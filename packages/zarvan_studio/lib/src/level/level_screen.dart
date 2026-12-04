import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/zarvan_core_io.dart'
    show FileLock, LockInfo, lockOwner;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_ui/zarvan_ui.dart';

import '../diff/level_diff_view.dart';
import '../inspector/inspector_panel.dart';
import '../assets/asset_browser.dart';
import '../assets/asset_index.dart';
import '../assets/brush_panel.dart';
import '../assets/project_stores.dart';
import '../palette/entity_palette.dart';
import '../validation/validation_panel.dart';
import '../playtest/play_test.dart';
import '../project/studio_project.dart';
import '../project/studio_diagnostics.dart';
import '../preview/preview_view.dart';
import 'editor_shortcuts.dart';
import 'level_canvas.dart';
import 'level_saver.dart';
import 'level_editor.dart';
import 'scene_panel.dart';
import '../prefs/strings.dart';
import '../studio_component_scope.dart';

/// Edits one level file in memory. A toolbar picks the tool; gestures on the
/// canvas go to the [LevelEditor], which turns them into undoable commands. Saving
/// comes in phase 3.11.
class LevelScreen extends StatefulWidget {
  final String levelPath;

  /// The project this level belongs to. Autosave backups go under it; without it
  /// there is nowhere to back up to, so autosave is off.
  final String? projectRoot;

  /// How often a dirty level is backed up. Null turns autosave off.
  final Duration? autosaveInterval;

  /// Starts the game process on the level (the "Run game" button). Null uses the real
  /// launcher; tests pass one with a recording process starter.
  final PlayTest? playTest;

  /// How often to check whether someone else changed the level file. Null turns the check off (the
  /// default, so tests need no timers; the project screen turns it on). A clean editor then reloads
  /// silently; one with unsaved edits asks.
  final Duration? watchInterval;

  /// Reports this level's save state to its workspace document tab.
  final ValueChanged<bool>? onDirtyChanged;

  /// Reports external game launch state to its workspace tab, which remains visible
  /// while another document is selected.
  final ValueChanged<PlayTestPhase>? onPlayTestPhaseChanged;

  /// Selects an entity when a project diagnostic opens this level.
  final int? focusEntityIndex;

  /// Scrolls the inspector to the component reported by a level diagnostic.
  final String? focusComponent;
  final String? focusField;

  /// Opens a project source location selected from play-test output.
  final StudioDiagnosticLocationOpener? onOpenLocation;

  /// Opens an atlas or project asset selected from the level's Assets tab.
  final ValueChanged<AtlasInfo>? onOpenAtlas;
  final ValueChanged<String>? onOpenAsset;

  /// Brings the existing Studio Home window forward without closing this one.
  final VoidCallback? onFocusHome;

  /// Returns to the project landing page without closing the level document.
  final VoidCallback? onReturnToExplorer;

  /// Shows or hides the project file tree alongside the level workspace.
  final VoidCallback? onToggleProjectTree;
  final bool projectTreeShown;

  /// Increments for each focus request, including repeated requests for the same entity.
  final int focusRequest;

  /// Who is editing, for the advisory file lock (see [FileLock]). Null uses `user@host`.
  final String? lockedAs;

  const LevelScreen({
    super.key,
    required this.levelPath,
    this.projectRoot,
    this.autosaveInterval = const Duration(seconds: 30),
    this.playTest,
    this.lockedAs,
    this.watchInterval,
    this.onDirtyChanged,
    this.onPlayTestPhaseChanged,
    this.focusEntityIndex,
    this.focusComponent,
    this.focusField,
    this.onOpenLocation,
    this.onOpenAtlas,
    this.onOpenAsset,
    this.onFocusHome,
    this.onReturnToExplorer,
    this.onToggleProjectTree,
    this.projectTreeShown = false,
    this.focusRequest = 0,
  });

  @override
  State<LevelScreen> createState() => _LevelScreenState();
}

class _LevelScreenState extends State<LevelScreen> {
  static const _maxPlayTestOutputChars = 500000;
  static const _inspectorDrawerBreakpoint = 900.0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  LevelEditor? _editor;
  AssetIndex? _assets;
  String? _loadError;
  Timer? _autosave;
  bool _running = false;
  _DockTab _activeDock = _DockTab.console;
  double _dockHeight = 210;
  final TransformationController _canvasView = TransformationController();
  bool _panMode = false;
  final GlobalKey _canvasViewportKey = GlobalKey();
  double _paletteWidth = 0;
  double _inspectorWidth = 0;
  bool _paletteCollapsed = false;
  bool _inspectorCollapsed = false;
  static const double _minCanvasZoom = 0.25;
  static const double _maxCanvasZoom = 2.5;
  static const double _dockGap = 8;
  static const double _canvasToolsHeight = 40;
  String? _saveError;
  LevelDocument? _recoveryDocument;
  late final FileLock _lock = FileLock(widget.levelPath);
  late final String _me = widget.lockedAs ?? lockOwner();

  /// Set when someone else holds the level's lock: this editor is then view-only.
  LockInfo? _lockedBy;
  bool _holdsLock = false;

  Timer? _watch;

  /// Size and modification time of the file as this editor last read or wrote it.
  String? _diskStamp;

  /// True while the file changed on disk and the editor has unsaved edits (so it did not reload).
  bool _diskChanged = false;
  bool? _lastReportedDirty;
  StreamSubscription<PlayTestOutput>? _playTestOutputSubscription;
  String _playTestTranscript = '';
  int _playTestRunId = 0;
  PlayTestPhase _playTestPhase = PlayTestPhase.idle;

  List<StudioDiagnostic> get _playTestDiagnostics {
    final root = widget.projectRoot;
    if (root == null) return const [];
    return parseStudioDiagnostics(_playTestTranscript, projectRoot: root);
  }

  void _reportDirty(bool dirty) {
    if (widget.onDirtyChanged == null || _lastReportedDirty == dirty) return;
    _lastReportedDirty = dirty;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _lastReportedDirty == dirty) {
        widget.onDirtyChanged?.call(dirty);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _playTestOutputSubscription = _gameLauncher.output.listen((event) {
      if (event.runId < _playTestRunId) return;
      if (event.reset) {
        _playTestRunId = event.runId;
        _playTestTranscript = '';
      }
      if (event.runId == _playTestRunId) {
        if (event.phase != null) {
          _playTestPhase = event.phase!;
          if (event.phase == PlayTestPhase.starting) {
            _activeDock = _DockTab.console;
          }
          widget.onPlayTestPhaseChanged?.call(event.phase!);
        }
        _playTestTranscript += event.text;
        if (_playTestTranscript.length > _maxPlayTestOutputChars) {
          _playTestTranscript = _playTestTranscript.substring(
            _playTestTranscript.length - _maxPlayTestOutputChars,
          );
        }
      }
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onPlayTestPhaseChanged?.call(_playTestPhase);
    });
    try {
      _editor = _readEditor();
      _loadRecoveryDraft();
      final focusEntityIndex = widget.focusEntityIndex;
      if (focusEntityIndex != null) _editor!.selectIndex(focusEntityIndex);
      _diskStamp = _stampOf();
    } on Object catch (e) {
      _loadError = 'Could not open ${widget.levelPath}: $e';
    }
    if (_editor != null && widget.projectRoot != null) {
      final result = _lock.acquire(_me);
      _holdsLock = result.acquired;
      _lockedBy = result.acquired ? null : result.holder;
    }
    final interval = widget.autosaveInterval;
    if (interval != null && widget.projectRoot != null) {
      _autosave = Timer.periodic(interval, (_) => _backUpIfDirty());
    }
    final watch = widget.watchInterval;
    if (watch != null && _editor != null) {
      _watch = Timer.periodic(watch, (_) => _checkDisk());
    }
  }

  @override
  void didUpdateWidget(covariant LevelScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.focusEntityIndex;
    if (widget.focusRequest == oldWidget.focusRequest || index == null) return;
    final editor = _editor;
    if (editor == null) return;
    setState(() {
      if (widget.focusComponent != null) _inspectorCollapsed = false;
      editor.selectIndex(index);
    });
    if (widget.focusComponent != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            MediaQuery.sizeOf(context).width < _inspectorDrawerBreakpoint) {
          _scaffoldKey.currentState?.openEndDrawer();
        }
      });
    }
  }

  /// A new editor on the file as it is now, with the project help (known sprites, prefabs) attached.
  LevelEditor _readEditor() {
    final json =
        jsonDecode(File(widget.levelPath).readAsStringSync())
            as Map<String, dynamic>;
    return _editorFor(LevelDocument.fromJson(json));
  }

  LevelEditor _editorFor(
    LevelDocument document, {
    LevelDocument? savedDocument,
  }) {
    final editor = LevelEditor(document, savedDocument: savedDocument);
    final root = widget.projectRoot;
    if (root != null) {
      _assets = AssetIndex.scan(root);
      editor
        ..atlasRegions = _assets!.declaredRegions
        ..prefabLoader = PrefabStore(root).load;
    }
    return editor;
  }

  void _loadRecoveryDraft() {
    final root = widget.projectRoot;
    if (root == null || _editor == null) return;
    final path = LevelSaver.autosavePath(
      projectRoot: root,
      levelPath: widget.levelPath,
    );
    var backup = File(path);
    if (!backup.existsSync()) {
      final legacy = LevelSaver.legacyAutosavePathIfUnambiguous(
        projectRoot: root,
        levelPath: widget.levelPath,
      );
      if (legacy == null) {
        if (LevelSaver.hasAmbiguousLegacyAutosave(
          projectRoot: root,
          levelPath: widget.levelPath,
        )) {
          _saveError =
              'An older autosave shares its filename with another level. '
              'It was kept in .studio/autosave and was not restored automatically.';
        }
        return;
      }
      backup = File(legacy);
    }
    if (!backup.existsSync()) return;
    try {
      final json =
          jsonDecode(backup.readAsStringSync()) as Map<String, dynamic>;
      final draft = LevelDocument.fromJson(json);
      if (encodeLevelJson(draft.toJson()) ==
          encodeLevelJson(_editor!.document.toJson())) {
        backup.deleteSync();
        return;
      }
      _recoveryDocument = draft;
    } on Object catch (error) {
      _saveError = 'Could not read autosave recovery: $error';
    }
  }

  Future<void> _showRecoveryChanges() async {
    final draft = _recoveryDocument;
    final editor = _editor;
    if (draft == null || editor == null) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('recovery-diff-dialog'),
        title: const Text('Autosaved draft changes'),
        content: SizedBox(
          width: 520,
          height: 320,
          child: LevelDiffView(diff: diffLevels(editor.document, draft)),
        ),
        actions: [
          context.zarvanUi.button(
            variant: ZarvanActionVariant.quiet,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _restoreRecoveryDraft() {
    final draft = _recoveryDocument;
    final current = _editor;
    if (draft == null || current == null || _diskChanged) return;
    final selectedName = current.selected?.name;
    final restored = _editorFor(draft, savedDocument: current.document);
    if (selectedName != null) {
      for (final entity in restored.document.entities) {
        if (entity.name == selectedName) restored.selected = entity;
      }
    }
    setState(() {
      _editor = restored;
      _recoveryDocument = null;
    });
  }

  void _discardRecoveryDraft() {
    final root = widget.projectRoot;
    if (root != null) {
      try {
        LevelSaver.clearAutosave(
          projectRoot: root,
          levelPath: widget.levelPath,
        );
      } on Object catch (error) {
        setState(() => _saveError = 'Could not discard recovery draft: $error');
        return;
      }
    }
    setState(() {
      _recoveryDocument = null;
      _saveError = null;
    });
  }

  String? _stampOf() {
    try {
      final stat = File(widget.levelPath).statSync();
      return '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
    } on Object {
      return null;
    }
  }

  /// Notices another person's (or tool's) save. A clean editor reloads; one with unsaved edits shows a
  /// banner and lets the designer choose, since either side's work would be lost silently otherwise.
  void _checkDisk() {
    final editor = _editor;
    if (editor == null || !mounted) return;
    final stamp = _stampOf();
    if (stamp == null || stamp == _diskStamp) return;
    if (editor.isDirty) {
      if (!_diskChanged) setState(() => _diskChanged = true);
      return;
    }
    _reloadFromDisk(announce: true);
  }

  /// Replaces the open document with the file's current content, keeping the selected entity by name.
  /// A half-written file (parse error) leaves everything as it was and is retried on the next check.
  void _reloadFromDisk({bool announce = false}) {
    final selectedName = _editor?.selected?.name;
    final LevelEditor fresh;
    try {
      fresh = _readEditor();
    } on Object {
      return;
    }
    if (selectedName != null) {
      for (final e in fresh.document.entities) {
        if (e.name == selectedName) fresh.selected = e;
      }
    }
    setState(() {
      _editor = fresh;
      _diskStamp = _stampOf();
      _diskChanged = false;
    });
    if (announce) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          key: const Key('level-reloaded'),
          content: Text(StudioStrings.t('level.reloaded')),
        ),
      );
    }
  }

  @override
  void dispose() {
    _autosave?.cancel();
    _watch?.cancel();
    _playTestOutputSubscription?.cancel();
    _gameLauncher.stop();
    if (_holdsLock) _lock.release(_me);
    _canvasView.dispose();
    super.dispose();
  }

  double get _canvasZoom => _canvasView.value.getMaxScaleOnAxis();

  Future<void> _showAddPanel({bool brushes = false}) async {
    final editor = _editor;
    if (editor == null) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => DefaultTabController(
        length: 2,
        initialIndex: brushes ? 1 : 0,
        child: AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
          contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          title: Row(
            children: [
              const Expanded(child: Text('Add to level')),
              context.zarvanUi.iconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(dialogContext).pop(),
                icon: Icons.close,
              ),
            ],
          ),
          content: SizedBox(
            width: 360,
            height: 480,
            child: Column(
              children: [
                const TabBar(
                  tabs: [
                    Tab(text: 'Objects'),
                    Tab(text: 'Brushes'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      EntityPalette(
                        editor: editor,
                        onChanged: () {
                          setState(() {});
                          Navigator.of(dialogContext).pop();
                        },
                      ),
                      if (widget.projectRoot case final root?)
                        BrushPanel(
                          editor: editor,
                          projectRoot: root,
                          onChanged: () {
                            setState(() {});
                            Navigator.of(dialogContext).pop();
                          },
                        )
                      else
                        const Center(
                          child: Text('Open a project to use brushes.'),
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
  }

  Widget _palettePane(double width) {
    final title = StudioStrings.t('level.palette');
    if (_paletteCollapsed) {
      return _collapsedPane(
        width: width,
        title: title,
        keyName: 'palette-expand',
        onExpand: () => setState(() => _paletteCollapsed = false),
      );
    }
    return SizedBox(
      key: const Key('palette-pane'),
      width: width,
      child: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final tabs = DefaultTabController.of(context);
                        return context.zarvanUi.segmented<int>(
                          options: const [
                            ZarvanOption<int>(
                              value: 0,
                              label: 'Scene',
                              icon: Icons.layers_outlined,
                            ),
                            ZarvanOption<int>(
                              value: 1,
                              label: 'Assets',
                              icon: Icons.image_outlined,
                            ),
                          ],
                          value: tabs.index,
                          onChanged: (index) {
                            if (index != null) tabs.animateTo(index);
                          },
                        );
                      },
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('palette-collapse'),
                    child: context.zarvanUi.iconButton(
                      tooltip: StudioStrings.t('level.collapsePanel'),
                      onPressed: () => setState(() => _paletteCollapsed = true),
                      icon: Icons.keyboard_double_arrow_left,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  Column(
                    children: [
                      Expanded(
                        flex: 6,
                        child: ScenePanel(
                          editor: _editor!,
                          levelName: p.basename(widget.levelPath),
                          onChanged: () => setState(() {}),
                          onAddEntity: () => _showAddPanel(),
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        flex: 4,
                        child: _assets == null
                            ? const Center(child: Text('No assets loaded.'))
                            : _AssetTray(
                                index: _assets!,
                                projectRoot: widget.projectRoot!,
                                onOpenAtlas: (atlas) =>
                                    widget.onOpenAtlas?.call(atlas),
                                onOpenFile: (path) =>
                                    widget.onOpenAsset?.call(path),
                              ),
                      ),
                    ],
                  ),
                  if (_assets case final assets?)
                    AssetBrowserPanel(
                      index: assets,
                      onClose: () {},
                      onOpenAtlas: (atlas) => widget.onOpenAtlas?.call(atlas),
                      onOpenFile: (path) => widget.onOpenAsset?.call(path),
                    )
                  else
                    const Center(
                      child: Text('Open a project to browse assets.'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _workspaceFrame({required Widget child}) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(7);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border.all(color: theme.dividerColor),
        borderRadius: radius,
      ),
      child: ClipRRect(borderRadius: radius, child: child),
    );
  }

  Widget _inspectorDrawer(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width * .88)
        .clamp(0.0, 520.0)
        .toDouble();
    return Drawer(
      key: const Key('inspector-drawer'),
      width: width,
      child: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.only(left: 14, right: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        StudioStrings.t('level.inspector'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    KeyedSubtree(
                      key: const Key('inspector-close-drawer'),
                      child: context.zarvanUi.iconButton(
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                        onPressed: () =>
                            _scaffoldKey.currentState?.closeEndDrawer(),
                        icon: Icons.close,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: InspectorPanel(
                editor: _editor!,
                onChanged: () => setState(() {}),
                projectRoot: widget.projectRoot,
                assets: _assets,
                focusComponent: widget.focusComponent,
                focusField: widget.focusField,
                focusRequest: widget.focusRequest,
                width: width,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inspectorPane(double width) {
    final title = StudioStrings.t('level.inspector');
    if (_inspectorCollapsed) {
      return _collapsedPane(
        width: width,
        title: title,
        keyName: 'inspector-expand',
        onExpand: () => setState(() => _inspectorCollapsed = false),
      );
    }
    return SizedBox(
      key: const Key('inspector-pane'),
      width: width,
      child: Column(
        children: [
          _paneHeader(
            title: title,
            keyName: 'inspector-collapse',
            onCollapse: () => setState(() => _inspectorCollapsed = true),
          ),
          Expanded(
            child: InspectorPanel(
              editor: _editor!,
              onChanged: () => setState(() {}),
              projectRoot: widget.projectRoot,
              assets: _assets,
              focusComponent: widget.focusComponent,
              focusField: widget.focusField,
              focusRequest: widget.focusRequest,
              width: width,
            ),
          ),
        ],
      ),
    );
  }

  Widget _paneHeader({
    required String title,
    required String keyName,
    required VoidCallback onCollapse,
  }) => Container(
    height: 40,
    padding: const EdgeInsets.only(left: 12, right: 4),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
        KeyedSubtree(
          key: Key(keyName),
          child: context.zarvanUi.iconButton(
            tooltip: StudioStrings.t('level.collapsePanel'),
            onPressed: onCollapse,
            icon: Icons.keyboard_double_arrow_left,
          ),
        ),
      ],
    ),
  );

  Widget _collapsedPane({
    required double width,
    required String title,
    required String keyName,
    required VoidCallback onExpand,
  }) => SizedBox(
    key: Key(keyName.startsWith('palette') ? 'palette-pane' : 'inspector-pane'),
    width: width,
    child: Column(
      children: [
        KeyedSubtree(
          key: Key(keyName),
          child: context.zarvanUi.iconButton(
            tooltip: StudioStrings.t('level.expandPanel'),
            onPressed: onExpand,
            icon: Icons.keyboard_double_arrow_right,
          ),
        ),
        const SizedBox(height: 8),
        RotatedBox(
          quarterTurns: 3,
          child: Text(title, style: Theme.of(context).textTheme.labelMedium),
        ),
      ],
    ),
  );

  Widget _resizeHandle({
    required String keyName,
    required ValueChanged<double> onDelta,
  }) => MouseRegion(
    cursor: SystemMouseCursors.resizeColumn,
    child: GestureDetector(
      key: Key(keyName),
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (details) => onDelta(details.delta.dx),
      child: SizedBox(
        width: 8,
        child: Center(
          child: Container(
            width: 1,
            height: double.infinity,
            color: Theme.of(context).dividerColor,
          ),
        ),
      ),
    ),
  );

  void _zoomCanvas(double factor) {
    final editor = _editor;
    final viewport =
        _canvasViewportKey.currentContext?.findRenderObject() as RenderBox?;
    final minimumZoom = editor != null && viewport?.hasSize == true
        ? _minimumCanvasZoom(editor, viewport!.size)
        : _minCanvasZoom;
    final target = (_canvasZoom * factor).clamp(minimumZoom, _maxCanvasZoom);
    final applied = target / _canvasZoom;
    final old = _canvasView.value;
    final center = viewport?.hasSize == true
        ? Offset(viewport!.size.width / 2, viewport.size.height / 2)
        : Offset.zero;
    final next = old.clone()..scaleByDouble(applied, applied, applied, 1);
    next[12] = center.dx - (center.dx - old[12]) * applied;
    next[13] = center.dy - (center.dy - old[13]) * applied;
    setState(() => _canvasView.value = next);
  }

  void _fitCanvas() {
    final editor = _editor;
    final viewport =
        _canvasViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (editor == null || viewport == null || !viewport.hasSize) return;
    final viewportSize = viewport.size;
    final canvas = _canvasSize(editor);
    final minimumZoom = _minimumCanvasZoom(editor, viewportSize);
    final scale =
        (viewportSize.width / canvas.width < viewportSize.height / canvas.height
                ? viewportSize.width / canvas.width
                : viewportSize.height / canvas.height)
            .clamp(minimumZoom, 1.0);
    final offsetX = (viewportSize.width - canvas.width * scale) / 2;
    final offsetY = (viewportSize.height - canvas.height * scale) / 2;
    final transform = Matrix4.identity()..scaleByDouble(scale, scale, scale, 1);
    transform[12] = offsetX;
    transform[13] = offsetY;
    setState(() => _canvasView.value = transform);
  }

  late final PlayTest _gameLauncher = widget.playTest ?? PlayTest();

  double _minimumCanvasZoom(LevelEditor editor, Size viewportSize) {
    if (viewportSize.width <= 0 || viewportSize.height <= 0) {
      return _minCanvasZoom;
    }
    final canvas = _canvasSize(editor);
    final fitScale =
        viewportSize.width / canvas.width < viewportSize.height / canvas.height
        ? viewportSize.width / canvas.width
        : viewportSize.height / canvas.height;
    return fitScale < _minCanvasZoom ? fitScale : _minCanvasZoom;
  }

  /// Asks Flutter which devices exist (not at startup: it can take seconds), then lets the designer pick
  /// the one the game runs on.
  Future<void> _chooseDevice() async {
    final devices = await _gameLauncher.listDevices();
    if (!mounted) return;
    final picked = await showDialog<PlayTestDevice>(
      context: context,
      builder: (context) => SimpleDialog(
        key: const Key('device-dialog'),
        title: Text(StudioStrings.t('level.device')),
        children: [
          if (devices.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No devices found.'),
            ),
          for (final d in devices)
            SimpleDialogOption(
              key: Key('device-${d.id}'),
              onPressed: () => Navigator.of(context).pop(d),
              child: Text('${d.name} (${d.id})'),
            ),
        ],
      ),
    );
    if (picked != null) setState(() => _gameLauncher.device = picked.id);
  }

  /// Starts the game on the level as it is now, edits included. Needs the level to
  /// belong to a project, since the snapshot is written into it.
  void _playTest() {
    if (_editor == null) {
      return;
    }
    setState(() {
      _running = true;
      _activeDock = _DockTab.preview;
    });
  }

  /// Runs the project's own game on the level as it is now, in a separate process (a
  /// crash there cannot take the studio down). Needs the level to belong to a project: the
  /// snapshot is written into it.
  Future<void> _runGame() async {
    final editor = _editor;
    final root = widget.projectRoot;
    if (editor == null || root == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final process = await _gameLauncher.launch(
        StudioProject.open(root),
        editor.document,
      );
      if (!mounted ||
          !_gameLauncher.owns(process) ||
          _gameLauncher.phase != PlayTestPhase.running) {
        return;
      }
      setState(() {});
      messenger.showSnackBar(
        SnackBar(
          key: const Key('run-game-started'),
          content: Text(StudioStrings.t('level.gameStarted')),
        ),
      );
    } on Object catch (e) {
      if (!mounted || _gameLauncher.phase != PlayTestPhase.failed) return;
      messenger.showSnackBar(
        SnackBar(
          key: const Key('run-game-failed'),
          content: Text(StudioStrings.t('level.startFailed', {'error': e})),
        ),
      );
    }
  }

  Future<void> _showPlayTestOutput() => showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Play-test output'),
      content: SizedBox(
        width: 720,
        height: 440,
        child: SingleChildScrollView(
          child: SelectableText(_playTestTranscript),
        ),
      ),
      actions: [
        context.zarvanUi.button(
          variant: ZarvanActionVariant.quiet,
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  /// Takes the lock from whoever has it, for when their editor crashed or they walked away.
  void _takeOver() {
    _lock.release(_me, force: true);
    final result = _lock.acquire(_me);
    setState(() {
      _holdsLock = result.acquired;
      _lockedBy = result.acquired ? null : result.holder;
    });
  }

  /// Compares the open level with the file on disk and shows what saving would change.
  Future<void> _showChanges() async {
    final editor = _editor;
    if (editor == null) return;
    LevelDocument saved;
    try {
      saved = LevelDocument.fromJson(
        (jsonDecode(File(widget.levelPath).readAsStringSync()) as Map)
            .cast<String, dynamic>(),
      );
    } on Object {
      saved = LevelDocument(entities: []);
    }
    if (!mounted) return;
    await showLevelChanges(context, before: saved, after: editor.document);
  }

  /// Writes the level file. A failure stays on screen rather than being lost, and
  /// the level stays dirty so nothing is marked saved that was not.
  void _save() {
    final editor = _editor;
    if (editor == null || _lockedBy != null || _diskChanged) return;
    try {
      LevelSaver.save(widget.levelPath, editor.document);
      final root = widget.projectRoot;
      if (root != null) {
        try {
          LevelSaver.clearAutosave(
            projectRoot: root,
            levelPath: widget.levelPath,
          );
        } on Object {
          // A stale backup is detected and removed when it matches the saved file.
        }
      }
      editor.markSaved();
      _diskStamp = _stampOf();
      _diskChanged = false;
      setState(() {
        _saveError = null;
        _recoveryDocument = null;
      });
    } on FileSystemException catch (e) {
      setState(() => _saveError = 'Could not save: ${e.message}');
    }
  }

  void _backUpIfDirty() {
    final editor = _editor;
    final root = widget.projectRoot;
    if (editor == null ||
        root == null ||
        _lockedBy != null ||
        !editor.isDirty) {
      return;
    }
    try {
      LevelSaver.autosave(
        projectRoot: root,
        levelPath: widget.levelPath,
        document: editor.document,
      );
    } on FileSystemException {
      // A missed backup is not worth interrupting the designer. The next tick
      // retries, and the explicit save reports its own failures.
    }
  }

  /// Runs an editor action and rebuilds, so the canvas and status bar show it.
  void _edit(void Function(LevelEditor editor) action) {
    setState(() => action(_editor!));
  }

  @override
  Widget build(BuildContext context) {
    final editor = _editor;
    _reportDirty(editor?.isDirty ?? false);
    if (editor == null) {
      return Scaffold(
        appBar: AppBar(title: Text(StudioStrings.t('level.title'))),
        body: Center(child: Text(_loadError!, key: const Key('level-error'))),
      );
    }

    final title = p.basenameWithoutExtension(widget.levelPath);
    final levelSegments = p
        .split(p.withoutExtension(widget.levelPath))
        .where((segment) => segment.isNotEmpty && segment != '.')
        .toList();
    var levelsIndex = -1;
    for (var index = 0; index < levelSegments.length; index++) {
      if (levelSegments[index].toLowerCase() == 'levels') levelsIndex = index;
    }
    final levelFolders =
        levelsIndex >= 0 && levelsIndex + 1 < levelSegments.length - 1
        ? levelSegments.sublist(levelsIndex + 1, levelSegments.length - 1)
        : const <String>[];
    final breadcrumbs = <ZarvanBreadcrumbItem>[
      ZarvanBreadcrumbItem(
        label: p.basename(widget.projectRoot ?? 'Project'),
        onPressed: widget.onReturnToExplorer,
      ),
      const ZarvanBreadcrumbItem(label: 'Levels'),
      for (final folder in levelFolders) ZarvanBreadcrumbItem(label: folder),
      ZarvanBreadcrumbItem(label: title),
    ];
    return StudioComponentScope(
      child: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          key: _scaffoldKey,
          endDrawer:
              MediaQuery.sizeOf(context).width < _inspectorDrawerBreakpoint
              ? _inspectorDrawer(context)
              : null,
          appBar: AppBar(
            title: Row(
              children: [
                if (widget.onFocusHome case final onFocusHome?) ...[
                  KeyedSubtree(
                    key: const Key('level-focus-home'),
                    child: studioUiComponents(context).iconButton(
                      tooltip: 'Show Home window (project stays open)',
                      onPressed: onFocusHome,
                      icon: Icons.arrow_back,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Icon(
                  Icons.folder_outlined,
                  size: 19,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: context.zarvanUi.breadcrumbs(breadcrumbs),
                  ),
                ),
                if (editor.isDirty)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      '•',
                      key: const Key('dirty-marker'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              if (widget.onToggleProjectTree case final onToggleProjectTree?)
                KeyedSubtree(
                  key: const Key('level-project-tree-toggle'),
                  child: studioUiComponents(context).iconButton(
                    tooltip: widget.projectTreeShown
                        ? 'Hide project files'
                        : 'Show project files',
                    onPressed: onToggleProjectTree,
                    icon: Icons.folder_open_outlined,
                    selected: widget.projectTreeShown,
                  ),
                ),
              if (MediaQuery.sizeOf(context).width < _inspectorDrawerBreakpoint)
                KeyedSubtree(
                  key: const Key('inspector-open-drawer'),
                  child: studioUiComponents(context).iconButton(
                    tooltip: StudioStrings.t('level.inspector'),
                    onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
                    icon: Icons.tune,
                  ),
                ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: _LevelActionBar(
                editor: editor,
                projectRoot: widget.projectRoot,
                gamePhase: _playTestPhase,
                device: _gameLauncher.device,
                locked: _lockedBy != null,
                diskChanged: _diskChanged,
                playTest: _playTest,
                runGame: _runGame,
                playTestDiagnostics: _playTestDiagnostics,
                playTestTranscript: _playTestTranscript,
                onOpenLocation: widget.onOpenLocation,
                showPlayTestOutput: _showPlayTestOutput,
                stopGame: () => setState(_gameLauncher.stop),
                chooseDevice: _chooseDevice,
                showChanges: _showChanges,
                save: _save,
                edit: _edit,
                panMode: _panMode,
                zoom: _canvasZoom,
                togglePan: () => setState(() => _panMode = !_panMode),
                zoomOut: () => _zoomCanvas(1 / 1.25),
                zoomIn: () => _zoomCanvas(1.25),
                fitCanvas: _fitCanvas,
              ),
            ),
          ),
          body: Column(
            children: [
              if (_diskChanged)
                MaterialBanner(
                  key: const Key('level-changed-on-disk'),
                  content: Text(StudioStrings.t('level.changedOnDisk')),
                  actions: [
                    KeyedSubtree(
                      key: const Key('disk-reload'),
                      child: context.zarvanUi.button(
                        variant: ZarvanActionVariant.secondary,
                        onPressed: _reloadFromDisk,
                        child: Text(StudioStrings.t('level.reloadMine')),
                      ),
                    ),
                    KeyedSubtree(
                      key: const Key('disk-keep'),
                      child: context.zarvanUi.button(
                        variant: ZarvanActionVariant.quiet,
                        onPressed: () => setState(() {
                          _diskStamp = _stampOf();
                          _diskChanged = false;
                        }),
                        child: Text(StudioStrings.t('level.keepMine')),
                      ),
                    ),
                  ],
                ),
              if (_recoveryDocument != null)
                MaterialBanner(
                  key: const Key('level-recovery-available'),
                  content: const Text(
                    'An autosaved draft differs from this level on disk.',
                  ),
                  actions: [
                    KeyedSubtree(
                      key: const Key('recovery-compare'),
                      child: context.zarvanUi.button(
                        variant: ZarvanActionVariant.quiet,
                        onPressed: _showRecoveryChanges,
                        child: const Text('Compare'),
                      ),
                    ),
                    KeyedSubtree(
                      key: const Key('recovery-discard'),
                      child: context.zarvanUi.button(
                        variant: ZarvanActionVariant.quiet,
                        onPressed: _discardRecoveryDraft,
                        child: const Text('Discard draft'),
                      ),
                    ),
                    KeyedSubtree(
                      key: const Key('recovery-restore'),
                      child: context.zarvanUi.button(
                        variant: ZarvanActionVariant.secondary,
                        onPressed: _diskChanged ? null : _restoreRecoveryDraft,
                        child: const Text('Restore draft'),
                      ),
                    ),
                  ],
                ),
              if (_lockedBy != null)
                MaterialBanner(
                  key: const Key('level-locked'),
                  content: Text(
                    '${_lockedBy!.owner} is editing this level (since ${_lockedBy!.acquiredAt.toLocal().toString().substring(0, 16)}). '
                    'Saving is off so you do not overwrite their work.',
                  ),
                  actions: [
                    KeyedSubtree(
                      key: const Key('lock-take-over'),
                      child: context.zarvanUi.button(
                        variant: ZarvanActionVariant.secondary,
                        onPressed: _takeOver,
                        child: Text(StudioStrings.t('level.takeOver')),
                      ),
                    ),
                  ],
                ),
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          const gutterWidth = 8.0;
                          const minimumCanvasWidth = 220.0;
                          final inspectorInDrawer =
                              MediaQuery.sizeOf(context).width <
                              _inspectorDrawerBreakpoint;
                          double paneWidth(
                            double desired,
                            double minimum,
                            double maximum,
                          ) => maximum <= minimum
                              ? maximum
                              : desired.clamp(minimum, maximum).toDouble();
                          final inspectorWidth = inspectorInDrawer
                              ? 0.0
                              : _inspectorCollapsed
                              ? 44.0
                              : paneWidth(
                                  _inspectorWidth > 0
                                      ? _inspectorWidth
                                      : constraints.maxWidth * .2,
                                  240,
                                  constraints.maxWidth -
                                      (_paletteCollapsed ? 44 : 240) -
                                      minimumCanvasWidth -
                                      2 * gutterWidth,
                                );
                          final paletteWidth = _paletteCollapsed
                              ? 44.0
                              : paneWidth(
                                  _paletteWidth > 0
                                      ? _paletteWidth
                                      : constraints.maxWidth * .22,
                                  240,
                                  constraints.maxWidth -
                                      inspectorWidth -
                                      minimumCanvasWidth -
                                      2 * gutterWidth,
                                );
                          final canvasViewportSize = Size(
                            constraints.maxWidth -
                                paletteWidth -
                                inspectorWidth -
                                2 * gutterWidth,
                            (constraints.maxHeight -
                                    _dockHeight -
                                    _dockGap -
                                    _canvasToolsHeight -
                                    1)
                                .clamp(0.0, constraints.maxHeight)
                                .toDouble(),
                          );
                          final minimumCanvasZoom = _minimumCanvasZoom(
                            editor,
                            canvasViewportSize,
                          );
                          return Row(
                            children: [
                              _workspaceFrame(
                                child: _palettePane(paletteWidth),
                              ),
                              _resizeHandle(
                                keyName: 'palette-resize-handle',
                                onDelta: (delta) {
                                  final max =
                                      constraints.maxWidth -
                                      inspectorWidth -
                                      minimumCanvasWidth -
                                      2 * gutterWidth;
                                  setState(() {
                                    _paletteWidth = paneWidth(
                                      paletteWidth + delta,
                                      240,
                                      max,
                                    );
                                  });
                                },
                              ),
                              Expanded(
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: _workspaceFrame(
                                        child: Column(
                                          children: [
                                            SizedBox(
                                              height: _canvasToolsHeight,
                                              child: _Toolbar(
                                                tool: editor.tool,
                                                hasBrush:
                                                    editor.activeBrush != null,
                                                onChanged: (tool) =>
                                                    _edit((e) => e.tool = tool),
                                                onAddBrush: () => _showAddPanel(
                                                  brushes: true,
                                                ),
                                              ),
                                            ),
                                            const Divider(height: 1),
                                            Expanded(
                                              child: ClipRect(
                                                key: _canvasViewportKey,
                                                child: Stack(
                                                  children: [
                                                    InteractiveViewer(
                                                      key: const Key(
                                                        'level-canvas-viewer',
                                                      ),
                                                      transformationController:
                                                          _canvasView,
                                                      alignment:
                                                          Alignment.topLeft,
                                                      panEnabled: _panMode,
                                                      scaleEnabled: _panMode,
                                                      constrained: false,
                                                      boundaryMargin:
                                                          const EdgeInsets.all(
                                                            2000,
                                                          ),
                                                      minScale:
                                                          minimumCanvasZoom,
                                                      maxScale: _maxCanvasZoom,
                                                      child: SizedBox.fromSize(
                                                        size: _canvasSize(
                                                          editor,
                                                        ),
                                                        child: IgnorePointer(
                                                          ignoring: _panMode,
                                                          child: Semantics(
                                                            label: _panMode
                                                                ? 'Level canvas: drag to pan, pinch or use zoom controls to change scale'
                                                                : 'Level canvas: tap or drag to use the selected tool; enable Pan to move the view',
                                                            child: GestureDetector(
                                                              key: const Key(
                                                                'level-canvas',
                                                              ),
                                                              behavior:
                                                                  HitTestBehavior
                                                                      .opaque,
                                                              onTapUp:
                                                                  (
                                                                    details,
                                                                  ) => _edit(
                                                                    (
                                                                      e,
                                                                    ) => e.tap(
                                                                      details
                                                                          .localPosition,
                                                                    ),
                                                                  ),
                                                              onPanStart:
                                                                  (
                                                                    details,
                                                                  ) => _edit(
                                                                    (
                                                                      e,
                                                                    ) => e.dragStart(
                                                                      details
                                                                          .localPosition,
                                                                    ),
                                                                  ),
                                                              onPanUpdate:
                                                                  (
                                                                    details,
                                                                  ) => _edit(
                                                                    (
                                                                      e,
                                                                    ) => e.dragUpdate(
                                                                      details
                                                                          .localPosition,
                                                                    ),
                                                                  ),
                                                              onPanEnd: (_) =>
                                                                  _edit(
                                                                    (
                                                                      e,
                                                                    ) => e.dragEnd(
                                                                      _lastPoint(
                                                                        e,
                                                                      ),
                                                                    ),
                                                                  ),
                                                              child: CustomPaint(
                                                                size:
                                                                    _canvasSize(
                                                                      editor,
                                                                    ),
                                                                painter:
                                                                    LevelCanvasPainter(
                                                                      editor:
                                                                          editor,
                                                                    ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: _dockGap),
                                    _EditorDock(
                                      editor: editor,
                                      tab: _activeDock,
                                      running: _running,
                                      height: _dockHeight,
                                      onResize: (delta) {
                                        final screenHeight = MediaQuery.sizeOf(
                                          context,
                                        ).height;
                                        final maximum = (screenHeight * .42)
                                            .clamp(190.0, 360.0)
                                            .toDouble();
                                        setState(() {
                                          _dockHeight = (_dockHeight - delta)
                                              .clamp(126.0, maximum)
                                              .toDouble();
                                        });
                                      },
                                      projectRoot: widget.projectRoot,
                                      transcript: _playTestTranscript,
                                      saveError: _saveError,
                                      statusText: _statusText(editor),
                                      onStartPreview: _playTest,
                                      onTogglePreview: (running) =>
                                          setState(() {
                                            _running = running;
                                            if (running) {
                                              _activeDock = _DockTab.preview;
                                            }
                                          }),
                                      onTabChanged: (tab) => setState(() {
                                        _activeDock = tab;
                                        if (tab == _DockTab.preview) {
                                          _running = true;
                                        }
                                      }),
                                      onValidationChanged: () =>
                                          setState(() {}),
                                    ),
                                  ],
                                ),
                              ),
                              if (!inspectorInDrawer) ...[
                                _resizeHandle(
                                  keyName: 'inspector-resize-handle',
                                  onDelta: (delta) {
                                    final max =
                                        constraints.maxWidth -
                                        paletteWidth -
                                        minimumCanvasWidth -
                                        2 * gutterWidth;
                                    setState(() {
                                      _inspectorWidth = paneWidth(
                                        inspectorWidth - delta,
                                        240,
                                        max,
                                      );
                                    });
                                  },
                                ),
                                _workspaceFrame(
                                  child: _inspectorPane(inspectorWidth),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Runs an editor shortcut. Letter keys are ignored while a text field has
  /// focus, so typing a value in the inspector never switches tools.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final editor = _editor;
    if (editor == null || event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_textFieldHasFocus()) return KeyEventResult.ignored;

    final keyboard = HardwareKeyboard.instance;
    final shortcut = shortcutFor(
      event.logicalKey,
      command: keyboard.isMetaPressed || keyboard.isControlPressed,
      shift: keyboard.isShiftPressed,
    );
    if (shortcut == null) return KeyEventResult.ignored;

    switch (shortcut.action) {
      case EditorAction.undo:
        _edit((e) => e.undo());
      case EditorAction.redo:
        _edit((e) => e.redo());
      case EditorAction.save:
        _save();
      case EditorAction.deleteSelected:
        _edit((e) => e.deleteSelected());
      case EditorAction.toggleGrid:
        _edit((e) => e.gridVisible = !e.gridVisible);
      case EditorAction.tool:
        _edit((e) => e.tool = shortcut.tool!);
    }
    return KeyEventResult.handled;
  }

  bool _textFieldHasFocus() =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  /// The last point the drag reached, for committing a move or stroke on release.
  /// Pan end carries no position, so the editor's own preview point is used.
  Offset _lastPoint(LevelEditor editor) => editor.lastDragPoint ?? Offset.zero;

  String _statusText(LevelEditor editor) {
    final selected = editor.selected;
    final selection = selected == null
        ? null
        : 'Selected: ${selected.name ?? 'entity ${editor.document.entities.indexOf(selected) + 1}'}';
    final hint = switch (editor.tool) {
      EditorTool.select => 'Select · click an entity to inspect it.',
      EditorTool.move =>
        'Move · drag an entity; Snap controls its landing position.',
      EditorTool.paintTile =>
        'Paint · click or drag tiles; each stroke is one undo step.',
      EditorTool.eraseTile => 'Erase · click or drag tiles to clear them.',
      EditorTool.fill => 'Fill · click a connected tile region to fill it.',
      EditorTool.placeEntity =>
        'Place · click the canvas to add the selected palette entity.',
      EditorTool.stamp =>
        editor.activeBrush == null
            ? 'Choose a tile pattern or prefab in the palette first.'
            : 'Stamp · click the canvas to place ${editor.activeBrush!.name}.',
    };
    return selection == null ? hint : '$hint  $selection';
  }

  /// Canvas extent in world units: at least the tile map, and always large
  /// enough to reach every entity, so a designer can place or drag one outside
  /// the map. A margin keeps markers at the edge reachable.
  Size _canvasSize(LevelEditor editor) {
    final geometry = editor.geometry;
    final map = geometry.tileMap;
    var width = map == null ? 320.0 : map.cols * map.tileWidth;
    var height = map == null ? 240.0 : map.rows * map.tileHeight;
    for (final at in geometry.entityPositions.values) {
      if (at.dx > width) width = at.dx;
      if (at.dy > height) height = at.dy;
    }
    return Size(width + 64, height + 64);
  }
}

class _AssetTray extends StatefulWidget {
  const _AssetTray({
    required this.index,
    required this.projectRoot,
    required this.onOpenAtlas,
    required this.onOpenFile,
  });

  final AssetIndex index;
  final String projectRoot;
  final ValueChanged<AtlasInfo> onOpenAtlas;
  final ValueChanged<String> onOpenFile;

  @override
  State<_AssetTray> createState() => _AssetTrayState();
}

class _AssetTrayState extends State<_AssetTray> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allAssets = <({String path, String label, AtlasInfo? atlas})>[
      for (final atlas in widget.index.atlases)
        (path: atlas.image, label: atlas.id, atlas: atlas),
      for (final image in widget.index.images)
        (path: image, label: p.basename(image), atlas: null),
    ];
    final query = _query.toLowerCase();
    final assets = allAssets
        .where(
          (asset) =>
              query.isEmpty ||
              asset.label.toLowerCase().contains(query) ||
              asset.path.toLowerCase().contains(query),
        )
        .toList();
    final tabs = DefaultTabController.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 34,
          child: Padding(
            padding: const EdgeInsets.only(left: 12, right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Assets',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                Text(
                  '${assets.length}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                context.zarvanUi.iconButton(
                  tooltip: 'Browse all project assets',
                  onPressed: () => tabs.animateTo(1),
                  icon: Icons.open_in_full,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: context.zarvanUi.textField(
                  key: const Key('asset-tray-search'),
                  controller: _search,
                  hintText: 'Search assets…',
                  prefixIcon: Icons.search,
                  onChanged: (value) => setState(() => _query = value.trim()),
                ),
              ),
              if (_query.isNotEmpty)
                context.zarvanUi.iconButton(
                  tooltip: 'Clear search',
                  onPressed: () => setState(() {
                    _search.clear();
                    _query = '';
                  }),
                  icon: Icons.close,
                ),
            ],
          ),
        ),
        Expanded(
          child: assets.isEmpty
              ? Center(
                  child: Text(
                    allAssets.isEmpty
                        ? 'No image assets'
                        : 'No matching assets',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = (constraints.maxWidth / 82)
                        .floor()
                        .clamp(2, 4)
                        .toInt();
                    return GridView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                      itemCount: assets.length > 12 ? 12 : assets.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 6,
                        mainAxisSpacing: 6,
                        childAspectRatio: .86,
                      ),
                      itemBuilder: (context, itemIndex) {
                        final asset = assets[itemIndex];
                        return Tooltip(
                          message: asset.path,
                          child: InkWell(
                            key: Key('asset-tray-${asset.path}'),
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => asset.atlas == null
                                ? widget.onOpenFile(asset.path)
                                : widget.onOpenAtlas(asset.atlas!),
                            child: Column(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: SizedBox.expand(
                                      child: Image.file(
                                        File(
                                          p.join(
                                            widget.projectRoot,
                                            asset.path,
                                          ),
                                        ),
                                        fit: BoxFit.contain,
                                        errorBuilder: (context, error, stack) =>
                                            ColoredBox(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                              child: const Center(
                                                child: Icon(
                                                  Icons.image_outlined,
                                                ),
                                              ),
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  asset.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

enum _DockTab { console, events, preview }

class _EditorDock extends StatelessWidget {
  const _EditorDock({
    required this.editor,
    required this.tab,
    required this.running,
    required this.height,
    required this.onResize,
    required this.projectRoot,
    required this.transcript,
    required this.saveError,
    required this.statusText,
    required this.onStartPreview,
    required this.onTogglePreview,
    required this.onTabChanged,
    required this.onValidationChanged,
  });

  final LevelEditor editor;
  final _DockTab tab;
  final bool running;
  final double height;
  final ValueChanged<double> onResize;
  final String? projectRoot;
  final String transcript;
  final String? saveError;
  final String statusText;
  final VoidCallback onStartPreview;
  final ValueChanged<bool> onTogglePreview;
  final ValueChanged<_DockTab> onTabChanged;
  final VoidCallback onValidationChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(7);
    return Container(
      key: const Key('level-editor-dock'),
      height: height,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: radius,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Column(
          children: [
            MouseRegion(
              cursor: SystemMouseCursors.resizeRow,
              child: GestureDetector(
                key: const Key('level-editor-dock-resize-handle'),
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (details) => onResize(details.delta.dy),
                child: SizedBox(
                  height: 5,
                  child: Center(
                    child: Container(
                      width: 34,
                      height: 2,
                      decoration: BoxDecoration(
                        color: colors.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 34,
              child: Row(
                children: [
                  for (final item in _DockTab.values)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: KeyedSubtree(
                        key: Key('dock-tab-${item.name}'),
                        child: context.zarvanUi.button(
                          variant: tab == item
                              ? ZarvanActionVariant.primary
                              : ZarvanActionVariant.quiet,
                          size: ZarvanActionSize.compact,
                          onPressed: () => onTabChanged(item),
                          icon: switch (item) {
                            _DockTab.console => Icons.terminal,
                            _DockTab.events => Icons.bolt_outlined,
                            _DockTab.preview => Icons.desktop_windows_outlined,
                          },
                          child: Text(switch (item) {
                            _DockTab.console => 'Console',
                            _DockTab.events => 'Events',
                            _DockTab.preview => 'Preview',
                          }),
                        ),
                      ),
                    ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      saveError ?? statusText,
                      key: const Key('selection-status'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: saveError == null
                            ? colors.onSurfaceVariant
                            : colors.error,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  if (running || tab == _DockTab.preview)
                    KeyedSubtree(
                      key: const Key('dock-preview-toggle'),
                      child: context.zarvanUi.iconButton(
                        tooltip: running ? 'Pause preview' : 'Resume preview',
                        onPressed: () => onTogglePreview(!running),
                        icon: running
                            ? Icons.pause_circle_outline
                            : Icons.play_circle_outline,
                      ),
                    ),
                  const SizedBox(width: 10),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: tab == _DockTab.preview
                  ? PreviewView(
                      document: editor.document,
                      running: running,
                      projectRoot: projectRoot,
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final previewWidth = (constraints.maxWidth * .28)
                            .clamp(190.0, 300.0)
                            .toDouble();
                        return Row(
                          children: [
                            Expanded(
                              child: tab == _DockTab.console
                                  ? _consoleView(context)
                                  : _eventsView(context),
                            ),
                            const VerticalDivider(width: 1),
                            SizedBox(
                              width: previewWidth,
                              child: _previewTile(context),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _consoleView(BuildContext context) => Column(
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 76),
        child: SingleChildScrollView(
          child: ValidationPanel(editor: editor, onSelect: onValidationChanged),
        ),
      ),
      const Divider(height: 1),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
          child: SingleChildScrollView(
            reverse: true,
            child: SelectableText(
              transcript.isEmpty
                  ? 'Ready. Select an object or run a preview.'
                  : transcript,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _previewTile(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      PreviewView(
        document: editor.document,
        running: running,
        autofocus: false,
        projectRoot: projectRoot,
      ),
      if (!running)
        ColoredBox(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .72),
          child: Center(
            child: KeyedSubtree(
              key: const Key('dock-run-preview'),
              child: context.zarvanUi.button(
                variant: ZarvanActionVariant.primary,
                icon: Icons.play_arrow,
                onPressed: onStartPreview,
                child: const Text('Run preview'),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _eventsView(BuildContext context) {
    final entries = <({int index, String entity, String id, String payload})>[
      for (var i = 0; i < editor.document.entities.length; i++)
        if (editor.document.entities[i].components['triggerZone']
            case final trigger?)
          (
            index: i,
            entity: editor.document.entities[i].name ?? 'Entity ${i + 1}',
            id: trigger['triggerId']?.toString() ?? 'Unnamed trigger',
            payload: trigger['data'] is Map
                ? jsonEncode(trigger['data'])
                : 'No payload',
          ),
    ];
    return Column(
      children: [
        ListTile(
          dense: true,
          leading: const Icon(Icons.bolt_outlined, size: 18),
          title: const Text('Configured trigger events'),
          subtitle: Text('${entries.length} trigger zones'),
        ),
        const Divider(height: 1),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Text(
                    'Add a triggerZone component to route a level event.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return ListTile(
                      dense: true,
                      selected: identical(
                        editor.selected,
                        editor.document.entities[entry.index],
                      ),
                      leading: const Icon(Icons.bolt_outlined, size: 17),
                      title: Text(
                        entry.id,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${entry.entity} · ${entry.payload}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () {
                        editor.selectIndex(entry.index);
                        onValidationChanged();
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// Compact tool picker with the full labels available as tooltips.
class _Toolbar extends StatelessWidget {
  final EditorTool tool;
  final bool hasBrush;
  final ValueChanged<EditorTool> onChanged;
  final VoidCallback onAddBrush;

  const _Toolbar({
    required this.tool,
    required this.hasBrush,
    required this.onChanged,
    required this.onAddBrush,
  });

  static const _labels = {
    EditorTool.select: ('Select', Icons.near_me_outlined),
    EditorTool.move: ('Move', Icons.open_with),
    EditorTool.paintTile: ('Paint', Icons.brush_outlined),
    EditorTool.eraseTile: ('Erase', Icons.auto_fix_off_outlined),
    EditorTool.fill: ('Fill', Icons.format_color_fill),
    EditorTool.placeEntity: ('Place', Icons.add_location_alt_outlined),
    EditorTool.stamp: ('Stamp', Icons.layers_outlined),
  };
  static const _shortcuts = {
    EditorTool.select: 'V',
    EditorTool.move: 'M',
    EditorTool.paintTile: 'B',
    EditorTool.eraseTile: 'E',
    EditorTool.fill: 'F',
    EditorTool.placeEntity: 'P',
  };

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const Key('level-tools'),
      height: 40,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: KeyedSubtree(
                key: const Key('tool-bar'),
                child: context.zarvanUi.segmented<EditorTool>(
                  options: [
                    for (final entry in _labels.entries)
                      ZarvanOption(
                        value: entry.key,
                        label: '',
                        icon: entry.value.$2,
                        tooltip: _shortcuts[entry.key] == null
                            ? entry.value.$1
                            : '${entry.value.$1} (${_shortcuts[entry.key]})',
                        enabled: entry.key != EditorTool.stamp || hasBrush,
                      ),
                  ],
                  value: tool,
                  onChanged: (next) {
                    if (next != null) onChanged(next);
                  },
                ),
              ),
            ),
          ),
          KeyedSubtree(
            key: const Key('brushes-open'),
            child: context.zarvanUi.iconButton(
              tooltip: 'Open tile and prefab brushes',
              onPressed: onAddBrush,
              icon: Icons.layers_outlined,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

/// An app-bar button that shows whether a view setting is on.
class _ToggleIcon extends StatelessWidget {
  final String keyName;
  final String tooltip;
  final IconData icon;
  final bool on;
  final VoidCallback onPressed;

  const _ToggleIcon({
    required this.keyName,
    required this.tooltip,
    required this.icon,
    required this.on,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: Key(keyName),
    child: context.zarvanUi.iconButton(
      icon: icon,
      tooltip: tooltip,
      onPressed: onPressed,
      selected: on,
    ),
  );
}

class _LevelActionBar extends StatelessWidget {
  final LevelEditor editor;
  final String? projectRoot;
  final PlayTestPhase gamePhase;
  final String device;
  final bool locked;
  final bool diskChanged;
  final VoidCallback playTest;
  final VoidCallback runGame;
  final List<StudioDiagnostic> playTestDiagnostics;
  final String playTestTranscript;
  final StudioDiagnosticLocationOpener? onOpenLocation;
  final VoidCallback showPlayTestOutput;
  final VoidCallback stopGame;
  final VoidCallback chooseDevice;
  final VoidCallback showChanges;
  final VoidCallback save;
  final void Function(void Function(LevelEditor)) edit;
  final bool panMode;
  final double zoom;
  final VoidCallback togglePan;
  final VoidCallback zoomOut;
  final VoidCallback zoomIn;
  final VoidCallback fitCanvas;

  const _LevelActionBar({
    required this.editor,
    required this.projectRoot,
    required this.gamePhase,
    required this.device,
    required this.locked,
    required this.diskChanged,
    required this.playTest,
    required this.runGame,
    required this.playTestDiagnostics,
    required this.playTestTranscript,
    required this.onOpenLocation,
    required this.showPlayTestOutput,
    required this.stopGame,
    required this.chooseDevice,
    required this.showChanges,
    required this.save,
    required this.edit,
    required this.panMode,
    required this.zoom,
    required this.togglePan,
    required this.zoomOut,
    required this.zoomIn,
    required this.fitCanvas,
  });

  @override
  Widget build(BuildContext context) {
    final starting = gamePhase == PlayTestPhase.starting;
    final stopping = gamePhase == PlayTestPhase.stopping;
    final active = starting || gamePhase == PlayTestPhase.running || stopping;
    final gameLabel = switch (gamePhase) {
      PlayTestPhase.starting => 'Starting…',
      PlayTestPhase.running => 'Stop game',
      PlayTestPhase.stopping => 'Stopping…',
      PlayTestPhase.failed => 'Retry game',
      _ => 'Run game',
    };
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            const SizedBox(width: 8),
            context.zarvanUi.badge(
              label: locked
                  ? 'Read only'
                  : diskChanged
                  ? 'Changed on disk'
                  : editor.isDirty
                  ? 'Unsaved'
                  : 'Saved',
              tone: locked || diskChanged
                  ? ZarvanStatusTone.warning
                  : editor.isDirty
                  ? ZarvanStatusTone.warning
                  : ZarvanStatusTone.success,
              icon: locked || diskChanged
                  ? Icons.info_outline
                  : editor.isDirty
                  ? Icons.edit_outlined
                  : Icons.check_circle_outline,
            ),
            const SizedBox(width: 8),
            _actionIcon(
              context,
              keyName: 'undo',
              icon: Icons.undo,
              tooltip:
                  'Undo${editor.history.undoLabel == null ? '' : ' ${editor.history.undoLabel}'}',
              onPressed: editor.history.canUndo
                  ? () => edit((e) => e.undo())
                  : null,
            ),
            _actionIcon(
              context,
              keyName: 'redo',
              icon: Icons.redo,
              tooltip:
                  'Redo${editor.history.redoLabel == null ? '' : ' ${editor.history.redoLabel}'}',
              onPressed: editor.history.canRedo
                  ? () => edit((e) => e.redo())
                  : null,
            ),
            const SizedBox(width: 4),
            const VerticalDivider(width: 18, indent: 8, endIndent: 8),
            const Spacer(),
            if (projectRoot != null) ...[
              _actionButton(
                context,
                keyName: starting
                    ? 'cancel-game-launch'
                    : active
                    ? 'stop-game'
                    : 'run-game',
                variant: active
                    ? ZarvanActionVariant.destructive
                    : ZarvanActionVariant.primary,
                icon: starting || stopping
                    ? null
                    : active
                    ? Icons.stop
                    : Icons.rocket_launch_outlined,
                onPressed: stopping
                    ? null
                    : active
                    ? stopGame
                    : runGame,
                label: gameLabel,
                leading: starting || stopping
                    ? const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
              ),
            ],
            const Spacer(),
            _actionIcon(
              context,
              keyName: 'playtest',
              icon: Icons.play_arrow,
              tooltip: 'Run preview',
              onPressed: playTest,
            ),
            _CanvasNavigationControls(
              panMode: panMode,
              zoom: zoom,
              onTogglePan: togglePan,
              onZoomOut: zoomOut,
              onZoomIn: zoomIn,
              onFit: fitCanvas,
            ),
            const VerticalDivider(width: 18, indent: 8, endIndent: 8),
            _ToggleIcon(
              keyName: 'toggle-grid',
              tooltip: StudioStrings.t('level.showGrid'),
              icon: Icons.grid_on,
              on: editor.gridVisible,
              onPressed: () => edit((e) => e.gridVisible = !e.gridVisible),
            ),
            PopupMenuButton<double>(
              key: const Key('grid-size'),
              tooltip: 'Grid size',
              initialValue: editor.gridSize,
              onSelected: (size) => edit((e) => e.gridSize = size),
              itemBuilder: (context) => [
                for (final size in [8.0, 16.0, 24.0, 32.0, 64.0])
                  PopupMenuItem(
                    value: size,
                    child: Row(
                      children: [
                        SizedBox(width: 44, child: Text('${size.toInt()} px')),
                        if (editor.gridSize == size)
                          const Icon(Icons.check, size: 16),
                      ],
                    ),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Grid', style: Theme.of(context).textTheme.labelSmall),
                    const SizedBox(width: 5),
                    Text(
                      '${editor.gridSize.toInt()} px',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const Icon(Icons.arrow_drop_down, size: 17),
                  ],
                ),
              ),
            ),
            _actionIcon(
              context,
              keyName: 'save',
              icon: Icons.save_outlined,
              tooltip: StudioStrings.t('level.save'),
              onPressed: editor.isDirty && !locked && !diskChanged
                  ? save
                  : null,
            ),
            PopupMenuButton<String>(
              tooltip: 'More level actions',
              onSelected: (action) {
                switch (action) {
                  case 'output':
                    showPlayTestOutput();
                  case 'diagnostics':
                    showStudioDiagnostics(
                      context,
                      playTestDiagnostics,
                      title: 'play-test diagnostic(s)',
                      onOpenLocation: onOpenLocation,
                    );
                  case 'device':
                    chooseDevice();
                  case 'changes':
                    showChanges();
                  case 'snap':
                    edit((e) => e.snapToGrid = !e.snapToGrid);
                  case 'tiles':
                    edit((e) => e.showTiles = !e.showTiles);
                  case 'entities':
                    edit((e) {
                      e.showEntities = !e.showEntities;
                      if (!e.showEntities) e.selected = null;
                    });
                  case 'delete':
                    edit((e) => e.deleteSelected());
                }
              },
              itemBuilder: (context) => [
                if (projectRoot != null)
                  PopupMenuItem(
                    value: 'output',
                    enabled: playTestTranscript.isNotEmpty,
                    child: const Text('Play-test output'),
                  ),
                if (projectRoot != null)
                  PopupMenuItem(
                    value: 'diagnostics',
                    enabled: playTestDiagnostics.isNotEmpty,
                    child: Text('Diagnostics (${playTestDiagnostics.length})'),
                  ),
                if (projectRoot != null)
                  PopupMenuItem(
                    value: 'device',
                    child: Text('Device: $device'),
                  ),
                PopupMenuItem(
                  value: 'changes',
                  enabled: editor.isDirty,
                  child: const Text('Show changes'),
                ),
                PopupMenuItem(
                  value: 'snap',
                  child: Text(
                    editor.snapToGrid ? 'Disable snap' : 'Enable snap',
                  ),
                ),
                PopupMenuItem(
                  value: 'tiles',
                  child: Text(editor.showTiles ? 'Hide tiles' : 'Show tiles'),
                ),
                PopupMenuItem(
                  value: 'entities',
                  child: Text(
                    editor.showEntities ? 'Hide entities' : 'Show entities',
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  enabled: editor.selected != null,
                  child: const Text('Delete selected'),
                ),
              ],
              icon: const Icon(Icons.more_horiz),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }

  Widget _actionButton(
    BuildContext context, {
    required String keyName,
    required ZarvanActionVariant variant,
    required VoidCallback? onPressed,
    required String label,
    IconData? icon,
    Widget? leading,
  }) => KeyedSubtree(
    key: Key(keyName),
    child: context.zarvanUi.button(
      variant: variant,
      size: ZarvanActionSize.compact,
      icon: icon,
      onPressed: onPressed,
      child: leading == null
          ? Text(label)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [leading, const SizedBox(width: 8), Text(label)],
            ),
    ),
  );

  Widget _actionIcon(
    BuildContext context, {
    required String keyName,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) => KeyedSubtree(
    key: Key(keyName),
    child: context.zarvanUi.iconButton(
      icon: icon,
      tooltip: tooltip,
      onPressed: onPressed,
    ),
  );
}

class _CanvasNavigationControls extends StatelessWidget {
  final bool panMode;
  final double zoom;
  final VoidCallback onTogglePan;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final VoidCallback onFit;

  const _CanvasNavigationControls({
    required this.panMode,
    required this.zoom,
    required this.onTogglePan,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onFit,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyedSubtree(
          key: const Key('level-pan-mode'),
          child: context.zarvanUi.iconButton(
            tooltip: StudioStrings.t('level.canvasPan'),
            icon: panMode ? Icons.pan_tool : Icons.pan_tool_outlined,
            onPressed: onTogglePan,
            selected: panMode,
          ),
        ),
        KeyedSubtree(
          key: const Key('level-zoom-out'),
          child: context.zarvanUi.iconButton(
            tooltip: StudioStrings.t('level.zoomOut'),
            icon: Icons.remove,
            onPressed: onZoomOut,
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            '${(zoom * 100).round()}%',
            key: const Key('level-zoom-value'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ),
        KeyedSubtree(
          key: const Key('level-zoom-in'),
          child: context.zarvanUi.iconButton(
            tooltip: StudioStrings.t('level.zoomIn'),
            icon: Icons.add,
            onPressed: onZoomIn,
          ),
        ),
        KeyedSubtree(
          key: const Key('level-zoom-fit'),
          child: context.zarvanUi.iconButton(
            tooltip: StudioStrings.t('level.fitCanvas'),
            icon: Icons.fit_screen_outlined,
            onPressed: onFit,
          ),
        ),
      ],
    ),
  );
}
