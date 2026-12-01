import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

void main() => runApp(const DatabaseEditorApp());

class DatabaseEditorApp extends StatelessWidget {
  const DatabaseEditorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Zarvan DB Editor',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xffc8a66a),
        brightness: Brightness.dark,
      ),
      useMaterial3: true,
    ),
    home: const EditorHome(),
  );
}

class EditorHome extends StatefulWidget {
  const EditorHome({super.key});
  @override
  State<EditorHome> createState() => _EditorHomeState();
}

class _EditorHomeState extends State<EditorHome> {
  final path = TextEditingController();
  final filter = TextEditingController();
  final queryValue = TextEditingController();
  final json = TextEditingController();
  Map<String, dynamic>? snapshot;
  String? collection;
  String? selectedId;
  String status = 'Open a database snapshot to begin';
  bool dirty = false;
  bool quizContentFormat = false;
  bool showFields = false;
  static const pageSize = 100;
  int page = 0;
  String queryField = '';

  List<String> get collections =>
      ((snapshot?['collections'] as Map?)?.keys ?? const <String>[])
          .cast<String>()
          .toList()
        ..sort();
  List<Map<String, dynamic>> get documents {
    final rows = (snapshot?['collections']?[collection] as List?) ?? const [];
    final needle = filter.text.toLowerCase();
    final query = queryValue.text.trim();
    Object? expected = query;
    if (query.isNotEmpty) {
      try {
        expected = jsonDecode(query);
      } on FormatException {
        // Unquoted text is treated as a string value.
      }
    }
    return rows
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where(
          (e) =>
              (needle.isEmpty ||
                  jsonEncode(e).toLowerCase().contains(needle)) &&
              (query.isEmpty ||
                  queryField.isEmpty ||
                  jsonEncode(e[queryField]) == jsonEncode(expected)),
        )
        .toList()
      ..sort((a, b) => '${a['_id']}'.compareTo('${b['_id']}'));
  }

  Future<void> openDb() async {
    setState(() => status = 'Choose a database file…');
    try {
      final selected = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'ZARVAN database',
            extensions: ['json', 'db'],
          ),
        ],
      );
      if (selected == null) {
        if (mounted) setState(() => status = 'Open cancelled');
        return;
      }
      final file = File(selected.path);
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        throw const FormatException('The database root must be a JSON object.');
      }
      final parsed = Map<String, dynamic>.from(decoded);
      final isZarvanSnapshot =
          parsed['formatVersion'] == 1 && parsed['collections'] is Map;
      final isQuizContent =
          parsed['schemaVersion'] is int &&
          parsed['categories'] is List &&
          parsed['questions'] is List;
      if (!isZarvanSnapshot && !isQuizContent) {
        throw const FormatException(
          'Unsupported JSON database. Expected a ZARVAN snapshot or a quiz database with schemaVersion, categories, and questions.',
        );
      }
      quizContentFormat = isQuizContent && !isZarvanSnapshot;
      if (quizContentFormat) {
        parsed['formatVersion'] = 1;
        parsed['collections'] = {
          'categories': _withStableIds(parsed.remove('categories') as List),
          'questions': _withStableIds(parsed.remove('questions') as List),
        };
      }
      setState(() {
        snapshot = parsed;
        collection =
            ((parsed['collections'] as Map).keys.cast<String>().toList()
                  ..sort())
                .firstOrNull;
        selectedId = null;
        page = 0;
        json.clear();
        dirty = false;
        status = 'Loaded ${file.path}';
      });
    } catch (e) {
      if (mounted) {
        setState(() => status = 'Could not open database');
        message('Could not open database: $e');
      }
    }
  }

  Future<void> saveDb() async {
    if (snapshot == null) return;
    try {
      var target = path.text.trim();
      if (target.isEmpty) {
        final location = await getSaveLocation(
          suggestedName: 'database.json',
          acceptedTypeGroups: [
            const XTypeGroup(label: 'JSON database', extensions: ['json']),
          ],
        );
        if (location == null) return;
        target = location.path;
        path.text = target;
      }
      await File(target).writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(_snapshotForDisk())}\n',
      );
      setState(() {
        dirty = false;
        status = 'Saved $target';
      });
    } catch (e) {
      message('Could not save database: $e');
    }
  }

  Future<void> createDatabase() async {
    final location = await getSaveLocation(
      suggestedName: 'database.json',
      acceptedTypeGroups: [
        const XTypeGroup(label: 'JSON database', extensions: ['json']),
      ],
    );
    if (location == null) return;
    path.text = location.path;
    setState(() {
      snapshot = {
        'formatVersion': 1,
        'schemaVersion': 1,
        'collections': <String, dynamic>{},
      };
      quizContentFormat = false;
      collection = null;
      selectedId = null;
      dirty = true;
      status = 'New database';
    });
  }

  Map<String, dynamic> _snapshotForDisk() {
    final output = Map<String, dynamic>.from(snapshot!);
    if (quizContentFormat) {
      final collections = output.remove('collections') as Map;
      output.remove('formatVersion');
      output['categories'] = _withoutStableIds(
        (collections['categories'] as List?) ?? const [],
      );
      output['questions'] = _withoutStableIds(
        (collections['questions'] as List?) ?? const [],
      );
    }
    return output;
  }

  List<Map<String, dynamic>> _withStableIds(List rows) => [
    for (final row in rows)
      if (row is Map) {...Map<String, dynamic>.from(row), '_id': row['id']},
  ];

  List<Map<String, dynamic>> _withoutStableIds(List rows) => [
    for (final row in rows)
      if (row is Map)
        (() {
          final document = Map<String, dynamic>.from(row);
          final id = document.remove('_id');
          document['id'] = id;
          return document;
        })(),
  ];

  void select(Map<String, dynamic> doc) {
    setState(() {
      selectedId = doc['_id'] as String?;
      json.text = const JsonEncoder.withIndent(
        '  ',
      ).convert(_displayDocument(doc));
    });
  }

  Map<String, dynamic> _displayDocument(Map<String, dynamic> document) {
    final shown = Map<String, dynamic>.from(document);
    if (quizContentFormat) shown.remove('_id');
    return shown;
  }

  void commitDocument() {
    try {
      final decoded = jsonDecode(json.text);
      if (decoded is! Map)
        throw const FormatException('A document must be a JSON object.');
      final value = Map<String, dynamic>.from(decoded);
      if (quizContentFormat) {
        final id = value['_id'] ?? value['id'] ?? selectedId;
        value.remove('_id');
        if (id is! String || id.trim().isEmpty) {
          throw const FormatException(
            'Document must have a non-empty string id.',
          );
        }
        value['id'] = id;
        value['_id'] = id;
      }
      if (value['_id'] is! String || (value['_id'] as String).trim().isEmpty)
        throw const FormatException(
          'Document must have a non-empty string _id.',
        );
      final rows = snapshot!['collections'][collection] as List;
      final index = rows.indexWhere((e) => e is Map && e['_id'] == selectedId);
      final duplicate = rows.any(
        (e) => e is Map && e['_id'] == value['_id'] && e['_id'] != selectedId,
      );
      if (duplicate)
        throw const FormatException(
          'That _id already exists in this collection.',
        );
      if (index < 0) {
        rows.add(Map<String, dynamic>.from(value));
      } else {
        rows[index] = Map<String, dynamic>.from(value);
      }
      setState(() {
        selectedId = value['_id'] as String;
        dirty = true;
        status = 'Unsaved changes';
      });
      message('Document applied. Save the database to write the file.');
    } catch (e) {
      message('Invalid document: $e');
    }
  }

  void newDocument() {
    setState(() {
      selectedId = null;
      json.text = const JsonEncoder.withIndent('  ').convert(
        quizContentFormat ? {'id': 'new-document'} : {'_id': 'new-document'},
      );
    });
  }

  List<String> get visibleFields => {
    for (final doc in documents.take(pageSize)) ...doc.keys,
  }.where((field) => field != '_id').toList()..sort();

  Future<void> addCollection() async {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create collection'),
        content: TextField(
          controller: nameController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Collection name'),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, nameController.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (name == null ||
        name.isEmpty ||
        snapshot!['collections'].containsKey(name))
      return;
    setState(() {
      snapshot!['collections'][name] = [];
      collection = name;
      selectedId = null;
      json.clear();
      dirty = true;
      status = 'Collection $name created';
    });
  }

  Future<void> deleteCollection(String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "$name"?'),
        content: Text(
          'This removes ${(snapshot!['collections'][name] as List).length} documents from the open snapshot.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete collection'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      (snapshot!['collections'] as Map).remove(name);
      collection = collections.firstOrNull;
      selectedId = null;
      json.clear();
      dirty = true;
    });
  }

  void deleteDocument() {
    if (selectedId == null) return;
    setState(() {
      (snapshot!['collections'][collection] as List).removeWhere(
        (e) => e is Map && e['_id'] == selectedId,
      );
      selectedId = null;
      json.clear();
      dirty = true;
      status = 'Unsaved changes';
    });
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
          color: const Color(0xff17191c),
          child: Row(
            children: [
              const Icon(
                Icons.storage_rounded,
                size: 30,
                color: Color(0xffc8a66a),
              ),
              const SizedBox(width: 12),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ZARVAN DB',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.4,
                    ),
                  ),
                  Text(
                    'Document database workspace',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(width: 30),
              Expanded(
                child: TextField(
                  controller: path,
                  decoration: const InputDecoration(
                    hintText: '/path/to/database.json',
                    prefixIcon: Icon(Icons.insert_drive_file_outlined),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => openDb(),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: createDatabase,
                icon: const Icon(Icons.add),
                label: const Text('New'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: openDb,
                icon: const Icon(Icons.folder_open),
                label: const Text('Open'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: snapshot == null ? null : saveDb,
                icon: const Icon(Icons.save),
                label: Text(dirty ? 'Save *' : 'Save'),
              ),
            ],
          ),
        ),
        Expanded(
          child: snapshot == null
              ? _welcome()
              : Row(
                  children: [
                    SizedBox(width: 248, child: _collections()),
                    const VerticalDivider(width: 1),
                    SizedBox(width: 440, child: _documents()),
                    const VerticalDivider(width: 1),
                    Expanded(child: _editor()),
                  ],
                ),
        ),
        Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          color: const Color(0xff151923),
          child: Row(
            children: [
              Text(
                status,
                style: const TextStyle(fontSize: 11, color: Colors.white60),
              ),
              const Spacer(),
              if (snapshot != null)
                Text(
                  '${collections.length} collections  ·  ${collection == null ? 0 : (snapshot!['collections'][collection] as List).length} documents',
                  style: const TextStyle(fontSize: 11, color: Colors.white60),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _welcome() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.storage_rounded, size: 72, color: Color(0xffc8a66a)),
          const SizedBox(height: 22),
          const Text(
            'Open a database snapshot',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          const Text(
            'Load a ZARVAN JSON snapshot to browse collections, edit documents, and save changes.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white60),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: 460,
            child: TextField(
              controller: path,
              decoration: const InputDecoration(
                labelText: 'Database file path',
                hintText: '/path/to/database.json',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => openDb(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: openDb,
            icon: const Icon(Icons.folder_open),
            label: const Text('Open database'),
          ),
        ],
      ),
    ),
  );

  Widget _collections() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'COLLECTIONS',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.2,
                  color: Colors.white60,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Create collection',
              onPressed: quizContentFormat ? null : addCollection,
              icon: const Icon(Icons.add, size: 19),
            ),
          ],
        ),
      ),
      Expanded(
        child: ListView(
          children: [
            for (final name in collections)
              ListTile(
                selected: name == collection,
                leading: const Icon(Icons.table_rows_outlined, size: 19),
                title: Text(name, overflow: TextOverflow.ellipsis),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(snapshot!['collections'][name] as List).length}',
                      style: const TextStyle(color: Colors.white54),
                    ),
                    if (!quizContentFormat)
                      PopupMenuButton<String>(
                        tooltip: 'Collection actions',
                        onSelected: (_) => deleteCollection(name),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete collection'),
                          ),
                        ],
                      ),
                  ],
                ),
                onTap: () => setState(() {
                  collection = name;
                  selectedId = null;
                  page = 0;
                  json.clear();
                }),
              ),
          ],
        ),
      ),
    ],
  );
  Widget _documents() {
    final rows = documents;
    final pageRows = rows.skip(page * pageSize).take(pageSize).toList();
    final fields = visibleFields.take(2).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: TextField(
            controller: filter,
            onChanged: (_) => setState(() => page = 0),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search documents',
              isDense: true,
              suffixIcon: filter.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        filter.clear();
                        setState(() => page = 0);
                      },
                      icon: const Icon(Icons.close),
                    ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: queryField,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Field',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Any field')),
                    for (final field in visibleFields)
                      DropdownMenuItem(
                        value: field,
                        child: Text(field, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (value) => setState(() {
                    queryField = value ?? '';
                    page = 0;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: queryValue,
                  onChanged: (_) => setState(() => page = 0),
                  decoration: const InputDecoration(
                    labelText: 'Exact value',
                    hintText: 'e.g. birds',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  collection == null ? 'DOCUMENTS' : collection!.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.1,
                    color: Colors.white60,
                  ),
                ),
              ),
              Text(
                '${rows.length} results',
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
              IconButton(
                tooltip: 'New document',
                onPressed: collection == null ? null : newDocument,
                icon: const Icon(Icons.add, size: 19),
              ),
            ],
          ),
        ),
        Container(height: 1, color: Colors.white12),
        Expanded(
          child: pageRows.isEmpty
              ? const Center(
                  child: Text(
                    'No documents match this query',
                    style: TextStyle(color: Colors.white54),
                  ),
                )
              : ListView.builder(
                  itemCount: pageRows.length,
                  itemBuilder: (context, index) {
                    final doc = pageRows[index];
                    final summary = fields
                        .map((field) => '$field: ${_shortValue(doc[field])}')
                        .join('   ·   ');
                    return ListTile(
                      selected: doc['_id'] == selectedId,
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 2,
                      ),
                      leading: const Icon(
                        Icons.data_object,
                        size: 18,
                        color: Color(0xffc8a66a),
                      ),
                      title: Text(
                        '${doc['_id']}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                        ),
                      ),
                      subtitle: summary.isEmpty
                          ? null
                          : Text(
                              summary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white54,
                              ),
                            ),
                      onTap: () => select(doc),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Colors.white12)),
          ),
          height: 46,
          child: Row(
            children: [
              Text(
                '${rows.isEmpty ? 0 : page * pageSize + 1}–${(page * pageSize + pageSize).clamp(0, rows.length)} of ${rows.length}',
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Previous page',
                onPressed: page == 0 ? null : () => setState(() => page--),
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: 'Next page',
                onPressed: (page + 1) * pageSize >= rows.length
                    ? null
                    : () => setState(() => page++),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _shortValue(Object? value) {
    final text = value is String ? value : jsonEncode(value);
    return text.length > 80 ? '${text.substring(0, 77)}…' : text;
  }

  int get _editorFieldCount {
    try {
      final value = jsonDecode(json.text);
      return value is Map ? value.length : 0;
    } on FormatException {
      return 0;
    }
  }

  Widget _editor() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Colors.white12)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    selectedId == null ? 'New document' : selectedId!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    selectedId == null
                        ? 'Unsaved document'
                        : '$_editorFieldCount fields  ·  ${collection ?? ''}',
                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                ],
              ),
            ),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.data_object),
                  label: Text('JSON'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.view_list_outlined),
                  label: Text('Fields'),
                ),
              ],
              selected: {showFields},
              onSelectionChanged: (value) =>
                  setState(() => showFields = value.first),
              showSelectedIcon: false,
            ),
            const SizedBox(width: 14),
            IconButton(
              tooltip: 'Delete document',
              onPressed: selectedId == null ? null : deleteDocument,
              icon: const Icon(Icons.delete_outline),
            ),
            const SizedBox(width: 6),
            FilledButton.icon(
              onPressed: commitDocument,
              icon: const Icon(Icons.check, size: 17),
              label: const Text('Apply'),
            ),
          ],
        ),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
          child: showFields
              ? _fieldInspector()
              : TextField(
                  controller: json,
                  onChanged: (_) => setState(() {}),
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    height: 1.55,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Select a document or create one.',
                    alignLabelWithHint: true,
                    contentPadding: EdgeInsets.all(18),
                    border: OutlineInputBorder(),
                  ),
                ),
        ),
      ),
    ],
  );

  Widget _fieldInspector() {
    Map<String, dynamic>? doc;
    try {
      final value = jsonDecode(json.text);
      if (value is Map) doc = Map<String, dynamic>.from(value);
    } on FormatException {
      return const Center(child: Text('Fix the JSON before viewing fields.'));
    }
    if (doc == null || doc!.isEmpty)
      return const Center(child: Text('No fields yet.'));
    final fields = doc!.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xff17191c),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: ListView.separated(
        itemCount: fields.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, color: Colors.white10),
        itemBuilder: (context, index) {
          final entry = fields[index];
          final type = entry.value == null
              ? 'null'
              : entry.value is List
              ? 'array'
              : entry.value is Map
              ? 'object'
              : entry.value.runtimeType.toString().toLowerCase();
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 190,
                  child: Text(
                    entry.key,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      color: Color(0xffe4c489),
                    ),
                  ),
                ),
                SizedBox(
                  width: 90,
                  child: Text(
                    type,
                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                ),
                Expanded(
                  child: SelectableText(
                    _shortValue(entry.value),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
