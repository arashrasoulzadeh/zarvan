import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/studio_ui.dart';

import '../assets/asset_index.dart';
import '../assets/atlas_view.dart';
import '../prefs/shortcuts.dart';
import '../prefs/strings.dart';
import '../project/atomic_file.dart';
import 'clip_event_timeline.dart';
import 'clip_playtest.dart';
import 'clip_preview.dart';
import '../project/document_recovery.dart';

/// Whether [path] holds AnimationClip-shaped JSON the clip editor can open.
bool looksLikeAnimationClipFile(String path) {
  if (!path.endsWith('.json')) return false;
  try {
    final text = File(path).readAsStringSync();
    final json = jsonDecode(text);
    parseAnimationClipLibrary(json);
    return true;
  } on Object {
    return false;
  }
}

/// Edits `AnimationClip` JSON on disk: frames, pivots, frameEvents, duration.
///
/// Same JSON the runtime/`animation.*` ops use — save writes the file in place
/// preserving single / map / `{clips:[…]}` form. When [projectRoot] is set,
/// the editor also offers an atlas region picker and a live onion-skin preview.
class ClipEditorScreen extends StatefulWidget {
  final String filePath;

  /// Project root used to resolve declared atlases for preview / region pick.
  /// Null keeps the JSON-only editor (tests / no project context).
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

  const ClipEditorScreen({
    super.key,
    required this.filePath,
    this.projectRoot,
    this.onDirtyChanged,
    this.externalConflict = false,
    this.canSave,
    this.shouldSaveRecoveryOnDispose,
  });

  @override
  State<ClipEditorScreen> createState() => _ClipEditorScreenState();
}

class _ClipEditorScreenState extends State<ClipEditorScreen> {
  late String _form;
  late Map<String, Map<String, dynamic>> _library;
  String? _selectedClip;
  int _selectedFrame = 0;
  String? _error;
  bool _dirty = false;
  bool? _lastReportedDirty;

  /// Session-only atlas for preview / picker (clips don't store atlasId).
  String? _atlasId;
  bool _playing = false;
  bool _onionSkin = true;
  bool _enginePlaytest = false;
  int _playtestRevision = 0;
  ProjectDocumentRecovery? _recovery;
  String? _recoveryDraft;
  Timer? _recoveryTimer;
  Timer? _historyCoalesceTimer;
  String? _coalescedHistoryBefore;
  String? _lastHistorySnapshot;
  String? _savedContentSnapshot;
  final List<String> _undoStack = [];
  final List<String> _redoStack = [];
  static const _maxHistoryEntries = 100;

  final _durationController = TextEditingController();
  final _regionController = TextEditingController();
  final _offsetXController = TextEditingController();
  final _offsetYController = TextEditingController();
  final _eventTypeController = TextEditingController(text: 'sfx');
  final _eventDataController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final root = widget.projectRoot;
    if (root != null) {
      _recovery = ProjectDocumentRecovery(
        projectRoot: root,
        filePath: widget.filePath,
      );
    }
    _load();
  }

  @override
  void dispose() {
    _recoveryTimer?.cancel();
    _historyCoalesceTimer?.cancel();
    if (widget.shouldSaveRecoveryOnDispose?.call() ?? true) {
      if (_dirty) _recovery?.write(_recoveryPayload());
    } else {
      _recovery?.clear();
    }
    _durationController.dispose();
    _regionController.dispose();
    _offsetXController.dispose();
    _offsetYController.dispose();
    _eventTypeController.dispose();
    _eventDataController.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get _clip =>
      _selectedClip == null ? null : _library[_selectedClip];

  void _load() {
    try {
      final text = File(widget.filePath).readAsStringSync();
      final json = jsonDecode(text);
      _form = detectAnimationLibraryForm(json);
      _library = parseAnimationClipLibrary(json);
      _selectedClip = _library.keys.isEmpty
          ? null
          : (_library.keys.toList()..sort()).first;
      _selectedFrame = 0;
      _error = null;
      _dirty = false;
      _playing = false;
      _syncControllers();
      _undoStack.clear();
      _redoStack.clear();
      _coalescedHistoryBefore = null;
      _historyCoalesceTimer?.cancel();
      _savedContentSnapshot = _contentSnapshot();
      _lastHistorySnapshot = _historySnapshot();
      final draft = _recovery?.read();
      if (draft != null && draft != _recoveryPayload()) {
        _recoveryDraft = draft;
      } else if (draft != null) {
        _recovery?.clear();
        _recoveryDraft = null;
      }
      setState(() {});
    } on Object catch (e) {
      setState(() => _error = '$e');
    }
  }

  void _syncControllers() {
    final clip = _clip;
    if (clip == null) return;
    _durationController.text =
        '${(clip['frameDurationSeconds'] as num?)?.toDouble() ?? 0.1}';
    final regions = (clip['frameRegions'] as List?)?.cast<String>() ?? const [];
    if (_selectedFrame >= regions.length) _selectedFrame = 0;
    if (regions.isEmpty) {
      _offsetXController.text = '0';
      _offsetYController.text = '0';
      return;
    }
    ensureFrameOffsets(clip, 'frameOffsetsX');
    ensureFrameOffsets(clip, 'frameOffsetsY');
    ensureFrameEvents(clip);
    final ox = (clip['frameOffsetsX'] as List)[_selectedFrame] as num;
    final oy = (clip['frameOffsetsY'] as List)[_selectedFrame] as num;
    _offsetXController.text = '$ox';
    _offsetYController.text = '$oy';
  }

  String _contentSnapshot() => jsonEncode({
    'form': _form,
    'library': encodeAnimationClipLibrary(_library, form: _form),
    'duration': _durationController.text.trim(),
  });

  String _contentFromHistorySnapshot(String snapshot) {
    final value = jsonDecode(snapshot) as Map<String, dynamic>;
    return jsonEncode({
      'form': value['form'],
      'library': value['library'],
      'duration': (value['duration'] as String? ?? '').trim(),
    });
  }

  String _historySnapshot() => jsonEncode({
    'form': _form,
    'library': encodeAnimationClipLibrary(_library, form: _form),
    'selectedClip': _selectedClip,
    'selectedFrame': _selectedFrame,
    'duration': _durationController.text,
    'region': _regionController.text,
    'offsetX': _offsetXController.text,
    'offsetY': _offsetYController.text,
    'eventType': _eventTypeController.text,
    'eventData': _eventDataController.text,
  });

  void _pushUndo(String snapshot) {
    _undoStack.add(snapshot);
    if (_undoStack.length > _maxHistoryEntries) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _flushCoalescedHistory() {
    _historyCoalesceTimer?.cancel();
    _historyCoalesceTimer = null;
    final before = _coalescedHistoryBefore;
    _coalescedHistoryBefore = null;
    if (before != null) _pushUndo(before);
  }

  void _syncHistoryBaseline() {
    _flushCoalescedHistory();
    _lastHistorySnapshot = _historySnapshot();
  }

  void _markDirty({bool coalesce = false}) {
    final currentSnapshot = _historySnapshot();
    final previousSnapshot = _lastHistorySnapshot;
    if (previousSnapshot == null) {
      _lastHistorySnapshot = currentSnapshot;
    } else if (previousSnapshot != currentSnapshot) {
      if (coalesce) {
        _coalescedHistoryBefore ??= previousSnapshot;
        _redoStack.clear();
        _historyCoalesceTimer?.cancel();
        if (_contentFromHistorySnapshot(_coalescedHistoryBefore!) ==
            _contentSnapshot()) {
          _coalescedHistoryBefore = null;
          _historyCoalesceTimer = null;
        } else {
          _historyCoalesceTimer = Timer(
            const Duration(milliseconds: 450),
            _flushCoalescedHistory,
          );
        }
      } else {
        _flushCoalescedHistory();
        _pushUndo(previousSnapshot);
      }
      _lastHistorySnapshot = currentSnapshot;
    }
    final isDirty = _contentSnapshot() != _savedContentSnapshot;
    setState(() => _dirty = isDirty);
    if (isDirty) {
      _scheduleRecovery();
    } else {
      _recoveryTimer?.cancel();
      _recoveryTimer = null;
      _recovery?.clear();
    }
  }

  void _undo() {
    _flushCoalescedHistory();
    if (_undoStack.isEmpty) return;
    final current = _historySnapshot();
    final previous = _undoStack.removeLast();
    _redoStack.add(current);
    if (_redoStack.length > _maxHistoryEntries) _redoStack.removeAt(0);
    _restoreHistorySnapshot(previous);
  }

  void _redo() {
    _flushCoalescedHistory();
    if (_redoStack.isEmpty) return;
    final current = _historySnapshot();
    final next = _redoStack.removeLast();
    _undoStack.add(current);
    if (_undoStack.length > _maxHistoryEntries) _undoStack.removeAt(0);
    _restoreHistorySnapshot(next);
  }

  void _restoreHistorySnapshot(String snapshot) {
    final value = jsonDecode(snapshot) as Map<String, dynamic>;
    _form = value['form'] as String;
    _library = parseAnimationClipLibrary(value['library']);
    final requestedClip = value['selectedClip'] as String?;
    _selectedClip = requestedClip != null && _library.containsKey(requestedClip)
        ? requestedClip
        : (_library.keys.isEmpty
              ? null
              : (_library.keys.toList()..sort()).first);
    final frameCount = (_clip?['frameRegions'] as List?)?.length ?? 0;
    _selectedFrame = frameCount == 0
        ? 0
        : (value['selectedFrame'] as int? ?? 0).clamp(0, frameCount - 1);
    _syncControllers();
    _durationController.text = value['duration'] as String? ?? '';
    _regionController.text = value['region'] as String? ?? '';
    _offsetXController.text = value['offsetX'] as String? ?? '';
    _offsetYController.text = value['offsetY'] as String? ?? '';
    _eventTypeController.text = value['eventType'] as String? ?? 'sfx';
    _eventDataController.text = value['eventData'] as String? ?? '';
    _playing = false;
    _enginePlaytest = false;
    _lastHistorySnapshot = _historySnapshot();
    final isDirty = _contentSnapshot() != _savedContentSnapshot;
    setState(() {
      _dirty = isDirty;
      _error = null;
    });
    if (isDirty) {
      _scheduleRecovery();
    } else {
      _recoveryTimer?.cancel();
      _recoveryTimer = null;
      _recovery?.clear();
    }
  }

  String _recoveryPayload() => jsonEncode({
    'form': _form,
    'library': encodeAnimationClipLibrary(_library, form: _form),
    'selectedClip': _selectedClip,
    'selectedFrame': _selectedFrame,
    'duration': _durationController.text,
    'region': _regionController.text,
    'offsetX': _offsetXController.text,
    'offsetY': _offsetYController.text,
    'eventType': _eventTypeController.text,
    'eventData': _eventDataController.text,
  });

  void _scheduleRecovery() {
    final recovery = _recovery;
    if (recovery == null) return;
    if (!_dirty) return;
    if (_recoveryTimer?.isActive ?? false) return;
    _recoveryTimer = Timer(const Duration(seconds: 2), () {
      _recoveryTimer = null;
      if (mounted && _dirty) {
        final saved = recovery.write(_recoveryPayload());
        if (!saved) {
          setState(() => _error = StudioStrings.t('clip.recoverySaveFailed'));
        } else if (_error?.startsWith(
              StudioStrings.t('clip.recoverySaveFailedShort'),
            ) ??
            false) {
          setState(() => _error = null);
        }
      }
    });
  }

  void _restoreRecoveryDraft() {
    final draft = _recoveryDraft;
    if (draft == null) return;
    try {
      final value = jsonDecode(draft) as Map<String, dynamic>;
      final libraryValue = value['library'];
      _form = value['form'] as String;
      _library = parseAnimationClipLibrary(libraryValue);
      _selectedClip = value['selectedClip'] as String?;
      if (_selectedClip == null || !_library.containsKey(_selectedClip)) {
        _selectedClip = _library.keys.isEmpty
            ? null
            : (_library.keys.toList()..sort()).first;
      }
      final frameCount = (_clip?['frameRegions'] as List?)?.length ?? 0;
      _selectedFrame = frameCount == 0
          ? 0
          : (value['selectedFrame'] as int? ?? 0).clamp(0, frameCount - 1);
      _syncControllers();
      _durationController.text = value['duration'] as String? ?? '';
      _regionController.text = value['region'] as String? ?? '';
      _offsetXController.text = value['offsetX'] as String? ?? '';
      _offsetYController.text = value['offsetY'] as String? ?? '';
      _eventTypeController.text = value['eventType'] as String? ?? 'sfx';
      _eventDataController.text = value['eventData'] as String? ?? '';
      _recoveryDraft = null;
      _markDirty();
    } on Object catch (error) {
      setState(
        () => _error = StudioStrings.t('clip.recoveryRestoreFailed', {
          'error': error,
        }),
      );
    }
  }

  void _discardRecoveryDraft() {
    _recovery?.clear();
    setState(() => _recoveryDraft = null);
  }

  void _reportDirty() {
    final current = _dirty;
    if (widget.onDirtyChanged == null || _lastReportedDirty == current) return;
    _lastReportedDirty = current;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _lastReportedDirty == current) {
        widget.onDirtyChanged?.call(current);
      }
    });
  }

  void _save() {
    if (widget.externalConflict || !(widget.canSave?.call(_dirty) ?? true)) {
      return;
    }
    final clip = _clip;
    if (clip == null) return;
    final duration = double.tryParse(_durationController.text.trim());
    if (duration == null || duration <= 0) {
      setState(() => _error = StudioStrings.t('clip.badDuration'));
      return;
    }
    clip['frameDurationSeconds'] = duration;
    try {
      final encoded = encodeAnimationClipLibrary(_library, form: _form);
      final text = encodeLevelJson(encoded);
      final target = File(widget.filePath);
      writeTextAtomically(target, text);
      setState(() {
        _dirty = false;
        _error = null;
        _recoveryDraft = null;
      });
      _savedContentSnapshot = _contentSnapshot();
      _lastHistorySnapshot = _historySnapshot();
      _recovery?.clear();
    } on Object catch (e) {
      setState(() => _error = StudioStrings.t('clip.saveFailed', {'error': e}));
    }
  }

  void _selectClip(String name) {
    setState(() {
      _selectedClip = name;
      _selectedFrame = 0;
      _playing = false;
      _syncControllers();
    });
    _syncHistoryBaseline();
  }

  void _selectFrame(int index) {
    setState(() {
      _selectedFrame = index;
      _playing = false;
      _syncControllers();
    });
    _syncHistoryBaseline();
  }

  void _addFrame() {
    final clip = _clip;
    if (clip == null) return;
    final region = _regionController.text.trim();
    if (region.isEmpty) return;
    final regions = List<String>.from(clip['frameRegions'] as List? ?? []);
    regions.add(region);
    clip['frameRegions'] = regions;
    ensureFrameOffsets(clip, 'frameOffsetsX');
    ensureFrameOffsets(clip, 'frameOffsetsY');
    ensureFrameEvents(clip);
    _regionController.clear();
    _selectedFrame = regions.length - 1;
    _syncControllers();
    _markDirty();
  }

  Future<void> _pickRegion({bool replaceSelected = false}) async {
    final root = widget.projectRoot;
    if (root == null || !mounted) return;
    final regions =
        (_clip?['frameRegions'] as List?)?.cast<String>() ?? const <String>[];
    final currentRegion = replaceSelected
        ? (regions.isEmpty
              ? null
              : regions[_selectedFrame.clamp(0, regions.length - 1)])
        : (_regionController.text.trim().isEmpty
              ? null
              : _regionController.text.trim());
    final picked = await showSpritePicker(
      context,
      projectRoot: root,
      index: AssetIndex.scan(root),
      currentAtlas: _atlasId,
      currentRegion: currentRegion,
    );
    if (picked == null || !mounted) return;
    setState(() => _atlasId = picked.$1);
    if (replaceSelected) {
      final clip = _clip;
      if (clip == null) return;
      final regions = List<String>.from(clip['frameRegions'] as List? ?? []);
      if (regions.isEmpty) {
        regions.add(picked.$2);
        clip['frameRegions'] = regions;
        ensureFrameOffsets(clip, 'frameOffsetsX');
        ensureFrameOffsets(clip, 'frameOffsetsY');
        ensureFrameEvents(clip);
        _selectedFrame = 0;
      } else {
        regions[_selectedFrame.clamp(0, regions.length - 1)] = picked.$2;
        clip['frameRegions'] = regions;
      }
      _syncControllers();
      _markDirty();
    } else {
      _regionController.text = picked.$2;
      setState(() {});
      _syncHistoryBaseline();
    }
  }

  void _removeFrame() {
    final clip = _clip;
    if (clip == null) return;
    final regions = List<String>.from(clip['frameRegions'] as List? ?? []);
    if (regions.isEmpty) return;
    final i = _selectedFrame.clamp(0, regions.length - 1);
    regions.removeAt(i);
    final ox = List<double>.from(
      (clip['frameOffsetsX'] as List?)?.map((e) => (e as num).toDouble()) ?? [],
    );
    final oy = List<double>.from(
      (clip['frameOffsetsY'] as List?)?.map((e) => (e as num).toDouble()) ?? [],
    );
    final ev = List<List<Map<String, dynamic>>>.from(
      ((clip['frameEvents'] as List?) ?? []).map(
        (f) => [
          for (final e in (f as List)) Map<String, dynamic>.from(e as Map),
        ],
      ),
    );
    if (i < ox.length) ox.removeAt(i);
    if (i < oy.length) oy.removeAt(i);
    if (i < ev.length) ev.removeAt(i);
    clip['frameRegions'] = regions;
    clip['frameOffsetsX'] = ox;
    clip['frameOffsetsY'] = oy;
    clip['frameEvents'] = ev;
    _selectedFrame = regions.isEmpty ? 0 : i.clamp(0, regions.length - 1);
    _syncControllers();
    _markDirty();
  }

  void _applyPivot() {
    final clip = _clip;
    if (clip == null) return;
    final ox = double.tryParse(_offsetXController.text.trim());
    final oy = double.tryParse(_offsetYController.text.trim());
    if (ox == null || oy == null) {
      setState(() => _error = StudioStrings.t('clip.badPivot'));
      return;
    }
    setClipFramePivot(
      clip,
      frameIndex: _selectedFrame,
      offsetX: ox,
      offsetY: oy,
    );
    _markDirty();
  }

  void _addEvent([int? frameIndex]) {
    final clip = _clip;
    if (clip == null) return;
    if (frameIndex != null) {
      _selectedFrame = frameIndex;
      _syncControllers();
      _syncHistoryBaseline();
    }
    final type = _eventTypeController.text.trim();
    if (type.isEmpty) return;
    Map<String, dynamic> data = const {};
    final raw = _eventDataController.text.trim();
    if (raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) {
          setState(() => _error = StudioStrings.t('clip.badEventData'));
          return;
        }
        data = Map<String, dynamic>.from(decoded);
      } on Object {
        setState(() => _error = StudioStrings.t('clip.badEventData'));
        return;
      }
    }
    setClipFrameEvent(clip, frameIndex: _selectedFrame, type: type, data: data);
    _eventDataController.clear();
    _markDirty();
  }

  void _removeEvent(int index) {
    final clip = _clip;
    if (clip == null) return;
    final frames = ensureFrameEvents(clip);
    if (index < 0 || index >= frames[_selectedFrame].length) return;
    frames[_selectedFrame].removeAt(index);
    _markDirty();
  }

  void _toggleLoop(bool? value) {
    final clip = _clip;
    if (clip == null || value == null) return;
    clip['loop'] = value;
    _markDirty();
  }

  Widget _iconAction(
    BuildContext context, {
    required String keyName,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    bool selected = false,
  }) => KeyedSubtree(
    key: Key(keyName),
    child: context.zarvanUi.iconButton(
      tooltip: tooltip,
      icon: icon,
      onPressed: onPressed,
      selected: selected,
    ),
  );

  Widget _workspaceFrame({
    required Widget child,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  }) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: context.zarvanUi.surface(padding: padding, child: child),
  );

  @override
  Widget build(BuildContext context) {
    _reportDirty();
    if (_error != null && _library.isEmpty) {
      return Center(key: const Key('clip-error'), child: Text(_error!));
    }
    final clip = _clip;
    final names = _library.keys.toList()..sort();
    final regions =
        (clip?['frameRegions'] as List?)?.cast<String>() ?? const <String>[];
    final events = (clip != null && regions.isNotEmpty)
        ? ensureFrameEvents(clip)[_selectedFrame.clamp(0, regions.length - 1)]
        : const <Map<String, dynamic>>[];

    return Directionality(
      textDirection: StudioStrings.isRtl
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: CallbackShortcuts(
        bindings: ShortcutMap.current.bindings({
          StudioAction.save: _save,
          StudioAction.levelUndo: _undo,
          StudioAction.levelRedo: _redo,
        }),
        child: Column(
          key: const Key('clip-editor'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: _workspaceFrame(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: context.zarvanUi.sectionHeader(
                          title: widget.filePath
                              .split(Platform.pathSeparator)
                              .last,
                          trailing: _dirty
                              ? KeyedSubtree(
                                  key: const Key('clip-dirty'),
                                  child: context.zarvanUi.badge(
                                    label: StudioStrings.t('clip.unsaved'),
                                    tone: ZarvanStatusTone.warning,
                                    icon: Icons.circle,
                                  ),
                                )
                              : null,
                        ),
                      ),
                      KeyedSubtree(
                        key: const Key('clip-undo'),
                        child: context.zarvanUi.iconButton(
                          tooltip: StudioStrings.t('clip.undo', {
                            'shortcut': formatShortcut(
                              ShortcutMap.current.bindingFor(
                                StudioAction.levelUndo,
                              ),
                            ),
                          }),
                          onPressed:
                              _undoStack.isEmpty &&
                                  _coalescedHistoryBefore == null
                              ? null
                              : _undo,
                          icon: Icons.undo,
                        ),
                      ),
                      KeyedSubtree(
                        key: const Key('clip-redo'),
                        child: context.zarvanUi.iconButton(
                          tooltip: StudioStrings.t('clip.redo', {
                            'shortcut': formatShortcut(
                              ShortcutMap.current.bindingFor(
                                StudioAction.levelRedo,
                              ),
                            ),
                          }),
                          onPressed: _redoStack.isEmpty ? null : _redo,
                          icon: Icons.redo,
                        ),
                      ),
                      KeyedSubtree(
                        key: const Key('clip-save'),
                        child: context.zarvanUi.iconButton(
                          tooltip: StudioStrings.t('clip.save'),
                          onPressed: widget.externalConflict ? null : _save,
                          icon: Icons.save_outlined,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_error != null)
              Material(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_error!, key: const Key('clip-banner-error')),
                ),
              ),
            if (_recoveryDraft != null)
              MaterialBanner(
                key: const Key('clip-recovery-banner'),
                content: Text(StudioStrings.t('clip.recoveryAvailable')),
                actions: [
                  KeyedSubtree(
                    key: const Key('clip-recovery-restore'),
                    child: context.zarvanUi.button(
                      variant: ZarvanActionVariant.secondary,
                      onPressed: _restoreRecoveryDraft,
                      child: Text(StudioStrings.t('common.restore')),
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('clip-recovery-discard'),
                    child: context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      onPressed: _discardRecoveryDraft,
                      child: Text(StudioStrings.t('common.discard')),
                    ),
                  ),
                ],
              ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (names.length > 1)
                    SizedBox(
                      width: 160,
                      child: _workspaceFrame(
                        child: ListView(
                          key: const Key('clip-list'),
                          children: [
                            for (final name in names)
                              KeyedSubtree(
                                key: Key('clip-pick-$name'),
                                child: context.zarvanUi.listRow(
                                  leading: const Icon(Icons.animation_outlined),
                                  title: name,
                                  selected: name == _selectedClip,
                                  onPressed: () => _selectClip(name),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (names.length > 1) const SizedBox(width: 8),
                  Expanded(
                    child: clip == null
                        ? Center(child: Text(StudioStrings.t('clip.empty')))
                        : _buildClipBody(context, clip, regions, events),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClipBody(
    BuildContext context,
    Map<String, dynamic> clip,
    List<String> regions,
    List<Map<String, dynamic>> events,
  ) {
    final root = widget.projectRoot;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 860;
          return Flex(
            direction: compact ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: compact ? 7 : 3,
                child: _workspaceFrame(
                  padding: const EdgeInsets.all(12),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            SizedBox(
                              width: 140,
                              child: context.zarvanUi.textField(
                                key: const Key('clip-duration'),
                                controller: _durationController,
                                hintText: '',
                                labelText: StudioStrings.t('clip.duration'),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => _markDirty(coalesce: true),
                              ),
                            ),
                            SizedBox(
                              width: 150,
                              child: KeyedSubtree(
                                key: const Key('clip-loop'),
                                child: context.zarvanUi.toggle(
                                  label: StudioStrings.t('clip.loop'),
                                  value: clip['loop'] as bool? ?? true,
                                  onChanged: (value) => _toggleLoop(value),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (regions.isNotEmpty)
                          ClipEventTimeline(
                            key: const Key('clip-timeline'),
                            regions: regions,
                            frameEvents: ensureFrameEvents(clip),
                            selectedFrame: _selectedFrame,
                            onSelectFrame: _selectFrame,
                            onAddEventAt: (i) => _addEvent(i),
                          )
                        else
                          Text(
                            StudioStrings.t('clip.frames'),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        const SizedBox(height: 8),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final input = context.zarvanUi.textField(
                              key: const Key('clip-region-input'),
                              controller: _regionController,
                              hintText: '',
                              labelText: StudioStrings.t('clip.regionName'),
                              onSubmitted: (_) => _addFrame(),
                            );
                            final actions = <Widget>[
                              if (root != null)
                                _iconAction(
                                  context,
                                  keyName: 'clip-pick-region',
                                  tooltip: StudioStrings.t('clip.pickRegion'),
                                  onPressed: () => _pickRegion(),
                                  icon: Icons.grid_on_outlined,
                                ),
                              _iconAction(
                                context,
                                keyName: 'clip-add-frame',
                                tooltip: StudioStrings.t('clip.addFrame'),
                                onPressed: _addFrame,
                                icon: Icons.add,
                              ),
                              if (root != null)
                                _iconAction(
                                  context,
                                  keyName: 'clip-replace-region',
                                  tooltip: StudioStrings.t(
                                    'clip.replaceRegion',
                                  ),
                                  onPressed: () =>
                                      _pickRegion(replaceSelected: true),
                                  icon: Icons.image_search_outlined,
                                ),
                              _iconAction(
                                context,
                                keyName: 'clip-remove-frame',
                                tooltip: StudioStrings.t('clip.removeFrame'),
                                onPressed: regions.isEmpty
                                    ? null
                                    : _removeFrame,
                                icon: Icons.remove,
                              ),
                            ];
                            if (constraints.maxWidth < 520) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  input,
                                  Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: actions,
                                    ),
                                  ),
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: input),
                                ...actions,
                              ],
                            );
                          },
                        ),
                        if (regions.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            StudioStrings.t('clip.pivot'),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              SizedBox(
                                width: 100,
                                child: context.zarvanUi.textField(
                                  key: const Key('clip-offset-x'),
                                  controller: _offsetXController,
                                  hintText: '',
                                  labelText: 'X',
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                        signed: true,
                                      ),
                                ),
                              ),
                              SizedBox(
                                width: 100,
                                child: context.zarvanUi.textField(
                                  key: const Key('clip-offset-y'),
                                  controller: _offsetYController,
                                  hintText: '',
                                  labelText: 'Y',
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                        signed: true,
                                      ),
                                ),
                              ),
                              KeyedSubtree(
                                key: const Key('clip-apply-pivot'),
                                child: context.zarvanUi.button(
                                  variant: ZarvanActionVariant.secondary,
                                  onPressed: _applyPivot,
                                  child: Text(
                                    StudioStrings.t('clip.applyPivot'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            StudioStrings.t('clip.events'),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          SizedBox(
                            height: 150,
                            child: ListView.builder(
                              key: const Key('clip-events'),
                              itemCount: events.length,
                              itemBuilder: (context, i) {
                                final e = events[i];
                                final data = e['data'];
                                return KeyedSubtree(
                                  key: Key('clip-event-$i'),
                                  child: context.zarvanUi.listRow(
                                    leading: const Icon(
                                      Icons.bolt_outlined,
                                      size: 18,
                                    ),
                                    title: '${e['type']}',
                                    subtitle: data == null ? null : '$data',
                                    trailing: _iconAction(
                                      context,
                                      keyName: 'clip-event-remove-$i',
                                      tooltip: StudioStrings.t(
                                        'clip.removeEvent',
                                      ),
                                      icon: Icons.close,
                                      onPressed: () => _removeEvent(i),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          Row(
                            children: [
                              SizedBox(
                                width: 100,
                                child: context.zarvanUi.textField(
                                  key: const Key('clip-event-type'),
                                  controller: _eventTypeController,
                                  hintText: '',
                                  labelText: StudioStrings.t('clip.eventType'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: context.zarvanUi.textField(
                                  key: const Key('clip-event-data'),
                                  controller: _eventDataController,
                                  labelText: StudioStrings.t('clip.eventData'),
                                  hintText: '{"id":"swing"}',
                                ),
                              ),
                              _iconAction(
                                context,
                                keyName: 'clip-add-event',
                                tooltip: StudioStrings.t('clip.addEvent'),
                                onPressed: _addEvent,
                                icon: Icons.add,
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (root != null) ...[
                SizedBox(width: compact ? 0 : 12, height: compact ? 12 : 0),
                Expanded(
                  flex: compact ? 3 : 2,
                  child: _workspaceFrame(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        context.zarvanUi.sectionHeader(
                          title: StudioStrings.t('clip.preview'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _iconAction(
                                context,
                                keyName: 'clip-pick-atlas',
                                tooltip: StudioStrings.t('clip.pickAtlas'),
                                onPressed: () => _pickRegion(),
                                icon: Icons.collections_outlined,
                              ),
                              _iconAction(
                                context,
                                keyName: 'clip-engine-playtest',
                                tooltip: StudioStrings.t('clip.enginePlaytest'),
                                onPressed: _atlasId == null || regions.isEmpty
                                    ? null
                                    : () => setState(() {
                                        _enginePlaytest = !_enginePlaytest;
                                        if (_enginePlaytest) {
                                          _playing = false;
                                          _playtestRevision++;
                                        }
                                      }),
                                icon: _enginePlaytest
                                    ? Icons.videogame_asset
                                    : Icons.videogame_asset_outlined,
                                selected: _enginePlaytest,
                              ),
                              if (_enginePlaytest)
                                _iconAction(
                                  context,
                                  keyName: 'clip-playtest-restart',
                                  tooltip: StudioStrings.t(
                                    'clip.playtestRestart',
                                  ),
                                  onPressed: () =>
                                      setState(() => _playtestRevision++),
                                  icon: Icons.refresh,
                                )
                              else ...[
                                _iconAction(
                                  context,
                                  keyName: 'clip-onion',
                                  tooltip: StudioStrings.t('clip.onionSkin'),
                                  onPressed: () =>
                                      setState(() => _onionSkin = !_onionSkin),
                                  icon: _onionSkin
                                      ? Icons.filter_none
                                      : Icons.filter_none_outlined,
                                  selected: _onionSkin,
                                ),
                                _iconAction(
                                  context,
                                  keyName: 'clip-play',
                                  tooltip: _playing
                                      ? StudioStrings.t('clip.pause')
                                      : StudioStrings.t('clip.play'),
                                  onPressed: regions.isEmpty
                                      ? null
                                      : () => setState(
                                          () => _playing = !_playing,
                                        ),
                                  icon: _playing
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                  selected: _playing,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (_atlasId != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              StudioStrings.t('clip.atlasLabel', {
                                'id': _atlasId!,
                              }),
                              key: const Key('clip-atlas-label'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        Expanded(
                          child: _enginePlaytest && _atlasId != null
                              ? ClipPlaytest(
                                  key: const Key('clip-playtest-widget'),
                                  projectRoot: root,
                                  clip: clip,
                                  atlasId: _atlasId!,
                                  revision: _playtestRevision,
                                )
                              : ClipPreview(
                                  key: const Key('clip-preview-widget'),
                                  projectRoot: root,
                                  clip: clip,
                                  atlasId: _atlasId,
                                  selectedFrame: _selectedFrame,
                                  playing: _playing,
                                  onionSkin: _onionSkin,
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
