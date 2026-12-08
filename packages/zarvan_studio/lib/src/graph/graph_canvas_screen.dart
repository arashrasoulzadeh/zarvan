import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:zarvan_studio/studio_ui.dart';

import 'graph_editor.dart';
import '../prefs/shortcuts.dart';
import '../prefs/strings.dart';
import '../project/atomic_file.dart';
import '../project/document_recovery.dart';

/// Pixel spacing between newly-added nodes, so they don't all land on top
/// of each other before the designer drags them apart.
const _newNodeStep = 160.0;
const _nodeWidth = 160.0;
const _portDotSize = 14.0;

/// The graph editor screen (docs/studio/design.md 4.9-4.11): a canvas of draggable
/// node boxes with click-to-connect ports, a params inspector for the
/// selected node, and a validation panel. Opens and saves
/// `GraphDocument.toJson()` at [graphPath].
///
/// The canvas pans (drag the background) and zooms (pinch, scroll wheel, or the
/// +/-/fit buttons). A node follows the pointer at any zoom.
class GraphCanvasScreen extends StatefulWidget {
  final String graphPath;

  /// Project root directory for recovery drafts and compiled AI exports.
  /// When null, inferred from [graphPath]'s parent folder.
  final String? projectRoot;
  final ValueChanged<bool>? onDirtyChanged;

  /// Prevents overwriting a file changed outside Studio until the workspace
  /// conflict banner has been resolved.
  final bool externalConflict;

  /// Rechecks the project file baseline immediately before committing a save.
  final bool Function(bool hasLocalEdits)? canSave;

  /// Returns false when the host is closing or reloading this editor after the
  /// user explicitly discarded unsaved changes, preventing a resurrected draft.
  final bool Function()? shouldSaveRecoveryOnDispose;

  /// Selects a node when a project diagnostic opens this graph.
  final String? focusNodeId;

  /// Increments for each focus request, including repeated requests for the same node.
  final int focusRequest;

  /// The kind of graph to start when [graphPath] doesn't exist yet. An existing
  /// file keeps the type it was saved with.
  final GraphType newType;

  const GraphCanvasScreen({
    super.key,
    required this.graphPath,
    this.projectRoot,
    this.newType = GraphType.dialogue,
    this.onDirtyChanged,
    this.externalConflict = false,
    this.canSave,
    this.shouldSaveRecoveryOnDispose,
    this.focusNodeId,
    this.focusRequest = 0,
  });

  @override
  State<GraphCanvasScreen> createState() => _GraphCanvasScreenState();
}

class _GraphCanvasScreenState extends State<GraphCanvasScreen> {
  late GraphEditor _editor;
  late String _savedJson;
  final TransformationController _view = TransformationController();

  /// True while a pointer is down on a node. The viewer's own pan/scale
  /// recognizer would otherwise claim the drag before the node's pan recognizer
  /// does (its slop is smaller), so the viewer is switched off for the duration
  /// and the node gets the gesture.
  bool _draggingNode = false;
  String? _dragSnapshot;
  String? _dragSelection;
  final List<({String json, String? selection})> _undoStack = [];
  final List<({String json, String? selection})> _redoStack = [];
  int _historyRevision = 0;
  static const double _minZoom = 0.25;
  static const double _maxZoom = 2.5;
  static const double _canvasPadding = 80;
  late String _addKind;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey _canvasViewportKey = GlobalKey();
  double _inspectorWidth = 300;
  bool _inspectorCollapsed = false;
  static const double _inspectorDrawerBreakpoint = 900;

  /// Why the last export or import failed, shown in a banner; null when fine.
  String? _toolError;

  /// The file the last successful export wrote, relative to the project.
  String? _exportedTo;
  bool? _lastReportedDirty;
  ProjectDocumentRecovery? _recovery;
  String? _recoveryDraft;
  Timer? _recoveryTimer;

  @override
  void initState() {
    super.initState();
    final file = File(widget.graphPath);
    String? diskText;
    try {
      diskText = file.existsSync() ? file.readAsStringSync() : null;
    } on Object catch (error) {
      _toolError = StudioStrings.t('graph.loadFailed', {'error': '$error'});
    }
    _recovery = ProjectDocumentRecovery(
      projectRoot: widget.projectRoot ?? _rootForPath(widget.graphPath),
      filePath: widget.graphPath,
    );
    _recoveryDraft = _recovery!.read();
    if (_recoveryDraft == diskText) {
      _recovery!.clear();
      _recoveryDraft = null;
    }
    if (diskText != null) {
      try {
        final json = jsonDecode(diskText) as Map<String, dynamic>;
        _editor = GraphEditor.fromDocument(GraphDocument.fromJson(json));
      } on Object catch (error) {
        _toolError = StudioStrings.t('graph.loadFailed', {'error': '$error'});
        _editor = GraphEditor(type: widget.newType);
      }
    } else {
      _editor = GraphEditor(type: widget.newType);
    }
    if (widget.focusNodeId != null &&
        _editor.nodes.any((node) => node.id == widget.focusNodeId)) {
      _editor.select(widget.focusNodeId);
    }
    _addKind = _editor.registry.keys.first;
    _savedJson = _encode();
  }

  @override
  void didUpdateWidget(covariant GraphCanvasScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nodeId = widget.focusNodeId;
    if (widget.focusRequest == oldWidget.focusRequest || nodeId == null) return;
    if (!_editor.nodes.any((node) => node.id == nodeId)) return;
    setState(() => _editor.select(nodeId));
  }

  @override
  void dispose() {
    _recoveryTimer?.cancel();
    if (widget.shouldSaveRecoveryOnDispose?.call() ?? true) {
      if (_dirty) _recovery?.write(_encode());
    } else {
      _recovery?.clear();
    }
    _view.dispose();
    super.dispose();
  }

  /// Current zoom factor (1 = actual size).
  double get zoom => _view.value.getMaxScaleOnAxis();

  /// Zooms by [factor] about the canvas origin's current screen position, clamped to
  /// the allowed range.
  void zoomBy(double factor) {
    final target = (zoom * factor).clamp(_minZoom, _maxZoom);
    final applied = target / zoom;
    setState(
      () =>
          _view.value = _view.value.clone()
            ..scaleByDouble(applied, applied, applied, 1),
    );
  }

  /// Resets to actual size with the canvas origin at the top-left.
  void resetView() => setState(() => _view.value = Matrix4.identity());

  /// Scales and positions the view so every node is visible and centered.
  void fitToContent(Size viewport) {
    if (_editor.nodes.isEmpty) return resetView();
    if (viewport.isEmpty) return;

    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    for (final node in _editor.nodes) {
      final position = _editor.layout[node.id] ?? Offset.zero;
      final kind = _editor.registry[node.kind];
      final height =
          38.0 +
          ((_outputPortsOf(node, kind).length + (kind?.inputs.length ?? 0)) *
              18.0);
      minX = minX < position.dx ? minX : position.dx;
      minY = minY < position.dy ? minY : position.dy;
      maxX = maxX > position.dx + _nodeWidth ? maxX : position.dx + _nodeWidth;
      maxY = maxY > position.dy + height ? maxY : position.dy + height;
    }

    const padding = 48.0;
    final contentWidth = maxX - minX + padding * 2;
    final contentHeight = maxY - minY + padding * 2;
    final scale =
        (viewport.width / contentWidth < viewport.height / contentHeight
                ? viewport.width / contentWidth
                : viewport.height / contentHeight)
            .clamp(_minZoom, 1.0);
    final offsetX =
        (viewport.width - contentWidth * scale) / 2 -
        minX * scale +
        padding * scale -
        _canvasOrigin.dx * scale;
    final offsetY =
        (viewport.height - contentHeight * scale) / 2 -
        minY * scale +
        padding * scale -
        _canvasOrigin.dy * scale;
    setState(
      () => _view.value = Matrix4.identity()
        ..translateByDouble(offsetX, offsetY, 0, 1)
        ..scaleByDouble(scale, scale, scale, 1),
    );
  }

  void _fitCanvasToContent() {
    final renderObject = _canvasViewportKey.currentContext?.findRenderObject();
    if (renderObject is RenderBox) fitToContent(renderObject.size);
  }

  Offset get _canvasOrigin {
    var minX = 0.0;
    var minY = 0.0;
    for (final position in _editor.layout.values) {
      if (position.dx < minX) minX = position.dx;
      if (position.dy < minY) minY = position.dy;
    }
    return Offset(_canvasPadding - minX, _canvasPadding - minY);
  }

  String _encode() =>
      const JsonEncoder.withIndent('  ').convert(_editor.document.toJson());

  void _editGraph(VoidCallback change) {
    final before = _encode();
    final selection = _editor.selectedNodeId;
    setState(() {
      _toolError = null;
      _exportedTo = null;
      _editor.lastError = null;
      change();
    });
    _commitGraphEdit(before, selection);
  }

  void _commitGraphEdit(String before, String? selection) {
    final after = _encode();
    if (before == after) return;
    _undoStack.add((json: before, selection: selection));
    if (_undoStack.length > 100) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final current = _encode();
    final currentSelection = _editor.selectedNodeId;
    final previous = _undoStack.removeLast();
    _redoStack.add((json: current, selection: currentSelection));
    if (_redoStack.length > 100) _redoStack.removeAt(0);
    _restoreGraph(previous);
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    final current = _encode();
    final currentSelection = _editor.selectedNodeId;
    final next = _redoStack.removeLast();
    _undoStack.add((json: current, selection: currentSelection));
    if (_undoStack.length > 100) _undoStack.removeAt(0);
    _restoreGraph(next);
  }

  void _restoreGraph(({String json, String? selection}) snapshot) {
    final document = GraphDocument.fromJson(
      jsonDecode(snapshot.json) as Map<String, dynamic>,
    );
    setState(() {
      _editor = GraphEditor.fromDocument(document, registry: _editor.registry);
      final selection = snapshot.selection;
      if (selection != null &&
          _editor.nodes.any((node) => node.id == selection)) {
        _editor.select(selection);
      }
      if (!_editor.registry.containsKey(_addKind)) {
        _addKind = _editor.registry.keys.first;
      }
      _historyRevision++;
      _toolError = null;
      _exportedTo = null;
    });
  }

  void _deleteSelectedNode() {
    final selected = _editor.selectedNodeId;
    if (selected == null) return;
    _editGraph(() => _editor.removeNode(selected));
  }

  void _finishNodeDrag() {
    final before = _dragSnapshot;
    if (before != null) _commitGraphEdit(before, _dragSelection);
    _dragSnapshot = null;
    _dragSelection = null;
  }

  KeyEventResult _onGraphKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (_matchesShortcut(StudioAction.save, event, keyboard)) {
      _save();
      return KeyEventResult.handled;
    }
    if (_textFieldHasFocus) return KeyEventResult.ignored;
    if (_matchesShortcut(StudioAction.levelUndo, event, keyboard)) {
      _undo();
      return KeyEventResult.handled;
    }
    if (_matchesShortcut(StudioAction.levelRedo, event, keyboard)) {
      _redo();
      return KeyEventResult.handled;
    }
    if (_matchesShortcut(StudioAction.levelDelete, event, keyboard)) {
      _deleteSelectedNode();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _matchesShortcut(
    StudioAction action,
    KeyEvent event,
    HardwareKeyboard keyboard,
  ) => ShortcutMap.current.activatorsFor(action).any((activator) {
    final keyMatches =
        activator.trigger == event.logicalKey ||
        (action == StudioAction.levelDelete &&
            activator.trigger == LogicalKeyboardKey.delete &&
            event.logicalKey == LogicalKeyboardKey.backspace);
    return keyMatches &&
        activator.meta == keyboard.isMetaPressed &&
        activator.control == keyboard.isControlPressed &&
        activator.shift == keyboard.isShiftPressed &&
        activator.alt == keyboard.isAltPressed;
  });

  bool get _textFieldHasFocus =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  bool get _dirty => _encode() != _savedJson;

  void _reportDirty() {
    final current = _dirty;
    _scheduleRecovery(current);
    if (widget.onDirtyChanged == null || _lastReportedDirty == current) return;
    _lastReportedDirty = current;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _lastReportedDirty == current) {
        widget.onDirtyChanged?.call(current);
      }
    });
  }

  void _scheduleRecovery(bool dirty) {
    final recovery = _recovery;
    if (recovery == null) return;
    if (!dirty) {
      _recoveryTimer?.cancel();
      _recoveryTimer = null;
      if (!recovery.clear()) {
        _toolError = StudioStrings.t('graph.recoveryClearFailed');
      }
      return;
    }
    if (_recoveryTimer?.isActive ?? false) return;
    _recoveryTimer = Timer(const Duration(seconds: 2), () {
      _recoveryTimer = null;
      if (mounted && _dirty) {
        final saved = recovery.write(_encode());
        if (!saved) {
          setState(
            () => _toolError = StudioStrings.t('graph.recoverySaveFailed'),
          );
        } else if (_toolError?.startsWith(
              StudioStrings.t('graph.recoverySaveFailedShort'),
            ) ??
            false) {
          setState(() => _toolError = null);
        }
      }
    });
  }

  void _restoreRecoveryDraft() {
    final draft = _recoveryDraft;
    if (draft == null) return;
    try {
      final before = _encode();
      final selection = _editor.selectedNodeId;
      final json = jsonDecode(draft) as Map<String, dynamic>;
      final editor = GraphEditor.fromDocument(GraphDocument.fromJson(json));
      setState(() {
        _editor = editor;
        _recoveryDraft = null;
        _addKind = _editor.registry.keys.first;
      });
      _commitGraphEdit(before, selection);
    } on Object catch (error) {
      setState(
        () => _toolError = StudioStrings.t('graph.recoveryRestoreFailed', {
          'error': error,
        }),
      );
    }
  }

  void _discardRecoveryDraft() {
    _recovery?.clear();
    setState(() => _recoveryDraft = null);
  }

  void _save() {
    if (widget.externalConflict || !(widget.canSave?.call(_dirty) ?? true)) {
      return;
    }
    final target = File(widget.graphPath);
    try {
      final contents = _encode();
      writeTextAtomically(target, contents);
      setState(() {
        _savedJson = contents;
        _toolError = null;
        _recoveryDraft = null;
      });
      _recovery?.clear();
    } on FileSystemException catch (error) {
      setState(
        () => _toolError = StudioStrings.t('graph.saveFailed', {
          'error': error.message,
        }),
      );
    }
  }

  /// The project folder this graph belongs to: the parent of its `graphs/` folder,
  /// or its own folder if it lives elsewhere.
  Directory get _projectRoot {
    return Directory(widget.projectRoot ?? _rootForPath(widget.graphPath));
  }

  static String _rootForPath(String graphPath) {
    final parent = File(graphPath).parent;
    return parent.path.split(Platform.pathSeparator).last == 'graphs'
        ? parent.parent.path
        : parent.path;
  }

  /// Compiles the graph to engine JSON and writes it to `assets/ai/<name>.json`,
  /// which a game loads with `BTNode.fromJson` / `StateMachine.fromJson`. A compile
  /// error is shown instead of writing anything.
  void _export() {
    try {
      final name = File(
        widget.graphPath,
      ).uri.pathSegments.last.replaceAll(RegExp(r'\.json$'), '');
      final json = _editor.compile(id: name, resolveTree: _resolveTree);
      if (json == null) return;
      final target = File('${_projectRoot.path}/assets/ai/$name.json');
      writeTextAtomically(
        target,
        '${const JsonEncoder.withIndent('  ').convert(json)}\n',
      );
      setState(() {
        _toolError = null;
        _exportedTo = 'assets/ai/${target.uri.pathSegments.last}';
      });
    } on GraphCompileException catch (e) {
      setState(() {
        _toolError = e.message;
        _exportedTo = null;
      });
    } on FileSystemException catch (e) {
      setState(() {
        _toolError = StudioStrings.t('graph.exportFailed', {
          'error': e.message,
        });
        _exportedTo = null;
      });
    }
  }

  /// A state's `behaviorTreeGraph`, compiled: the referenced behavior-tree graph file
  /// loaded and compiled, or null if it is missing or doesn't compile (the state is
  /// then exported without a tree).
  Map<String, dynamic>? _resolveTree(String relativePath) {
    try {
      final file = File('${_projectRoot.path}/$relativePath');
      final doc = GraphDocument.fromJson(
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
      );
      return GraphEditor.fromDocument(doc).compile();
    } on Object {
      return null;
    }
  }

  Future<void> _import() async {
    final path = await showDialog<String>(
      context: context,
      builder: (context) => const _ImportPathDialog(),
    );
    if (path == null || path.trim().isEmpty) return;
    final file = File('${_projectRoot.path}/${path.trim()}');
    String? error;
    try {
      final before = _encode();
      final selection = _editor.selectedNodeId;
      error = _editor.importBehaviorTree(
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
      );
      if (error == null) _commitGraphEdit(before, selection);
    } on FileSystemException {
      error = StudioStrings.t('graph.importReadFailed', {'path': path.trim()});
    } on FormatException {
      error = StudioStrings.t('graph.importInvalidJson', {'path': path.trim()});
    } on TypeError {
      error = StudioStrings.t('graph.importInvalidTree', {'path': path.trim()});
    }
    setState(() => _toolError = error);
  }

  void _addNode() {
    final index = _editor.nodes.length;
    _editGraph(() {
      final node = _editor.addNode(
        _addKind,
        Offset(40 + (index % 4) * _newNodeStep, 40 + (index ~/ 4) * 120),
      );
      _editor.select(node.id);
    });
  }

  void _clickPort(String nodeId, String port, {required bool isOutput}) {
    _editGraph(() => _editor.clickPort(nodeId, port, isOutput: isOutput));
  }

  @override
  Widget build(BuildContext context) {
    _reportDirty();
    final theme = Theme.of(context);
    final issues = _editor.validate();
    final inspectorInDrawer =
        MediaQuery.sizeOf(context).width < _inspectorDrawerBreakpoint;
    return Focus(
      autofocus: true,
      onKeyEvent: _onGraphKey,
      child: Scaffold(
        key: _scaffoldKey,
        endDrawer: inspectorInDrawer ? _inspectorDrawer(context) : null,
        appBar: AppBar(
          title: Row(
            children: [
              Flexible(
                child: Text(
                  widget.graphPath.split(Platform.pathSeparator).last,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_dirty)
                const Padding(
                  padding: EdgeInsetsDirectional.only(start: 8),
                  child: Text('•', key: Key('graph-dirty')),
                ),
            ],
          ),
          actions: [
            KeyedSubtree(
              key: const Key('graph-save'),
              child: context.zarvanUi.iconButton(
                tooltip:
                    '${StudioStrings.t('graph.save')} (${formatShortcut(ShortcutMap.current.bindingFor(StudioAction.save))})',
                onPressed: _dirty && !widget.externalConflict ? _save : null,
                icon: Icons.save_outlined,
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_recoveryDraft != null)
              MaterialBanner(
                key: const Key('graph-recovery-banner'),
                content: Text(StudioStrings.t('graph.recoveryAvailable')),
                actions: [
                  KeyedSubtree(
                    key: const Key('graph-recovery-restore'),
                    child: context.zarvanUi.button(
                      variant: ZarvanActionVariant.secondary,
                      onPressed: _restoreRecoveryDraft,
                      child: Text(StudioStrings.t('graph.restore')),
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('graph-recovery-discard'),
                    child: context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      onPressed: _discardRecoveryDraft,
                      child: Text(StudioStrings.t('graph.discard')),
                    ),
                  ),
                ],
              ),
            // The tools live in a scrollable row of their own, not in the AppBar:
            // inside the project window this screen gets a narrow pane, and a dozen
            // AppBar actions overflowed it.
            SingleChildScrollView(
              key: const Key('graph-toolbar'),
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: KeyedSubtree(
                      key: const Key('graph-add-kind'),
                      child: SizedBox(
                        width: 210,
                        child: context.zarvanUi.select<String>(
                          value: _addKind,
                          options: [
                            for (final kind in _editor.registry.keys)
                              ZarvanOption<String>(value: kind, label: kind),
                          ],
                          onChanged: (value) {
                            if (value != null) setState(() => _addKind = value);
                          },
                        ),
                      ),
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('graph-add-node'),
                    child: context.zarvanUi.iconButton(
                      tooltip: StudioStrings.t('graph.addNode'),
                      onPressed: _addNode,
                      icon: Icons.add_box_outlined,
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('graph-undo'),
                    child: context.zarvanUi.iconButton(
                      tooltip:
                          '${StudioStrings.t('graph.undo')} (${formatShortcut(ShortcutMap.current.bindingFor(StudioAction.levelUndo))})',
                      onPressed: _undoStack.isEmpty ? null : _undo,
                      icon: Icons.undo,
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('graph-redo'),
                    child: context.zarvanUi.iconButton(
                      tooltip:
                          '${StudioStrings.t('graph.redo')} (${formatShortcut(ShortcutMap.current.bindingFor(StudioAction.levelRedo))})',
                      onPressed: _redoStack.isEmpty ? null : _redo,
                      icon: Icons.redo,
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('graph-delete-node'),
                    child: context.zarvanUi.iconButton(
                      tooltip:
                          '${StudioStrings.t('graph.deleteNode')} (${formatShortcut(ShortcutMap.current.bindingFor(StudioAction.levelDelete))})',
                      onPressed: _editor.selectedNodeId == null
                          ? null
                          : _deleteSelectedNode,
                      icon: Icons.delete_outline,
                    ),
                  ),
                  if (_editor.type != GraphType.dialogue)
                    KeyedSubtree(
                      key: const Key('graph-export'),
                      child: context.zarvanUi.iconButton(
                        tooltip: StudioStrings.t('graph.export'),
                        onPressed: _export,
                        icon: Icons.output,
                      ),
                    ),
                  if (_editor.type == GraphType.behaviorTree)
                    KeyedSubtree(
                      key: const Key('graph-import'),
                      child: context.zarvanUi.iconButton(
                        tooltip: StudioStrings.t('graph.importTooltip'),
                        onPressed: _import,
                        icon: Icons.input,
                      ),
                    ),
                  KeyedSubtree(
                    key: const Key('graph-zoom-out'),
                    child: context.zarvanUi.iconButton(
                      tooltip: StudioStrings.t('graph.zoomOut'),
                      onPressed: () => zoomBy(1 / 1.25),
                      icon: Icons.zoom_out,
                    ),
                  ),
                  PopupMenuButton<double>(
                    key: const Key('graph-zoom-presets'),
                    tooltip: StudioStrings.t('graph.zoomPreset'),
                    onSelected: (value) => zoomBy(value / zoom),
                    itemBuilder: (context) => [
                      for (final preset in [
                        0.25,
                        0.5,
                        0.75,
                        1.0,
                        1.25,
                        1.5,
                        2.0,
                        2.5,
                      ])
                        PopupMenuItem<double>(
                          value: preset,
                          child: Row(
                            children: [
                              SizedBox(
                                width: 54,
                                child: Text('${(preset * 100).round()}%'),
                              ),
                              if ((zoom - preset).abs() < .001)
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
                          Text(
                            '${(zoom * 100).round()}%',
                            key: const Key('graph-zoom-value'),
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                          const Icon(Icons.arrow_drop_down, size: 17),
                        ],
                      ),
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('graph-zoom-in'),
                    child: context.zarvanUi.iconButton(
                      tooltip: StudioStrings.t('graph.zoomIn'),
                      onPressed: () => zoomBy(1.25),
                      icon: Icons.zoom_in,
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('graph-zoom-fit'),
                    child: context.zarvanUi.iconButton(
                      tooltip: StudioStrings.t('graph.fit'),
                      onPressed: _fitCanvasToContent,
                      icon: Icons.fit_screen_outlined,
                    ),
                  ),
                  if (inspectorInDrawer)
                    KeyedSubtree(
                      key: const Key('graph-inspector-open-drawer'),
                      child: context.zarvanUi.iconButton(
                        tooltip: StudioStrings.t('graph.openInspector'),
                        onPressed: () =>
                            _scaffoldKey.currentState?.openEndDrawer(),
                        icon: Icons.tune,
                      ),
                    ),
                ],
              ),
            ),
            if (_toolError != null)
              Container(
                key: const Key('graph-tool-error'),
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                color: theme.colorScheme.errorContainer,
                child: Text(
                  _toolError!,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            if (_exportedTo != null)
              Container(
                key: const Key('graph-exported'),
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                color: theme.colorScheme.secondaryContainer,
                child: Text(
                  StudioStrings.t('graph.exportedTo', {'path': _exportedTo}),
                ),
              ),
            if (_editor.lastError != null)
              Container(
                key: const Key('graph-port-error'),
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                color: theme.colorScheme.errorContainer,
                child: Text(
                  _editor.lastError!,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isRtl =
                        Directionality.of(context) == TextDirection.rtl;
                    final inspectorWidth = _inspectorCollapsed
                        ? 44.0
                        : _inspectorWidth
                              .clamp(
                                240.0,
                                (constraints.maxWidth - 260)
                                    .clamp(240.0, 520.0)
                                    .toDouble(),
                              )
                              .toDouble();
                    return Row(
                      children: [
                        Expanded(child: _canvas(context)),
                        if (!inspectorInDrawer) ...[
                          const SizedBox(width: 8),
                          _graphResizeHandle(
                            keyName: 'graph-inspector-resize-handle',
                            onDelta: (delta) => setState(() {
                              _inspectorWidth =
                                  (_inspectorWidth + (isRtl ? delta : -delta))
                                      .clamp(240.0, 520.0)
                                      .toDouble();
                            }),
                          ),
                          const SizedBox(width: 8),
                          _inspectorCollapsed
                              ? _collapsedInspectorRail()
                              : _inspectorPanel(inspectorWidth),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
            if (issues.isNotEmpty) _validationPanel(context, issues),
          ],
        ),
      ),
    );
  }

  Widget _inspectorDrawer(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width * .88)
        .clamp(0.0, 520.0)
        .toDouble();
    return Drawer(
      key: const Key('graph-inspector-drawer'),
      width: width,
      child: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(StudioStrings.t('graph.inspector'))),
                    context.zarvanUi.iconButton(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).closeButtonTooltip,
                      onPressed: () =>
                          _scaffoldKey.currentState?.closeEndDrawer(),
                      icon: Icons.close,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: _inspector(context)),
          ],
        ),
      ),
    );
  }

  Widget _inspectorPanel(double width) {
    final theme = Theme.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: context.zarvanUi.surface(
        padding: EdgeInsets.zero,
        child: SizedBox(
          width: width,
          child: Container(
            key: const Key('graph-inspector-pane'),
            child: Column(
              children: [
                SizedBox(
                  height: 40,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 12,
                      end: 4,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            StudioStrings.t('graph.inspector'),
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        context.zarvanUi.iconButton(
                          tooltip: StudioStrings.t('graph.collapseInspector'),
                          icon: isRtl
                              ? Icons.keyboard_double_arrow_left
                              : Icons.keyboard_double_arrow_right,
                          onPressed: () =>
                              setState(() => _inspectorCollapsed = true),
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: theme.dividerColor),
                Expanded(child: _inspector(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _collapsedInspectorRail() => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: context.zarvanUi.surface(
      padding: EdgeInsets.zero,
      child: SizedBox(
        key: const Key('graph-inspector-collapsed'),
        width: 44,
        child: Column(
          children: [
            context.zarvanUi.iconButton(
              tooltip: StudioStrings.t('graph.expandInspector'),
              icon: Directionality.of(context) == TextDirection.rtl
                  ? Icons.keyboard_double_arrow_right
                  : Icons.keyboard_double_arrow_left,
              onPressed: () => setState(() => _inspectorCollapsed = false),
            ),
            const SizedBox(height: 8),
            RotatedBox(
              quarterTurns: 3,
              child: Text(
                StudioStrings.t('graph.inspector'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _graphWorkspaceFrame({required Widget child}) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: context.zarvanUi.surface(padding: EdgeInsets.zero, child: child),
  );

  Widget _graphResizeHandle({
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

  Widget _canvas(BuildContext context) {
    final origin = _canvasOrigin;
    final maxX = _editor.layout.values.fold(
      600.0,
      (m, o) => o.dx > m ? o.dx : m,
    );
    final maxY = _editor.layout.values.fold(
      600.0,
      (m, o) => o.dy > m ? o.dy : m,
    );
    return _graphWorkspaceFrame(
      child: ClipRect(
        key: _canvasViewportKey,
        child: InteractiveViewer(
          key: const Key('graph-canvas-viewer'),
          transformationController: _view,
          panEnabled: !_draggingNode,
          scaleEnabled: !_draggingNode,
          constrained: false,
          boundaryMargin: const EdgeInsets.all(2000),
          minScale: _minZoom,
          maxScale: _maxZoom,
          child: SizedBox(
            key: const Key('graph-canvas'),
            width: maxX + origin.dx + 160,
            height: maxY + origin.dy + 160,
            child: Stack(
              children: [
                CustomPaint(
                  size: Size(maxX + origin.dx + 160, maxY + origin.dy + 160),
                  painter: _EdgesPainter(editor: _editor, origin: origin),
                ),
                for (final node in _editor.nodes)
                  _nodeBox(context, node, origin: origin),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _nodeBox(
    BuildContext context,
    GraphNode node, {
    required Offset origin,
  }) {
    final theme = Theme.of(context);
    final position = _editor.layout[node.id] ?? Offset.zero;
    final kind = _editor.registry[node.kind];
    final outputs = _outputPortsOf(node, kind);
    final selected = _editor.selectedNodeId == node.id;
    return Positioned(
      left: position.dx + origin.dx,
      top: position.dy + origin.dy,
      child: Listener(
        onPointerDown: (_) {
          _dragSnapshot = _encode();
          _dragSelection = _editor.selectedNodeId;
          setState(() => _draggingNode = true);
        },
        onPointerUp: (_) {
          setState(() => _draggingNode = false);
          _finishNodeDrag();
        },
        onPointerCancel: (_) {
          setState(() => _draggingNode = false);
          _finishNodeDrag();
        },
        child: GestureDetector(
          key: Key('graph-node-${node.id}'),
          onTap: () => setState(() => _editor.select(node.id)),
          // The pointer delta is in screen pixels; the node lives in canvas units.
          onPanUpdate: (details) => setState(
            () => _editor.moveNode(node.id, position + details.delta / zoom),
          ),
          child: Container(
            width: _nodeWidth,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : theme.dividerColor,
                width: selected ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  node.kind == node.id
                      ? node.kind
                      : '${node.kind} (${node.id})',
                  style: theme.textTheme.labelMedium,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                for (final input in kind?.inputs ?? const [])
                  _portRow(node.id, input.name, isOutput: false),
                for (final output in outputs)
                  _portRow(node.id, output, isOutput: true),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<String> _outputPortsOf(GraphNode node, NodeKind? kind) {
    if (node.kind == 'choice') {
      final choices = node.params['choices'] as List? ?? const [];
      return [for (final c in choices) (c as Map)['id'] as String];
    }
    return [for (final port in kind?.outputs ?? const []) port.name];
  }

  Widget _portRow(String nodeId, String portName, {required bool isOutput}) {
    final armed = _editor.armedOutput == (nodeId, portName);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: isOutput
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          if (!isOutput)
            _portDot(nodeId, portName, isOutput: false, armed: armed),
          if (!isOutput) const SizedBox(width: 4),
          Text(portName, style: const TextStyle(fontSize: 11)),
          if (isOutput) const SizedBox(width: 4),
          if (isOutput)
            _portDot(nodeId, portName, isOutput: true, armed: armed),
        ],
      ),
    );
  }

  Widget _portDot(
    String nodeId,
    String portName, {
    required bool isOutput,
    required bool armed,
  }) {
    return GestureDetector(
      key: Key('graph-port-$nodeId-$portName-${isOutput ? 'out' : 'in'}'),
      onTap: () => _clickPort(nodeId, portName, isOutput: isOutput),
      child: Container(
        width: _portDotSize,
        height: _portDotSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: armed
              ? Colors.amber
              : (isOutput ? Colors.lightBlue : Colors.green),
        ),
      ),
    );
  }

  Widget _inspector(BuildContext context) {
    final nodeId = _editor.selectedNodeId;
    if (nodeId == null) {
      return Center(
        key: Key('graph-no-selection'),
        child: Text(StudioStrings.t('graph.selectNode')),
      );
    }
    final node = _editor.nodeById(nodeId);
    if (node == null) return const SizedBox.shrink();
    final kind = _editor.registry[node.kind];
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          context.zarvanUi.sectionHeader(
            title: node.kind,
            trailing: context.zarvanUi.badge(
              label: StudioStrings.t('graph.node'),
              icon: Icons.hub_outlined,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  node.id,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (_editor.entryNodeId == node.id)
                context.zarvanUi.badge(
                  label: StudioStrings.t('graph.entry'),
                  icon: Icons.play_arrow_outlined,
                )
              else
                context.zarvanUi.button(
                  variant: ZarvanActionVariant.quiet,
                  size: ZarvanActionSize.compact,
                  onPressed: () =>
                      _editGraph(() => _editor.entryNodeId = node.id),
                  child: Text(StudioStrings.t('graph.setEntry')),
                ),
            ],
          ),
          const SizedBox(height: 8),
          context.zarvanUi.divider(),
          Expanded(
            child: ListView(
              children: [
                for (final field in kind?.paramsSchema ?? const [])
                  _paramField(node, field),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _paramField(GraphNode node, FieldSchema field) {
    final current = node.params[field.name] ?? field.defaultValue;
    Widget control;
    switch (field.type) {
      case FieldType.bool:
        control = KeyedSubtree(
          key: Key('graph-field-${field.name}'),
          child: context.zarvanUi.toggle(
            label: field.name,
            value: current == true,
            onChanged: (value) => _editGraph(
              () => _editor.setParams(node.id, {
                ...node.params,
                field.name: value,
              }),
            ),
          ),
        );
      case FieldType.list:
      case FieldType.object:
        control = Row(
          children: [
            Expanded(
              child: Text(
                current is List
                    ? StudioStrings.t('graph.itemCount', {
                        'count': current.length,
                      })
                    : current is Map
                    ? StudioStrings.t('graph.fieldCount', {
                        'count': current.length,
                      })
                    : StudioStrings.t('graph.empty'),
                key: Key('graph-field-${field.name}'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            context.zarvanUi.iconButton(
              tooltip: StudioStrings.t('graph.editJson', {'field': field.name}),
              icon: Icons.edit_outlined,
              onPressed: () => _editStructuredParam(node, field, current),
            ),
          ],
        );
      default:
        control = context.zarvanUi.textField(
          key: Key('graph-field-${field.name}'),
          initialValue: current?.toString() ?? '',
          hintText: '',
          labelText: field.name,
          onSubmitted: (text) => _editGraph(
            () => _editor.setParams(node.id, {
              ...node.params,
              field.name: field.type == FieldType.double
                  ? double.tryParse(text) ?? text
                  : text,
            }),
          ),
        );
    }
    return KeyedSubtree(
      key: ValueKey(
        'graph-node-field-${node.id}-${field.name}-$_historyRevision',
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: control,
      ),
    );
  }

  Future<void> _editStructuredParam(
    GraphNode node,
    FieldSchema field,
    Object? current,
  ) async {
    final fallback = field.type == FieldType.list ? const [] : const {};
    final initial = current ?? field.defaultValue ?? fallback;
    final controller = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(initial),
    );
    try {
      final apply = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            StudioStrings.t('graph.editField', {'field': field.name}),
          ),
          content: SizedBox(
            width: 560,
            height: 360,
            child: TextField(
              controller: controller,
              textDirection: TextDirection.ltr,
              expands: true,
              maxLines: null,
              minLines: null,
              style: const TextStyle(fontFamily: 'monospace'),
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
                labelText: StudioStrings.t('graph.json'),
              ),
            ),
          ),
          actions: [
            context.zarvanUi.button(
              variant: ZarvanActionVariant.quiet,
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(StudioStrings.t('common.cancel')),
            ),
            context.zarvanUi.button(
              variant: ZarvanActionVariant.primary,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(StudioStrings.t('code.apply')),
            ),
          ],
        ),
      );
      if (apply != true || !mounted) return;
      final decoded = jsonDecode(controller.text);
      final Object? value;
      if (field.type == FieldType.list) {
        if (decoded is! List) {
          throw FormatException(StudioStrings.t('graph.invalidArray'));
        }
        value = decoded;
      } else {
        if (decoded is! Map) {
          throw FormatException(StudioStrings.t('graph.invalidObject'));
        }
        value = Map<String, dynamic>.from(decoded);
      }
      _editGraph(
        () => _editor.setParams(node.id, {...node.params, field.name: value}),
      );
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              StudioStrings.t('graph.applyFailed', {
                'field': field.name,
                'error': error.message,
              }),
            ),
          ),
        );
      }
    } on TypeError {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              StudioStrings.t('graph.objectKeys', {'field': field.name}),
            ),
          ),
        );
      }
    } finally {
      controller.dispose();
    }
  }

  Widget _validationPanel(BuildContext context, List<GraphIssue> issues) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('graph-validation-panel'),
      constraints: const BoxConstraints(maxHeight: 140),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final issue in issues)
            ListTile(
              dense: true,
              key: Key('graph-issue-${issue.nodeId}-${issue.kind}'),
              leading: Icon(
                Icons.error_outline,
                color: theme.colorScheme.error,
              ),
              title: Text(issue.message),
              onTap: issue.nodeId == null
                  ? null
                  : () => setState(() => _editor.select(issue.nodeId)),
            ),
        ],
      ),
    );
  }
}

/// Draws a line between each connected pair of ports. Port screen positions
/// are approximated from node layout rather than measured render boxes — a
/// node's a fixed width and its ports stack top to bottom in a known order,
/// so this is exact for this screen's own fixed node layout, not a general
/// "ask the render tree" solution.
class _EdgesPainter extends CustomPainter {
  final GraphEditor editor;
  final Offset origin;

  const _EdgesPainter({required this.editor, required this.origin});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 2;
    for (final edge in editor.edges) {
      final from = _portPosition(edge.fromNode, edge.fromPort, isOutput: true);
      final to = _portPosition(edge.toNode, edge.toPort, isOutput: false);
      if (from == null || to == null) continue;
      canvas.drawLine(from + origin, to + origin, paint);
    }
  }

  Offset? _portPosition(
    String nodeId,
    String portName, {
    required bool isOutput,
  }) {
    final base = editor.layout[nodeId];
    if (base == null) return null;
    final node = editor.nodeById(nodeId);
    if (node == null) return null;
    final kind = editor.registry[node.kind];
    final ports = isOutput
        ? (node.kind == 'choice'
              ? [
                  for (final c in (node.params['choices'] as List? ?? const []))
                    (c as Map)['id'] as String,
                ]
              : [for (final p in kind?.outputs ?? const []) p.name])
        : [for (final p in kind?.inputs ?? const []) p.name];
    final index = ports.indexOf(portName);
    if (index < 0) return null;
    // Header line + each port row before this one, matching _nodeBox's layout.
    final rowsBefore = isOutput ? (kind?.inputs.length ?? 0) + index : index;
    final y = base.dy + 24 + rowsBefore * 20 + 10;
    final x = isOutput ? base.dx + _nodeWidth - 6 : base.dx + 6;
    return Offset(x, y);
  }

  @override
  bool shouldRepaint(covariant _EdgesPainter oldDelegate) => true;
}

/// Asks for a project-relative path. Owns its text controller so it is disposed
/// with the dialog's own element, after the closing animation - disposing it from
/// the caller as soon as `showDialog` returned left the still-animating field
/// using a dead controller.
class _ImportPathDialog extends StatefulWidget {
  const _ImportPathDialog();

  @override
  State<_ImportPathDialog> createState() => _ImportPathDialogState();
}

class _ImportPathDialogState extends State<_ImportPathDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(StudioStrings.t('graph.importTitle')),
      content: context.zarvanUi.textField(
        key: const Key('graph-import-path'),
        controller: _controller,
        autofocus: true,
        hintText: StudioStrings.t('graph.importHint'),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        context.zarvanUi.button(
          variant: ZarvanActionVariant.quiet,
          onPressed: () => Navigator.pop(context),
          child: Text(StudioStrings.t('common.cancel')),
        ),
        KeyedSubtree(
          key: const Key('graph-import-confirm'),
          child: context.zarvanUi.button(
            variant: ZarvanActionVariant.primary,
            onPressed: () => Navigator.pop(context, _controller.text),
            child: Text(StudioStrings.t('graph.import')),
          ),
        ),
      ],
    );
  }
}
