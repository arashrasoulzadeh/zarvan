import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_core/schemas.dart' show ComponentSchema;
import 'package:yaml/yaml.dart';
import 'package:zarvan_core/zarvan_core.dart' show GraphType;
import 'package:zarvan_studio/studio_ui.dart';

import '../animation/clip_editor_screen.dart';
import '../assets/asset_browser.dart';
import '../assets/asset_index.dart';
import '../assets/project_asset_scans.dart';
import '../assets/atlas_view.dart';
import '../code/code_editor_screen.dart';
import '../debug/breakpoints.dart';
import '../debug/debug_panel.dart';
import '../lsp/sdk_locator.dart';
import '../workspace/content_workspace.dart';
import '../graph/graph_canvas_screen.dart';
import '../level/level_screen.dart';
import '../playtest/play_test.dart';
import '../plugins/studio_plugins.dart';
import '../prefs/shortcuts.dart';
import '../prefs/strings.dart';
import '../studio_component_scope.dart';
import '../tools/asset_viewer_screen.dart';
import '../tools/engine_workspace_screen.dart';
import 'build_panel.dart';
import 'document_recovery.dart';
import 'git_panel.dart';
import 'git_status.dart';
import 'image_view.dart';
import 'level_file_classifier.dart';
import 'project_explorer.dart';
import 'project_problems.dart';
import 'project_search.dart';
import 'project_tree.dart';
import 'pub_get.dart';
import 'studio_project.dart';
import 'studio_file_poller.dart';
import 'studio_terminal.dart';
import 'studio_tool_paths.dart';

typedef _DocumentMenuChoice = ({
  String? documentPath,
  bool closeOthers,
  bool closeAll,
});

enum _ProjectTool {
  contentWorkspace,
  engineWorkspace,
  buildPanel,
  gitChanges,
  refreshGit,
  getPackages,
  terminal,
}

enum _ProjectCreateAction { level, dialogue, behaviorTree, stateMachine }

String _projectFileStamp(String path) {
  try {
    final stat = File(path).statSync();
    if (stat.type != FileSystemEntityType.file) return 'missing';
    return '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
  } on Object {
    return 'missing';
  }
}

List<(String, int, int, String)> _searchProjectInWorker(
  (String, String) request,
) {
  final (root, query) = request;
  final matches = searchProject(root, listProjectTree(root), query);
  return [
    for (final match in matches)
      (match.relativePath, match.line, match.character, match.lineText),
  ];
}

Future<List<(String, int, int, String)>> _searchProjectInIsolate(
  String root,
  String query,
) => Isolate.run(() => _searchProjectInWorker((root, query)));

class _OpenDocument {
  final String path;
  final levelKey = GlobalKey<LevelScreenState>();
  final AtlasInfo? atlas;
  late final FocusScopeNode focusScopeNode = FocusScopeNode(
    debugLabel: 'Studio document: $path',
  );
  FocusNode? lastFocusedNode;
  final ValueNotifier<bool> isDirty = ValueNotifier(false);
  final ValueNotifier<CodeEditorNavigationRequest?> codeNavigation =
      ValueNotifier(null);
  final ValueNotifier<void Function(String text)?> codeBufferWriter =
      ValueNotifier(null);
  int _codeNavigationRequest = 0;
  final ValueNotifier<PlayTestPhase> playTestPhase = ValueNotifier(
    PlayTestPhase.idle,
  );
  GraphType newGraphType;
  int jumpLine;
  int jumpCharacter;
  int revision = 0;
  int? discardedRevision;
  int focusRequest = 0;
  int? focusEntityIndex;
  String? focusComponent;
  String? focusField;
  String? focusNodeId;
  String diskStamp;
  bool externalConflict = false;
  final bool isLevel;

  void requestCodeNavigation(int line, int character) {
    codeNavigation.value = CodeEditorNavigationRequest(
      id: ++_codeNavigationRequest,
      line: line,
      character: character,
    );
  }

  _OpenDocument(
    this.path, {
    this.diskStamp = 'missing',
    this.isLevel = false,
    this.newGraphType = GraphType.dialogue,
    this.jumpLine = 0,
    this.jumpCharacter = 0,
    this.atlas,
    this.focusEntityIndex,
    this.focusComponent,
    this.focusField,
    this.focusNodeId,
    this.focusRequest = 0,
  });

  String get tabLabel => atlas == null
      ? p.basename(path)
      : StudioStrings.t('project.atlas', {'id': atlas!.id});
  String get tabTooltip => atlas == null
      ? path
      : StudioStrings.t('project.atlas', {'id': atlas!.id});

  void dispose() {
    focusScopeNode.dispose();
    isDirty.dispose();
    codeNavigation.dispose();
    codeBufferWriter.dispose();
    playTestPhase.dispose();
  }
}

/// A project workspace: the Explorer is shown until a document is opened. Level
/// files open in the level editor, and every other file opens in its matching editor.
class ProjectScreen extends StatefulWidget {
  final StudioProject project;
  final File? prefsFile;
  final VoidCallback? onFocusHome;

  /// Passed to each code editor the window opens. Tests turn it off.
  final bool useLanguageServer;

  /// Starts `flutter pub get`. Tests inject a fake; null runs the real command.
  final PubProcessStarter? pubGetStarter;

  /// Runs git for the file tree's change marks (the app passes [runGit]). Null shows no marks, which is also
  /// what keeps most widget tests from spawning a real process.
  final GitRunner? gitRunner;

  /// Starts terminal commands. Tests inject a fake; null uses `/bin/sh -c`.
  final TerminalProcessStarter? terminalStarter;

  const ProjectScreen({
    super.key,
    required this.project,
    this.prefsFile,
    this.onFocusHome,
    this.useLanguageServer = true,
    this.pubGetStarter,
    this.gitRunner,
    this.terminalStarter,
  });

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen> {
  StudioToolPaths get _toolPaths => StudioToolPaths.fromPreferences(
    widget.prefsFile ?? studioPrefsFile(),
    projectRoot: widget.project.root,
  );

  String? _open;
  bool _showExplorer = true;
  bool _showEngine = false;
  bool _engineWorkspaceOpened = false;
  bool _showPackagePages = false;
  bool _packagePageDirty = false;
  final Map<String, bool> _packagePageDirtyStates = {};
  RegisteredStudioProjectPage? _activePackagePage;
  bool _treeCollapsed = false;
  bool _showLevelProjectTree = true;
  double _treeWidth = 248;
  final List<_OpenDocument> _documents = [];
  final List<RegisteredStudioProjectPage> _visitedPackagePages = [];
  final Map<String, int> _packagePageRevisions = {};
  final Map<String, ValueNotifier<int>> _packagePageSaveRequests = {};
  final Set<String> _reportedPackageAvailabilityErrors = {};

  /// Folders the designer has expanded. Empty at start, so the tree opens closed.
  final Set<String> _expanded = {};
  List<ProjectEntry>? _projectTree;
  final _levelFiles = LevelFileClassifier();
  Future<AssetIndex>? _assetIndexFuture;
  int _projectExplorerRefreshKey = 0;
  int _projectManifestRevision = 0;
  final ValueNotifier<int> _projectManifestChanges = ValueNotifier(0);
  late String _projectManifestDiskStamp;
  Set<String>? _projectPackages;
  late Future<void> _projectPackagesLoad;
  int _projectPackagesGeneration = 0;
  FileKind _filter = FileKind.all;
  String? _selectedExplorerLevel;
  String _explorerQuery = '';

  bool _assetsOpen = false;
  bool _problemsOpen = false;
  Future<ProjectAudit>? _problemsAudit;
  bool _searchOpen = false;
  bool _gitOpen = false;
  bool _terminalOpen = false;
  bool _confirmingExit = false;
  bool _confirmingPackagePageExit = false;
  StudioFilePoller? _openFileWatcher;
  Timer? _searchDebounce;
  int _diagnosticFocusRequest = 0;
  int _searchGeneration = 0;
  String? _terminalInitialCommand;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _packagePageSearchController =
      TextEditingController();
  List<ProjectMatch> _searchResults = const [];
  bool _searching = false;
  String? _searchError;

  @override
  void didUpdateWidget(covariant ProjectScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project.root != widget.project.root) {
      for (final document in _documents) {
        document.dispose();
      }
      _documents.clear();
      _open = null;
      _activePackagePage = null;
      _packagePageDirty = false;
      _showPackagePages = false;
      _showExplorer = true;
      _showEngine = false;
      _expanded.clear();
      _projectTree = null;
      _levelFiles.clear();
      _assetIndexFuture = null;
      _projectPackages = null;
      _projectManifestDiskStamp = _projectFileStamp(
        p.join(widget.project.root, 'pubspec.yaml'),
      );
      _notifyProjectManifestChanged();
      _projectPackagesLoad = _reloadProjectPackages();
      _searchDebounce?.cancel();
      _searchGeneration++;
      _searchResults = const [];
      _searching = false;
      _searchError = null;
      if (_problemsOpen) _problemsAudit = _readProjectAudit();
    }
  }

  late final _breakpoints = BreakpointStore(projectRoot: widget.project.root);
  String? _debugProgram;
  String? _debugExecutable;

  void _toggleDebugger(String program) {
    setState(() {
      if (_debugProgram != null) {
        _debugProgram = null;
      } else {
        _debugProgram = program;
        _debugExecutable = findDartBinary(
          projectRoot: widget.project.root,
          flutterSdk: _toolPaths.flutterSdk,
        );
      }
    });
  }

  @override
  void dispose() {
    _breakpoints.dispose();
    _searchController.dispose();
    _packagePageSearchController.dispose();
    _openFileWatcher?.dispose();
    _searchDebounce?.cancel();
    _searchGeneration++;
    for (final request in _packagePageSaveRequests.values) {
      request.dispose();
    }
    _projectManifestChanges.dispose();
    for (final document in _documents) {
      document.dispose();
    }
    super.dispose();
  }

  bool get _hasUnsavedDocuments =>
      _documents.any((document) => document.isDirty.value);

  bool get _hasDirtyPackagePages =>
      _packagePageDirtyStates.values.any((isDirty) => isDirty);

  Future<bool> _confirmDiscardPackagePage() async {
    if (!_packagePageDirty) return true;
    if (_confirmingPackagePageExit || !mounted) return false;
    _confirmingPackagePageExit = true;
    try {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(StudioStrings.t('project.confirmPackageDiscardTitle')),
          content: Text(StudioStrings.t('project.confirmPackageDiscardBody')),
          actions: [
            studioUiComponents(context).button(
              variant: ZarvanActionVariant.quiet,
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(StudioStrings.t('project.keepEditing')),
            ),
            studioUiComponents(context).button(
              variant: ZarvanActionVariant.destructive,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(StudioStrings.t('project.discardContinue')),
            ),
          ],
        ),
      );
      return mounted && discard == true;
    } finally {
      _confirmingPackagePageExit = false;
    }
  }

  Future<bool> _confirmLeavePackagePage() async {
    if (!_packagePageDirty) return true;
    final discard = await _confirmDiscardPackagePage();
    if (!discard || !mounted) return false;
    final activePage = _activePackagePage;
    setState(() {
      _packagePageDirty = false;
      if (activePage != null) {
        final key = _packagePageKey(activePage);
        _packagePageDirtyStates[key] = false;
        _packagePageRevisions.update(
          key,
          (revision) => revision + 1,
          ifAbsent: () => 1,
        );
      }
    });
    return true;
  }

  String _packagePageKey(RegisteredStudioProjectPage page) =>
      '${page.pluginName}/${page.page.id}';

  void _requestActivePackagePageSave() {
    final page = _visibleActivePackagePage;
    if (page == null) return;
    final requests = _packagePageSaveRequests[_packagePageKey(page)];
    if (requests != null) requests.value++;
  }

  void _reportPackagePageDirty(RegisteredStudioProjectPage page, bool dirty) {
    if (!mounted) return;
    final key = _packagePageKey(page);
    final isActive =
        _activePackagePage?.pluginName == page.pluginName &&
        _activePackagePage?.page.id == page.page.id;
    if ((_packagePageDirtyStates[key] ?? false) == dirty &&
        (!isActive || _packagePageDirty == dirty)) {
      return;
    }
    setState(() {
      _packagePageDirtyStates[key] = dirty;
      if (isActive) _packagePageDirty = dirty;
    });
  }

  void _refreshProjectTree() {
    try {
      final tree = listProjectTree(widget.project.root);
      setState(() {
        _projectTree = tree;
        _assetIndexFuture = null;
        _projectExplorerRefreshKey++;
      });
      _projectPackagesLoad = _reloadProjectPackages();
    } on Object catch (error) {
      _showExplorerMessage(
        StudioStrings.t('project.refreshFilesFailed', {'error': error}),
      );
    }
  }

  void _resizeTree(double delta) {
    setState(() => _treeWidth = (_treeWidth + delta).clamp(180.0, 420.0));
  }

  void _toggleLevelProjectTree() => setState(() {
    _showLevelProjectTree = !_showLevelProjectTree;
    if (_showLevelProjectTree) _treeCollapsed = false;
  });

  void _collapseProjectTree() => setState(() {
    _treeCollapsed = true;
    _showLevelProjectTree = false;
  });

  void _returnToProjectExplorer() async {
    if (!await _confirmLeavePackagePage()) {
      return;
    }
    _rememberDocumentFocus();
    setState(() {
      _showExplorer = true;
      _showPackagePages = false;
      _activePackagePage = null;
      _showEngine = false;
      _showLevelProjectTree = true;
      _open = null;
      _projectExplorerRefreshKey++;
    });
  }

  void _setDocumentDirty(String path, bool isDirty) {
    if (!mounted) return;
    if (!isDirty && p.normalize(path) == 'pubspec.yaml') {
      final manifestStamp = _projectFileStamp(
        p.join(widget.project.root, path),
      );
      if (manifestStamp != _projectManifestDiskStamp) {
        _projectManifestDiskStamp = manifestStamp;
        _notifyProjectManifestChanged();
      }
      _projectPackagesLoad = _reloadProjectPackages();
    }
    for (final document in _documents) {
      if (document.path == path) {
        if (!isDirty && !document.externalConflict) {
          document.diskStamp = _projectFileStamp(
            p.join(widget.project.root, path),
          );
        }
        if (document.isDirty.value != isDirty) {
          if (!isDirty) _projectTree = null;
          setState(() {
            document.isDirty.value = isDirty;
            if (!isDirty && document.isLevel) {
              _projectExplorerRefreshKey++;
            }
          });
        }
        return;
      }
    }
  }

  bool _allowDocumentSave(String path, {required bool hasLocalEdits}) {
    final document = _documents.where((item) => item.path == path).firstOrNull;
    if (document == null) return true;
    if (document.externalConflict) return false;
    final stamp = _projectFileStamp(p.join(widget.project.root, path));
    if (stamp == document.diskStamp) return true;
    setState(() {
      if (hasLocalEdits) {
        document.externalConflict = true;
      } else {
        document.diskStamp = stamp;
        document.revision++;
      }
    });
    return false;
  }

  void _syncOpenCodeEditors(Map<String, String> writtenFiles) {
    for (final document in _documents) {
      final fullPath = p.normalize(p.join(widget.project.root, document.path));
      final writtenPath = writtenFiles.keys
          .where((path) => p.equals(path, fullPath))
          .firstOrNull;
      if (writtenPath == null || document.externalConflict) continue;
      final updatedText = writtenFiles[writtenPath]!;
      final writer = document.codeBufferWriter.value;
      if (writer == null) continue;
      document.diskStamp = _projectFileStamp(fullPath);
      writer(updatedText);
    }
  }

  bool _canApplyRelatedCodeFile(String path) {
    final document = _documents
        .where(
          (item) => p.equals(
            p.normalize(p.join(widget.project.root, item.path)),
            p.normalize(path),
          ),
        )
        .firstOrNull;
    return document != null &&
        !document.externalConflict &&
        document.codeBufferWriter.value != null;
  }

  void _openSearch() {
    final existingQuery = _searchController.text.trim();
    final shouldRerun =
        existingQuery.isNotEmpty && _searchResults.isEmpty && !_searching;
    setState(() {
      _searchOpen = true;
      _problemsOpen = false;
      _assetsOpen = false;
      _gitOpen = false;
    });
    if (shouldRerun) _runSearch(existingQuery);
  }

  void _toggleProblems() => setState(() {
    _problemsOpen = !_problemsOpen;
    if (_problemsOpen) {
      _problemsAudit = _readProjectAudit();
      _searchOpen = false;
      _assetsOpen = false;
      _gitOpen = false;
    }
  });

  void _refreshProjectProblems() {
    setState(() => _problemsAudit = _readProjectAudit());
  }

  Future<ProjectAudit> _readProjectAudit() {
    final projectRoot = widget.project.root;
    final schemas = StudioPlugins.schemas;
    final graphKinds = snapshotProjectGraphKinds();
    return _scanProjectAudit(projectRoot, schemas, graphKinds);
  }

  void _openProblemsFromEngine() {
    setState(() {
      _showEngine = false;
      _problemsOpen = true;
      _problemsAudit = _readProjectAudit();
      _searchOpen = false;
      _assetsOpen = false;
      _gitOpen = false;
    });
    final path = _open;
    if (path != null && !_showExplorer) _focusDocument(path);
  }

  void _returnFromEngineWorkspace() {
    setState(() => _showEngine = false);
    final path = _open;
    if (path != null && !_showExplorer) _focusDocument(path);
  }

  void _openTerminalWithCommand(String command) => setState(() {
    _showEngine = false;
    _terminalOpen = true;
    _terminalInitialCommand = command;
    _assetsOpen = false;
    _gitOpen = false;
    _problemsOpen = false;
    _searchOpen = false;
  });

  void _openEngineWorkspace() async {
    if (!await _confirmLeavePackagePage()) {
      return;
    }
    _rememberDocumentFocus();
    setState(() {
      _activePackagePage = null;
      _packagePageDirty = false;
      _showPackagePages = false;
      _showEngine = true;
      _engineWorkspaceOpened = true;
      _assetsOpen = false;
      _gitOpen = false;
      _problemsOpen = false;
      _searchOpen = false;
    });
  }

  void _openContentWorkspace() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog.fullscreen(
        child: ContentWorkspace(
          root: widget.project.root,
          flutter: _toolPaths.flutterExecutable,
          cli: _toolPaths.zarvanCli ?? 'zarvan',
          flutterSdk: _toolPaths.flutterSdk,
          environment: _toolPaths.processEnvironment,
          onOpenFile: _openDocument,
          isFileOpen: (path) => _documents.any((document) => document.path == path),
        ),
      ),
    );
  }

  void _toggleAssets() => setState(() {
    _assetsOpen = !_assetsOpen;
    if (_assetsOpen) {
      _searchOpen = false;
      _problemsOpen = false;
      _gitOpen = false;
    }
  });

  void _toggleGit() => setState(() {
    _gitOpen = !_gitOpen;
    if (_gitOpen) {
      _searchOpen = false;
      _problemsOpen = false;
      _assetsOpen = false;
      _refreshGit();
    }
  });

  void _openDocument(
    String path, {
    GraphType? newGraphType,
    int? jumpLine,
    int? jumpCharacter,
    int? focusEntityIndex,
    String? focusComponent,
    String? focusField,
    String? focusNodeId,
    int? focusRequest,
  }) async {
    // Language-server and debugger locations may be absolute. Keep project
    // tabs keyed by the same normalized paths used by the explorer.
    path = p.isAbsolute(path)
        ? p.normalize(p.relative(path, from: widget.project.root))
        : p.normalize(path);
    if (!await _confirmLeavePackagePage()) return;
    if (!mounted) return;
    if (_open != path) _rememberDocumentFocus();
    setState(() {
      _activePackagePage = null;
      _packagePageDirty = false;
      _showPackagePages = false;
      _showEngine = false;
      final index = _documents.indexWhere((entry) => entry.path == path);
      if (index < 0) {
        _documents.add(
          _OpenDocument(
            path,
            diskStamp: _projectFileStamp(p.join(widget.project.root, path)),
            isLevel:
                path.startsWith('assets/levels/') &&
                path.endsWith('.json') &&
                _looksLikeEngineLevel(p.join(widget.project.root, path)),
            newGraphType: newGraphType ?? GraphType.dialogue,
            jumpLine: jumpLine ?? 0,
            jumpCharacter: jumpCharacter ?? 0,
            focusEntityIndex: focusEntityIndex,
            focusComponent: focusComponent,
            focusField: focusField,
            focusNodeId: focusNodeId,
            focusRequest: focusRequest ?? 0,
          ),
        );
      } else if (jumpLine != null ||
          jumpCharacter != null ||
          focusRequest != null) {
        final document = _documents[index];
        if (jumpLine != null || jumpCharacter != null) {
          if (document.codeBufferWriter.value != null ||
              kindOf(ProjectEntry(path, isDirectory: false)) == FileKind.code) {
            document.requestCodeNavigation(jumpLine ?? 0, jumpCharacter ?? 0);
          } else {
            document
              ..jumpLine = jumpLine ?? document.jumpLine
              ..jumpCharacter = jumpCharacter ?? document.jumpCharacter;
            document.revision++;
          }
        }
        if (focusRequest != null) {
          document
            ..focusEntityIndex = focusEntityIndex
            ..focusComponent = focusComponent
            ..focusField = focusField
            ..focusNodeId = focusNodeId
            ..focusRequest = focusRequest;
        }
      }
      _open = path;
      _showExplorer = false;
      _showEngine = false;
      if (_engineLevelPaths.contains(path)) _selectedExplorerLevel = path;
      _assetsOpen = false;
      _gitOpen = false;
    });
    _focusDocument(path);
  }

  void _selectDocument(String path) async {
    if (!await _confirmLeavePackagePage()) return;
    if (!mounted) return;
    if (_open != path) _rememberDocumentFocus();
    setState(() {
      _activePackagePage = null;
      _packagePageDirty = false;
      _showPackagePages = false;
      _open = path;
      _showExplorer = false;
      _showEngine = false;
    });
    _focusDocument(path);
  }

  void _selectAdjacentDocument(int direction) {
    if (_documents.isEmpty) return;
    final activeIndex = _documents.indexWhere(
      (document) => document.path == _open,
    );
    final baseIndex = activeIndex < 0 ? 0 : activeIndex;
    final nextIndex =
        (baseIndex + direction + _documents.length) % _documents.length;
    _selectDocument(_documents[nextIndex].path);
  }

  void _closeActiveDocument() {
    if (_showExplorer ||
        _showEngine ||
        _showPackagePages ||
        _visibleActivePackagePage != null) {
      return;
    }
    final path = _open;
    if (path != null) _closeDocument(path);
  }

  Future<void> _openAtlasDocument(AtlasInfo atlas) async {
    if (!await _confirmLeavePackagePage()) return;
    if (!mounted) return;
    final documentId = 'atlas:${atlas.id}';
    if (_open != documentId) _rememberDocumentFocus();
    setState(() {
      _activePackagePage = null;
      _packagePageDirty = false;
      _showPackagePages = false;
      if (!_documents.any((document) => document.path == documentId)) {
        _documents.add(_OpenDocument(documentId, atlas: atlas));
      }
      _open = documentId;
      _showExplorer = false;
      _showEngine = false;
      _assetsOpen = false;
      _gitOpen = false;
      _problemsOpen = false;
      _searchOpen = false;
    });
    _focusDocument(documentId);
  }

  void _rememberDocumentFocus() {
    final path = _open;
    if (path == null) return;
    for (final document in _documents) {
      if (document.path == path) {
        final focused = document.focusScopeNode.focusedChild;
        if (focused != null) document.lastFocusedNode = focused;
        return;
      }
    }
  }

  void _focusDocument(String path) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _open != path ||
          _showExplorer ||
          _showPackagePages ||
          _showEngine) {
        return;
      }
      for (final document in _documents) {
        if (document.path == path) {
          final previous = document.lastFocusedNode;
          if (previous != null &&
              previous.context != null &&
              previous.canRequestFocus) {
            previous.requestFocus();
          } else {
            document.focusScopeNode.requestFocus();
          }
          return;
        }
      }
    });
  }

  void _notifyProjectManifestChanged() {
    _projectManifestRevision++;
    _projectManifestChanges.value++;
  }

  void _checkOpenFiles() {
    if (!mounted) return;
    final manifestStamp = _projectFileStamp(
      p.join(widget.project.root, 'pubspec.yaml'),
    );
    if (manifestStamp != _projectManifestDiskStamp) {
      _projectManifestDiskStamp = manifestStamp;
      _projectTree = null;
      _projectExplorerRefreshKey++;
      _notifyProjectManifestChanged();
      _projectPackagesLoad = _reloadProjectPackages();
      setState(() {});
    }
    if (_documents.isEmpty) return;
    final changed = <_OpenDocument>[];
    for (final document in _documents) {
      if (document.atlas != null || document.path.startsWith('atlas:')) {
        continue;
      }
      final fullPath = p.join(widget.project.root, document.path);
      if (document.isLevel) {
        // LevelScreen owns the level-specific merge/reload controls.
        continue;
      }
      final stamp = _projectFileStamp(fullPath);
      if (stamp == document.diskStamp) continue;
      if (document.isDirty.value) {
        if (document.externalConflict) continue;
        document.externalConflict = true;
      } else {
        document.diskStamp = stamp;
        document.revision++;
      }
      changed.add(document);
    }
    if (changed.isNotEmpty) {
      _projectTree = null;
      setState(() {});
    }
  }

  void _markDocumentDiscarded(_OpenDocument document) {
    document.discardedRevision = document.revision;
    if (document.atlas != null || document.path.startsWith('atlas:')) return;
    if (!document.isLevel) {
      try {
        ProjectDocumentRecovery(
          projectRoot: widget.project.root,
          filePath: p.join(widget.project.root, document.path),
        ).clear();
      } on Object {
        // Best-effort cleanup; dispose() will also clear recovery.
      }
    }
  }

  void _resolveExternalChange(_OpenDocument document, {required bool reload}) {
    if (reload) {
      _projectTree = null;
      _markDocumentDiscarded(document);
    }
    setState(() {
      document
        ..externalConflict = false
        ..diskStamp = _projectFileStamp(
          p.join(widget.project.root, document.path),
        );
      if (reload) {
        document.isDirty.value = false;
        document.revision++;
      }
    });
  }

  Future<void> _closeDocument(String path) async {
    _OpenDocument? document;
    for (final candidate in _documents) {
      if (candidate.path == path) {
        document = candidate;
        break;
      }
    }
    final openDocument = document;
    if (openDocument == null) return;
    if (openDocument.isDirty.value) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(StudioStrings.t('project.confirmDocumentDiscardTitle')),
          content: Text(
            StudioStrings.t('project.documentHasChanges', {
              'name': openDocument.tabLabel,
            }),
          ),
          actions: [
            studioUiComponents(context).button(
              variant: ZarvanActionVariant.quiet,
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(StudioStrings.t('project.keepOpen')),
            ),
            studioUiComponents(context).button(
              variant: ZarvanActionVariant.destructive,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(StudioStrings.t('project.discardClose')),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
      _markDocumentDiscarded(openDocument);
    }
    _OpenDocument? removed;
    setState(() {
      final index = _documents.indexWhere((document) => document.path == path);
      if (index < 0) return;
      removed = _documents.removeAt(index);
      if (_open == path) {
        _open = _documents.isEmpty
            ? null
            : _documents[(index - 1).clamp(0, _documents.length - 1).toInt()]
                  .path;
        _showExplorer = _documents.isEmpty;
      }
    });
    final closedDocument = removed;
    if (closedDocument != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        closedDocument.dispose();
      });
    }
    final activePath = _open;
    if (!_showExplorer && activePath != null) _focusDocument(activePath);
  }

  Future<void> _closeDocumentsExcept(String? keepPath) async {
    if (!await _confirmLeavePackagePage() || !mounted) return;
    final closing = [
      for (final document in _documents)
        if (document.path != keepPath) document,
    ];
    if (closing.isEmpty) return;

    final dirty = closing.where((document) => document.isDirty.value).toList();
    if (dirty.isNotEmpty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(StudioStrings.t('project.confirmCloseDocumentsTitle')),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  StudioStrings.t('project.confirmCloseDocumentsBody', {
                    'count': dirty.length,
                  }),
                ),
                const SizedBox(height: 8),
                for (final document in dirty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• ${document.tabLabel}'),
                  ),
              ],
            ),
          ),
          actions: [
            studioUiComponents(context).button(
              variant: ZarvanActionVariant.quiet,
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(StudioStrings.t('project.keepOpen')),
            ),
            studioUiComponents(context).button(
              variant: ZarvanActionVariant.destructive,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(StudioStrings.t('project.discardClose')),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
      for (final document in dirty) {
        _markDocumentDiscarded(document);
      }
    }

    final closingPaths = {for (final document in closing) document.path};
    final removed = <_OpenDocument>[];
    setState(() {
      _documents.removeWhere((document) {
        if (!closingPaths.contains(document.path)) return false;
        removed.add(document);
        return true;
      });
      _activePackagePage = null;
      _showPackagePages = false;
      _showEngine = false;
      if (keepPath == null) {
        _open = null;
        _showExplorer = true;
        _packagePageDirty = false;
        _showLevelProjectTree = false;
        _assetsOpen = false;
        _gitOpen = false;
        _problemsOpen = false;
        _searchOpen = false;
        _projectExplorerRefreshKey++;
      } else {
        _open = keepPath;
        _showExplorer = false;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final document in removed) {
        document.dispose();
      }
    });
    final activePath = _open;
    if (!_showExplorer && activePath != null) _focusDocument(activePath);
  }

  Future<void> _confirmCloseWorkspace() async {
    if (_confirmingExit || !mounted) return;
    _confirmingExit = true;
    try {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(StudioStrings.t('project.confirmWorkspaceLeaveTitle')),
          content: Text(StudioStrings.t('project.confirmWorkspaceLeaveBody')),
          actions: [
            studioUiComponents(context).button(
              variant: ZarvanActionVariant.quiet,
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(StudioStrings.t('project.stay')),
            ),
            studioUiComponents(context).button(
              variant: ZarvanActionVariant.destructive,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(StudioStrings.t('project.leaveDiscard')),
            ),
          ],
        ),
      );
      if (discard == true && mounted) {
        for (final document in _documents) {
          if (document.isDirty.value) _markDocumentDiscarded(document);
        }
        Navigator.of(context).pop();
      }
    } finally {
      _confirmingExit = false;
    }
  }

  /// Opens the file a problem came from, then dismisses the problems panel.
  void _openProblem(ProjectProblem problem) {
    _openDocument(
      problem.file,
      focusEntityIndex:
          problem.source == ProblemSource.level && problem.entityIndex >= 0
          ? problem.entityIndex
          : null,
      focusComponent: problem.component,
      focusField: problem.field,
      focusNodeId: problem.source == ProblemSource.graph
          ? problem.nodeId
          : null,
      focusRequest: ++_diagnosticFocusRequest,
    );
    setState(() => _problemsOpen = false);
  }

  /// Starts a new graph: opens the next free `graphs/graphN.json`. The file is
  /// created on the graph editor's first save, so abandoning it leaves nothing behind.
  void _newGraph(GraphType type) {
    _openDocument(widget.project.nextGraphPath(), newGraphType: type);
    setState(() {
      _problemsOpen = false;
      _filter = FileKind.all;
    });
  }

  void _closeSearch() => setState(() {
    _searchDebounce?.cancel();
    _searchGeneration++;
    _searching = false;
    _searchError = null;
    _searchOpen = false;
    _searchResults = const [];
  });

  void _submitSearch([String? query]) {
    _runSearch((query ?? _searchController.text).trim());
    _openSearch();
  }

  void _runSearch(String query) {
    _searchDebounce?.cancel();
    final generation = ++_searchGeneration;
    if (query.isEmpty) {
      setState(() {
        _searchResults = const [];
        _searching = false;
        _searchError = null;
      });
      return;
    }
    final root = widget.project.root;
    setState(() {
      _searchResults = const [];
      _searching = true;
      _searchError = null;
    });
    _searchDebounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final records = await _searchProjectInIsolate(root, query);
        if (!mounted || generation != _searchGeneration) return;
        setState(() {
          _searchResults = [
            for (final match in records)
              ProjectMatch(match.$1, match.$2, match.$3, match.$4),
          ];
          _searching = false;
        });
      } on Object catch (error) {
        if (!mounted || generation != _searchGeneration) return;
        setState(() {
          _searchError = StudioStrings.t('project.searchFailed', {
            'error': error,
          });
          _searching = false;
        });
      }
    });
  }

  void _openMatch(ProjectMatch match) {
    _openDocument(
      match.relativePath,
      jumpLine: match.line,
      jumpCharacter: match.character,
    );
  }

  void _expandProjectFolder(String relativePath) {
    setState(() {
      _filter = FileKind.all;
      var current = '';
      for (final part in p.split(relativePath)) {
        current = current.isEmpty ? part : p.join(current, part);
        _expanded.add(current);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _projectManifestDiskStamp = _projectFileStamp(
      p.join(widget.project.root, 'pubspec.yaml'),
    );
    _projectPackagesLoad = _reloadProjectPackages();
    final levels = _engineLevelPaths;
    _selectedExplorerLevel = levels.isEmpty ? null : levels.first;
    _refreshGit();
    _openFileWatcher = StudioFilePoller(
      const Duration(seconds: 2),
      _checkOpenFiles,
    );
  }

  List<String> get _engineLevelPaths => [
    for (final path in widget.project.levelPaths())
      if (_looksLikeEngineLevel(p.join(widget.project.root, path))) path,
  ];

  bool _pubGetRunning = false;

  /// Files git reports as changed, by project-relative path. Empty outside a repository.
  Map<String, GitChange> _git = const {};

  Future<void> _refreshGit() async {
    if (widget.gitRunner == null) return;
    final found = await readGitStatus(
      widget.project.root,
      run: widget.gitRunner,
    );
    if (mounted) setState(() => _git = found);
  }

  /// Runs `flutter pub get` and shows what it printed, so a missing dependency is fixed without leaving the studio.
  Future<void> _pubGet() async {
    if (_pubGetRunning) return;
    setState(() => _pubGetRunning = true);
    final result = await runPubGet(
      widget.project.root,
      flutter: _toolPaths.flutterExecutable,
      start: widget.pubGetStarter,
    );
    if (!mounted) return;
    setState(() => _pubGetRunning = false);
    _projectPackagesLoad = _reloadProjectPackages();
    await _projectPackagesLoad;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('pub-get-result'),
        title: Text(
          StudioStrings.t(
            result.succeeded ? 'project.pubGetDone' : 'project.pubGetFailed',
          ),
        ),
        content: SizedBox(
          width: 560,
          height: 280,
          child: SingleChildScrollView(
            child: SelectableText(
              result.output,
              key: const Key('pub-get-output'),
            ),
          ),
        ),
        actions: [
          studioUiComponents(context).button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(StudioStrings.t('project.close')),
          ),
        ],
      ),
    );
  }

  Future<void> _createLevel() async {
    final controller = TextEditingController(
      text: 'level${_engineLevelPaths.length + 1}',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(StudioStrings.t('project.createLevel')),
        content: studioUiComponents(context).textField(
          key: const Key('create-level-name'),
          controller: controller,
          hintText: 'level1',
          labelText: StudioStrings.t('project.levelName'),
          autofocus: true,
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          studioUiComponents(context).button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(StudioStrings.t('common.cancel')),
          ),
          KeyedSubtree(
            key: const Key('create-level-confirm'),
            child: studioUiComponents(context).button(
              variant: ZarvanActionVariant.primary,
              onPressed: () => Navigator.of(context).pop(controller.text),
              child: Text(StudioStrings.t('project.create')),
            ),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || name == null) return;

    final base = p.basenameWithoutExtension(name.trim());
    final safeName = base.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    if (safeName.isEmpty) {
      _showExplorerMessage(StudioStrings.t('project.enterLevelName'));
      return;
    }
    final relativePath = p.join('assets', 'levels', '$safeName.json');
    final file = File(p.join(widget.project.root, relativePath));
    if (file.existsSync()) {
      _showExplorerMessage(
        StudioStrings.t('project.levelExists', {'name': safeName}),
      );
      return;
    }
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({'entities': []}),
      );
      _projectTree = null;
      setState(() => _selectedExplorerLevel = relativePath);
      _openDocument(relativePath);
    } on Object catch (error) {
      _showExplorerMessage(
        StudioStrings.t('project.createLevelFailed', {'error': error}),
      );
    }
  }

  void _duplicateLevel(String relativePath) {
    try {
      final source = File(p.join(widget.project.root, relativePath));
      final folder = p.dirname(relativePath);
      final base = p.basenameWithoutExtension(relativePath);
      var suffix = 1;
      late String duplicatePath;
      do {
        final copyName = suffix == 1 ? '$base copy' : '$base copy $suffix';
        duplicatePath = p.join(folder, '$copyName${p.extension(relativePath)}');
        suffix++;
      } while (File(p.join(widget.project.root, duplicatePath)).existsSync());
      source.copySync(p.join(widget.project.root, duplicatePath));
      _projectTree = null;
      setState(() => _selectedExplorerLevel = duplicatePath);
    } on Object catch (error) {
      _showExplorerMessage(
        StudioStrings.t('project.duplicateLevelFailed', {'error': error}),
      );
    }
  }

  void _showExplorerMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  List<RegisteredStudioProjectPage> get _availablePackagePages => [
    for (final page in StudioPlugins.projectPages)
      if (((_projectPackages?.contains(page.ownerPackage) ?? false) ||
              page.page.showWhenDependencyMissing) &&
          _isPackagePageAvailable(page))
        page,
  ];

  bool _isPackagePageAvailable(RegisteredStudioProjectPage page) {
    final isAvailable = page.page.isAvailable;
    if (isAvailable == null) return true;
    try {
      return isAvailable(widget.project.root);
    } on Object catch (error, stackTrace) {
      final pageKey = '${page.pluginName}/${page.page.id}';
      if (_reportedPackageAvailabilityErrors.add(pageKey)) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'zarvan_studio',
            context: ErrorDescription(
              'while checking availability for ${page.ownerPackage}/${page.page.id}',
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _reloadProjectPackages() async {
    final projectRoot = widget.project.root;
    final generation = ++_projectPackagesGeneration;
    final manifest = File(p.join(projectRoot, 'pubspec.yaml'));
    Set<String> packages = {};
    try {
      final source = await manifest.readAsString();
      final yaml = loadYaml(source);
      if (yaml is YamlMap) {
        for (final section in ['dependencies', 'dev_dependencies']) {
          final dependencies = yaml[section];
          if (dependencies is YamlMap) {
            packages.addAll(dependencies.keys.whereType<String>());
          }
        }
      }
    } on Object {
      // An absent or invalid manifest means no package-owned pages are available.
    }
    if (!mounted ||
        widget.project.root != projectRoot ||
        generation != _projectPackagesGeneration) {
      return;
    }
    setState(() => _projectPackages = packages);
  }

  RegisteredStudioProjectPage? get _visibleActivePackagePage {
    final active = _activePackagePage;
    if (active == null) return null;
    // Keep an already-open page mounted while the project manifest is being
    // edited. Otherwise removing the package from pubspec.yaml would replace
    // the page immediately, potentially hiding its unsaved state before the
    // user can save or explicitly leave it.
    for (final candidate in StudioPlugins.projectPages) {
      if (candidate.pluginName == active.pluginName &&
          candidate.page.id == active.page.id) {
        return candidate;
      }
    }
    return null;
  }

  void _selectPackagePage(RegisteredStudioProjectPage page) async {
    await _projectPackagesLoad;
    if (!mounted) return;
    final isAvailable = _availablePackagePages.any(
      (candidate) =>
          candidate.pluginName == page.pluginName &&
          candidate.page.id == page.page.id,
    );
    if (!isAvailable) return;
    if (_activePackagePage?.pluginName == page.pluginName &&
        _activePackagePage?.page.id == page.page.id) {
      return;
    }
    if (!await _confirmLeavePackagePage()) return;
    if (!mounted) return;
    _rememberDocumentFocus();
    setState(() {
      if (!_visitedPackagePages.any(
        (visited) =>
            visited.pluginName == page.pluginName &&
            visited.page.id == page.page.id,
      )) {
        _visitedPackagePages.add(page);
      }
      _activePackagePage = page;
      _packagePageDirty =
          _packagePageDirtyStates[_packagePageKey(page)] ?? false;
      _showPackagePages = true;
      _showEngine = false;
      _showExplorer = true;
      _open = null;
      _assetsOpen = false;
      _gitOpen = false;
      _problemsOpen = false;
      _searchOpen = false;
      _terminalOpen = false;
    });
  }

  void _showPackagePageList() async {
    if (_showPackagePages) return;
    await _projectPackagesLoad;
    if (!mounted) return;
    if (!await _confirmLeavePackagePage()) return;
    if (!mounted) return;
    _rememberDocumentFocus();
    final availablePages = _availablePackagePages;
    setState(() {
      _packagePageDirty = false;
      _showPackagePages = true;
      _activePackagePage = availablePages.length == 1
          ? availablePages.single
          : null;
      _packagePageDirty = availablePages.length == 1
          ? _packagePageDirtyStates[_packagePageKey(availablePages.single)] ??
                false
          : false;
      if (availablePages.length == 1 &&
          !_visitedPackagePages.any(
            (visited) =>
                visited.pluginName == availablePages.single.pluginName &&
                visited.page.id == availablePages.single.page.id,
          )) {
        _visitedPackagePages.add(availablePages.single);
      }
      _showExplorer = true;
      _open = null;
    });
  }

  void _showProjectFiles() async {
    if (!_showPackagePages) return;
    if (!await _confirmLeavePackagePage()) return;
    if (!mounted) return;
    setState(() {
      _activePackagePage = null;
      _packagePageDirty = false;
      _showPackagePages = false;
      _showEngine = false;
      _showExplorer = true;
      _open = null;
    });
  }

  Widget _homeFocusButton() {
    final focusHome = widget.onFocusHome;
    if (focusHome == null) return const SizedBox.shrink();
    return KeyedSubtree(
      key: const Key('project-focus-home'),
      child: studioUiComponents(context).iconButton(
        tooltip: StudioStrings.t('project.homeFocus'),
        onPressed: focusHome,
        icon: StudioStrings.isRtl ? Icons.arrow_forward : Icons.arrow_back,
      ),
    );
  }

  Widget _zarvanBrand(BuildContext context) =>
      ZarvanStudioBrand(compact: MediaQuery.sizeOf(context).width < 1200);

  Widget _workspaceToolbar(BuildContext context) {
    if (_showEngine) {
      final theme = Theme.of(context);
      return Container(
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: theme.dividerColor)),
        ),
        child: Row(
          children: [
            _homeFocusButton(),
            const SizedBox(width: 8),
            _zarvanBrand(context),
            const SizedBox(width: 10),
            const VerticalDivider(width: 1, indent: 13, endIndent: 13),
            const SizedBox(width: 12),
            KeyedSubtree(
              key: const Key('engine-back-to-project'),
              child: studioUiComponents(context).iconButton(
                tooltip: StudioStrings.t('project.backToProject'),
                onPressed: _returnFromEngineWorkspace,
                icon: StudioStrings.isRtl
                    ? Icons.arrow_forward
                    : Icons.arrow_back,
              ),
            ),
            Text(
              StudioStrings.t('engine.title'),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              'ZARVAN 2D ENGINE',
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 1.1,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }
    final inExplorer = _showExplorer;
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 870;
        final showInlineSearch = constraints.maxWidth >= 1300 && inExplorer;
        final activePackagePage = _visibleActivePackagePage;
        final activeDocument = _documents
            .where((document) => document.path == _open)
            .firstOrNull;
        final hasDocumentConflict = inExplorer
            ? _documents.any((document) => document.externalConflict)
            : activeDocument?.externalConflict ?? false;
        final hasDocumentEdits =
            _hasDirtyPackagePages ||
            (activePackagePage != null || inExplorer
                ? _hasUnsavedDocuments
                : activeDocument?.isDirty.value ?? false);
        final workspaceStatus = StudioStrings.t(
          hasDocumentConflict
              ? 'project.changedOnDisk'
              : hasDocumentEdits
              ? 'project.unsaved'
              : 'project.saved',
        );
        final workspaceStatusIcon = hasDocumentConflict
            ? Icons.sync_problem_outlined
            : hasDocumentEdits
            ? Icons.edit_outlined
            : Icons.check_circle;
        final workspaceStatusColor = hasDocumentConflict
            ? theme.colorScheme.error
            : hasDocumentEdits
            ? theme.colorScheme.primary
            : ZarvanDesktopPalette.of(context).success;
        if (!inExplorer && activeDocument?.isLevel == true && _showLevelProjectTree) {
          return _levelWorkspaceHeader(
            context,
            activeDocument!,
            workspaceStatus,
            workspaceStatusIcon,
            workspaceStatusColor,
          );
        }
        return Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              _homeFocusButton(),
              const SizedBox(width: 8),
              _zarvanBrand(context),
              const SizedBox(width: 10),
              const VerticalDivider(width: 1, indent: 13, endIndent: 13),
              const SizedBox(width: 10),
              Icon(
                Icons.folder_outlined,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Tooltip(
                  message: inExplorer && activePackagePage == null
                      ? p.basename(widget.project.root)
                      : StudioStrings.t('project.returnExplorer'),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(5),
                      onTap: inExplorer && activePackagePage == null
                          ? null
                          : _returnToProjectExplorer,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 4,
                        ),
                        child: Text(
                          p.basename(widget.project.root),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (activeDocument != null) ...[
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 5),
                  child: Icon(
                    StudioStrings.isRtl
                        ? Icons.chevron_left
                        : Icons.chevron_right,
                    size: 17,
                  ),
                ),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: compact ? 130 : 260),
                    child: Tooltip(
                      message: activeDocument.path,
                      child: Text(
                        activeDocument.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ),
                ),
              ] else if (inExplorer || activePackagePage != null) ...[
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 5),
                  child: Icon(
                    StudioStrings.isRtl
                        ? Icons.chevron_left
                        : Icons.chevron_right,
                    size: 17,
                  ),
                ),
                Text(
                  activePackagePage?.page.titleFor(context) ??
                      StudioStrings.t(
                        _showPackagePages
                            ? 'project.packages'
                            : 'project.explorer',
                      ),
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if ((inExplorer && activePackagePage == null) ||
                  activeDocument != null ||
                  activePackagePage != null) ...[
                const SizedBox(width: 12),
                Icon(
                  workspaceStatusIcon,
                  size: 15,
                  color: workspaceStatusColor,
                ),
                const SizedBox(width: 6),
                Text(workspaceStatus, style: theme.textTheme.labelSmall),
              ],
              const Spacer(),
              if (showInlineSearch)
                SizedBox(
                  width: compact ? 138 : 205,
                  height: 40,
                  child: Row(
                    children: [
                      Expanded(
                        child: studioUiComponents(context).textField(
                          key: const Key('project-global-search'),
                          controller: _searchController,
                          hintText: StudioStrings.t('project.searchHint'),
                          prefixIcon: Icons.search,
                          onChanged: (value) =>
                              setState(() => _explorerQuery = value),
                          onSubmitted: _submitSearch,
                        ),
                      ),
                      KeyedSubtree(
                        key: const Key('project-search'),
                        child: studioUiComponents(context).iconButton(
                          tooltip: StudioStrings.t('project.search'),
                          onPressed: _submitSearch,
                          icon: Icons.manage_search,
                        ),
                      ),
                    ],
                  ),
                )
              else
                KeyedSubtree(
                  key: const Key('project-search'),
                  child: studioUiComponents(context).iconButton(
                    tooltip: StudioStrings.t('project.search'),
                    onPressed: _openSearch,
                    icon: Icons.manage_search,
                  ),
                ),
              const SizedBox(width: 4),
              KeyedSubtree(
                key: const Key('project-assets'),
                child: studioUiComponents(context).iconButton(
                  tooltip: StudioStrings.t('project.assets'),
                  onPressed: _toggleAssets,
                  icon: Icons.perm_media_outlined,
                  selected: _assetsOpen,
                ),
              ),
              KeyedSubtree(
                key: const Key('project-content-workspace-button'),
                child: studioUiComponents(context).iconButton(
                  tooltip: 'Project workspace',
                  onPressed: _openContentWorkspace,
                  icon: Icons.account_tree_outlined,
                ),
              ),
              PopupMenuButton<_ProjectCreateAction>(
                key: const Key('project-new-menu'),
                tooltip: StudioStrings.t('project.createNew'),
                icon: const Icon(Icons.add),
                onSelected: (action) {
                  switch (action) {
                    case _ProjectCreateAction.level:
                      _createLevel();
                    case _ProjectCreateAction.dialogue:
                      _newGraph(GraphType.dialogue);
                    case _ProjectCreateAction.behaviorTree:
                      _newGraph(GraphType.behaviorTree);
                    case _ProjectCreateAction.stateMachine:
                      _newGraph(GraphType.stateMachine);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    key: const Key('project-create-level'),
                    value: _ProjectCreateAction.level,
                    child: Row(
                      children: [
                        const Icon(Icons.grid_view_outlined, size: 18),
                        const SizedBox(width: 10),
                        Text(StudioStrings.t('project.createLevel')),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    key: const Key('new-graph-dialogue'),
                    value: _ProjectCreateAction.dialogue,
                    child: Text(StudioStrings.t('project.newGraph.dialogue')),
                  ),
                  PopupMenuItem(
                    key: const Key('new-graph-behaviorTree'),
                    value: _ProjectCreateAction.behaviorTree,
                    child: Text(
                      StudioStrings.t('project.newGraph.behaviorTree'),
                    ),
                  ),
                  PopupMenuItem(
                    key: const Key('new-graph-stateMachine'),
                    value: _ProjectCreateAction.stateMachine,
                    child: Text(
                      StudioStrings.t('project.newGraph.stateMachine'),
                    ),
                  ),
                ],
              ),
              KeyedSubtree(
                key: const Key('project-problems'),
                child: studioUiComponents(context).iconButton(
                  tooltip: StudioStrings.t('project.problems'),
                  onPressed: _toggleProblems,
                  icon: Icons.rule_outlined,
                  selected: _problemsOpen,
                ),
              ),
              PopupMenuButton<_ProjectTool>(
                key: const Key('project-tools'),
                tooltip: StudioStrings.t('project.tools'),
                icon: const Icon(Icons.more_horiz),
                onSelected: (tool) {
                  switch (tool) {
                    case _ProjectTool.contentWorkspace:
                      _openContentWorkspace();
                    case _ProjectTool.buildPanel:
                      showDialog<void>(context: context, builder: (_) => const StudioBuildPanel());
                    case _ProjectTool.engineWorkspace:
                      _openEngineWorkspace();
                    case _ProjectTool.gitChanges:
                      _toggleGit();
                    case _ProjectTool.refreshGit:
                      _refreshGit();
                    case _ProjectTool.getPackages:
                      _pubGet();
                    case _ProjectTool.terminal:
                      setState(() {
                        _terminalOpen = !_terminalOpen;
                        if (!_terminalOpen) _terminalInitialCommand = null;
                      });
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    key: const Key('project-engine-workspace'),
                    value: _ProjectTool.engineWorkspace,
                    child: Row(
                      children: [
                        const Icon(Icons.memory_outlined, size: 18),
                        const SizedBox(width: 10),
                        Text(StudioStrings.t('project.engineWorkspace')),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    key: const Key('project-content-workspace'),
                    value: _ProjectTool.contentWorkspace,
                    child: const Text('Project workspace'),
                  ),
                  PopupMenuItem(
                    key: const Key('project-build-panel'),
                    value: _ProjectTool.buildPanel,
                    child: Text(StudioStrings.t('buildPanel.title')),
                  ),
                  PopupMenuItem(
                    key: const Key('project-git-panel'),
                    value: _ProjectTool.gitChanges,
                    child: Text(StudioStrings.t('project.gitChanges')),
                  ),
                  PopupMenuItem(
                    key: const Key('project-git-refresh'),
                    value: _ProjectTool.refreshGit,
                    child: Text(StudioStrings.t('project.gitRefresh')),
                  ),
                  PopupMenuItem(
                    key: const Key('project-pub-get'),
                    value: _ProjectTool.getPackages,
                    child: Text(StudioStrings.t('project.pubGet.short')),
                  ),
                  PopupMenuItem(
                    key: const Key('project-terminal'),
                    value: _ProjectTool.terminal,
                    child: Text(StudioStrings.t('terminal.title')),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _levelWorkspaceHeader(
    BuildContext context,
    _OpenDocument document,
    String status,
    IconData statusIcon,
    Color statusColor,
  ) {
    final theme = Theme.of(context);
    final palette = ZarvanDesktopPalette.of(context);
    final compact = MediaQuery.sizeOf(context).width < 900;
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: palette.panel,
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          if (widget.onFocusHome case final onFocusHome?)
            studioUiComponents(context).iconButton(
              tooltip: StudioStrings.t('project.homeFocus'),
              onPressed: onFocusHome,
              icon: Icons.home_outlined,
            ),
          ZarvanStudioBrand(compact: compact),
          const SizedBox(width: 12),
          const VerticalDivider(width: 1, indent: 13, endIndent: 13),
          const SizedBox(width: 12),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: context.zarvanUi.breadcrumbs([
                ZarvanBreadcrumbItem(
                  label: p.basename(widget.project.root),
                  onPressed: _returnToProjectExplorer,
                ),
                for (final part in p.split(document.path))
                  ZarvanBreadcrumbItem(label: part),
              ]),
            ),
          ),
          if (!compact) ...[
            Icon(statusIcon, size: 15, color: statusColor),
            const SizedBox(width: 5),
            Text(status, style: theme.textTheme.labelSmall),
            const SizedBox(width: 12),
          ],
          studioUiComponents(context).button(
            variant: ZarvanActionVariant.secondary,
            icon: Icons.desktop_windows_outlined,
            onPressed: () => document.levelKey.currentState?.startPreview(),
            child: Text(StudioStrings.t('level.preview')),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder<PlayTestPhase>(
            valueListenable: document.playTestPhase,
            builder: (context, phase, _) {
              final active = phase == PlayTestPhase.running || phase == PlayTestPhase.starting;
              return KeyedSubtree(
                key: Key(active ? 'stop-game' : 'run-game'),
                child: studioUiComponents(context).button(
                  variant: active ? ZarvanActionVariant.destructive : ZarvanActionVariant.primary,
                  icon: active ? Icons.stop : Icons.play_arrow,
                  onPressed: phase == PlayTestPhase.stopping
                      ? null : () => document.levelKey.currentState?.startOrStopGame(),
                  child: Text(active ? StudioStrings.t('level.stopGame') : StudioStrings.isRtl ? 'اجرا' : 'Run'),
                ),
              );
            },
          ),
          PopupMenuButton<String>(
            tooltip: StudioStrings.t('project.tools'),
            onSelected: (value) {
              switch (value) {
                case 'explorer': _returnToProjectExplorer();
                case 'search': _openSearch();
                case 'assets': _toggleAssets();
                case 'problems': _toggleProblems();
                case 'git': _toggleGit();
                case 'refreshGit': _refreshGit();
                case 'terminal':
                  setState(() {
                    _terminalOpen = !_terminalOpen;
                    if (!_terminalOpen) _terminalInitialCommand = null;
                  });
                case 'packages': _pubGet();
                case 'engine': _openEngineWorkspace();
                case 'content': _openContentWorkspace();
                case 'build':
                  showDialog<void>(context: context, builder: (_) => const StudioBuildPanel());
                case 'tree': _toggleLevelProjectTree();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'explorer', child: Text(StudioStrings.t('project.explorer'))),
              PopupMenuItem(value: 'search', child: Text(StudioStrings.t('project.search'))),
              PopupMenuItem(value: 'assets', child: Text(StudioStrings.t('project.assets'))),
              PopupMenuItem(value: 'problems', child: Text(StudioStrings.t('project.problems'))),
              PopupMenuItem(value: 'content', child: const Text('Project workspace')),
              PopupMenuItem(value: 'engine', child: Text(StudioStrings.t('project.engineWorkspace'))),
              PopupMenuItem(value: 'build', child: Text(StudioStrings.t('buildPanel.title'))),
              PopupMenuItem(value: 'git', child: Text(StudioStrings.t('project.gitChanges'))),
              PopupMenuItem(value: 'refreshGit', child: Text(StudioStrings.t('project.gitRefresh'))),
              PopupMenuItem(value: 'packages', child: Text(StudioStrings.t('project.pubGet.short'))),
              PopupMenuItem(value: 'terminal', child: Text(StudioStrings.t('terminal.title'))),
              const PopupMenuDivider(),
              PopupMenuItem(value: 'tree', child: Text(StudioStrings.t('project.collapseExplorer'))),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _projectTree ??= listProjectTree(widget.project.root);
    final kindFiltered = _filter == FileKind.all
        ? visibleTree(all, _expanded)
        : filterFiles(all, _filter);
    final shown = _explorerQuery.trim().isEmpty
        ? kindFiltered
        : all
              .where(
                (entry) => entry.relativePath.toLowerCase().contains(
                  _explorerQuery.trim().toLowerCase(),
                ),
              )
              .toList();
    final activeDocument = _documents.where(
      (document) => document.path == _open,
    );
    final levelEditorFocused =
        !_showExplorer && activeDocument.any((document) => document.isLevel);
    final showProjectTree = !levelEditorFocused || _showLevelProjectTree;
    return Directionality(
      textDirection: StudioStrings.isRtl
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: StudioComponentScope(
        child: CallbackShortcuts(
          bindings: ShortcutMap.current.bindings({
            StudioAction.searchProject: _openSearch,
            StudioAction.nextDocument: () => _selectAdjacentDocument(1),
            StudioAction.previousDocument: () => _selectAdjacentDocument(-1),
            StudioAction.closeDocument: _closeActiveDocument,
            if (_visibleActivePackagePage != null)
              StudioAction.save: _requestActivePackagePageSave,
          }),
          child: PopScope(
            canPop: !_hasUnsavedDocuments && !_hasDirtyPackagePages,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _confirmCloseWorkspace();
            },
            child: Scaffold(
              body: Focus(
                // Claims focus for the window itself, so Cmd/Ctrl+Shift+F reaches the
                // CallbackShortcuts above even before anything else has been clicked.
                autofocus: true,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          if (!levelEditorFocused || _showLevelProjectTree)
                            _workspaceToolbar(context),
                          Expanded(
                            child: IndexedStack(
                              index: _showEngine ? 1 : 0,
                              children: [
                                ExcludeFocus(
                                  excluding: _showEngine,
                                  child: Row(
                                    children: [
                                      if (showProjectTree && _treeCollapsed)
                                        SizedBox(
                                          width: 44,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              border: BorderDirectional(
                                                end: BorderSide(
                                                  color: Theme.of(
                                                    context,
                                                  ).dividerColor,
                                                ),
                                              ),
                                            ),
                                            child: Column(
                                              children: [
                                                SizedBox(
                                                  height: 48,
                                                  child: KeyedSubtree(
                                                    key: const Key(
                                                      'project-tree-expand',
                                                    ),
                                                    child: studioUiComponents(context).iconButton(
                                                      tooltip: StudioStrings.t(
                                                        'project.expandExplorer',
                                                      ),
                                                      onPressed: () => setState(() {
                                                        _treeCollapsed = false;
                                                        if (levelEditorFocused) {
                                                          _showLevelProjectTree =
                                                              true;
                                                        }
                                                      }),
                                                      icon: StudioStrings.isRtl
                                                          ? Icons
                                                                .keyboard_double_arrow_left
                                                          : Icons
                                                                .keyboard_double_arrow_right,
                                                    ),
                                                  ),
                                                ),
                                                const Expanded(
                                                  child: SizedBox.shrink(),
                                                ),
                                              ],
                                            ),
                                          ),
                                        )
                                      else if (showProjectTree) ...[
                                        SizedBox(
                                          width: _treeWidth,
                                          child: _treePanel(shown),
                                        ),
                                        _ExplorerResizeHandle(
                                          onDelta: _resizeTree,
                                        ),
                                      ],
                                      Expanded(
                                        child: Column(
                                          children: [
                                            Expanded(child: _content()),
                                            if (_auxiliaryPanelOpen) ...[
                                              Divider(
                                                height: 1,
                                                color: Theme.of(
                                                  context,
                                                ).dividerColor,
                                              ),
                                              SizedBox(
                                                height: _assetsOpen ? 240 : 220,
                                                child: _auxiliaryPanel(),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                _engineWorkspaceOpened
                                    ? EngineWorkspaceScreen(
                                        projectRoot: widget.project.root,
                                        projectManifestRevision:
                                            _projectManifestRevision,
                                        project: widget.project,
                                        onOpenManifest: () =>
                                            _openDocument('pubspec.yaml'),
                                        onOpenBuildConfig: () =>
                                            _openDocument('zarvan.build.yaml'),
                                        onGetPackages: _pubGet,
                                        packagePages: _availablePackagePages,
                                        onOpenPackagePage: _selectPackagePage,
                                        onOpenTerminalCommand:
                                            _openTerminalWithCommand,
                                        onOpenProblems: _openProblemsFromEngine,
                                        onOpenProblem: _openProblem,
                                      )
                                    : const SizedBox.expand(),
                              ],
                            ),
                          ),
                          if (_terminalOpen && !_showEngine)
                            StudioTerminalPanel(
                              projectRoot: widget.project.root,
                              processStarter:
                                  widget.terminalStarter ??
                                  (
                                    executable,
                                    arguments, {
                                    required workingDirectory,
                                  }) => Process.start(
                                    executable,
                                    arguments,
                                    workingDirectory: workingDirectory,
                                    environment: _toolPaths.processEnvironment,
                                  ),
                              initialCommand: _terminalInitialCommand,
                              onOpenLocation: (file, line, column) {
                                _openDocument(
                                  file,
                                  jumpLine: line,
                                  jumpCharacter: column,
                                );
                                setState(() {
                                  _terminalOpen = false;
                                  _terminalInitialCommand = null;
                                });
                              },
                              onClose: () => setState(() {
                                _terminalOpen = false;
                                _terminalInitialCommand = null;
                              }),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _treePanel(List<ProjectEntry> shown) {
    final packagePages = _availablePackagePages;
    final theme = Theme.of(context);
    return Column(
      children: [
        SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 14, end: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    StudioStrings.isRtl ? 'کاوشگر پروژه' : 'Project Explorer',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                KeyedSubtree(
                  key: const Key('project-tree-refresh'),
                  child: studioUiComponents(context).iconButton(
                    tooltip: StudioStrings.t('project.refreshFiles'),
                    onPressed: _refreshProjectTree,
                    icon: Icons.refresh,
                  ),
                ),
                KeyedSubtree(
                  key: const Key('project-tree-collapse'),
                  child: studioUiComponents(context).iconButton(
                    tooltip: StudioStrings.t('project.collapseExplorer'),
                    onPressed: _collapseProjectTree,
                    icon: StudioStrings.isRtl
                        ? Icons.keyboard_double_arrow_right
                        : Icons.keyboard_double_arrow_left,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(10, 2, 10, 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: PopupMenuButton<bool>(
              key: const Key('workspace-sections'),
              initialValue: _showPackagePages,
              onSelected: (packages) {
                if (packages) {
                  _showPackagePageList();
                } else {
                  _showProjectFiles();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: false, child: Text(StudioStrings.t('project.files'))),
                PopupMenuItem(value: true, child: Text(StudioStrings.t('project.packages'))),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 16),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_showPackagePages ? Icons.extension_outlined : Icons.folder_outlined, size: 17),
                  const SizedBox(width: 6),
                  Text(StudioStrings.t(_showPackagePages ? 'project.packages' : 'project.files')),
                  const Icon(Icons.arrow_drop_down, size: 18),
                ]),
              ),
            ),
          ),
        ),
        if (!_showPackagePages)
          _FilterBar(
            selected: _filter,
            onChanged: (kind) => setState(() => _filter = kind),
          ),
        Expanded(
          child: _showPackagePages
              ? _packagePagesList(packagePages, theme)
              : ListView(
                  key: const Key('file-tree'),
                  children: [for (final entry in shown) _row(entry)],
                ),
        ),
      ],
    );
  }

  Widget _packagePagesList(
    List<RegisteredStudioProjectPage> packagePages,
    ThemeData theme,
  ) {
    if (packagePages.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.extension_outlined,
              size: 24,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              StudioStrings.t('project.noPackagePages'),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            Text(
              StudioStrings.t('project.packagePagesHelp'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }
    final query = _packagePageSearchController.text.trim().toLowerCase();
    final visiblePages = packagePages.where((registered) {
      if (query.isEmpty) return true;
      final title = registered.page.titleFor(context).toLowerCase();
      final description =
          registered.page.descriptionFor(context)?.toLowerCase() ?? '';
      return title.contains(query) ||
          description.contains(query) ||
          registered.ownerPackage.toLowerCase().contains(query) ||
          registered.pluginName.toLowerCase().contains(query) ||
          registered.page.id.toLowerCase().contains(query);
    }).toList();
    final noMatches = Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.extension_outlined,
            size: 24,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            StudioStrings.t('project.packagePagesNoMatches'),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          Text(
            StudioStrings.t('engine.noSearchResults'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    final pagesByPackage = <String, List<RegisteredStudioProjectPage>>{};
    for (final registered in visiblePages) {
      (pagesByPackage[registered.ownerPackage] ??= []).add(registered);
    }
    for (final pages in pagesByPackage.values) {
      pages.sort((a, b) {
        final titleOrder = a.page
            .titleFor(context)
            .toLowerCase()
            .compareTo(b.page.titleFor(context).toLowerCase());
        if (titleOrder != 0) return titleOrder;
        final pluginOrder = a.pluginName.compareTo(b.pluginName);
        return pluginOrder != 0 ? pluginOrder : a.page.id.compareTo(b.page.id);
      });
    }
    final packages = pagesByPackage.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
          child: studioUiComponents(context).textField(
            key: const Key('package-page-search'),
            controller: _packagePageSearchController,
            hintText: StudioStrings.t('project.searchPackagePages'),
            prefixIcon: Icons.search,
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: visiblePages.isEmpty
              ? noMatches
              : ListView(
                  key: const Key('package-pages-list'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                      child: Text(
                        StudioStrings.t('project.packageToolsTitle'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                    for (final package in packages)
                      ExpansionTile(
                        key: PageStorageKey('package-pages-${package.key}'),
                        initiallyExpanded:
                            pagesByPackage.length == 1 ||
                            package.value.any(
                              (page) =>
                                  page.pluginName ==
                                      _activePackagePage?.pluginName &&
                                  page.page.id == _activePackagePage?.page.id,
                            ),
                        tilePadding: const EdgeInsetsDirectional.only(
                          start: 14,
                          end: 10,
                        ),
                        childrenPadding: const EdgeInsetsDirectional.only(
                          start: 8,
                          end: 4,
                          bottom: 6,
                        ),
                        leading: Icon(
                          Icons.extension_outlined,
                          size: 17,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                package.key,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                            Text(
                              '${package.value.length}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        children: [
                          for (final registered in package.value)
                            _packagePageRow(registered, theme),
                        ],
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _packagePageRow(
    RegisteredStudioProjectPage registered,
    ThemeData theme,
  ) {
    final title = registered.page.titleFor(context);
    final description = registered.page.descriptionFor(context);
    final projectPackages = _projectPackages;
    final needsDependencySetup =
        registered.page.showWhenDependencyMissing &&
        projectPackages != null &&
        !projectPackages.contains(registered.ownerPackage);
    final tooltip = description?.trim().isNotEmpty ?? false
        ? description!.trim()
        : StudioStrings.t('project.packagePageFrom', {
            'title': title,
            'package': registered.ownerPackage,
          });
    return KeyedSubtree(
      key: Key('package-page-${registered.pluginName}-${registered.page.id}'),
      child: Tooltip(
        message: tooltip,
        child: studioUiComponents(context).listRow(
          leading: Icon(
            registered.page.icon,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          title: title,
          subtitle: description,
          selected:
              _activePackagePage?.pluginName == registered.pluginName &&
              _activePackagePage?.page.id == registered.page.id,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (needsDependencySetup)
                Tooltip(
                  message: StudioStrings.t('project.setupDependencyMissing', {
                    'package': registered.ownerPackage,
                  }),
                  child: studioUiComponents(context).badge(
                    label: StudioStrings.t('project.setup'),
                    tone: ZarvanStatusTone.warning,
                    icon: Icons.build_outlined,
                  ),
                ),
              if (_packagePageDirtyStates[_packagePageKey(registered)] ?? false)
                Tooltip(
                  message: StudioStrings.t('project.unsaved'),
                  child: Icon(
                    Icons.circle,
                    size: 8,
                    color: theme.colorScheme.primary,
                  ),
                ),
              Icon(
                StudioStrings.isRtl ? Icons.chevron_left : Icons.chevron_right,
                size: 18,
              ),
            ],
          ),
          onPressed: () => _selectPackagePage(registered),
        ),
      ),
    );
  }

  /// Every level and graph problem in the project, errors first, in one list.
  /// Tapping a problem opens its file; Refresh starts a new project scan.
  Widget _problemsPanel() {
    final audit = _problemsAudit ??= _readProjectAudit();
    return FutureBuilder<ProjectAudit>(
      key: const Key('project-problems-panel'),
      future: audit,
      builder: (context, snapshot) {
        final problems = [...?snapshot.data?.problems]
          ..sort((a, b) {
            if (a.isError != b.isError) return a.isError ? -1 : 1;
            final fileOrder = a.file.compareTo(b.file);
            if (fileOrder != 0) return fileOrder;
            return a.message.compareTo(b.message);
          });
        final errors = problems.where((problem) => problem.isError).length;
        final isLoading = snapshot.connectionState == ConnectionState.waiting;
        return Column(
          children: [
            ListTile(
              dense: true,
              title: Text(
                snapshot.hasError
                    ? StudioStrings.t('project.problemsFailed')
                    : isLoading
                    ? StudioStrings.t('project.checkingProblems')
                    : problems.isEmpty
                    ? StudioStrings.t('project.noProblems')
                    : StudioStrings.t('project.problemCounts', {
                        'errors': errors,
                        'warnings': problems.length - errors,
                      }),
                key: const Key('project-problems-summary'),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  KeyedSubtree(
                    key: const Key('project-problems-refresh'),
                    child: studioUiComponents(context).iconButton(
                      tooltip: StudioStrings.t('project.refreshProblems'),
                      onPressed: _refreshProjectProblems,
                      icon: Icons.refresh,
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('project-problems-close'),
                    child: studioUiComponents(context).iconButton(
                      tooltip: StudioStrings.t('project.close'),
                      onPressed: _toggleProblems,
                      icon: Icons.close,
                    ),
                  ),
                ],
              ),
            ),
            if (snapshot.hasError)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  StudioStrings.t('project.problemsScanFailed', {
                    'error': snapshot.error,
                  }),
                  textAlign: TextAlign.center,
                ),
              )
            else if (isLoading)
              const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: ListView(
                key: const Key('project-problems-list'),
                children: [
                  for (var i = 0; i < problems.length; i++)
                    ListTile(
                      key: Key('project-problem-$i'),
                      dense: true,
                      leading: Icon(
                        problems[i].isError
                            ? Icons.error_outline
                            : Icons.warning_amber_outlined,
                        size: 18,
                        color: problems[i].isError
                            ? Theme.of(context).colorScheme.error
                            : null,
                      ),
                      title: Text(
                        problems[i].message,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                      ),
                      subtitle: Text(
                        '${StudioStrings.t(problems[i].source == ProblemSource.level ? 'project.problemSource.level' : 'project.problemSource.graph')} · ${problems[i].file}',
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _openProblem(problems[i]),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// The find-in-project panel: a query field and the matching lines across the
  /// project's code, data, and level files. Tapping a result opens its file there.
  Widget _searchPanel() {
    return Column(
      key: const Key('project-search-panel'),
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: studioUiComponents(context).textField(
                  key: const Key('project-search-input'),
                  controller: _searchController,
                  autofocus: true,
                  hintText: StudioStrings.t('project_screen.find_in_project'),
                  onChanged: _runSearch,
                ),
              ),
              KeyedSubtree(
                key: const Key('project-search-close'),
                child: studioUiComponents(context).iconButton(
                  tooltip: StudioStrings.t('project.close'),
                  onPressed: _closeSearch,
                  icon: Icons.close,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 12),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              _searchController.text.isEmpty
                  ? ''
                  : _searching
                  ? StudioStrings.t('project.searching')
                  : _searchError ??
                        StudioStrings.t('project.searchMatches', {
                          'count': _searchResults.length,
                        }),
              key: const Key('project-search-count'),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            key: const Key('project-search-results'),
            children: [
              for (final match in _searchResults)
                ListTile(
                  key: Key(
                    'project-match-${match.relativePath}-${match.line}-${match.character}',
                  ),
                  dense: true,
                  title: Text(
                    match.lineText.trim(),
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${match.relativePath}:${match.line + 1}',
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _openMatch(match),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The mark beside a file git sees as changed (a letter), or a dot on a folder that contains such files.
  Widget? _gitBadge(ProjectEntry entry) {
    if (entry.isDirectory) {
      return folderHasChanges(_git, entry.relativePath)
          ? Icon(
              Icons.circle,
              key: Key('git-dir-${entry.relativePath}'),
              size: 8,
              semanticLabel: StudioStrings.t('project.containsChanges'),
            )
          : null;
    }
    final change = _git[entry.relativePath];
    if (change == null) return null;
    final statusLabel = StudioStrings.t(switch (change) {
      GitChange.added => 'git.status.added',
      GitChange.modified => 'git.status.modified',
      GitChange.deleted => 'git.status.deleted',
      GitChange.renamed => 'git.status.renamed',
      GitChange.untracked => 'git.status.untracked',
      GitChange.conflicted => 'git.status.conflicted',
    });
    return Text(
      change.badge,
      key: Key('git-${entry.relativePath}'),
      semanticsLabel: StudioStrings.t('git.status.semantics', {
        'status': statusLabel,
      }),
      style: TextStyle(
        fontWeight: FontWeight.bold,
        color: switch (change) {
          GitChange.added || GitChange.untracked => Colors.green,
          GitChange.deleted || GitChange.conflicted => Colors.red,
          _ => Colors.orange,
        },
      ),
    );
  }

  /// One row of the tree or of a filtered list. A folder toggles open or closed; a
  /// file opens on the right. In a filtered list the path is shown, since names
  /// repeat across folders.
  Widget _row(ProjectEntry entry) {
    final filtered =
        _filter != FileKind.all || _explorerQuery.trim().isNotEmpty;
    final openDoc = entry.isDirectory
        ? null
        : _documents.where((d) => d.path == entry.relativePath).firstOrNull;
    final gitBadge = _gitBadge(entry);
    final trailing = openDoc == null
        ? gitBadge
        : ValueListenableBuilder<bool>(
            valueListenable: openDoc.isDirty,
            builder: (context, dirty, _) {
              final hasConflict = openDoc.externalConflict;
              if (!dirty && !hasConflict) return gitBadge ?? const SizedBox();
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasConflict)
                    Icon(
                      Icons.sync_problem_outlined,
                      size: 13,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  if (dirty) ...[
                    if (hasConflict) const SizedBox(width: 4),
                    Icon(
                      Icons.circle,
                      size: 7,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ],
                  if (gitBadge != null) ...[
                    const SizedBox(width: 6),
                    gitBadge,
                  ],
                ],
              );
            },
          );
    return ListTile(
      key: Key('file-${entry.relativePath}'),
      dense: true,
      selected: entry.relativePath == _open,
      contentPadding: EdgeInsetsDirectional.only(
        start: filtered ? 12 : 12.0 + entry.depth * 14,
        end: 8,
      ),
      leading: entry.isDirectory
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(
                _expanded.contains(entry.relativePath)
                    ? Icons.expand_more
                    : StudioStrings.isRtl ? Icons.chevron_left : Icons.chevron_right,
                size: 16,
              ),
              const SizedBox(width: 3),
              Icon(
                _expanded.contains(entry.relativePath) ? Icons.folder_open_outlined : Icons.folder_outlined,
                size: 18,
              ),
            ])
          : Icon(_iconFor(entry.name), size: 18),
      title: Text(
        filtered ? entry.relativePath : entry.name,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: trailing,
      onTap: () {
        if (entry.isDirectory) {
          setState(() {
            if (!_expanded.remove(entry.relativePath)) {
              _expanded.add(entry.relativePath);
            }
          });
        } else {
          _openDocument(entry.relativePath);
        }
      },
    );
  }

  Widget _content() {
    final packagePage = _visibleActivePackagePage;
    final workspaceIndex = packagePage != null
        ? 2
        : _showExplorer || _showPackagePages
        ? 1
        : 0;
    return IndexedStack(
      index: workspaceIndex,
      children: [
        ExcludeFocus(
          excluding: workspaceIndex != 0,
          child: TickerMode(
            enabled: workspaceIndex == 0 && !_showEngine,
            child: _documentWorkspace(),
          ),
        ),
        workspaceIndex == 1
            ? _projectLandingWorkspace()
            : const SizedBox.expand(),
        ExcludeFocus(
          excluding: workspaceIndex != 2,
          child: TickerMode(
            enabled: workspaceIndex == 2 && !_showEngine,
            child: _packagePageStack(packagePage),
          ),
        ),
      ],
    );
  }

  Widget _packagePageStack(RegisteredStudioProjectPage? activePage) {
    if (_visitedPackagePages.isEmpty) return const SizedBox.shrink();
    var activeIndex = _visitedPackagePages.indexWhere(
      (page) =>
          page.pluginName == activePage?.pluginName &&
          page.page.id == activePage?.page.id,
    );
    if (activeIndex < 0) activeIndex = 0;
    return IndexedStack(
      index: activeIndex,
      children: [
        for (var index = 0; index < _visitedPackagePages.length; index++)
          ExcludeFocus(
            excluding: index != activeIndex,
            child: TickerMode(
              enabled: index == activeIndex,
              child: _packagePageContent(_visitedPackagePages[index]),
            ),
          ),
      ],
    );
  }

  Widget _documentWorkspace() {
    if (_documents.isEmpty) return const SizedBox.expand();
    final activeIndex = _documents.indexWhere(
      (document) => document.path == _open,
    );
    return Column(
      children: [
        _documentTabs(),
        if (activeIndex >= 0 && _documents[activeIndex].externalConflict)
          MaterialBanner(
            key: Key('external-conflict-${_documents[activeIndex].path}'),
            content: Text(
              StudioStrings.t('project.externalConflictBody', {
                'name': _documents[activeIndex].tabLabel,
              }),
            ),
            actions: [
              KeyedSubtree(
                key: const Key('external-reload'),
                child: studioUiComponents(context).button(
                  variant: ZarvanActionVariant.secondary,
                  onPressed: () => _resolveExternalChange(
                    _documents[activeIndex],
                    reload: true,
                  ),
                  child: Text(StudioStrings.t('project.reloadDisk')),
                ),
              ),
              KeyedSubtree(
                key: const Key('external-keep'),
                child: studioUiComponents(context).button(
                  variant: ZarvanActionVariant.quiet,
                  onPressed: () => _resolveExternalChange(
                    _documents[activeIndex],
                    // If the editor has been undone back to its saved state,
                    // there is no local change left to keep over the disk file.
                    reload: !_documents[activeIndex].isDirty.value,
                  ),
                  child: Text(
                    _documents[activeIndex].isDirty.value
                        ? StudioStrings.t('project.keepMineOverwrite')
                        : StudioStrings.t('project.useDiskVersion'),
                  ),
                ),
              ),
            ],
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final documents = IndexedStack(
                index: activeIndex < 0 ? 0 : activeIndex,
                children: [
                  for (var index = 0; index < _documents.length; index++)
                    ExcludeFocus(
                      key: ValueKey('document-focus-${_documents[index].path}'),
                      excluding: index != (activeIndex < 0 ? 0 : activeIndex),
                      child: TickerMode(
                        enabled: index == activeIndex,
                        child: FocusScope(
                          node: _documents[index].focusScopeNode,
                          child: _buildDocument(_documents[index]),
                        ),
                      ),
                    ),
                ],
              );
              final compact = constraints.maxWidth < 1000;
              final debugger = _debugProgram == null ? null : DebugPanel(
                projectRoot: widget.project.root,
                program: _debugProgram!,
                dartExecutable: _debugExecutable,
                breakpoints: _breakpoints,
                onClose: () => setState(() => _debugProgram = null),
                onOpenLocation: (path, line, character) =>
                    _openDocument(path, jumpLine: line, jumpCharacter: character),
              );
              return Flex(
                direction: compact && debugger != null
                    ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: documents),
                  if (debugger != null)
                    if (compact)
                      SizedBox(height: 240, child: debugger)
                    else
                      SizedBox(width: 320, child: debugger),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _projectLandingWorkspace() => Column(
    children: [
      if (_documents.isNotEmpty) _documentTabs(),
      Expanded(
        child: _showPackagePages
            ? _packagePageChooser()
            : _projectExplorerView(),
      ),
    ],
  );

  Widget _packagePageChooser() {
    final packagePages = _availablePackagePages;
    return Center(
      child: studioUiComponents(context).emptyState(
        icon: packagePages.isEmpty
            ? Icons.extension_off_outlined
            : Icons.extension_outlined,
        title: packagePages.isEmpty
            ? StudioStrings.t('project.packageToolsEmpty')
            : StudioStrings.t('project.packageToolsChoose'),
        description: packagePages.isEmpty
            ? StudioStrings.t('project.packageToolsHint')
            : StudioStrings.t('project.packageToolsHelp'),
      ),
    );
  }

  Widget _packagePageContent(RegisteredStudioProjectPage packagePage) {
    final pageKey = _packagePageKey(packagePage);
    final revision = _packagePageRevisions[pageKey] ?? 0;
    return Column(
      children: [
        if (_documents.isNotEmpty) _documentTabs(),
        Expanded(
          child: KeyedSubtree(
            key: ValueKey(
              'package-page-${packagePage.pluginName}-${packagePage.page.id}-$revision',
            ),
            child: packagePage.page.builder(
              context,
              StudioProjectPageContext(
                packageName: packagePage.ownerPackage,
                pageId: packagePage.page.id,
                projectRoot: widget.project.root,
                projectManifestChanges: _projectManifestChanges,
                openDocument: _openDocument,
                openTerminalCommand: _openTerminalWithCommand,
                openProblems: _toggleProblems,
                saveRequests: _packagePageSaveRequests.putIfAbsent(
                  pageKey,
                  () => ValueNotifier(0),
                ),
                onDirtyChanged: (dirty) {
                  if ((_packagePageRevisions[pageKey] ?? 0) != revision) {
                    return;
                  }
                  _reportPackagePageDirty(packagePage, dirty);
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _projectExplorerView() => ProjectExplorer(
    key: const Key('no-file-open'),
    project: widget.project,
    levelPaths: _engineLevelPaths,
    refreshKey: _projectExplorerRefreshKey,
    query: _explorerQuery,
    selectedLevel: _selectedExplorerLevel,
    onSelectLevel: (path) => setState(() => _selectedExplorerLevel = path),
    onOpenLevel: (path) {
      setState(() => _selectedExplorerLevel = path);
      _openDocument(path);
    },
    onDuplicateLevel: _duplicateLevel,
    onCreateLevel: _createLevel,
    onOpenFile: _openDocument,
    onOpenEngineWorkspace: () => _openEngineWorkspace(),
    onOpenWorkspace: _openContentWorkspace,
    onOpenFolder: _expandProjectFolder,
  );

  Widget _atlasView(AtlasInfo atlas) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            StudioStrings.t('assets.atlasTitle', {
              'id': atlas.id,
              'count': atlas.regions.length,
              'image': atlas.image,
            }),
            key: const Key('atlas-title'),
          ),
        ),
        Expanded(
          child: AtlasView(
            key: ValueKey('atlas-${atlas.id}'),
            projectRoot: widget.project.root,
            atlas: atlas,
          ),
        ),
      ],
    );
  }

  bool get _auxiliaryPanelOpen =>
      _assetsOpen || _gitOpen || _problemsOpen || _searchOpen;

  Widget _auxiliaryPanel() {
    if (_assetsOpen) {
      final assetIndex = _assetIndexFuture ??= _readProjectAssetIndex();
      return FutureBuilder<AssetIndex>(
        future: assetIndex,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              key: const Key('asset-index-error'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  StudioStrings.t('project.assetIndexFailed', {
                    'error': snapshot.error,
                  }),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final index = snapshot.data;
          if (index == null) {
            return const Center(
              key: Key('asset-index-loading'),
              child: CircularProgressIndicator(),
            );
          }
          return AssetBrowserPanel(
            index: index,
            onClose: _toggleAssets,
            onOpenAtlas: _openAtlasDocument,
            onOpenFile: _openDocument,
          );
        },
      );
    }
    if (_gitOpen) {
      return GitPanel(
        projectRoot: widget.project.root,
        changes: _git,
        gitRunner: widget.gitRunner,
        onClose: _toggleGit,
        onRefresh: _refreshGit,
        onOpenFile: _openDocument,
      );
    }
    if (_problemsOpen) return _problemsPanel();
    if (_searchOpen) return _searchPanel();
    return const SizedBox.shrink();
  }

  Future<AssetIndex> _readProjectAssetIndex() {
    final root = widget.project.root;
    return projectAssetScans.scan(root);
  }

  Widget _documentTabs() => SizedBox(
    height: 48,
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Row(
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                if (!(_documents.where((document) => document.path == _open).firstOrNull?.isLevel ?? false))
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 4,
                    top: 4,
                    bottom: 4,
                  ),
                  child: Material(
                    color: _showExplorer && !_showPackagePages
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    child: InkWell(
                      key: const Key('project-tab-explorer'),
                      borderRadius: BorderRadius.circular(6),
                      onTap: _returnToProjectExplorer,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.grid_view_outlined, size: 16),
                            SizedBox(width: 7),
                            Text(StudioStrings.t('project.explorer')),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                for (final document in _documents)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 4,
                      top: 4,
                      bottom: 4,
                    ),
                    child: Material(
                      color: document.path == _open
                          ? Theme.of(context).colorScheme.secondaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            key: Key('project-tab-${document.path}'),
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _selectDocument(document.path),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              child: Tooltip(
                                message: document.tabTooltip,
                                child: ValueListenableBuilder<PlayTestPhase>(
                                  valueListenable: document.playTestPhase,
                                  builder: (context, phase, _) =>
                                      ValueListenableBuilder<bool>(
                                        valueListenable: document.isDirty,
                                        builder: (context, dirty, _) => Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(document.tabLabel),
                                            if (phase !=
                                                PlayTestPhase.idle) ...[
                                              const SizedBox(width: 7),
                                              Tooltip(
                                                message: switch (phase) {
                                                  PlayTestPhase.starting =>
                                                    StudioStrings.t(
                                                      'project.gameStarting',
                                                    ),
                                                  PlayTestPhase.running =>
                                                    StudioStrings.t(
                                                      'project.gameRunning',
                                                    ),
                                                  PlayTestPhase.stopping =>
                                                    StudioStrings.t(
                                                      'project.gameStopping',
                                                    ),
                                                  PlayTestPhase.stopped =>
                                                    StudioStrings.t(
                                                      'project.gameStopped',
                                                    ),
                                                  PlayTestPhase.exited =>
                                                    StudioStrings.t(
                                                      'project.gameExited',
                                                    ),
                                                  PlayTestPhase.failed =>
                                                    StudioStrings.t(
                                                      'project.gameFailed',
                                                    ),
                                                  PlayTestPhase.idle => '',
                                                },
                                                child: Icon(
                                                  switch (phase) {
                                                    PlayTestPhase.starting =>
                                                      Icons.hourglass_top,
                                                    PlayTestPhase.running =>
                                                      Icons.play_circle_outline,
                                                    PlayTestPhase.stopping =>
                                                      Icons
                                                          .stop_circle_outlined,
                                                    PlayTestPhase.stopped =>
                                                      Icons
                                                          .stop_circle_outlined,
                                                    PlayTestPhase.exited =>
                                                      Icons
                                                          .check_circle_outline,
                                                    PlayTestPhase.failed =>
                                                      Icons.error_outline,
                                                    PlayTestPhase.idle =>
                                                      Icons.circle,
                                                  },
                                                  key: Key(
                                                    'project-tab-game-${document.path}',
                                                  ),
                                                  size: 14,
                                                  color: switch (phase) {
                                                    PlayTestPhase.failed =>
                                                      Theme.of(
                                                        context,
                                                      ).colorScheme.error,
                                                    PlayTestPhase.stopped =>
                                                      Theme.of(
                                                        context,
                                                      ).colorScheme.tertiary,
                                                    PlayTestPhase.exited =>
                                                      Theme.of(context)
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                    _ => Theme.of(
                                                      context,
                                                    ).colorScheme.primary,
                                                  },
                                                ),
                                              ),
                                            ],
                                            if (document.externalConflict) ...[
                                              const SizedBox(width: 7),
                                              Icon(
                                                Icons.sync_problem_outlined,
                                                key: Key(
                                                  'project-tab-conflict-${document.path}',
                                                ),
                                                size: 14,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.error,
                                              ),
                                            ],
                                            if (dirty) ...[
                                              const SizedBox(width: 7),
                                              Icon(
                                                Icons.circle,
                                                size: 8,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.error,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                ),
                              ),
                            ),
                          ),
                          KeyedSubtree(
                            key: Key('project-tab-close-${document.path}'),
                            child: studioUiComponents(context).iconButton(
                              tooltip: StudioStrings.t('project.closeTab', {
                                'shortcut': formatShortcut(
                                  ShortcutMap.current.bindingFor(
                                    StudioAction.closeDocument,
                                  ),
                                ),
                              }),
                              onPressed: () => _closeDocument(document.path),
                              icon: Icons.close,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_documents.isNotEmpty) _openDocumentsMenu(),
        ],
      ),
    ),
  );

  Widget _openDocumentsMenu() => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, end: 8),
    child: PopupMenuButton<_DocumentMenuChoice>(
      key: const Key('project-open-document-menu'),
      tooltip: StudioStrings.t('project.openDocuments'),
      icon: const Icon(Icons.keyboard_arrow_down),
      onSelected: (value) {
        if (value.closeAll) {
          _closeDocumentsExcept(null);
        } else if (value.closeOthers) {
          _closeDocumentsExcept(_open);
        } else if (value.documentPath case final path?) {
          _selectDocument(path);
        }
      },
      itemBuilder: (context) => [
        for (final document in _documents)
          PopupMenuItem<_DocumentMenuChoice>(
            value: (
              documentPath: document.path,
              closeOthers: false,
              closeAll: false,
            ),
            height: 58,
            child: SizedBox(
              width: 300,
              child: Row(
                children: [
                  Icon(
                    document.path == _open
                        ? Icons.radio_button_checked
                        : Icons.description_outlined,
                    size: 17,
                    semanticLabel: document.path == _open
                        ? StudioStrings.t('project.activeDocument')
                        : null,
                    color: document.path == _open
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          document.tabLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          document.path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                  if (document.externalConflict)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: Tooltip(
                        message: StudioStrings.t('project.changedOnDisk'),
                        child: Icon(
                          Icons.sync_problem_outlined,
                          size: 16,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    )
                  else if (document.isDirty.value)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: Tooltip(
                        message: StudioStrings.t('project.unsaved'),
                        child: Icon(
                          Icons.circle,
                          size: 8,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (_documents.length > 1) ...[
          const PopupMenuDivider(),
          PopupMenuItem<_DocumentMenuChoice>(
            value: (documentPath: null, closeOthers: true, closeAll: false),
            enabled: _open != null,
            child: Row(
              children: [
                const Icon(Icons.tab_unselected, size: 17),
                const SizedBox(width: 10),
                Text(StudioStrings.t('project.closeOtherTabs')),
              ],
            ),
          ),
        ],
        PopupMenuItem<_DocumentMenuChoice>(
          value: (documentPath: null, closeOthers: false, closeAll: true),
          child: Row(
            children: [
              const Icon(Icons.close, size: 17),
              const SizedBox(width: 10),
              Text(StudioStrings.t('project.closeAllTabs')),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildDocument(_OpenDocument document) {
    final atlas = document.atlas;
    if (atlas != null) return _atlasView(atlas);
    final open = document.path;
    final fullPath = p.join(widget.project.root, open);
    if (p.extension(open).toLowerCase() == '.zarvanasset') {
      return AssetViewerScreen(
        key: ValueKey('asset-viewer-$fullPath:${document.revision}'),
        initialPath: fullPath,
        embedded: true,
      );
    }
    // Only engine LevelDocument JSON (`entities` list) opens in the tile
    // editor. Game-specific sidecars under assets/levels/ (Mobarez wave
    // defs, etc.) fall through to the code editor instead of failing load.
    if (open.startsWith('assets/levels/') &&
        open.endsWith('.json') &&
        _looksLikeEngineLevel(fullPath)) {
      return LevelScreen(
        key: document.levelKey,
        levelPath: fullPath,
        projectRoot: widget.project.root,
        focusEntityIndex: document.focusEntityIndex,
        focusComponent: document.focusComponent,
        focusField: document.focusField,
        focusRequest: document.focusRequest,
        watchInterval: const Duration(seconds: 2),
        onOpenAtlas: _openAtlasDocument,
        onOpenAsset: _openDocument,
        onOpenLocation: (file, line, column) =>
            _openDocument(file, jumpLine: line, jumpCharacter: column),
        onFocusHome: widget.onFocusHome,
        onReturnToExplorer: _returnToProjectExplorer,
        onToggleProjectTree: _toggleLevelProjectTree,
        projectTreeShown: _showLevelProjectTree,
        embeddedHeader: _showLevelProjectTree && _open == open,
        showBrand: !_showLevelProjectTree && _open == open && document.isLevel,
        onDirtyChanged: (dirty) => _setDocumentDirty(open, dirty),
        onExternalConflictChanged: (conflict) {
          if (document.externalConflict != conflict) {
            setState(() => document.externalConflict = conflict);
          }
        },
        shouldSaveRecoveryOnDispose: () =>
            document.discardedRevision != document.revision,
        onPlayTestPhaseChanged: (phase) => document.playTestPhase.value = phase,
      );
    }
    final documentRevision = document.revision;
    if (kindOf(ProjectEntry(open, isDirectory: false)) == FileKind.graph) {
      return GraphCanvasScreen(
        key: ValueKey('$fullPath:$documentRevision'),
        graphPath: fullPath,
        projectRoot: widget.project.root,
        newType: document.newGraphType,
        focusNodeId: document.focusNodeId,
        focusRequest: document.focusRequest,
        externalConflict: document.externalConflict,
        canSave: (hasLocalEdits) =>
            _allowDocumentSave(open, hasLocalEdits: hasLocalEdits),
        shouldSaveRecoveryOnDispose: () =>
            document.discardedRevision != documentRevision,
        onDirtyChanged: (dirty) => _setDocumentDirty(open, dirty),
      );
    }
    if (kindOf(ProjectEntry(open, isDirectory: false)) == FileKind.image) {
      return ImageView(
        key: ValueKey('$fullPath:$documentRevision'),
        filePath: fullPath,
      );
    }
    if (File(fullPath).existsSync() && looksLikeAnimationClipFile(fullPath)) {
      return ClipEditorScreen(
        key: ValueKey('clip-$fullPath:$documentRevision'),
        filePath: fullPath,
        projectRoot: widget.project.root,
        externalConflict: document.externalConflict,
        canSave: (hasLocalEdits) =>
            _allowDocumentSave(open, hasLocalEdits: hasLocalEdits),
        shouldSaveRecoveryOnDispose: () =>
            document.discardedRevision != documentRevision,
        onDirtyChanged: (dirty) => _setDocumentDirty(open, dirty),
      );
    }
    if (File(fullPath).existsSync()) {
      return CodeEditorScreen(
        // The jump position is part of the key so picking a different match in
        // the same already-open file creates a fresh editor at that position,
        // rather than reusing state whose cursor was set only in initState.
        key: ValueKey(
          '$fullPath:${document.jumpLine}:${document.jumpCharacter}:$documentRevision',
        ),
        filePath: fullPath,
        projectRoot: widget.project.root,
        breakpoints: _breakpoints,
        onToggleDebugger: () => _toggleDebugger(fullPath),
        useLanguageServer: widget.useLanguageServer,
        flutterSdk: _toolPaths.flutterSdk,
        externalConflict: document.externalConflict,
        canSave: (hasLocalEdits) =>
            _allowDocumentSave(open, hasLocalEdits: hasLocalEdits),
        shouldSaveRecoveryOnDispose: () =>
            document.discardedRevision != documentRevision,
        initialLine: document.jumpLine,
        initialCharacter: document.jumpCharacter,
        navigationRequests: document.codeNavigation,
        workspaceTextWriter: document.codeBufferWriter,
        onRelatedFilesWritten: _syncOpenCodeEditors,
        canApplyRelatedFile: _canApplyRelatedCodeFile,
        onOpenLocation: (path, line, character) =>
            _openDocument(path, jumpLine: line, jumpCharacter: character),
        onDirtyChanged: (dirty) => _setDocumentDirty(open, dirty),
      );
    }
    return Center(child: Text(StudioStrings.t('project.fileGone')));
  }

  bool _looksLikeEngineLevel(String path) => _levelFiles.isLevel(path);

  IconData _iconFor(String name) {
    if (name.endsWith('.dart')) return Icons.code;
    if (name.endsWith('.json')) return Icons.data_object;
    if (name.endsWith('.png')) return Icons.image_outlined;
    if (name.toLowerCase().endsWith('.zarvanasset')) {
      return Icons.inventory_2_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }
}

Future<ProjectAudit> _scanProjectAudit(
  String root,
  Map<String, ComponentSchema> schemas,
  dynamic graphKinds,
) => Isolate.run(
  () => collectProjectAudit(
    StudioProject.open(root),
    schemas: schemas,
    graphKinds: graphKinds,
  ),
);

class _ExplorerResizeHandle extends StatelessWidget {
  final ValueChanged<double> onDelta;

  const _ExplorerResizeHandle({required this.onDelta});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 8,
    child: Semantics(
      label: StudioStrings.t('project.resizeExplorer'),
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (details) =>
              onDelta(StudioStrings.isRtl ? -details.delta.dx : details.delta.dx),
          child: Center(
            child: VerticalDivider(
              width: 1,
              thickness: 1,
              color: Theme.of(context).dividerColor,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The type filter above the file tree. "All" shows the tree; a type shows just the
/// files of that type.
class _FilterBar extends StatelessWidget {
  final FileKind selected;
  final ValueChanged<FileKind> onChanged;

  const _FilterBar({required this.selected, required this.onChanged});

  static const _labelKeys = {
    FileKind.all: 'project.filter.all',
    FileKind.code: 'project.filter.code',
    FileKind.level: 'project.filter.levels',
    FileKind.graph: 'project.filter.graphs',
    FileKind.image: 'project.filter.images',
    FileKind.data: 'project.filter.data',
    FileKind.other: 'project.filter.other',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 0, 10, 6),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: PopupMenuButton<FileKind>(
          key: const Key('project-filter-menu'),
          initialValue: selected,
          onSelected: onChanged,
          itemBuilder: (context) => [
            for (final entry in _labelKeys.entries)
              PopupMenuItem(
                key: Key('filter-${entry.key.name}'),
                value: entry.key,
                child: Text(StudioStrings.t(entry.value)),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.filter_list, size: 17),
                const SizedBox(width: 6),
                Text(StudioStrings.t(_labelKeys[selected]!)),
                const Icon(Icons.arrow_drop_down, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
