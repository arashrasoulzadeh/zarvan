import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/studio_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../prefs/shortcuts.dart';
import '../prefs/strings.dart';

/// Visual editor screen for browsing, querying, and editing ZARVAN document databases in Studio.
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
  String status = StudioStrings.t('database.status.openToBegin');
  bool dirty = false;
  bool _draftDirty = false;
  bool _saving = false;
  bool _confirmingExit = false;
  bool _externalConflict = false;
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
        title: Text(StudioStrings.t('database.discardUnsavedTitle')),
        content: Text(
          StudioStrings.t('database.discardUnsavedBody', {'action': action}),
        ),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(StudioStrings.t('project.keepEditing')),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.destructive,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(StudioStrings.t('project.discardContinue')),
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
        title: Text(StudioStrings.t('database.discardDraftTitle')),
        content: Text(
          StudioStrings.t('database.discardDraftBody', {'action': action}),
        ),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(StudioStrings.t('project.keepEditing')),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.destructive,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(StudioStrings.t('project.discardContinue')),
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
        title: Text(StudioStrings.t('database.replaceFileTitle')),
        content: Text(
          StudioStrings.t('database.replaceFileBody', {'path': target}),
        ),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(StudioStrings.t('common.cancel')),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.destructive,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(StudioStrings.t('database.replaceFile')),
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
      if (await _confirmDiscardUnsaved(
            StudioStrings.t('database.action.leave'),
          ) &&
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
    if (!await _confirmDiscardUnsaved(
          StudioStrings.t('database.action.openAnother'),
        ) ||
        !mounted) {
      return;
    }
    setState(() => status = StudioStrings.t('database.status.chooseFile'));
    try {
      var target = useTypedPath ? path.text.trim() : '';
      if (target.isEmpty) {
        final selected = await openFile(
          acceptedTypeGroups: [
            XTypeGroup(
              label: StudioStrings.t('database.fileType'),
              extensions: const ['json', 'db'],
            ),
          ],
        );
        if (!mounted) return;
        if (selected == null) {
          if (mounted) {
            setState(
              () => status = StudioStrings.t('database.status.cancelled'),
            );
          }
          return;
        }
        target = selected.path;
      }
      final file = File(target);
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        throw FormatException(StudioStrings.t('database.error.rootObject'));
      }
      final parsed = Map<String, dynamic>.from(decoded);
      final isZarvanSnapshot =
          parsed['formatVersion'] == 1 && parsed['collections'] is Map;
      final isQuizContent =
          parsed['schemaVersion'] is int &&
          parsed['categories'] is List &&
          parsed['questions'] is List;
      if (!isZarvanSnapshot && !isQuizContent) {
        throw FormatException(
          StudioStrings.t('database.error.unsupportedFormat'),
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
        status = StudioStrings.t('database.status.loaded', {'path': file.path});
      });
    } catch (e) {
      if (mounted) {
        setState(() => status = StudioStrings.t('database.error.open'));
        message(StudioStrings.t('database.error.openDetails', {'error': e}));
      }
    }
  }

  Future<void> saveDb({bool forceOverwrite = false}) async {
    if (snapshot == null || _saving) return;
    if (_draftDirty) {
      message(StudioStrings.t('database.applyBeforeSave'));
      return;
    }
    setState(() => _saving = true);
    try {
      var target = path.text.trim();
      if (target.isEmpty) {
        final location = await getSaveLocation(
          suggestedName: 'database.json',
          acceptedTypeGroups: [
            XTypeGroup(
              label: StudioStrings.t('database.fileType'),
              extensions: const ['json'],
            ),
          ],
        );
        if (location == null) return;
        if (!mounted) return;
        target = location.path;
        path.text = target;
      }
      if (!forceOverwrite &&
          target == _sourcePath &&
          _sourceStamp != null &&
          _sourceStamp != _stampOf(target)) {
        final conflictMessage = StudioStrings.t(
          'database.error.externalChange',
        );
        setState(() {
          _externalConflict = true;
          status = StudioStrings.t('database.status.saveBlocked');
        });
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
      _externalConflict = false;
      setState(() {
        final currentContents =
            '${const JsonEncoder.withIndent('  ').convert(_snapshotForDisk())}\n';
        dirty = currentContents != contents;
        status = StudioStrings.t(
          dirty ? 'database.status.savedWithEdits' : 'database.status.saved',
          {'path': target},
        );
      });
    } catch (e) {
      if (mounted) {
        message(StudioStrings.t('database.error.save', {'error': e}));
      }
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
    if (!await _confirmDiscardUnsaved(
          StudioStrings.t('database.action.create'),
        ) ||
        !mounted) {
      return;
    }
    final location = await getSaveLocation(
      suggestedName: 'database.json',
      acceptedTypeGroups: [
        XTypeGroup(
          label: StudioStrings.t('database.fileType'),
          extensions: const ['json'],
        ),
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
      status = StudioStrings.t('database.status.newDatabase');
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
        !await _confirmDiscardDraft(
          StudioStrings.t('database.action.selectDocument'),
        )) {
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
        throw FormatException(StudioStrings.t('database.error.documentObject'));
      }
      final value = Map<String, dynamic>.from(decoded);
      if (quizContentFormat) {
        final id = value['_id'] ?? value['id'] ?? selectedId;
        value.remove('_id');
        if (id is! String || id.trim().isEmpty) {
          throw FormatException(StudioStrings.t('database.error.documentId'));
        }
        value['id'] = id;
        value['_id'] = id;
      }
      if (value['_id'] is! String || (value['_id'] as String).trim().isEmpty) {
        throw FormatException(
          StudioStrings.t('database.error.documentInternalId'),
        );
      }
      final rows = snapshot!['collections'][collection] as List;
      final index = rows.indexWhere((e) => e is Map && e['_id'] == selectedId);
      final duplicate = rows.any(
        (e) => e is Map && e['_id'] == value['_id'] && e['_id'] != selectedId,
      );
      if (duplicate) {
        throw FormatException(StudioStrings.t('database.error.duplicateId'));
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
        status = StudioStrings.t('project.unsaved');
      });
      message(StudioStrings.t('database.documentApplied'));
    } catch (e) {
      message(StudioStrings.t('database.error.invalidDocument', {'error': e}));
    }
  }

  Future<void> newDocument() async {
    if (_draftDirty &&
        !await _confirmDiscardDraft(
          StudioStrings.t('database.action.createDocument'),
        )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      selectedId = null;
      _draftDirty = true;
      status = StudioStrings.t('database.status.newDocumentDraft');
      json.text = const JsonEncoder.withIndent('  ').convert(
        quizContentFormat ? {'id': 'new-document'} : {'_id': 'new-document'},
      );
    });
  }

  List<String> get visibleFields => {
    for (final doc in documents.take(pageSize)) ...doc.keys,
  }.where((field) => field != '_id').toList()..sort();

  Future<void> addCollection() async {
    if (_draftDirty &&
        !await _confirmDiscardDraft(
          StudioStrings.t('database.action.createCollection'),
        )) {
      return;
    }
    if (!mounted) return;
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(StudioStrings.t('database.createCollection')),
        content: context.zarvanUi.textField(
          controller: nameController,
          autofocus: true,
          labelText: StudioStrings.t('database.collectionName'),
          hintText: StudioStrings.t('database.collectionName'),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.pop(context),
            child: Text(StudioStrings.t('common.cancel')),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.primary,
            onPressed: () => Navigator.pop(context, nameController.text.trim()),
            child: Text(StudioStrings.t('project.create')),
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
      status = StudioStrings.t('database.status.collectionCreated', {
        'name': name,
      });
    });
  }

  Future<void> deleteCollection(String name) async {
    if (_draftDirty &&
        !await _confirmDiscardDraft(
          StudioStrings.t('database.action.deleteCollection'),
        )) {
      return;
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          StudioStrings.t('database.confirmDeleteCollection', {'name': name}),
        ),
        content: Text(
          StudioStrings.t('database.deleteCollectionBody', {
            'count': (snapshot!['collections'][name] as List).length,
          }),
        ),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.pop(context, false),
            child: Text(StudioStrings.t('common.cancel')),
          ),
          context.zarvanUi.button(
            variant: ZarvanActionVariant.destructive,
            onPressed: () => Navigator.pop(context, true),
            child: Text(StudioStrings.t('database.deleteCollection')),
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
    if (_draftDirty &&
        !await _confirmDiscardDraft(
          StudioStrings.t('database.action.deleteDocument'),
        )) {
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
      status = StudioStrings.t('project.unsaved');
    });
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: StudioStrings.isRtl ? TextDirection.rtl : TextDirection.ltr,
    child: CallbackShortcuts(
      bindings: ShortcutMap.current.bindings({
        StudioAction.save: () => saveDb(),
      }),
      child: PopScope(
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
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final identity = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        context.zarvanUi.iconButton(
                          tooltip: StudioStrings.t('settings.back'),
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
                              StudioStrings.t('database.workspaceSubtitle'),
                              style: TextStyle(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                    final pathField = context.zarvanUi.textField(
                      controller: path,
                      hintText: '/path/to/database.json',
                      prefixIcon: Icons.insert_drive_file_outlined,
                      onSubmitted: (_) => openDb(useTypedPath: true),
                    );
                    final actions = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        context.zarvanUi.button(
                          onPressed: _saving ? null : createDatabase,
                          icon: Icons.add,
                          variant: ZarvanActionVariant.secondary,
                          child: Text(StudioStrings.t('database.new')),
                        ),
                        const SizedBox(width: 8),
                        context.zarvanUi.button(
                          onPressed: _saving ? null : openDb,
                          icon: Icons.folder_open,
                          variant: ZarvanActionVariant.secondary,
                          child: Text(StudioStrings.t('database.open')),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: StudioStrings.t('database.saveShortcut', {
                            'shortcut': formatShortcut(
                              ShortcutMap.current.bindingFor(StudioAction.save),
                            ),
                          }),
                          child: context.zarvanUi.button(
                            onPressed: snapshot == null || _saving
                                ? null
                                : saveDb,
                            icon: Icons.save,
                            variant: ZarvanActionVariant.primary,
                            child: Text(
                              _saving
                                  ? StudioStrings.t('database.saving')
                                  : _hasUnsavedChanges
                                  ? StudioStrings.t('database.saveDirty')
                                  : StudioStrings.t('database.save'),
                            ),
                          ),
                        ),
                      ],
                    );
                    if (constraints.maxWidth < 1120) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          identity,
                          const SizedBox(height: 12),
                          pathField,
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: actions,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        identity,
                        const SizedBox(width: 30),
                        Expanded(child: pathField),
                        const SizedBox(width: 8),
                        actions,
                      ],
                    );
                  },
                ),
              ),
              if (_externalConflict)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: KeyedSubtree(
                    key: const Key('database-conflict-banner'),
                    child: context.zarvanUi.surface(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.sync_problem_outlined,
                            size: 18,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              StudioStrings.t('database.conflictBanner'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(width: 8),
                          KeyedSubtree(
                            key: const Key('database-conflict-reload'),
                            child: context.zarvanUi.button(
                              variant: ZarvanActionVariant.secondary,
                              size: ZarvanActionSize.compact,
                              onPressed: _saving
                                  ? null
                                  : () async {
                                      setState(() {
                                        dirty = false;
                                        _draftDirty = false;
                                        _externalConflict = false;
                                      });
                                      await openDb(useTypedPath: true);
                                    },
                              child: Text(
                                StudioStrings.t('database.reloadFromDisk'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          KeyedSubtree(
                            key: const Key('database-conflict-overwrite'),
                            child: context.zarvanUi.button(
                              variant: ZarvanActionVariant.destructive,
                              size: ZarvanActionSize.compact,
                              onPressed: _saving
                                  ? null
                                  : () => saveDb(forceOverwrite: true),
                              child: Text(
                                StudioStrings.t('database.overwriteDisk'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: snapshot == null
                      ? _welcome()
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            if (constraints.maxWidth < 960) {
                              return Column(
                                children: [
                                  Expanded(
                                    flex: 4,
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: (constraints.maxWidth * .32)
                                              .clamp(140.0, 240.0)
                                              .toDouble(),
                                          child: _workspaceFrame(
                                            child: _collections(),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: _workspaceFrame(
                                            child: _documents(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Expanded(
                                    flex: 6,
                                    child: _workspaceFrame(child: _editor()),
                                  ),
                                ],
                              );
                            }
                            final collectionWidth = (constraints.maxWidth * .22)
                                .clamp(200.0, 270.0)
                                .toDouble();
                            final documentWidth = (constraints.maxWidth * .32)
                                .clamp(300.0, 440.0)
                                .toDouble();
                            return Row(
                              children: [
                                SizedBox(
                                  width: collectionWidth,
                                  child: _workspaceFrame(child: _collections()),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: documentWidth,
                                  child: _workspaceFrame(child: _documents()),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _workspaceFrame(child: _editor()),
                                ),
                              ],
                            );
                          },
                        ),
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
                        color:
                            status ==
                                StudioStrings.t('database.status.saveBlocked')
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    if (snapshot != null)
                      Text(
                        StudioStrings.t('database.summaryCounts', {
                          'collections': collections.length,
                          'documents': collection == null
                              ? 0
                              : (snapshot!['collections'][collection] as List)
                                    .length,
                        }),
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
      ),
    ),
  );

  Widget _workspaceFrame({required Widget child}) => ClipRRect(
    borderRadius: BorderRadius.circular(7),
    child: context.zarvanUi.surface(padding: EdgeInsets.zero, child: child),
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
            StudioStrings.t('database.welcomeTitle'),
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Text(
            StudioStrings.t('database.welcomeBody'),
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
              labelText: StudioStrings.t('database.filePath'),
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
            child: Text(StudioStrings.t('database.openDatabase')),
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
                StudioStrings.t('database.collections').toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.2,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            context.zarvanUi.iconButton(
              tooltip: StudioStrings.t('database.createCollection'),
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
                subtitle: StudioStrings.t('database.documentCount', {
                  'count': (snapshot!['collections'][name] as List).length,
                }),
                trailing: quizContentFormat
                    ? null
                    : PopupMenuButton<String>(
                        tooltip: StudioStrings.t('database.collectionActions'),
                        onSelected: (_) => deleteCollection(name),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(
                              StudioStrings.t('database.deleteCollection'),
                            ),
                          ),
                        ],
                      ),
                onPressed: () async {
                  if (_draftDirty &&
                      !await _confirmDiscardDraft(
                        StudioStrings.t('database.action.switchCollection'),
                      )) {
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
            hintText: StudioStrings.t('database.searchDocuments'),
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
                  label: StudioStrings.t('database.field'),
                  options: [
                    ZarvanOption(
                      value: '',
                      label: StudioStrings.t('database.anyField'),
                    ),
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
                  labelText: StudioStrings.t('database.exactValue'),
                  hintText: StudioStrings.t('database.exampleValue'),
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
                  collection == null
                      ? StudioStrings.t('database.documents').toUpperCase()
                      : collection!.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.1,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                StudioStrings.t('database.results', {'count': rows.length}),
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              context.zarvanUi.iconButton(
                tooltip: StudioStrings.t('database.newDocument'),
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
                    StudioStrings.t('database.noDocumentMatches'),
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
                StudioStrings.t('database.pageRange', {
                  'start': rows.isEmpty ? 0 : page * pageSize + 1,
                  'end': (page * pageSize + pageSize).clamp(0, rows.length),
                  'count': rows.length,
                }),
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              context.zarvanUi.iconButton(
                tooltip: StudioStrings.t('database.previousPage'),
                icon: StudioStrings.isRtl
                    ? Icons.chevron_right
                    : Icons.chevron_left,
                onPressed: page == 0 ? null : () => setState(() => page--),
              ),
              context.zarvanUi.iconButton(
                tooltip: StudioStrings.t('database.nextPage'),
                icon: StudioStrings.isRtl
                    ? Icons.chevron_left
                    : Icons.chevron_right,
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
                    selectedId == null
                        ? StudioStrings.t('database.newDocument')
                        : selectedId!,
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
                        ? StudioStrings.t('database.unsavedDocument')
                        : StudioStrings.t('database.fieldCountAndCollection', {
                            'count': _editorFieldCount,
                            'collection': collection ?? '',
                          }),
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            context.zarvanUi.segmented<bool>(
              options: [
                ZarvanOption(
                  value: false,
                  label: StudioStrings.t('database.json'),
                  icon: Icons.data_object,
                ),
                ZarvanOption(
                  value: true,
                  label: StudioStrings.t('database.fields'),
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
              tooltip: StudioStrings.t('database.deleteDocument'),
              variant: ZarvanActionVariant.destructive,
              onPressed: selectedId == null ? null : deleteDocument,
            ),
            const SizedBox(width: 6),
            context.zarvanUi.button(
              onPressed: commitDocument,
              icon: Icons.check,
              variant: ZarvanActionVariant.primary,
              child: Text(StudioStrings.t('database.apply')),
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
                  textDirection: TextDirection.ltr,
                  onChanged: (_) => setState(() {
                    _draftDirty = true;
                    status = StudioStrings.t('database.status.draftDirty');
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
                  decoration: InputDecoration(
                    hintText: StudioStrings.t('database.selectOrCreate'),
                    alignLabelWithHint: true,
                    contentPadding: const EdgeInsets.all(18),
                    border: const OutlineInputBorder(),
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
      return Center(child: Text(StudioStrings.t('database.fixJsonForFields')));
    }
    final document = doc;
    if (document == null || document.isEmpty) {
      return Center(child: Text(StudioStrings.t('database.noFields')));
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
              ? StudioStrings.t('database.value.null')
              : entry.value is List
              ? StudioStrings.t('database.value.array')
              : entry.value is Map
              ? StudioStrings.t('database.value.object')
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
