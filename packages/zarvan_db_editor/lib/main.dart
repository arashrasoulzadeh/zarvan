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
  final json = TextEditingController();
  Map<String, dynamic>? snapshot;
  String? collection;
  String? selectedId;
  String status = 'Open a database snapshot to begin';
  bool dirty = false;

  List<String> get collections =>
      ((snapshot?['collections'] as Map?)?.keys ?? const <String>[])
          .cast<String>()
          .toList()
        ..sort();
  List<Map<String, dynamic>> get documents {
    final rows = (snapshot?['collections']?[collection] as List?) ?? const [];
    final needle = filter.text.toLowerCase();
    return rows
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where(
          (e) => needle.isEmpty || jsonEncode(e).toLowerCase().contains(needle),
        )
        .toList()
      ..sort((a, b) => '${a['_id']}'.compareTo('${b['_id']}'));
  }

  Future<void> openDb() async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'ZARVAN database',
            extensions: ['json', 'db'],
          ),
        ],
      );
      if (selected == null) return;
      final file = File(selected.path);
      final parsed =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if (parsed['formatVersion'] != 1 || parsed['collections'] is! Map)
        throw const FormatException(
          'Unsupported database snapshot. Expected formatVersion 1 with collections.',
        );
      setState(() {
        snapshot = parsed;
        collection =
            ((parsed['collections'] as Map).keys.cast<String>().toList()
                  ..sort())
                .firstOrNull;
        selectedId = null;
        json.clear();
        dirty = false;
        status = 'Loaded ${file.path}';
      });
    } catch (e) {
      message('Could not open database: $e');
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
        '${const JsonEncoder.withIndent('  ').convert(snapshot)}\n',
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
      collection = null;
      selectedId = null;
      dirty = true;
      status = 'New database';
    });
  }

  void select(Map<String, dynamic> doc) {
    setState(() {
      selectedId = doc['_id'] as String?;
      json.text = const JsonEncoder.withIndent('  ').convert(doc);
    });
  }

  void commitDocument() {
    try {
      final value = jsonDecode(json.text);
      if (value is! Map ||
          value['_id'] is! String ||
          (value['_id'] as String).trim().isEmpty)
        throw const FormatException(
          'Document must be an object with a non-empty string _id.',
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
      json.text = const JsonEncoder.withIndent(
        '  ',
      ).convert({'_id': 'new-document'});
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
                    SizedBox(width: 220, child: _collections()),
                    const VerticalDivider(width: 1),
                    SizedBox(width: 340, child: _documents()),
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
              tooltip: 'Add collection',
              onPressed: () {
                final name = 'collection_${collections.length + 1}';
                (snapshot!['collections'] as Map)[name] = [];
                setState(() {
                  collection = name;
                  dirty = true;
                });
              },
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
                leading: const Icon(Icons.table_chart_outlined, size: 18),
                title: Text(name, overflow: TextOverflow.ellipsis),
                trailing: Text(
                  '${(snapshot!['collections'][name] as List).length}',
                  style: const TextStyle(color: Colors.white54),
                ),
                onTap: () => setState(() {
                  collection = name;
                  selectedId = null;
                  json.clear();
                }),
              ),
          ],
        ),
      ),
    ],
  );
  Widget _documents() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
        child: TextField(
          controller: filter,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Filter documents…',
            isDense: true,
            border: OutlineInputBorder(),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Text(
              '${documents.length} DOCUMENTS',
              style: const TextStyle(
                fontSize: 10,
                letterSpacing: 1,
                color: Colors.white54,
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'New document',
              onPressed: newDocument,
              icon: const Icon(Icons.add, size: 19),
            ),
          ],
        ),
      ),
      Expanded(
        child: ListView(
          children: [
            for (final doc in documents)
              ListTile(
                selected: doc['_id'] == selectedId,
                dense: true,
                leading: const Icon(Icons.data_object, size: 18),
                title: Text('${doc['_id']}', overflow: TextOverflow.ellipsis),
                onTap: () => select(doc),
              ),
          ],
        ),
      ),
    ],
  );
  Widget _editor() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'DOCUMENT EDITOR',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.2,
                  color: Colors.white60,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: selectedId == null ? null : deleteDocument,
              icon: const Icon(Icons.delete_outline, size: 17),
              label: const Text('Delete'),
            ),
            const SizedBox(width: 8),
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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: TextField(
            controller: json,
            expands: true,
            minLines: null,
            maxLines: null,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              height: 1.5,
            ),
            decoration: const InputDecoration(
              hintText: 'Select a document or create one. Edit its JSON here.',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
        ),
      ),
    ],
  );
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
