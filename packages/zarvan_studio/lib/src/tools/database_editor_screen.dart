import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:zarvan_ui/zarvan_ui.dart';
import 'package:file_selector/file_selector.dart';

class DatabaseEditorScreen extends StatefulWidget {
  const DatabaseEditorScreen({super.key});
  @override
  State<DatabaseEditorScreen> createState() => _DatabaseEditorScreenState();
}

class _DatabaseEditorScreenState extends State<DatabaseEditorScreen> {
  final path = TextEditingController();
  final filter = TextEditingController();
  final queryValue = TextEditingController();
  final json = TextEditingController();
  Map<String, dynamic>? snapshot;
  String? collection;
  String? selectedId;
  String status = 'Open a database snapshot to begin';
  bool dirty = false;
  bool _draftDirty = false;
  bool _saving = false;
  bool _confirmingExit = false;
  String? _sourcePath;
  String? _sourceStamp;
  bool quizContentFormat = false;
  bool showFields = false;
  static const pageSize = 100;
  int page = 0;
  String queryField = '';

  bool get _hasUnsavedChanges => dirty || _draftDirty;

  String _stampOf(String target) {
    try {
      final file = File(target);
      if (!file.existsSync()) return 'missing';
      final stat = file.statSync();
      if (stat.type != FileSystemEntityType.file) return 'missing';
      return '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
    } on Object {
      return 'unavailable';
    }
  }

  Future<bool> _confirmDiscardUnsaved(String action) async {
    if (!_hasUnsavedChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved database edits?'),
        content: Text('$action will discard changes that have not been saved.'),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep editing'),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.destructive,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard and continue'),
          ),
        ],
      ),
    );
    return mounted && discard == true;
  }

  Future<bool> _confirmDiscardDraft(String action) async {
    if (!_draftDirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unapplied document edits?'),
        content: Text(
          '$action will discard the current JSON draft. Changes already applied to the database will remain unsaved.',
        ),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep editing'),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.destructive,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard draft'),
          ),
        ],
      ),
    );
    return mounted && discard == true;
  }

  Future<bool> _confirmReplaceFile(String target) async {
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace existing file?'),
        content: Text('$target already exists. Replace its contents?'),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.destructive,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Replace file'),
          ),
        ],
      ),
    );
    return mounted && replace == true;
  }

  Future<void> _confirmExit() async {
    if (_confirmingExit || !mounted) return;
    _confirmingExit = true;
    try {
      if (await _confirmDiscardUnsaved('Leaving the Database Editor') &&
          mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      _confirmingExit = false;
    }
  }

  @override
  void dispose() {
    path.dispose();
    filter.dispose();
    queryValue.dispose();
    json.dispose();
    super.dispose();
  }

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

  Future<void> openDb({bool useTypedPath = false}) async {
    if (_saving) return;
    if (!await _confirmDiscardUnsaved('Opening another database') || !mounted) {
      return;
    }
    setState(() => status = 'Choose a database file…');
    try {
      var target = useTypedPath ? path.text.trim() : '';
      if (target.isEmpty) {
        final selected = await openFile(
          acceptedTypeGroups: [
            const XTypeGroup(
              label: 'ZARVAN database',
              extensions: ['json', 'db'],
            ),
          ],
        );
        if (!mounted) return;
        if (selected == null) {
          if (mounted) setState(() => status = 'Open cancelled');
          return;
        }
        target = selected.path;
      }
      final file = File(target);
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
      final loadedQuizContentFormat = isQuizContent && !isZarvanSnapshot;
      if (loadedQuizContentFormat) {
        parsed['formatVersion'] = 1;
        parsed['collections'] = {
          'categories': _withStableIds(parsed.remove('categories') as List),
          'questions': _withStableIds(parsed.remove('questions') as List),
        };
      }
      if (!mounted) return;
      setState(() {
        path.text = file.path;
        _sourcePath = file.path;
        _sourceStamp = _stampOf(file.path);
        snapshot = parsed;
        quizContentFormat = loadedQuizContentFormat;
        collection =
            ((parsed['collections'] as Map).keys.cast<String>().toList()
                  ..sort())
                .firstOrNull;
        selectedId = null;
        page = 0;
        json.clear();
        dirty = false;
        _draftDirty = false;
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
    if (snapshot == null || _saving) return;
    if (_draftDirty) {
      message('Apply the current document edits before saving the database.');
      return;
    }
    setState(() => _saving = true);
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
        if (!mounted) return;
        target = location.path;
        path.text = target;
      }
      if (target == _sourcePath &&
          _sourceStamp != null &&
          _sourceStamp != _stampOf(target)) {
        const conflictMessage =
            'This database changed outside Studio. Reopen it before saving to protect the newer file.';
        setState(() => status = 'Changed on disk · save blocked');
        message(conflictMessage);
        return;
      }
      final destination = File(target);
      if (target != _sourcePath && await destination.exists()) {
        if (!mounted || !await _confirmReplaceFile(target)) return;
      }
      final contents =
          '${const JsonEncoder.withIndent('  ').convert(_snapshotForDisk())}\n';
      await _writeAtomically(destination, contents);
      if (!mounted) return;
      _sourcePath = target;
      _sourceStamp = _stampOf(target);
      setState(() {
        final currentContents =
            '${const JsonEncoder.withIndent('  ').convert(_snapshotForDisk())}\n';
        dirty = currentContents != contents;
        status = dirty ? 'Saved $target · newer edits remain' : 'Saved $target';
      });
    } catch (e) {
      if (mounted) message('Could not save database: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _writeAtomically(File target, String contents) async {
    await target.parent.create(recursive: true);
    final temporary = File(
      '${target.path}.studio-${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    final backup = File(
      '${target.path}.studio-${DateTime.now().microsecondsSinceEpoch}.bak',
    );
    var hadOriginal = false;
    var committed = false;
    try {
      await temporary.writeAsString(contents, flush: true);
      hadOriginal = await target.exists();
      if (hadOriginal) await target.rename(backup.path);
      try {
        await temporary.rename(target.path);
        committed = true;
      } on Object {
        if (hadOriginal && await backup.exists() && !await target.exists()) {
          await backup.rename(target.path);
        }
        rethrow;
      }
    } finally {
      if (await temporary.exists()) await temporary.delete();
      if (committed && await backup.exists()) {
        try {
          await backup.delete();
        } on Object {
          // A leftover backup does not invalidate a successfully replaced file.
        }
      }
    }
  }

  Future<void> createDatabase() async {
    if (_saving) return;
    if (!await _confirmDiscardUnsaved('Creating a new database') || !mounted) {
      return;
    }
    final location = await getSaveLocation(
      suggestedName: 'database.json',
      acceptedTypeGroups: [
        const XTypeGroup(label: 'JSON database', extensions: ['json']),
      ],
    );
    if (location == null) return;
    if (!mounted) return;
    if (await File(location.path).exists() &&
        !await _confirmReplaceFile(location.path)) {
      return;
    }
    if (!mounted) return;
    path.text = location.path;
    _sourcePath = location.path;
    _sourceStamp = _stampOf(location.path);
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
      _draftDirty = false;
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

  Future<void> select(Map<String, dynamic> doc) async {
    if (_draftDirty &&
        !await _confirmDiscardDraft('Selecting another document')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      selectedId = doc['_id'] as String?;
      _draftDirty = false;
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
      if (decoded is! Map) {
        throw const FormatException('A document must be a JSON object.');
      }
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
      if (value['_id'] is! String || (value['_id'] as String).trim().isEmpty) {
        throw const FormatException(
          'Document must have a non-empty string _id.',
        );
      }
      final rows = snapshot!['collections'][collection] as List;
      final index = rows.indexWhere((e) => e is Map && e['_id'] == selectedId);
      final duplicate = rows.any(
        (e) => e is Map && e['_id'] == value['_id'] && e['_id'] != selectedId,
      );
      if (duplicate) {
        throw const FormatException(
          'That _id already exists in this collection.',
        );
      }
      if (index < 0) {
        rows.add(Map<String, dynamic>.from(value));
      } else {
        rows[index] = Map<String, dynamic>.from(value);
      }
      setState(() {
        selectedId = value['_id'] as String;
        dirty = true;
        _draftDirty = false;
        status = 'Unsaved changes';
      });
      message('Document applied. Save the database to write the file.');
    } catch (e) {
      message('Invalid document: $e');
    }
  }

  Future<void> newDocument() async {
    if (_draftDirty &&
        !await _confirmDiscardDraft('Creating another document')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      selectedId = null;
      _draftDirty = true;
      status = 'New document edits not applied';
      json.text = const JsonEncoder.withIndent('  ').convert(
        quizContentFormat ? {'id': 'new-document'} : {'_id': 'new-document'},
      );
    });
  }

  List<String> get visibleFields => {
    for (final doc in documents.take(pageSize)) ...doc.keys,
  }.where((field) => field != '_id').toList()..sort();

  Future<void> addCollection() async {
    if (_draftDirty && !await _confirmDiscardDraft('Creating a collection')) {
      return;
    }
    if (!mounted) return;
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create collection'),
        content: context.zarvanUi.textField(
          controller: nameController,
          autofocus: true,
          labelText: 'Collection name',
          hintText: 'Collection name',
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.primary,
            onPressed: () => Navigator.pop(context, nameController.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (!mounted) return;
    if (name == null ||
        name.isEmpty ||
        snapshot!['collections'].containsKey(name)) {
      return;
    }
    setState(() {
      snapshot!['collections'][name] = [];
      collection = name;
      selectedId = null;
      _draftDirty = false;
      json.clear();
      dirty = true;
      status = 'Collection $name created';
    });
  }

  Future<void> deleteCollection(String name) async {
    if (_draftDirty &&
        !await _confirmDiscardDraft('Deleting this collection')) {
      return;
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "$name"?'),
        content: Text(
          'This removes ${(snapshot!['collections'][name] as List).length} documents from the open snapshot.',
        ),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.destructive,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete collection'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      (snapshot!['collections'] as Map).remove(name);
      collection = collections.firstOrNull;
      selectedId = null;
      _draftDirty = false;
      json.clear();
      dirty = true;
    });
  }

  Future<void> deleteDocument() async {
    if (selectedId == null) return;
    if (_draftDirty && !await _confirmDiscardDraft('Deleting this document')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      (snapshot!['collections'][collection] as List).removeWhere(
        (e) => e is Map && e['_id'] == selectedId,
      );
      selectedId = null;
      _draftDirty = false;
      json.clear();
      dirty = true;
      status = 'Unsaved changes';
    });
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_hasUnsavedChanges,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _confirmExit();
    },
    child: Scaffold(
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
            color: ZarvanDesktopPalette.of(context).panel,
            child: Row(
              children: [
                context.zarvanUi.iconButton(
                  tooltip: 'Back to Studio',
                  icon: Icons.arrow_back,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.storage_rounded,
                  size: 30,
                  color: ZarvanDesktopPalette.of(context).accent,
                ),
                const SizedBox(width: 12),
                Column(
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
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 30),
                Expanded(
                  child: context.zarvanUi.textField(
                    controller: path,
                    hintText: '/path/to/database.json',
                    prefixIcon: Icons.insert_drive_file_outlined,
                    onSubmitted: (_) => openDb(useTypedPath: true),
                  ),
                ),
                const SizedBox(width: 8),
                context.zarvanUi.button(
                  onPressed: _saving ? null : createDatabase,
                  icon: Icons.add,
                  variant: ZarvanActionVariant.secondary,
                  child: const Text('New'),
                ),
                const SizedBox(width: 8),
                context.zarvanUi.button(
                  onPressed: _saving ? null : openDb,
                  icon: Icons.folder_open,
                  variant: ZarvanActionVariant.secondary,
                  child: const Text('Open'),
                ),
                const SizedBox(width: 8),
                context.zarvanUi.button(
                  onPressed: snapshot == null || _saving ? null : saveDb,
                  icon: Icons.save,
                  variant: ZarvanActionVariant.primary,
                  child: Text(
                    _saving
                        ? 'Saving…'
                        : _hasUnsavedChanges
                        ? 'Save *'
                        : 'Save',
                  ),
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
            color: ZarvanDesktopPalette.of(context).panel,
            child: Row(
              children: [
                Text(
                  status,
                  style: TextStyle(
                    fontSize: 11,
                    color: status.startsWith('Changed on disk')
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (snapshot != null)
                  Text(
                    '${collections.length} collections  ·  ${collection == null ? 0 : (snapshot!['collections'][collection] as List).length} documents',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _welcome() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.storage_rounded,
            size: 72,
            color: ZarvanDesktopPalette.of(context).accent,
          ),
          const SizedBox(height: 22),
          Text(
            'Open a database snapshot',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Text(
            'Load a ZARVAN JSON snapshot to browse collections, edit documents, and save changes.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: 460,
            child: context.zarvanUi.textField(
              controller: path,
              labelText: 'Database file path',
              hintText: '/path/to/database.json',
              onSubmitted: (_) => openDb(useTypedPath: true),
            ),
          ),
          const SizedBox(height: 12),
          context.zarvanUi.button(
            onPressed: openDb,
            icon: Icons.folder_open,
            variant: ZarvanActionVariant.primary,
            size: ZarvanActionSize.large,
            child: const Text('Open database'),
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
            Expanded(
              child: Text(
                'COLLECTIONS',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.2,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            context.zarvanUi.iconButton(
              tooltip: 'Create collection',
              icon: Icons.add,
              onPressed: quizContentFormat ? null : addCollection,
            ),
          ],
        ),
      ),
      Expanded(
        child: ListView(
          children: [
            for (final name in collections)
              context.zarvanUi.listRow(
                selected: name == collection,
                leading: const Icon(Icons.table_rows_outlined, size: 19),
                title: name,
                subtitle:
                    '${(snapshot!['collections'][name] as List).length} documents',
                trailing: quizContentFormat
                    ? null
                    : PopupMenuButton<String>(
                        tooltip: 'Collection actions',
                        onSelected: (_) => deleteCollection(name),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete collection'),
                          ),
                        ],
                      ),
                onPressed: () async {
                  if (_draftDirty &&
                      !await _confirmDiscardDraft('Switching collections')) {
                    return;
                  }
                  if (!mounted) return;
                  setState(() {
                    collection = name;
                    queryField = '';
                    selectedId = null;
                    _draftDirty = false;
                    page = 0;
                    json.clear();
                  });
                },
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
          child: context.zarvanUi.textField(
            controller: filter,
            prefixIcon: Icons.search,
            hintText: 'Search documents',
            onChanged: (_) => setState(() => page = 0),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: Row(
            children: [
              Expanded(
                child: context.zarvanUi.select<String>(
                  value: queryField,
                  label: 'Field',
                  options: [
                    const ZarvanOption(value: '', label: 'Any field'),
                    for (final field in visibleFields)
                      ZarvanOption(value: field, label: field),
                  ],
                  onChanged: (value) => setState(() {
                    queryField = value ?? '';
                    page = 0;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: context.zarvanUi.textField(
                  controller: queryValue,
                  onChanged: (_) => setState(() => page = 0),
                  labelText: 'Exact value',
                  hintText: 'e.g. birds',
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
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.1,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                '${rows.length} results',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              context.zarvanUi.iconButton(
                tooltip: 'New document',
                icon: Icons.add,
                onPressed: collection == null ? null : newDocument,
              ),
            ],
          ),
        ),
        Container(height: 1, color: ZarvanDesktopPalette.of(context).border),
        Expanded(
          child: pageRows.isEmpty
              ? Center(
                  child: Text(
                    'No documents match this query',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: pageRows.length,
                  itemBuilder: (context, index) {
                    final doc = pageRows[index];
                    final summary = fields
                        .map((field) => '$field: ${_shortValue(doc[field])}')
                        .join('   ·   ');
                    return context.zarvanUi.listRow(
                      selected: doc['_id'] == selectedId,
                      leading: const Icon(Icons.data_object, size: 18),
                      title: '${doc['_id']}',
                      subtitle: summary.isEmpty ? null : summary,
                      onPressed: () => select(doc),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: ZarvanDesktopPalette.of(context).border),
            ),
          ),
          height: 46,
          child: Row(
            children: [
              Text(
                '${rows.isEmpty ? 0 : page * pageSize + 1}–${(page * pageSize + pageSize).clamp(0, rows.length)} of ${rows.length}',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              context.zarvanUi.iconButton(
                tooltip: 'Previous page',
                icon: Icons.chevron_left,
                onPressed: page == 0 ? null : () => setState(() => page--),
              ),
              context.zarvanUi.iconButton(
                tooltip: 'Next page',
                icon: Icons.chevron_right,
                onPressed: (page + 1) * pageSize >= rows.length
                    ? null
                    : () => setState(() => page++),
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
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: ZarvanDesktopPalette.of(context).border),
          ),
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
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            context.zarvanUi.segmented<bool>(
              options: const [
                ZarvanOption(
                  value: false,
                  label: 'JSON',
                  icon: Icons.data_object,
                ),
                ZarvanOption(
                  value: true,
                  label: 'Fields',
                  icon: Icons.view_list_outlined,
                ),
              ],
              value: showFields,
              onChanged: (value) {
                if (value != null) setState(() => showFields = value);
              },
            ),
            const SizedBox(width: 14),
            context.zarvanUi.iconButton(
              icon: Icons.delete_outline,
              tooltip: 'Delete document',
              variant: ZarvanActionVariant.destructive,
              onPressed: selectedId == null ? null : deleteDocument,
            ),
            const SizedBox(width: 6),
            context.zarvanUi.button(
              onPressed: commitDocument,
              icon: Icons.check,
              variant: ZarvanActionVariant.primary,
              child: const Text('Apply'),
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
                  onChanged: (_) => setState(() {
                    _draftDirty = true;
                    status = 'Document edits not applied';
                  }),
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
    final document = doc;
    if (document == null || document.isEmpty) {
      return const Center(child: Text('No fields yet.'));
    }
    final fields = document.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ZarvanDesktopPalette.of(context).panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ZarvanDesktopPalette.of(context).border),
      ),
      child: ListView.separated(
        itemCount: fields.length,
        separatorBuilder: (_, _) =>
            Divider(height: 1, color: ZarvanDesktopPalette.of(context).border),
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
                    style: TextStyle(
                      fontFamily: 'monospace',
                      color: ZarvanDesktopPalette.of(context).accentHover,
                    ),
                  ),
                ),
                SizedBox(
                  width: 90,
                  child: Text(
                    type,
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
