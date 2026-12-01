import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/zarvan_core_io.dart'
    show FileLock, LockInfo, lockOwner;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../diff/level_diff_view.dart';
import '../inspector/inspector_panel.dart';
import '../assets/asset_index.dart';
import '../assets/brush_panel.dart';
import '../assets/project_stores.dart';
import '../palette/entity_palette.dart';
import '../validation/validation_panel.dart';
import '../playtest/play_test.dart';
import '../project/studio_project.dart';
import '../preview/preview_view.dart';
import 'editor_shortcuts.dart';
import 'level_canvas.dart';
import 'level_saver.dart';
import 'level_editor.dart';
import '../prefs/strings.dart';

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
  });

  @override
  State<LevelScreen> createState() => _LevelScreenState();
}

class _LevelScreenState extends State<LevelScreen> {
  LevelEditor? _editor;
  AssetIndex? _assets;
  String? _loadError;
  Timer? _autosave;
  bool _previewing = false;
  bool _running = false;
  final TransformationController _canvasView = TransformationController();
  bool _panMode = false;
  final GlobalKey _canvasViewportKey = GlobalKey();
  double _paletteWidth = 200;
  double _inspectorWidth = 300;
  bool _paletteCollapsed = false;
  bool _inspectorCollapsed = false;
  static const double _minCanvasZoom = 0.25;
  static const double _maxCanvasZoom = 2.5;
  String? _saveError;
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

  @override
  void initState() {
    super.initState();
    try {
      _editor = _readEditor();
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

  /// A new editor on the file as it is now, with the project help (known sprites, prefabs) attached.
  LevelEditor _readEditor() {
    final json =
        jsonDecode(File(widget.levelPath).readAsStringSync())
            as Map<String, dynamic>;
    final editor = LevelEditor(LevelDocument.fromJson(json));
    final root = widget.projectRoot;
    if (root != null) {
      _assets = AssetIndex.scan(root);
      editor
        ..atlasRegions = _assets!.declaredRegions
        ..prefabLoader = PrefabStore(root).load;
    }
    return editor;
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
    _gameLauncher.stop();
    if (_holdsLock) _lock.release(_me);
    _canvasView.dispose();
    super.dispose();
  }

  double get _canvasZoom => _canvasView.value.getMaxScaleOnAxis();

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
      child: Column(
        children: [
          _paneHeader(
            title: title,
            keyName: 'palette-collapse',
            onCollapse: () => setState(() => _paletteCollapsed = true),
          ),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  flex: 7,
                  child: EntityPalette(
                    editor: _editor!,
                    onChanged: () => setState(() {}),
                  ),
                ),
                if (widget.projectRoot != null)
                  Expanded(
                    flex: 3,
                    child: BrushPanel(
                      editor: _editor!,
                      projectRoot: widget.projectRoot!,
                      onChanged: () => setState(() {}),
                    ),
                  ),
              ],
            ),
          ),
        ],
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
        IconButton(
          key: Key(keyName),
          tooltip: StudioStrings.t('level.collapsePanel'),
          visualDensity: VisualDensity.compact,
          onPressed: onCollapse,
          icon: const Icon(Icons.keyboard_double_arrow_left),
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
        IconButton(
          key: Key(keyName),
          tooltip: StudioStrings.t('level.expandPanel'),
          onPressed: onExpand,
          icon: const Icon(Icons.keyboard_double_arrow_right),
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
    final target = (_canvasZoom * factor).clamp(_minCanvasZoom, _maxCanvasZoom);
    final applied = target / _canvasZoom;
    setState(
      () =>
          _canvasView.value = _canvasView.value.clone()
            ..scaleByDouble(applied, applied, applied, 1),
    );
  }

  void _fitCanvas() {
    final editor = _editor;
    final viewport =
        _canvasViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (editor == null || viewport == null || !viewport.hasSize) return;
    final viewportSize = viewport.size;
    final canvas = _canvasSize(editor);
    final scale =
        (viewportSize.width / canvas.width < viewportSize.height / canvas.height
                ? viewportSize.width / canvas.width
                : viewportSize.height / canvas.height)
            .clamp(_minCanvasZoom, 1.0);
    setState(
      () =>
          _canvasView.value = Matrix4.identity()
            ..scaleByDouble(scale, scale, scale, 1),
    );
  }

  late final PlayTest _gameLauncher = widget.playTest ?? PlayTest();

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
      _previewing = true;
      _running = true;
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
      if (mounted) setState(() {});
      // The game can also end by itself (a crash, the player closing it): the button follows.
      process.exitCode.then((_) {
        if (mounted) setState(() {});
      });
      messenger.showSnackBar(
        SnackBar(
          key: const Key('run-game-started'),
          content: Text(StudioStrings.t('level.gameStarted')),
        ),
      );
    } on Object catch (e) {
      messenger.showSnackBar(
        SnackBar(
          key: const Key('run-game-failed'),
          content: Text(StudioStrings.t('level.startFailed', {'error': e})),
        ),
      );
    }
  }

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
    if (editor == null || _lockedBy != null) return;
    try {
      LevelSaver.save(widget.levelPath, editor.document);
      editor.markSaved();
      _diskStamp = _stampOf();
      _diskChanged = false;
      setState(() => _saveError = null);
    } on FileSystemException catch (e) {
      setState(() => _saveError = 'Could not save: ${e.message}');
    }
  }

  void _backUpIfDirty() {
    final editor = _editor;
    final root = widget.projectRoot;
    if (editor == null || root == null || !editor.isDirty) return;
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
    if (editor == null) {
      return Scaffold(
        appBar: AppBar(title: Text(StudioStrings.t('level.title'))),
        body: Center(child: Text(_loadError!, key: const Key('level-error'))),
      );
    }

    final title = widget.levelPath.split(Platform.pathSeparator).last;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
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
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(72),
            child: _LevelActionBar(
              editor: editor,
              projectRoot: widget.projectRoot,
              gameRunning: _gameLauncher.isRunning,
              device: _gameLauncher.device,
              locked: _lockedBy != null,
              playTest: _playTest,
              runGame: _runGame,
              stopGame: () => setState(_gameLauncher.stop),
              chooseDevice: _chooseDevice,
              showChanges: _showChanges,
              save: _save,
              edit: _edit,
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
                  TextButton(
                    key: const Key('disk-reload'),
                    onPressed: _reloadFromDisk,
                    child: Text(StudioStrings.t('level.reloadMine')),
                  ),
                  TextButton(
                    key: const Key('disk-keep'),
                    onPressed: () => setState(() {
                      _diskStamp = _stampOf();
                      _diskChanged = false;
                    }),
                    child: Text(StudioStrings.t('level.keepMine')),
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
                  TextButton(
                    key: const Key('lock-take-over'),
                    onPressed: _takeOver,
                    child: Text(StudioStrings.t('level.takeOver')),
                  ),
                ],
              ),
            _ModeSwitch(
              previewing: _previewing,
              onChanged: (previewing) => setState(() {
                _previewing = previewing;
                _running = previewing;
              }),
            ),
            Expanded(
              child: _previewing
                  ? PreviewView(
                      document: editor.document,
                      running: _running,
                      projectRoot: widget.projectRoot,
                    )
                  : Column(
                      children: [
                        _Toolbar(
                          tool: editor.tool,
                          onChanged: (tool) => _edit((e) => e.tool = tool),
                        ),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              const gutterWidth = 8.0;
                              const minimumCanvasWidth = 220.0;
                              double paneWidth(
                                double desired,
                                double minimum,
                                double maximum,
                              ) => maximum <= minimum
                                  ? maximum
                                  : desired.clamp(minimum, maximum).toDouble();
                              final inspectorWidth = _inspectorCollapsed
                                  ? 44.0
                                  : paneWidth(
                                      _inspectorWidth,
                                      200,
                                      constraints.maxWidth -
                                          (_paletteCollapsed ? 44 : 160) -
                                          minimumCanvasWidth -
                                          2 * gutterWidth,
                                    );
                              final paletteWidth = _paletteCollapsed
                                  ? 44.0
                                  : paneWidth(
                                      _paletteWidth,
                                      160,
                                      constraints.maxWidth -
                                          inspectorWidth -
                                          minimumCanvasWidth -
                                          2 * gutterWidth,
                                    );
                              return Row(
                                children: [
                                  _palettePane(paletteWidth),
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
                                          _paletteWidth + delta,
                                          160,
                                          max,
                                        );
                                      });
                                    },
                                  ),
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
                                            alignment: Alignment.topLeft,
                                            panEnabled: _panMode,
                                            scaleEnabled: _panMode,
                                            constrained: false,
                                            boundaryMargin:
                                                const EdgeInsets.all(2000),
                                            minScale: _minCanvasZoom,
                                            maxScale: _maxCanvasZoom,
                                            child: SizedBox.fromSize(
                                              size: _canvasSize(editor),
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
                                                        HitTestBehavior.opaque,
                                                    onTapUp: (details) => _edit(
                                                      (e) => e.tap(
                                                        details.localPosition,
                                                      ),
                                                    ),
                                                    onPanStart: (details) =>
                                                        _edit(
                                                          (e) => e.dragStart(
                                                            details
                                                                .localPosition,
                                                          ),
                                                        ),
                                                    onPanUpdate: (details) =>
                                                        _edit(
                                                          (e) => e.dragUpdate(
                                                            details
                                                                .localPosition,
                                                          ),
                                                        ),
                                                    onPanEnd: (_) => _edit(
                                                      (e) => e.dragEnd(
                                                        _lastPoint(e),
                                                      ),
                                                    ),
                                                    child: CustomPaint(
                                                      size: _canvasSize(editor),
                                                      painter:
                                                          LevelCanvasPainter(
                                                            editor: editor,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            bottom: 8,
                                            right: 8,
                                            child: _CanvasNavigationControls(
                                              panMode: _panMode,
                                              zoom: _canvasZoom,
                                              onTogglePan: () => setState(
                                                () => _panMode = !_panMode,
                                              ),
                                              onZoomOut: () =>
                                                  _zoomCanvas(1 / 1.25),
                                              onZoomIn: () => _zoomCanvas(1.25),
                                              onFit: _fitCanvas,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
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
                                          _inspectorWidth - delta,
                                          200,
                                          max,
                                        );
                                      });
                                    },
                                  ),
                                  _inspectorPane(inspectorWidth),
                                ],
                              );
                            },
                          ),
                        ),
                        ValidationPanel(
                          editor: editor,
                          onSelect: () => setState(() {}),
                        ),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text(
                            _saveError ?? _statusText(editor),
                            key: const Key('selection-status'),
                            style: _saveError == null
                                ? null
                                : TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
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
    if (selected == null) return 'Tap an entity to select it.';
    final index = editor.document.entities.indexOf(selected);
    return 'Selected: ${selected.name ?? 'entity ${index + 1}'}';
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

/// The tool picker: one button per [EditorTool], with the active one selected.
class _Toolbar extends StatelessWidget {
  final EditorTool tool;
  final ValueChanged<EditorTool> onChanged;

  const _Toolbar({required this.tool, required this.onChanged});

  static const _labels = {
    EditorTool.select: ('Select', Icons.near_me_outlined),
    EditorTool.move: ('Move', Icons.open_with),
    EditorTool.paintTile: ('Paint', Icons.brush_outlined),
    EditorTool.eraseTile: ('Erase', Icons.auto_fix_off_outlined),
    EditorTool.fill: ('Fill', Icons.format_color_fill),
    EditorTool.placeEntity: ('Place', Icons.add_location_alt_outlined),
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(8),
      child: SegmentedButton<EditorTool>(
        key: const Key('tool-bar'),
        segments: [
          for (final entry in _labels.entries)
            ButtonSegment(
              value: entry.key,
              label: Text(entry.value.$1),
              icon: Icon(entry.value.$2),
            ),
        ],
        selected: {tool},
        onSelectionChanged: (set) => onChanged(set.first),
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
  Widget build(BuildContext context) {
    return IconButton(
      key: Key(keyName),
      tooltip: tooltip,
      isSelected: on,
      onPressed: onPressed,
      icon: Icon(icon),
      selectedIcon: Icon(icon, color: Theme.of(context).colorScheme.primary),
    );
  }
}

/// Switches the level screen between editing and the running preview.
class _ModeSwitch extends StatelessWidget {
  final bool previewing;
  final ValueChanged<bool> onChanged;

  const _ModeSwitch({required this.previewing, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: SegmentedButton<bool>(
        key: const Key('mode-switch'),
        segments: [
          ButtonSegment(
            value: false,
            label: Text(StudioStrings.t('level.modeEdit')),
            icon: Icon(Icons.edit_outlined),
          ),
          ButtonSegment(
            value: true,
            label: Text(StudioStrings.t('level.modePreview')),
            icon: Icon(Icons.play_circle_outline),
          ),
        ],
        selected: {previewing},
        onSelectionChanged: (set) => onChanged(set.first),
      ),
    );
  }
}

class _LevelActionBar extends StatelessWidget {
  final LevelEditor editor;
  final String? projectRoot;
  final bool gameRunning;
  final String device;
  final bool locked;
  final VoidCallback playTest;
  final VoidCallback runGame;
  final VoidCallback stopGame;
  final VoidCallback chooseDevice;
  final VoidCallback showChanges;
  final VoidCallback save;
  final void Function(void Function(LevelEditor)) edit;

  const _LevelActionBar({
    required this.editor,
    required this.projectRoot,
    required this.gameRunning,
    required this.device,
    required this.locked,
    required this.playTest,
    required this.runGame,
    required this.stopGame,
    required this.chooseDevice,
    required this.showChanges,
    required this.save,
    required this.edit,
  });

  @override
  Widget build(BuildContext context) {
    final actions = <Widget>[
      _ActionItem(
        label: 'Preview',
        child: IconButton(
          key: const Key('playtest'),
          tooltip: StudioStrings.t('level.runPreview'),
          onPressed: playTest,
          icon: const Icon(Icons.play_arrow),
        ),
      ),
      if (projectRoot != null)
        _ActionItem(
          label: gameRunning ? 'Stop game' : 'Run game',
          child: IconButton(
            key: Key(gameRunning ? 'stop-game' : 'run-game'),
            tooltip: StudioStrings.t(
              gameRunning ? 'level.stopGame' : 'level.runGame',
            ),
            onPressed: gameRunning ? stopGame : runGame,
            icon: Icon(
              gameRunning
                  ? Icons.stop_circle_outlined
                  : Icons.rocket_launch_outlined,
            ),
          ),
        ),
      if (projectRoot != null)
        _ActionItem(
          label: device,
          child: IconButton(
            key: const Key('game-device'),
            tooltip: '${StudioStrings.t('level.device')}: $device',
            icon: const Icon(Icons.devices_outlined),
            onPressed: chooseDevice,
          ),
        ),
      _ActionItem(
        label: 'Changes',
        child: IconButton(
          key: const Key('show-changes'),
          tooltip: StudioStrings.t('level.changes'),
          onPressed: editor.isDirty ? showChanges : null,
          icon: const Icon(Icons.difference_outlined),
        ),
      ),
      _ActionItem(
        label: 'Save',
        child: IconButton(
          key: const Key('save'),
          tooltip: StudioStrings.t('level.save'),
          onPressed: editor.isDirty && !locked ? save : null,
          icon: const Icon(Icons.save_outlined),
        ),
      ),
      _ActionItem(
        label: 'Undo',
        child: IconButton(
          key: const Key('undo'),
          tooltip: editor.history.undoLabel == null
              ? 'Nothing to undo'
              : 'Undo ${editor.history.undoLabel}',
          onPressed: editor.history.canUndo
              ? () => edit((e) => e.undo())
              : null,
          icon: const Icon(Icons.undo),
        ),
      ),
      _ActionItem(
        label: 'Redo',
        child: IconButton(
          key: const Key('redo'),
          tooltip: editor.history.redoLabel == null
              ? 'Nothing to redo'
              : 'Redo ${editor.history.redoLabel}',
          onPressed: editor.history.canRedo
              ? () => edit((e) => e.redo())
              : null,
          icon: const Icon(Icons.redo),
        ),
      ),
      _ActionItem(
        label: 'Grid',
        child: _ToggleIcon(
          keyName: 'toggle-grid',
          tooltip: StudioStrings.t('level.showGrid'),
          icon: Icons.grid_on,
          on: editor.gridVisible,
          onPressed: () => edit((e) => e.gridVisible = !e.gridVisible),
        ),
      ),
      _ActionItem(
        label: 'Snap',
        child: _ToggleIcon(
          keyName: 'toggle-snap',
          tooltip: StudioStrings.t('level.snapGrid'),
          icon: Icons.align_horizontal_left,
          on: editor.snapToGrid,
          onPressed: () => edit((e) => e.snapToGrid = !e.snapToGrid),
        ),
      ),
      _ActionItem(
        label: 'Tiles',
        child: _ToggleIcon(
          keyName: 'toggle-tiles',
          tooltip: StudioStrings.t('level.showTiles'),
          icon: Icons.view_module_outlined,
          on: editor.showTiles,
          onPressed: () => edit((e) => e.showTiles = !e.showTiles),
        ),
      ),
      _ActionItem(
        label: 'Entities',
        child: _ToggleIcon(
          keyName: 'toggle-entities',
          tooltip: StudioStrings.t('level.showEntities'),
          icon: Icons.place_outlined,
          on: editor.showEntities,
          onPressed: () => edit((e) => e.showEntities = !e.showEntities),
        ),
      ),
      _ActionItem(
        label: 'Delete',
        child: IconButton(
          key: const Key('delete-selected'),
          tooltip: StudioStrings.t('level.deleteSelected'),
          onPressed: editor.selected == null
              ? null
              : () => edit((e) => e.deleteSelected()),
          icon: const Icon(Icons.delete_outline),
        ),
      ),
    ];

    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SizedBox(
        height: 72,
        child: Scrollbar(
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: actions,
          ),
        ),
      ),
    );
  }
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
    elevation: 3,
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: StudioStrings.t('level.canvasPan'),
            child: FilterChip(
              key: const Key('level-pan-mode'),
              selected: panMode,
              onSelected: (_) => onTogglePan(),
              avatar: Icon(
                panMode ? Icons.pan_tool : Icons.pan_tool_outlined,
                size: 18,
              ),
              label: Text(StudioStrings.t('level.pan')),
              visualDensity: VisualDensity.compact,
            ),
          ),
          IconButton(
            key: const Key('level-zoom-out'),
            tooltip: StudioStrings.t('level.zoomOut'),
            onPressed: onZoomOut,
            icon: const Icon(Icons.zoom_out),
          ),
          SizedBox(
            width: 44,
            child: Text(
              '${(zoom * 100).round()}%',
              key: const Key('level-zoom-value'),
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            key: const Key('level-zoom-in'),
            tooltip: StudioStrings.t('level.zoomIn'),
            onPressed: onZoomIn,
            icon: const Icon(Icons.zoom_in),
          ),
          IconButton(
            key: const Key('level-zoom-fit'),
            tooltip: StudioStrings.t('level.fitCanvas'),
            onPressed: onFit,
            icon: const Icon(Icons.fit_screen_outlined),
          ),
        ],
      ),
    ),
  );
}

class _ActionItem extends StatelessWidget {
  final String label;
  final Widget child;

  const _ActionItem({required this.label, required this.child});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 64,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(height: 40, child: child),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    ),
  );
}
