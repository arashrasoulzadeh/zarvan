import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart'
    show
        AtlasRegistry,
        Camera,
        EngineView,
        FrameStats,
        GameConfig,
        ShaderPostFx,
        ShaderPostProcessed,
        SpriteAtlas;
import 'package:flutter/services.dart';
import 'package:zarvan_studio/studio_extensions.dart' show PreviewInputControl;
import 'package:zarvan_studio/studio_ui.dart';

import '../level/level_geometry.dart';
import '../level/variable_editor.dart';
import '../textures/atlas_catalog.dart';
import 'profiler_panel.dart';
import 'performance_capture.dart';
import 'runtime_inspector.dart';
import 'preview_world.dart';
import '../prefs/strings.dart';

/// The game actions the preview's controls send, keyed by the names the platformer
/// input system listens for.
final _leftKeys = {LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.keyA};
final _rightKeys = {LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.keyD};
final _jumpKeys = {
  LogicalKeyboardKey.space,
  LogicalKeyboardKey.arrowUp,
  LogicalKeyboardKey.keyW,
};

/// Runs the level in the engine and draws it. Starts with [running] true and
/// rebuilds the world from the document each time it starts, so every play shows
/// the level as it is now.
///
/// Uses the engine's runtime [EngineView] for rendering and stepping. Controls:
/// arrow keys or A/D to move, Space or W to jump, and on-screen Left, Jump, and
/// Right buttons for the same actions. Fit width scales the whole level to the
/// window's width, so a wide level can be seen at once.
class PreviewView extends StatefulWidget {
  final LevelDocument document;
  final bool running;
  final bool autofocus;

  /// The project whose atlas catalog supplies the art. Null draws plain shapes only.
  final String? projectRoot;

  const PreviewView({
    super.key,
    required this.document,
    required this.running,
    this.autofocus = true,
    this.projectRoot,
  });

  @override
  State<PreviewView> createState() => _PreviewViewState();
}

class _PreviewViewState extends State<PreviewView> with WidgetsBindingObserver {
  final FocusNode _focus = FocusNode();
  final Set<String> _held = {};
  PreviewWorld? _preview;
  String? _error;
  bool _fitWidth = true;
  bool _textures = true;
  bool _profiler = false;
  bool _variables = false;
  bool _liveReload = true;
  bool _atlasPolling = false;
  Timer? _assetTimer;
  Map<String, SpriteAtlas> _atlases = const {};
  final AtlasRegistry _atlasRegistry = AtlasRegistry();
  final AtlasRegistry _emptyAtlasRegistry = AtlasRegistry();
  int _atlasLoadGeneration = 0;
  String? _atlasFingerprint;
  final Camera _camera = Camera();
  final FrameStats _frameStats = FrameStats();
  final ValueNotifier<int> _profilerRevision = ValueNotifier(0);
  late GameConfig _gameConfig;
  String? _configError;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    _gameConfig = _readGameConfig();
    _appResumed =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _focus.addListener(_clearHeldActionsWhenUnfocused);
    if (widget.running) {
      _start();
    }
    _loadAtlases();
    _assetTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!_liveReload ||
          !widget.running ||
          _atlasPolling ||
          widget.projectRoot == null) {
        return;
      }
      _atlasPolling = true;
      try {
        await _loadAtlases();
      } on Object catch (error) {
        if (mounted) setState(() => _error = 'Asset reload failed: $error');
      } finally {
        _atlasPolling = false;
      }
    });
  }

  GameConfig _readGameConfig() {
    _configError = null;
    final root = widget.projectRoot;
    if (root != null) {
      final file = File(
        '$root${Platform.pathSeparator}assets${Platform.pathSeparator}game_config.json',
      );
      if (file.existsSync()) {
        try {
          final decoded = jsonDecode(file.readAsStringSync());
          if (decoded is! Map<String, dynamic>) {
            throw const FormatException('Expected a JSON object.');
          }
          return GameConfig.fromJson(decoded);
        } on Object catch (error) {
          _configError = 'Could not read assets/game_config.json: $error';
        }
      }
    }
    return GameConfig(worldWidth: 4000, worldHeight: 4000);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) return;
    setState(() => _appResumed = resumed);
    if (!resumed && _gameConfig.pauseOnBackground) {
      _clearHeldActions();
    }
  }

  Future<void> _loadAtlases() async {
    final generation = ++_atlasLoadGeneration;
    final root = widget.projectRoot;
    if (root == null) {
      _releaseAtlases();
      _atlases = const {};
      return;
    }
    final catalog = AtlasCatalog.read(root);
    final entries = Map<String, AtlasEntry>.of(catalog.entries);
    final packedId = _gameConfig.packedAtlasId;
    final packedImage = _gameConfig.packedAtlasImage;
    final packedManifest = _gameConfig.packedAtlasManifest;
    if (packedId != null &&
        packedId.isNotEmpty &&
        packedImage != null &&
        packedImage.isNotEmpty &&
        packedManifest != null &&
        packedManifest.isNotEmpty &&
        !entries.containsKey(packedId)) {
      entries[packedId] = AtlasEntry(
        image: packedImage,
        manifest: packedManifest,
      );
    }
    final resolvedCatalog = AtlasCatalog(entries);
    final fingerprint = resolvedCatalog.fileFingerprint(root);
    if (fingerprint != null &&
        fingerprint == _atlasFingerprint &&
        _atlases.length == entries.length) {
      return;
    }
    final loaded = await resolvedCatalog.load(root);
    if (!mounted ||
        generation != _atlasLoadGeneration ||
        root != widget.projectRoot) {
      for (final atlas in loaded.values) {
        atlas.image.dispose();
      }
      return;
    }
    _releaseAtlases();
    for (final entry in loaded.entries) {
      _atlasRegistry.register(entry.key, entry.value);
    }
    _atlasFingerprint =
        loaded.length == entries.length &&
            fingerprint == resolvedCatalog.fileFingerprint(root)
        ? fingerprint
        : null;
    setState(() => _atlases = loaded);
  }

  void _releaseAtlases() {
    _atlasFingerprint = null;
    for (final id in _atlases.keys) {
      _atlasRegistry.unregister(id);
    }
  }

  void _clearHeldActions() {
    final inputController = _preview?.runtime.inputController;
    if (inputController != null) {
      for (final action in List<String>.of(
        inputController.state.pressedActions,
      )) {
        inputController.setAction(action, false);
      }
    }
    _held.clear();
    _preview?.pressActions(const {});
  }

  void _clearHeldActionsWhenUnfocused() {
    if (_focus.hasFocus) return;
    final input = _preview?.input;
    if (_held.isEmpty && (input?.pressedActions.isEmpty ?? true)) return;
    _clearHeldActions();
  }

  @override
  void didUpdateWidget(PreviewView old) {
    super.didUpdateWidget(old);
    if (widget.projectRoot != old.projectRoot) {
      _configError = null;
      _gameConfig = _readGameConfig();
      _releaseAtlases();
      _atlases = const {};
      _preview?.world.dispose();
      _preview = null;
      _error = null;
      if (widget.running) {
        _start(rebuild: true, reloadProjectConfig: false);
      }
      _loadAtlases();
    } else if (widget.running && !old.running) {
      _start(rebuild: true, reloadAtlases: true);
    } else if (widget.running &&
        _liveReload &&
        !(_preview?.matchesDocument(widget.document) ?? false)) {
      if (!(_preview?.tryApplyDocument(widget.document) ?? false)) {
        _start(rebuild: true, reloadProjectConfig: false);
      }
    }
  }

  @override
  void dispose() {
    _assetTimer?.cancel();
    _preview?.world.dispose();
    _atlasLoadGeneration++;
    _releaseAtlases();
    _focus.removeListener(_clearHeldActionsWhenUnfocused);
    WidgetsBinding.instance.removeObserver(this);
    _focus.dispose();
    _profilerRevision.dispose();
    super.dispose();
  }

  void _start({
    bool rebuild = false,
    bool reloadProjectConfig = true,
    bool reloadAtlases = false,
  }) {
    // The game configuration can be edited in the same project workspace while
    // Preview is open. Re-read it for every run so a restart uses the settings
    // that the game runtime would load now.
    if (reloadProjectConfig) _gameConfig = _readGameConfig();
    if (reloadAtlases) _loadAtlases();
    if (_configError != null) {
      _error = _configError;
      return;
    }
    try {
      _preview?.world.dispose();
      _preview = null;
      _preview = PreviewWorld.of(
        widget.document,
        width: _gameConfig.worldWidth,
        height: _gameConfig.worldHeight,
      );
      if (_preview!.runtime.viewportConfig != null ||
          _preview!.runtime.camera != null) {
        _fitWidth = false;
      }
      _error = null;
    } on Object catch (e) {
      _error = 'The level could not be run: $e';
      return;
    }
    _held.clear();
    _camera
      ..x = 0
      ..y = 0
      ..zoom = 1;
    final runtime = _preview!.runtime;
    final shakeIntensity = runtime.screenShakeIntensity;
    if (runtime.camera == null) {
      _camera.shakeIntensity = shakeIntensity ?? 1.0;
    } else if (shakeIntensity != null) {
      runtime.camera!.shakeIntensity = shakeIntensity;
    }
    _focus.requestFocus();
    if (rebuild && mounted) setState(() {});
  }

  /// The game action a key stands for, or null when it is not a control.
  String? _actionFor(LogicalKeyboardKey key) {
    if (_leftKeys.contains(key)) return 'left';
    if (_rightKeys.contains(key)) return 'right';
    if (_jumpKeys.contains(key)) return 'jump';
    return null;
  }

  void _hold(String action, bool down) {
    setState(() {
      if (down) {
        _held.add(action);
      } else {
        _held.remove(action);
      }
    });
    final inputController = _preview?.runtime.inputController;
    if (inputController != null) {
      inputController.setAction(action, down);
    } else {
      _preview?.pressActions(Set.of(_held));
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final inputController = _preview?.runtime.inputController;
    if (inputController != null) {
      return inputController.handleKeyEvent(event);
    }
    final action = _actionFor(event.logicalKey);
    if (action == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent) _hold(action, true);
    if (event is KeyUpEvent) _hold(action, false);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      return Center(child: Text(error, key: const Key('preview-error')));
    }
    final preview = _preview;
    if (preview == null) {
      return Center(
        child: Text(
          StudioStrings.t('preview_view.press_play_to_run_the_level'),
        ),
      );
    }

    final visible = TickerMode.valuesOf(context).enabled;
    final geometry = LevelGeometry.of(widget.document);
    return Focus(
      focusNode: _focus,
      autofocus: widget.autofocus,
      onKeyEvent: _onKey,
      child: Column(
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Controls(
                    inputControls: preview.runtime.inputControls,
                    fitWidth: _fitWidth,
                    fitWidthEnabled:
                        preview.runtime.viewportConfig == null &&
                        preview.runtime.camera == null,
                    onFitChanged: (value) => setState(() => _fitWidth = value),
                    textures: _textures,
                    hasTextures: _atlases.isNotEmpty,
                    onTexturesChanged: (value) =>
                        setState(() => _textures = value),
                    profiler: _profiler,
                    onProfilerChanged: (value) =>
                        setState(() => _profiler = value),
                    onHold: _hold,
                  ),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: () =>
                            setState(() => _liveReload = !_liveReload),
                        child: Text(
                          _liveReload ? 'Live reload on' : 'Live reload off',
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            _start(rebuild: true, reloadAtlases: true),
                        child: const Text('Restart preview'),
                      ),
                      TextButton(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => PerformanceCapture(
                            world: preview.world,
                            frames: _frameStats,
                          ),
                        ),
                        child: const Text('Capture performance'),
                      ),
                      TextButton(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) =>
                              RuntimeInspector(world: preview.world),
                        ),
                        child: const Text('Inspect runtime'),
                      ),
                    ],
                  ),
                  if (preview.world.variables?.definitions.isNotEmpty ?? false)
                    TextButton(
                      onPressed: () => setState(() => _variables = !_variables),
                      child: Text(
                        StudioStrings.isRtl
                            ? 'بازرسی متغیرها'
                            : 'Inspect variables',
                      ),
                    ),
                  if (_variables && preview.world.variables != null)
                    SizedBox(
                      height: 180,
                      child: VariableLivePanel(
                        key: ValueKey(preview),
                        world: preview.world,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final levelWidth = _levelWidth(geometry);
                final runtime = preview.runtime;
                final scale = _fitWidth && levelWidth > 0
                    ? constraints.maxWidth / levelWidth
                    : 1.0;
                final camera = runtime.camera;
                if (camera == null) {
                  _camera
                    ..zoom = scale
                    ..x = scale == 0 ? 0 : constraints.maxWidth / (2 * scale)
                    ..y = scale == 0 ? 0 : constraints.maxHeight / (2 * scale);
                }
                final scene = EngineView(
                  key: ValueKey(preview),
                  world: preview.world,
                  atlasRegistry: _textures
                      ? _atlasRegistry
                      : _emptyAtlasRegistry,
                  camera: camera ?? _camera,
                  cameraFollowEntity: !_fitWidth || levelWidth == 0
                      ? runtime.cameraFollowEntity
                      : null,
                  cameraRig: runtime.cameraRig,
                  viewportConfig: runtime.viewportConfig,
                  backgroundColor:
                      runtime.backgroundColor ?? _gameConfig.backgroundColor,
                  ambientBrightness:
                      runtime.ambientBrightness ??
                      _gameConfig.ambientBrightness,
                  dayNightCycle: runtime.dayNightCycle,
                  autoGpuShadows: runtime.autoGpuShadows ?? true,
                  colorblindMode: runtime.colorblindMode ?? 'none',
                  onWorldTap: runtime.onWorldTap,
                  onWorldPointerDown: runtime.onWorldPointerDown,
                  onWorldDrag: runtime.onWorldDrag,
                  showFpsOverlay: _gameConfig.showFpsOverlay,
                  showColliderDebug: _gameConfig.showColliderDebug,
                  showPerformanceOverlay: _gameConfig.showPerformanceOverlay,
                  showAutoTileBitmask:
                      _gameConfig.showAutoTileBitmask ||
                      runtime.showAutoTileBitmask,
                  maxFps: _gameConfig.maxFps,
                  fixedTimestepSeconds: _gameConfig.fixedTimestepSeconds,
                  singlePassLighting: _gameConfig.singlePassLighting,
                  frameStats: _frameStats,
                  paused:
                      !widget.running ||
                      !visible ||
                      (_gameConfig.pauseOnBackground && !_appResumed),
                  onPostTick: runtime.onPostTick == null && !_profiler
                      ? null
                      : (dt, world) {
                          runtime.onPostTick?.call(dt, world);
                          if (_profiler && mounted) {
                            _profilerRevision.value++;
                          }
                        },
                );
                final postFx = runtime.postFx;
                final canvas = postFx == null
                    ? scene
                    : ValueListenableBuilder<ShaderPostFx>(
                        valueListenable: postFx,
                        builder: (context, fx, child) =>
                            ShaderPostProcessed(fx: fx, child: child!),
                        child: scene,
                      );
                return ClipRect(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: KeyedSubtree(
                          key: const Key('preview-canvas'),
                          child: canvas,
                        ),
                      ),
                      if (_profiler && preview.world.profiler != null)
                        Positioned(
                          top: 8,
                          right: 8,
                          // Refresh the overlay without rebuilding the editor
                          // geometry, controls or engine view on every tick.
                          child: ValueListenableBuilder<int>(
                            valueListenable: _profilerRevision,
                            builder: (context, revision, child) =>
                                ProfilerPanel(
                                  profiler: preview.world.profiler!,
                                  frameStats: _frameStats,
                                ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Width of the level in world units, from its tile map, or 0 when there is none.
  double _levelWidth(LevelGeometry geometry) {
    final map = geometry.tileMap;
    if (map == null) return 0;
    return map.cols * map.tileWidth;
  }
}

/// The toolbar above the preview: on-screen movement buttons, texture and camera
/// controls, and the engine profiler.
class _Controls extends StatelessWidget {
  final List<PreviewInputControl>? inputControls;
  final bool fitWidth;
  final bool fitWidthEnabled;
  final ValueChanged<bool> onFitChanged;
  final bool textures;
  final bool hasTextures;
  final ValueChanged<bool> onTexturesChanged;
  final bool profiler;
  final ValueChanged<bool> onProfilerChanged;
  final void Function(String action, bool down) onHold;

  const _Controls({
    required this.inputControls,
    required this.fitWidth,
    required this.fitWidthEnabled,
    required this.onFitChanged,
    required this.textures,
    required this.hasTextures,
    required this.onTexturesChanged,
    required this.profiler,
    required this.onProfilerChanged,
    required this.onHold,
  });

  @override
  Widget build(BuildContext context) {
    final visibleControls =
        inputControls ??
        [
          PreviewInputControl(
            action: 'left',
            label: StudioStrings.t('preview_view.control.left'),
          ),
          PreviewInputControl(
            action: 'jump',
            label: StudioStrings.t('preview_view.control.jump'),
          ),
          PreviewInputControl(
            action: 'right',
            label: StudioStrings.t('preview_view.control.right'),
          ),
        ];
    return Padding(
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var index = 0; index < visibleControls.length; index++) ...[
              if (index > 0) const SizedBox(width: 8),
              _HoldButton(
                key: Key('control-${visibleControls[index].action}'),
                label: visibleControls[index].label,
                action: visibleControls[index].action,
                onHold: onHold,
                icon: visibleControls[index].icon,
              ),
            ],
            const SizedBox(width: 16),
            Text(StudioStrings.t('preview_view.fit_width')),
            context.zarvanUi.switchControl(
              key: const Key('fit-width'),
              label: StudioStrings.t('preview_view.fit_width'),
              value: fitWidth,
              onChanged: fitWidthEnabled ? onFitChanged : null,
            ),
            const SizedBox(width: 8),
            Text(
              StudioStrings.t(
                hasTextures
                    ? 'preview_view.textures'
                    : 'preview_view.textures_none_declared',
              ),
            ),
            context.zarvanUi.switchControl(
              key: const Key('textures'),
              label: StudioStrings.t('preview_view.textures'),
              value: textures && hasTextures,
              onChanged: hasTextures ? onTexturesChanged : null,
            ),
            const SizedBox(width: 8),
            Text(StudioStrings.t('preview_view.profiler')),
            context.zarvanUi.switchControl(
              key: const Key('profiler-toggle'),
              label: StudioStrings.t('preview_view.profiler'),
              value: profiler,
              onChanged: onProfilerChanged,
            ),
          ],
        ),
      ),
    );
  }
}

/// A button that counts as held while it is pressed, like the key it stands for.
class _HoldButton extends StatelessWidget {
  final String label;
  final String action;
  final IconData? icon;
  final void Function(String action, bool down) onHold;

  const _HoldButton({
    super.key,
    required this.label,
    required this.action,
    required this.onHold,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => onHold(action, true),
      onPointerUp: (_) => onHold(action, false),
      onPointerCancel: (_) => onHold(action, false),
      child: context.zarvanUi.button(
        variant: ZarvanActionVariant.secondary,
        onPressed: () {},
        icon: icon,
        child: Text(label),
      ),
    );
  }
}
