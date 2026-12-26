import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart'
    show registerPhysicsComponents, installTriggerZones;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kReleaseMode;
import 'package:flutter/animation.dart' as flutter_animation show Tween;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show AssetBundle, FontLoader, rootBundle;
import 'zarvan_asset_bundle.dart';
import 'zarvan_remote_asset_bundle.dart';
import 'loading_controller.dart';
import 'game_network.dart';
import 'loading_pipeline.dart';

import 'package:zarvan_rendering/zarvan_rendering.dart' hide Text;
import 'game_config.dart';
import '../input/input.dart';
import '../ui/splash_screen.dart';
import '../ui/loading_overlay.dart';
import '../input/on_screen_controls.dart';
import '../register_components.dart';
import 'scene.dart';
import 'startup_timeline.dart';
import 'scene_transition.dart';
import 'snapshot_transition.dart';
import 'localization_flutter.dart';

/// The top-level entry point a game implements. Extend this instead of
/// hand-wiring `World`/`Ticker`/`CustomPaint` yourself — `runGame` handles
/// orientation, asset loading, app-lifecycle pause/resume, scene
/// switching, and the render loop; you only define *what* the game is.
abstract class Game {
  Game({GameNetwork? network}) : _network = network;

  /// Opens every local Zarvan pack during the initial loading screen and
  /// retains their compressed bytes in memory. Defaults to lazy loading.
  bool get preloadAllZarvanAssetPacks => false;

  GameNetwork? _network;

  /// Shared HTTP transport for this game's scenes and compatible SDKs.
  ///
  /// `network.getClient()` returns a standard `package:http` client. Requests
  /// remain background work by default; pass `loadingLabel` or use
  /// `network.withLoading` when a wait should show the loading overlay.
  GameNetwork get network => _network ??= GameNetwork();

  /// Shared delayed overlay controller once this game is attached to a runner.
  /// Custom loading screens and SDKs can inspect or track active operations.
  LoadingController? get loadingController => _network?.loadingController;

  /// Preparation tasks to run whenever [scene] loads, after its asset bundle
  /// is available and before [Scene.populate]. Dependencies allow the runner
  /// to parallelize independent work and order tasks that rely on each other.
  List<GameLoadStep> loadingSteps(Scene scene) => const [];

  /// Maximum number of independent [loadingSteps] and scene steps to run at
  /// once. Defaults to four.
  int get maxParallelLoadingSteps => 4;

  GameConfig get config;

  /// The `Scene` (level/room) `GameRunner` loads first. A game with
  /// rooms/doors switches to further scenes at runtime via the
  /// `SceneController` handed to each `Scene.populate` call — see
  /// `Scene`'s doc comment.
  Scene createInitialScene();

  /// The `GameState` `GameRunner` creates once and hands to every
  /// `Scene.populate` call for this game's whole run — the one thing
  /// that survives a `loadScene` swap (see `Scene.populate`'s doc
  /// comment). Defaults to an empty state; override to seed starting
  /// values (e.g. `GameState({'coinsCollected': 0})`).
  GameState createInitialState() => GameState();

  /// Game variables available in every scene. Level documents may also
  /// declare variables when a scene loads.
  List<VariableDefinition> get variableDefinitions => const [];

  /// Trusted factories available to authored variable hooks.
  VariableHookRegistry createVariableHookRegistry() => VariableHookRegistry();

  /// Returns null (no keyboard input wired) by default — override to
  /// supply an `InputController` with custom key bindings. The same
  /// controller drives on-screen touch controls too (see
  /// `onScreenButtons`/`onScreenJoystickVertical`), so keyboard and
  /// touch input end up setting the exact same logical actions.
  InputController? createInputController() => null;

  /// Buttons shown by the default on-screen control overlay (see
  /// `GameConfig.onScreenControls`). Defaults to a single jump button —
  /// override for a game with more/different actions.
  List<OnScreenButtonSpec> onScreenButtons() => const [
    OnScreenButtonSpec('jump', 'JUMP'),
  ];

  /// Whether the on-screen joystick also sets `"up"`/`"down"`. Off by
  /// default (the common platformer case, where vertical movement is
  /// gravity/jump, not joystick-driven) — override for a top-down or
  /// free-movement game.
  bool get onScreenJoystickVertical => false;

  /// Whether the on-screen joystick is visible before the first touch.
  /// Keep the default floating behavior for normal mobile games; demos can
  /// opt into a fixed visible control pad.
  bool get onScreenControlsFloating => true;

  /// Returns null (static camera) by default — override to make the
  /// camera follow a specific entity (typically the player) each frame.
  EntityId? cameraFollowEntity(World world) => null;

  /// `null` (default) — override to supply your own `FrameStats`
  /// instance, which `GameRunner` then keeps updated every frame (the
  /// same object passed to `EngineView.frameStats`, see its own doc
  /// comment) — read it yourself (e.g. log it periodically to a device
  /// you can `adb logcat`/console-attach to, when `EngineView.showFpsOverlay`'s
  /// on-screen readout isn't reachable) instead of relying only on the
  /// overlay text.
  FrameStats? get frameStats => null;

  /// Called when the app is backgrounded/inactive, if
  /// `config.pauseOnBackground` is true. Override for save-on-pause etc.
  void onPause() {}

  /// Called when the app returns to the foreground after a pause.
  void onResume() {}

  /// Colorblind simulation mode for [EngineView] (`none`, `protanopia`,
  /// `deuteranopia`, `tritanopia`). Read each frame from your
  /// `PlayerOptions` so a settings menu takes effect immediately.
  String get colorblindMode => 'none';

  /// Full-screen post-processing (bloom, CRT, chromatic aberration, pixelate)
  /// applied by [runGame]. Set `postFx.value` any time; the default is off
  /// and costs nothing.
  final ValueNotifier<ShaderPostFx> postFx = ValueNotifier(
    const ShaderPostFx(),
  );

  /// Multiplier for [Camera] shake (`0` off, `1` as authored). Bind from
  /// `PlayerOptions.screenShakeIntensity` the same way as [colorblindMode].
  double get screenShakeIntensity => 1.0;

  /// Whether the game ever draws a `BackdropBlur`. Blurring the screen builds
  /// GPU pipelines on first use, which on some drivers stalls a frame for
  /// seconds, so a game that blurs says so and the engine builds them behind
  /// the loading screen instead.
  bool get usesBackdropBlur => false;

  /// Shader effect kinds that screens opened later will draw. They are built
  /// behind the loading screen along with the ones the first screen uses.
  Set<String> get laterEffects => const {};

  /// Whether shadow-casting lights may pick the GPU shadow shader on their own
  /// when it gives the same result (see `EngineView.autoGpuShadows`). On by
  /// default; return false to keep every shadow on the CPU raycast.
  bool get autoGpuShadows => true;

  /// Optional letterbox / aspect fit for [EngineView]. `null` (default)
  /// fills the host widget with no bars — the original behavior. Set
  /// e.g. `ViewportConfig(targetAspectRatio: 9 / 16)` for a portrait
  /// game hosted in a wide window; pair with a matching [Camera.zoom]
  /// when the world is authored at a fixed logical size.
  ViewportConfig? get viewportConfig => null;

  /// Shown while the initial scene's `populate`/`loadAssets` are
  /// running, before the first frame can render. A later
  /// `SceneController.loadScene` switch keeps rendering the outgoing
  /// scene (via Flutter's `FutureBuilder`, which retains the last
  /// resolved snapshot while a new future is in flight) rather than
  /// flashing back to this screen — override `Scene.loadAssets` to stay
  /// fast if a room switch should feel instant. Defaults to a centered
  /// spinner on the configured background color — override for a
  /// branded splash screen/logo instead.
  Widget buildLoadingScreen(BuildContext context) {
    return SplashScreen(config: splash, progress: loadingProgress);
  }

  /// Fade duration when the initial loading screen gives way to the first
  /// scene. Zero keeps the existing immediate handoff.
  Duration get loadingScreenExitDuration => Duration.zero;

  /// Shown when the initial scene or a later scene fails to load. Override to
  /// present game-specific recovery actions or diagnostics. The raw [error] is
  /// also available from `loadingMonitor.error`.
  Widget buildLoadingErrorScreen(BuildContext context, Object error) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.white70, size: 36),
            const SizedBox(height: 12),
            Text(
              'Unable to load this scene',
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 6),
            Text(
              'Check the device logs for details.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }

  /// Artwork and options for the default splash: logo, title, accent colour,
  /// minimum time on screen. Override to brand a game; the default shows the
  /// ZARVAN logo.
  SplashConfig get splash => const SplashConfig();

  /// Fed by `GameRunner` while the initial scene loads; the default splash
  /// draws it. A custom [buildLoadingScreen] can listen to it too.
  final LoadingProgress loadingProgress = LoadingProgress();

  /// Observable per-step state for the current scene load. Custom loading
  /// screens can listen for progress from parallel preparation steps.
  final GameLoadingMonitor loadingMonitor = GameLoadingMonitor();
}

class _LoadedGame {
  final World world;
  final AtlasRegistry atlasRegistry;
  final Camera camera;
  final InputController? inputController;
  final Scene scene;
  final GameLoadingCancellation cancellation;

  _LoadedGame(
    this.world,
    this.atlasRegistry,
    this.camera,
    this.inputController,
    this.scene,
    this.cancellation,
  );
}

/// Hosts a [Game]: applies orientation, loads assets, then renders via
/// `EngineView`. Use `runGame` unless you need to embed a game inside a
/// larger Flutter app (e.g. one tab of a bigger app) — in that case use
/// this widget directly instead of `runGame`'s full `MaterialApp` wrapper.
class GameRunner extends StatefulWidget {
  final Game game;

  const GameRunner({super.key, required this.game});

  @override
  State<GameRunner> createState() => _GameRunnerState();
}

class _PixelDissolveClipper extends CustomClipper<Path> {
  const _PixelDissolveClipper(this.progress);

  final double progress;
  static const double tileSize = 14;

  @override
  Path getClip(Size size) {
    final path = Path();
    final columns = (size.width / tileSize).ceil();
    final rows = (size.height / tileSize).ceil();
    final cellWidth = size.width / columns;
    final cellHeight = size.height / rows;
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        final noise =
            ((column * 92837111) ^
                (row * 689287499) ^
                ((column + 1) * (row + 3) * 283923481)) &
            0x7FFFFFFF;
        final revealAt = noise / 0x80000000;
        if (revealAt >= progress) {
          path.addRect(
            Rect.fromLTWH(
              column * cellWidth,
              row * cellHeight,
              cellWidth + 0.5,
              cellHeight + 0.5,
            ),
          );
        }
      }
    }
    return path;
  }

  @override
  bool shouldReclip(_PixelDissolveClipper oldClipper) =>
      oldClipper.progress != progress;
}

class _GameRunnerState extends State<GameRunner> with WidgetsBindingObserver {
  final SceneController _sceneController = SceneController();
  final LoadingController _loadingController = LoadingController(
    enabled: false,
  );
  late final GameState _gameState;
  late Future<_LoadedGame> _future;
  bool _paused = false;
  bool _initialSceneFadeScheduled = false;
  bool _initialSceneFadeStarted = false;
  bool _initialSceneFadeComplete = false;

  /// Pushed overlays, bottom first; only the last one takes taps, the ones
  /// beneath stay visible but frozen.
  final List<_LoadedGame> _overlays = [];

  /// Scenes suspended by `pushScene`, newest last, each with the overlays it
  /// had; popping restores them untouched.
  final List<(Future<_LoadedGame>, List<_LoadedGame>, GameLoadingCancellation?)>
  _suspended = [];
  final Set<GameLoadingCancellation> _loadingCancellations = {};
  final Set<GameLoadingCancellation> _overlayLoadingCancellations = {};
  GameLoadingCancellation? _currentSceneLoadCancellation;
  final _sceneAssetReleases = <GameLoadingCancellation, void Function()>{};

  /// The in-flight snapshot transition: the outgoing scene's frame, its config,
  /// and a completer `_loadSceneWithTransition` awaits. Null when none.
  (ui.Image, SceneTransitionConfig, Completer<void>)? _snapshotTransition;

  /// Wraps the base scene's `EngineView` (not an overlay's, and not
  /// `OnScreenControls`) so [_captureScreenshot] can find its
  /// `RenderRepaintBoundary` and snapshot exactly the gameplay viewport
  /// — the same thing a player actually sees, not whatever UI happens
  /// to be layered on top.
  final GlobalKey _engineViewRepaintKey = GlobalKey();

  /// The `_future` a load error was already reported for -- `build`
  /// re-runs every frame while the loading screen's own spinner
  /// animates, and without this a single load failure would spam
  /// `FlutterError.reportError` once per frame for as long as it stays
  /// on screen instead of once, the moment it happens.
  Future<_LoadedGame>? _reportedErrorFor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.game.network.bindLoadingController(_loadingController);
    widget.game.config.applyOrientation();
    widget.game.config.applyFullscreen();
    _sceneController.attach(
      loadScene: _loadScene,
      pushOverlay: _pushOverlay,
      popOverlay: _popOverlay,
      loadSceneWithTransition: _loadSceneWithTransition,
      pushScene: _pushScene,
      popScene: _popScene,
      captureScreenshot: _captureScreenshot,
    );
    if (widget.game.config.logFrameTimings) {
      _timings.start();
      _startup.mark('init');
    }
    EffectShader.pageTurn.warmUp();
    EffectShader.lanterns.warmUp();
    EffectShader.ripple.warmUp();
    _gameState = widget.game.createInitialState();
    _future = _loadInitial(widget.game.createInitialScene());
    if (widget.game.config.logFrameTimings) {
      _future.then((_) async {
        await SchedulerBinding.instance.endOfFrame;
        _mark('first-frame');
        _startup.flush();
        _startupDone = true;
      }, onError: (Object _) {});
    }
  }

  /// The first load, held on the splash for `SplashConfig.minDuration`.
  Future<_LoadedGame> _loadInitial(Scene scene) async {
    final hold = widget.game.splash.minDuration;
    final minimum = hold == Duration.zero ? null : Future<void>.delayed(hold);
    final cancellation = _newLoadingCancellation();
    _currentSceneLoadCancellation = cancellation;
    final loaded = await _load(scene, cancellation);
    _loadingController.enabled = true;
    if (minimum != null) await minimum;
    _mark('splash-held');
    return loaded;
  }

  /// The `SceneController` callback: rebuilds `_future` with [next], so
  /// `build`'s `FutureBuilder` shows the loading screen again while it
  /// resolves, then swaps in the new scene's `World`/camera/atlases.
  /// Also drops any active overlay — a full scene switch makes whatever
  /// was paused underneath it moot.
  void _loadScene(Scene next) {
    final outgoing = _future;
    _currentSceneLoadCancellation?.cancel();
    for (final cancellation in _overlayLoadingCancellations) {
      cancellation.cancel();
    }
    _overlayLoadingCancellations.clear();
    final cancellation = _newLoadingCancellation();
    _currentSceneLoadCancellation = cancellation;
    final dropped = List<_LoadedGame>.of(_overlays);
    final incoming = _loadingController.track(
      'Loading scene',
      () => _load(next, cancellation),
    );
    setState(() {
      _future = incoming;
      _overlays.clear();
    });
    for (final overlay in dropped.reversed) {
      _exitLoadedGame(overlay);
    }
    outgoing.then(_exitLoadedGame, onError: (_) {});
  }

  void _pushScene(Scene next) {
    _suspended.add((
      _future,
      List.of(_overlays),
      _currentSceneLoadCancellation,
    ));
    final cancellation = _newLoadingCancellation();
    _currentSceneLoadCancellation = cancellation;
    final incoming = _loadingController.track(
      'Loading scene',
      () => _load(next, cancellation),
    );
    setState(() {
      _future = incoming;
      _overlays.clear();
    });
  }

  void _popScene() {
    if (_suspended.isEmpty) return;
    final outgoing = _future;
    _currentSceneLoadCancellation?.cancel();
    final dropped = List<_LoadedGame>.of(_overlays);
    final (restored, restoredOverlays, restoredCancellation) = _suspended
        .removeLast();
    restored.then((loaded) => loaded.world.variables?.refreshGameValues(),
        onError: (_) {});
    for (final overlay in restoredOverlays) {
      overlay.world.variables?.refreshGameValues();
    }
    _currentSceneLoadCancellation = restoredCancellation;
    setState(() {
      _future = restored;
      _overlays
        ..clear()
        ..addAll(restoredOverlays);
    });
    for (final overlay in dropped.reversed) {
      _exitLoadedGame(overlay);
    }
    outgoing.then(_exitLoadedGame, onError: (_) {});
  }

  /// Loads [next] with an optional [transition] effect, in two phases
  /// sharing one `World` swap: [transition] plays once covering the
  /// current scene, [next] loads exactly like [_loadScene], then
  /// [transition] plays again revealing it. `EngineView` keeps ticking
  /// whichever `World` is live throughout (its own `Ticker` isn't gated
  /// by `setState`), which is what actually advances
  /// `SceneTransitionSystem`/the tween underneath each phase — this
  /// just awaits each phase's own real-time duration before moving on.
  Future<void> _loadSceneWithTransition(
    Scene next,
    SceneTransitionConfig? transition,
  ) async {
    if (transition == null) {
      _loadScene(next);
      return;
    }
    // Nothing can be tapped while a transition runs, nor for a moment after,
    // so a finger still on its way to the old screen cannot hit the new one.
    _lockInput();
    try {
      if (transition.type.usesSnapshot) {
        await _loadSceneWithSnapshot(next, transition);
        return;
      }
      final outgoingWorld = (await _future).world;
      await _runTransitionPhase(outgoingWorld, transition, covering: true);
      _loadScene(next);
      final incomingWorld = (await _future).world;
      await _runTransitionPhase(incomingWorld, transition, covering: false);
    } finally {
      _unlockInputAfter(transition.inputGraceSeconds);
    }
  }

  /// True while a transition is running and for `inputGraceSeconds` after it:
  /// the scene on screen takes no taps, drags or key presses meanwhile.
  bool _inputLocked = false;
  final FrameTimingLogger _timings = FrameTimingLogger();

  /// Phases of the first load, logged once the first frame is up (only with
  /// `GameConfig.logFrameTimings`).
  final StartupTimeline _startup = StartupTimeline();
  bool _startupDone = false;

  void _mark(String label) {
    if (widget.game.config.logFrameTimings && !_startupDone) {
      _startup.mark(label);
    }
  }

  /// Prints what a frame was doing whenever one takes over 20 ms, or 1.5 frame intervals under a `maxFps` cap (only with
  /// `GameConfig.logFrameTimings`), so a spike can be traced to the step, the
  /// paint or the lighting rather than just counted.
  late final FrameStats _spikeStats = FrameStats()
    ..spikeThresholdMs = FrameStats.spikeThresholdFor(widget.game.config.maxFps)
    ..onSpike = (s) => debugPrint(
      '[zarvan:spike] frame=${s.frameMs.toStringAsFixed(1)}ms '
      'step=${s.stepMs.toStringAsFixed(1)} paint=${s.paintMs.toStringAsFixed(1)} '
      'light=${s.lightingMs.toStringAsFixed(1)} entities=${s.entities} '
      'sprites=${s.sprites} particles=${s.particles}',
    );
  Timer? _unlockTimer;

  void _lockInput() {
    _unlockTimer?.cancel();
    _unlockTimer = null;
    if (!_inputLocked && mounted) setState(() => _inputLocked = true);
  }

  void _unlockInputAfter(double seconds) {
    _unlockTimer?.cancel();
    _unlockTimer = Timer(Duration(milliseconds: (seconds * 1000).round()), () {
      _unlockTimer = null;
      if (mounted) setState(() => _inputLocked = false);
    });
  }

  /// Slide / crossfade / pixel-dissolve: snapshot the outgoing scene, load
  /// [next] underneath, then play the effect over it (see
  /// `SnapshotTransitionPainter`). If no frame has painted yet there is nothing to
  /// snapshot, so it degrades to a plain scene load.
  Future<void> _loadSceneWithSnapshot(
    Scene next,
    SceneTransitionConfig transition,
  ) async {
    // The curl's shader compiles on first use; wait for it so the page never
    // slides off as a stand-in.
    if (transition.type == SceneTransitionType.pageTurn) {
      await EffectShader.pageTurn.warmUp();
    } else if (transition.type == SceneTransitionType.lanterns) {
      await EffectShader.lanterns.warmUp();
    } else if (transition.type == SceneTransitionType.ripple) {
      await EffectShader.ripple.warmUp();
    }
    final snapshot = await _captureImage();
    _loadScene(next);
    if (snapshot == null) return;
    await _future;
    if (!mounted) {
      snapshot.dispose();
      return;
    }
    final done = Completer<void>();
    setState(() => _snapshotTransition = (snapshot, transition, done));
    await done.future;
  }

  void _finishSnapshotTransition() {
    final active = _snapshotTransition;
    if (active == null) return;
    setState(() => _snapshotTransition = null);
    active.$1.dispose();
    if (!active.$3.isCompleted) active.$3.complete();
  }

  /// Spawns a [SceneTransition] on [world] and waits out its real-time
  /// duration. [covering]: see [SceneTransition.covering].
  Future<void> _runTransitionPhase(
    World world,
    SceneTransitionConfig transition, {
    required bool covering,
  }) async {
    final entity = world.spawn();
    final sceneTransition = SceneTransition(
      config: transition,
      covering: covering,
    );
    sceneTransition.start(
      world,
      cameraX: world.width / 2,
      cameraY: world.height / 2,
    );
    world.componentsOf<SceneTransition>().set(entity, sceneTransition);
    await Future.delayed(
      Duration(milliseconds: (transition.duration * 1000).round()),
    );
    if (world.entities.isAlive(entity)) world.destroy(entity);
  }

  /// Loads [overlay] into its own small `World` (via the same `_load`
  /// every scene uses) without touching `_future` at all — the base
  /// scene's `World` just keeps existing, frozen (see `build`'s
  /// `paused: _paused || _overlays.isNotEmpty`), so popping the overlay
  /// resumes it exactly where it left off. This is the whole mechanism
  /// behind `SceneController.pushOverlay`'s "pause without losing
  /// state" contract.
  Future<void> _pushOverlay(Scene overlay) async {
    final cancellation = _newLoadingCancellation();
    _overlayLoadingCancellations.add(cancellation);
    try {
      final loaded = await _loadingController.track(
        'Loading scene',
        () => _load(overlay, cancellation),
      );
      if (!mounted || cancellation.isCancelled) {
        _releaseSceneAssets(cancellation);
        return;
      }
      setState(() => _overlays.add(loaded));
    } on GameLoadingCancelledException {
      // A full scene replacement made this overlay obsolete while it loaded.
    } finally {
      _overlayLoadingCancellations.remove(cancellation);
    }
  }

  void _popOverlay() {
    if (_overlays.isEmpty) return;
    late final _LoadedGame popped;
    setState(() => popped = _overlays.removeLast());
    _exitLoadedGame(popped);
  }

  void _releaseSceneAssets(GameLoadingCancellation cancellation) {
    _sceneAssetReleases.remove(cancellation)?.call();
  }

  void _exitLoadedGame(_LoadedGame loaded) {
    try {
      loaded.scene.onExit(loaded.world);
    } finally {
      loaded.world.dispose();
      _releaseSceneAssets(loaded.cancellation);
    }
  }

  /// Snapshots the base scene's `EngineView` (see
  /// [_engineViewRepaintKey]'s own doc comment) as PNG bytes —
  /// `SceneController.captureScreenshot`'s implementation, typically
  /// used right before `SaveGame.save(..., thumbnail: bytes)` for a
  /// save-slot preview. [pixelRatio] scales the capture relative to
  /// logical pixels; a thumbnail usually wants well under `1.0` to
  /// keep the saved bytes small. Returns `null` if `EngineView` hasn't
  /// painted a frame yet (its `RenderRepaintBoundary` isn't attached
  /// to the render tree until then) rather than throwing — a save
  /// taken too early just gets no thumbnail instead of crashing.
  Future<Uint8List?> _captureScreenshot({double pixelRatio = 1.0}) async {
    final image = await _captureImage(pixelRatio: pixelRatio);
    if (image == null) return null;
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// The base scene's current frame as a `ui.Image` (caller disposes), or null
  /// before the first paint. Shared by screenshots and snapshot transitions.
  Future<ui.Image?> _captureImage({double pixelRatio = 1.0}) async {
    final renderObject = _engineViewRepaintKey.currentContext
        ?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) return null;
    return renderObject.toImage(pixelRatio: pixelRatio);
  }

  /// Lazily decoded once and reused for every scene load thereafter —
  /// `GameConfig.packedAtlasId`'s whole point is *fewer* atlas image
  /// decodes than one per source sprite, so re-decoding this same
  /// packed image from bytes on every `loadScene`/`pushOverlay` call
  /// would undermine that. `null` forever when packed-atlas config
  /// isn't set or `usePackedAtlas` is off, at no cost beyond the one
  /// null check in [_load].
  Future<SpriteAtlas>? _packedAtlasFuture;
  Future<ZarvanPackAssetBundle?>? _zarvanPackBundleFuture;

  /// Flutter Web's font loading is asynchronous and the framework
  /// doesn't block the first frame on it — normally invisible, since a
  /// typical app's first real text appears after a user interaction,
  /// well after the font has finished loading in the background. This
  /// engine doesn't get that grace period: a `Scene.populate` can spawn
  /// `Text`/push a dialogue overlay on literally the very first frame,
  /// racing the bundled default font's `rootBundle.load`. Observed live
  /// on web/CanvasKit: `Text`'s `Position`/size/color were all correct
  /// and sprites rendered normally, but every glyph silently painted
  /// nothing — once a font family fails to resolve for a `Paragraph`,
  /// CanvasKit's `FontCollection` caches that failure for the rest of
  /// the session, so it doesn't self-correct once the bytes do arrive a
  /// few frames later. Awaited once, cached *on success only*, in
  /// [_load] (which already runs before any scene's content can need
  /// it) rather than per-call — caching a *failed* attempt here too
  /// used to permanently break every later scene load for the rest of
  /// the process (this field is `static`, so one transient asset-load
  /// failure poisoned it forever, with no way to recover): caught live
  /// via `packed_atlas_test.dart`'s test that deliberately fails an
  /// unrelated asset load by nulling out the whole `flutter/assets`
  /// channel, which left [_defaultFontFuture] permanently rejected and
  /// broke every `testWidgets` after it in the same process.
  static Future<void>? _defaultFontFuture;

  Future<void> _ensureDefaultFontLoaded() {
    final future = _defaultFontFuture ??= _loadDefaultFont();
    // Bounded, and forgets a failed/timed-out attempt instead of
    // caching the rejection forever (see [_defaultFontFuture]'s own doc
    // comment) — the next call retries from scratch rather than
    // replaying the same error. A missing/corrupt/slow-to-resolve
    // bundled font is also not worth treating as fatal to (or capable
    // of indefinitely stalling) the whole scene load: the engine
    // already tolerates a missing sprite atlas the same way (see
    // `DialogueBoxScene.loadAssets`) -- `Text` just falls back to
    // whatever typeface the platform resolves for an unset
    // `fontFamily`, which is exactly this engine's behavior before
    // this font ever existed. The timeout also matters for
    // `testWidgets` specifically: a `rootBundle.load` that never
    // replies (an asset channel mock with no handler for this path, or
    // one some other test in the same process left in a bad state)
    // would otherwise hang every later `GameRunner` test for the rest
    // of that 10-minute-timeout-bounded suite run instead of just this
    // one scene failing to get its font.
    return future
        .timeout(const Duration(seconds: 5), onTimeout: () {})
        .catchError((Object error, StackTrace stackTrace) {
          _defaultFontFuture = null;
        });
  }

  static Future<void> _loadDefaultFont() async {
    final loader = FontLoader('packages/zarvan_rendering/EngineDefault')
      ..addFont(
        rootBundle.load(
          'packages/zarvan_rendering/assets/fonts/EngineDefault-Regular.ttf',
        ),
      );
    await loader.load();
  }

  /// The world's height: the configured one, or, for a game that fills the
  /// screen, as tall as the screen shows at the world's width (never shorter
  /// than configured, never more than half again) so the layout can spread.
  double _worldHeightFor(Game game) {
    final base = game.config.worldHeight;
    if (game.viewportConfig?.fillScreen != true) return base;
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return base;
    final size = views.first.physicalSize;
    if (size.width <= 0) return base;
    final tall = game.config.worldWidth * size.height / size.width;
    return tall.clamp(base, base * 1.5);
  }

  /// Builds a brand-new `World` for [scene] rather than clearing the
  /// previous one — the previous scene's systems (added in its own
  /// `populate`) would otherwise keep running against the new scene's
  /// entities, a class of bug a fresh `World` rules out entirely.
  GameLoadingCancellation _newLoadingCancellation() {
    final cancellation = GameLoadingCancellation();
    _loadingCancellations.add(cancellation);
    return cancellation;
  }

  Future<_LoadedGame> _load(
    Scene scene,
    GameLoadingCancellation cancellation,
  ) async {
    final monitor = widget.game.loadingMonitor;
    final runId = monitor.begin();
    try {
      final loaded = await _prepareScene(
        scene,
        cancellation,
        monitorRunId: runId,
      );
      monitor.complete(runId: runId);
      return loaded;
    } on GameLoadingCancelledException catch (error) {
      _releaseSceneAssets(cancellation);
      monitor.cancel(error: error, runId: runId);
      rethrow;
    } catch (error) {
      _releaseSceneAssets(cancellation);
      monitor.fail(error, runId: runId);
      rethrow;
    } finally {
      _loadingCancellations.remove(cancellation);
    }
  }

  Future<_LoadedGame> _prepareScene(
    Scene scene,
    GameLoadingCancellation cancellation, {
    required int monitorRunId,
  }) async {
    final progress = widget.game.loadingProgress;
    cancellation.throwIfCancelled();
    scene.bindLoadingController(_loadingController);
    scene.bindNetwork(widget.game.network);
    scene.bindLoadingCancellation(cancellation);
    scene.bindRestoringFromSave(false);
    progress.report(0.05, 'Preparing');
    await _ensureDefaultFontLoaded();
    cancellation.throwIfCancelled();
    _mark('font');
    progress.report(0.15, 'Loading world');
    final world = World(
      width: widget.game.config.worldWidth,
      height: _worldHeightFor(widget.game),
      variableHookRegistry: widget.game.createVariableHookRegistry(),
      variables: VariableStore(
        widget.game.variableDefinitions,
        gameValues: _gameState.variables,
      ),
    );
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    registerFlutterComponents(world);
    world.addSystem(SceneTransitionSystem());
    progress.report(0.16, 'Loading asset packs');
    final customAssetBundle = await scene.createAssetBundle(rootBundle);
    if (customAssetBundle is ZarvanRemoteAssetBundle &&
        customAssetBundle.releaseOnSceneExit) {
      _sceneAssetReleases[cancellation] = customAssetBundle.releaseScene;
    }
    cancellation.throwIfCancelled();
    if (customAssetBundle != null) {
      scene.bindAssetBundle(customAssetBundle);
    } else if (scene.assetPackSceneId != null) {
      progress.report(0.18, 'Reading asset catalog');
      _zarvanPackBundleFuture ??= ZarvanPackAssetBundle.tryLoad(
        rootBundle,
        loadingController: _loadingController,
      );
      final packedAssets = await _zarvanPackBundleFuture!;
      cancellation.throwIfCancelled();
      if (packedAssets != null) {
        progress.report(0.21, 'Opening scene assets');
        final sceneBundle = await packedAssets.forScene(
          scene.assetPackSceneId,
          cancellation: cancellation,
          onProgress: (label) => progress.report(0.22, label),
        );
        _sceneAssetReleases[cancellation] = sceneBundle.releaseScene;
        cancellation.throwIfCancelled();
        scene.bindAssetBundle(sceneBundle);
        if (widget.game.preloadAllZarvanAssetPacks) {
          progress.report(0.22, 'Preloading all Zarvan asset packs');
          final stats = await sceneBundle.preloadAll(
            cancellation: cancellation,
            onProgress: (completed, total, packId) {
              final fraction = total == 0 ? 1.0 : completed / total;
              progress.report(
                0.22 + 0.02 * fraction,
                'Loading asset pack $completed/$total',
              );
            },
          );
          cancellation.throwIfCancelled();
          final mib = stats.byteLength / (1024 * 1024);
          debugPrint(
            'ZARVAN packs resident: ${stats.packCount} packs, '
            '${mib.toStringAsFixed(1)} MiB compressed.',
          );
        }
      }
    }
    final loadingSteps = [
      ...widget.game.loadingSteps(scene),
      ...scene.loadingSteps,
    ];
    if (loadingSteps.isNotEmpty) {
      final context = GameLoadingContext(
        scene: scene,
        world: world,
        gameState: _gameState,
        assetBundle: scene.assetBundle,
        network: widget.game.network,
        cancellation: cancellation,
      );
      await GameLoadingPipeline(
        maxParallelSteps: widget.game.maxParallelLoadingSteps,
      ).run(
        steps: loadingSteps,
        context: context,
        loadingController: _loadingController,
        onProgress: (fraction, label) =>
            progress.report(0.24 + 0.12 * fraction, 'Preparing: $label'),
        onStepUpdate: (snapshot) =>
            widget.game.loadingMonitor.update(snapshot, runId: monitorRunId),
      );
      scene.bindRestoringFromSave(context.restoredFromSave);
    }
    progress.report(0.38, 'Building scene');
    await scene.populate(world, _sceneController, _gameState);
    if (world.hasVariableSignals) installTriggerZones(world);
    cancellation.throwIfCancelled();
    _mark('populate');

    progress.report(0.5, 'Loading assets');
    scene.assetProgressSink = (fraction, label) =>
        progress.report(0.5 + 0.35 * fraction.clamp(0.0, 1.0), label);
    final atlasRegistry = await scene.loadAssets();
    cancellation.throwIfCancelled();
    _mark('assets');
    scene.assetProgressSink = null;
    progress.report(0.85, 'Loading assets');
    await _registerPackedAtlas(atlasRegistry, bundle: scene.assetBundle);
    cancellation.throwIfCancelled();
    final camera = scene.createCamera(world)
      ..shakeIntensity = widget.game.screenShakeIntensity;
    final inputController = widget.game.createInputController();
    progress.report(0.9, 'Warming up');
    await EngineWarmup.run(
      world,
      report: (f, label) => progress.report(0.9 + 0.09 * f, label),
      warmBlur: widget.game.usesBackdropBlur,
      warmPostFx: !widget.game.postFx.value.isIdentity,
      extraEffects: widget.game.laterEffects,
    );
    cancellation.throwIfCancelled();
    _mark('warm-up');
    await scene.warmUp(world);
    cancellation.throwIfCancelled();
    scene.onEnter(world);
    _mark('scene-ready');
    progress.report(1, 'Ready');
    return _LoadedGame(
      world,
      atlasRegistry,
      camera,
      inputController,
      scene,
      cancellation,
    );
  }

  /// Registers `GameConfig.packedAtlasId`'s packed sprite sheet into
  /// [atlasRegistry], decoding it once (cached in [_packedAtlasFuture])
  /// and reusing that same `SpriteAtlas` — the decoded `ui.Image` and
  /// its region map — across every scene rather than re-decoding per
  /// load. A no-op when packed-atlas config isn't fully set, when
  /// [usePackedAtlas] is off, or when [atlasRegistry] already has
  /// something registered under this id (a scene's own `loadAssets`
  /// wins over the auto-registration, e.g. to override just this one
  /// scene during development).
  Future<void> _registerPackedAtlas(
    AtlasRegistry atlasRegistry, {
    required AssetBundle bundle,
  }) async {
    final config = widget.game.config;
    final id = config.packedAtlasId;
    final imagePath = config.packedAtlasImage;
    final manifestPath = config.packedAtlasManifest;
    if (!usePackedAtlas ||
        id == null ||
        imagePath == null ||
        manifestPath == null) {
      return;
    }
    if (atlasRegistry.has(id)) return;

    _packedAtlasFuture ??= SpriteAtlas.loadFromAssets(
      imageAssetPath: imagePath,
      manifestAssetPath: manifestPath,
      bundle: bundle,
    );
    atlasRegistry.register(id, await _packedAtlasFuture!);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android clears an immersive SystemUiMode the moment the app loses
    // focus (backgrounded, a system dialog, etc.) -- re-applying it here
    // is what makes `fullscreen` stick across a resume instead of only
    // working until the very first interruption. Unconditional (not
    // gated by pauseOnBackground below), since a game that doesn't pause
    // in the background still needs this reapplied on resume.
    if (state == AppLifecycleState.resumed) {
      widget.game.config.applyFullscreen();
    }

    if (!widget.game.config.pauseOnBackground) return;
    final shouldPause = state != AppLifecycleState.resumed;
    if (shouldPause == _paused) return;
    setState(() => _paused = shouldPause);
    shouldPause ? widget.game.onPause() : widget.game.onResume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final cancellation in _loadingCancellations) {
      cancellation.cancel();
    }
    _currentSceneLoadCancellation?.cancel();
    for (final cancellation in _sceneAssetReleases.keys.toList()) {
      _releaseSceneAssets(cancellation);
    }
    _loadingController.dispose();
    widget.game.network.dispose();
    _unlockTimer?.cancel();
    _timings.stop();
    final active = _snapshotTransition;
    if (active != null) {
      active.$1.dispose();
      if (!active.$3.isCompleted) active.$3.complete();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _loadingController,
      builder: (context, _) {
        final loading = _loadingController.isVisible;
        return Stack(
          fit: StackFit.expand,
          children: [
            _buildGameContent(context, loading: loading),
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !loading,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 140),
                  child: loading
                      ? LoadingOverlay(
                          key: const ValueKey('zarvan-loading'),
                          controller: _loadingController,
                        )
                      : const SizedBox.expand(key: ValueKey('zarvan-idle')),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildGameContent(BuildContext context, {required bool loading}) {
    return FutureBuilder<_LoadedGame>(
      future: _future,
      builder: (context, snapshot) {
        // A `Scene.populate`/`loadAssets` exception otherwise vanishes
        // completely -- `FutureBuilder` only exposes it via
        // `snapshot.error`, and the `loaded == null` branch below can't
        // tell "still loading" apart from "failed to load" without this,
        // so a broken scene (a malformed level asset, a null-asserted
        // component that isn't actually present) just hangs on the
        // loading screen forever with zero diagnostic -- found live
        // debugging exactly that hang, which cost real time to track
        // down blind before adding this. `FlutterError.reportError`
        // (not a bare `print`) so it goes through whatever error
        // reporting the embedding app has already configured, the same
        // as a framework-caught build error would.
        if (snapshot.hasError && !identical(_reportedErrorFor, _future)) {
          _reportedErrorFor = _future;
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: snapshot.error!,
              stack: snapshot.stackTrace,
              library: 'zarvan_flutter',
              context: ErrorDescription('while loading a Scene in GameRunner'),
            ),
          );
        }
        if (snapshot.hasError) {
          return _transitionContent(
            'error',
            ColoredBox(
              color: widget.game.config.backgroundColor,
              child: widget.game.buildLoadingErrorScreen(
                context,
                snapshot.error!,
              ),
            ),
          );
        }
        final loaded = snapshot.data;
        if (loaded == null) {
          return _transitionContent(
            'loading',
            ColoredBox(
              color: widget.game.config.backgroundColor,
              child: widget.game.buildLoadingScreen(context),
            ),
          );
        }
        final overlay = _overlays.isEmpty ? null : _overlays.last;
        final engineView = RepaintBoundary(
          key: _engineViewRepaintKey,
          child: EngineView(
            world: loaded.world,
            atlasRegistry: loaded.atlasRegistry,
            camera: loaded.camera
              ..shakeIntensity = widget.game.screenShakeIntensity,
            inputController: loaded.inputController,
            textDirection: LocalizationFlutter.textDirection,
            cameraFollowEntity: loaded.scene.cameraFollowEntity(loaded.world),
            backgroundColor: widget.game.config.backgroundColor,
            colorblindMode: widget.game.colorblindMode,
            viewportConfig: widget.game.viewportConfig,
            autoGpuShadows: widget.game.autoGpuShadows,
            paused: _paused || overlay != null || loading,
            // Forced off in a real release build regardless of what
            // game_config.json says -- these are debugging aids, not
            // something a shipped build should ever be able to leak
            // (a config file left with one of these true by accident,
            // the common way this actually happens, otherwise ships
            // fps/tick/entity-count text or collider outlines to real
            // players). kReleaseMode is a compile-time constant Dart
            // tree-shakes the disabled branch from entirely in a release
            // build, not a runtime check with any cost.
            showFpsOverlay: !kReleaseMode && widget.game.config.showFpsOverlay,
            showColliderDebug:
                !kReleaseMode && widget.game.config.showColliderDebug,
            showPerformanceOverlay:
                !kReleaseMode && widget.game.config.showPerformanceOverlay,
            showAutoTileBitmask:
                !kReleaseMode &&
                (widget.game.config.showAutoTileBitmask ||
                    loaded.scene.showAutoTileBitmask),
            ambientBrightness:
                loaded.scene.ambientBrightness ??
                widget.game.config.ambientBrightness,
            spriteRenderScale: widget.game.config.spriteRenderScale,
            autoSpriteLod: widget.game.config.autoSpriteLod,
            spriteLodMaxDimensionPx: widget.game.config.spriteLodMaxDimensionPx,
            dayNightCycle: loaded.scene.dayNightCycle,
            maxFps: widget.game.config.maxFps,
            fixedTimestepSeconds: widget.game.config.fixedTimestepSeconds,
            frameStats:
                widget.game.frameStats ??
                (widget.game.config.logFrameTimings ? _spikeStats : null),
            singlePassLighting: widget.game.config.singlePassLighting,
            // No taps while an overlay is up -- it alone should be
            // interactive, so the paused scene underneath can't be
            // accidentally poked through it.
            onWorldTap: overlay == null && !loading
                ? (worldPosition) => loaded.scene.handleTap(
                    loaded.world,
                    _sceneController,
                    worldPosition,
                  )
                : null,
            onWorldPointerDown: overlay == null && !loading
                ? (worldPosition) => loaded.scene.handlePointerDown(
                    loaded.world,
                    _sceneController,
                    worldPosition.dx,
                    worldPosition.dy,
                  )
                : null,
            onWorldDrag: overlay == null && !loading
                ? (start, delta, ended) => loaded.scene.handleDrag(
                    loaded.world,
                    _sceneController,
                    start,
                    delta,
                    ended,
                  )
                : null,
            onWorldScroll: overlay == null && !loading
                ? (worldPosition, scrollDelta) => loaded.scene.handleScroll(
                    loaded.world,
                    _sceneController,
                    worldPosition,
                    scrollDelta,
                  )
                : null,
            // Call scene's update method after each world step for per-frame logic
            onPostTick: (dt, world) => loaded.scene.update(dt, world),
            shouldContinueTicking: () => loaded.scene.needsContinuousUpdates,
            frameRequests: loaded.scene.frameRequests,
          ),
        );

        final controller = loaded.inputController;
        // No controls at all while an overlay (e.g. a pause menu) is up
        // -- the base scene is frozen then, so they'd do nothing --  and
        // none for the current scene (base or overlay) when it opts out
        // via `Scene.showOnScreenControls` (every `ButtonMenuScene` does
        // — a menu is tap-driven, not movement/action-driven).
        final showControls =
            controller != null &&
            !loading &&
            _shouldShowOnScreenControls() &&
            overlay == null &&
            loaded.scene.showOnScreenControls;
        final children = [
          engineView,
          if (showControls)
            OnScreenControls(
              controller: controller,
              verticalEnabled: widget.game.onScreenJoystickVertical,
              floating: widget.game.onScreenControlsFloating,
              buttons: widget.game.onScreenButtons(),
              atlasRegistry: loaded.atlasRegistry,
            ),
          for (final under in _overlays.take(
            _overlays.isEmpty ? 0 : _overlays.length - 1,
          ))
            EngineView(
              key: ObjectKey(under),
              world: under.world,
              atlasRegistry: under.atlasRegistry,
              camera: under.camera,
              textDirection: LocalizationFlutter.textDirection,
              paused: true,
              backgroundColor: const Color(0x99101018),
              maxFps: widget.game.config.maxFps,
              spriteRenderScale: widget.game.config.spriteRenderScale,
              autoSpriteLod: widget.game.config.autoSpriteLod,
              spriteLodMaxDimensionPx:
                  widget.game.config.spriteLodMaxDimensionPx,
              fixedTimestepSeconds: widget.game.config.fixedTimestepSeconds,
              singlePassLighting: widget.game.config.singlePassLighting,
            ),
          if (overlay != null)
            EngineView(
              key: ObjectKey(overlay),
              world: overlay.world,
              atlasRegistry: overlay.atlasRegistry,
              camera: overlay.camera,
              textDirection: LocalizationFlutter.textDirection,
              // No keyboard focus for the overlay -- it's tap-driven
              // only, so it never steals focus the base scene would
              // otherwise want back once resumed.
              backgroundColor: const Color(0x99101018),
              maxFps: widget.game.config.maxFps,
              spriteRenderScale: widget.game.config.spriteRenderScale,
              autoSpriteLod: widget.game.config.autoSpriteLod,
              spriteLodMaxDimensionPx:
                  widget.game.config.spriteLodMaxDimensionPx,
              fixedTimestepSeconds: widget.game.config.fixedTimestepSeconds,
              singlePassLighting: widget.game.config.singlePassLighting,
              onWorldTap: (worldPosition) => overlay.scene.handleTap(
                overlay.world,
                _sceneController,
                worldPosition,
              ),
              onWorldPointerDown: (worldPosition) =>
                  overlay.scene.handlePointerDown(
                    overlay.world,
                    _sceneController,
                    worldPosition.dx,
                    worldPosition.dy,
                  ),
              onWorldDrag: (start, delta, ended) => overlay.scene.handleDrag(
                overlay.world,
                _sceneController,
                start,
                delta,
                ended,
              ),
              onWorldScroll: (worldPosition, scrollDelta) =>
                  overlay.scene.handleScroll(
                    overlay.world,
                    _sceneController,
                    worldPosition,
                    scrollDelta,
                  ),
              onPostTick: (dt, world) => overlay.scene.update(dt, world),
            ),
        ];
        final transition = _snapshotTransition;
        if (transition != null) {
          children.add(
            Positioned.fill(
              child: SnapshotTransition(
                snapshot: transition.$1,
                config: transition.$2,
                onDone: _finishSnapshotTransition,
              ),
            ),
          );
        }
        final shown = children.length == 1
            ? engineView
            : Stack(children: children);
        final exitDuration = widget.game.loadingScreenExitDuration;
        if (!_initialSceneFadeComplete && exitDuration != Duration.zero) {
          if (!_initialSceneFadeScheduled) {
            _initialSceneFadeScheduled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() => _initialSceneFadeStarted = true);
            });
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              AbsorbPointer(
                absorbing: true,
                child: ColoredBox(
                  color: widget.game.config.backgroundColor,
                  child: shown,
                ),
              ),
              TweenAnimationBuilder<double>(
                tween: flutter_animation.Tween(
                  begin: 0,
                  end: _initialSceneFadeStarted ? 1 : 0,
                ),
                duration: exitDuration,
                curve: Curves.easeInOutCubic,
                onEnd: () {
                  if (!mounted ||
                      !_initialSceneFadeStarted ||
                      _initialSceneFadeComplete) {
                    return;
                  }
                  setState(() => _initialSceneFadeComplete = true);
                },
                builder: (context, progress, child) => ClipPath(
                  clipper: _PixelDissolveClipper(progress),
                  clipBehavior: Clip.hardEdge,
                  child: child,
                ),
                child: ColoredBox(
                  color: widget.game.config.backgroundColor,
                  child: widget.game.buildLoadingScreen(context),
                ),
              ),
            ],
          );
        }
        _initialSceneFadeComplete = true;
        return _transitionContent(
          'loaded',
          AbsorbPointer(absorbing: _inputLocked || loading, child: shown),
        );
      },
    );
  }

  Widget _transitionContent(String state, Widget child) {
    final duration = widget.game.loadingScreenExitDuration;
    if (duration == Duration.zero) return child;
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) =>
          FadeTransition(opacity: animation, child: child),
      child: KeyedSubtree(key: ValueKey(state), child: child),
    );
  }

  bool _shouldShowOnScreenControls() {
    switch (widget.game.config.onScreenControls) {
      case OnScreenControlsMode.on:
        return true;
      case OnScreenControlsMode.off:
        return false;
      case OnScreenControlsMode.auto:
        return defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS;
    }
  }
}

/// Whether `GameRunner` auto-registers `GameConfig.packedAtlasId`'s
/// packed sprite sheet (see its doc comment) into every loaded `Scene`.
/// `true` by default — a `--dart-define=USE_PACKED_ATLAS=false` build
/// (or `flutter run`/`flutter test` invocation) flips it off without
/// touching `game_config.json`, e.g. while iterating on art, where
/// re-running `zarvan pack-assets` after every image change is more
/// friction than just loading each image individually until the next
/// packed build. Meaningless unless `GameConfig.packedAtlasId` is also
/// set — this only gates *using* a packed atlas that's configured, it
/// can't summon one that isn't.
const bool usePackedAtlas = bool.fromEnvironment(
  'USE_PACKED_ATLAS',
  defaultValue: true,
);

/// One-line entry point: `void main() => runGame(MyGame());`. Wraps
/// [GameRunner] in a `MaterialApp`/`Scaffold` sized to fill the screen —
/// use `GameRunner` directly if you need to embed the game inside a
/// larger app instead of owning the whole screen.
void runGame(Game game) {
  runApp(
    MaterialApp(
      title: game.config.title,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(scaffoldBackgroundColor: game.config.backgroundColor),
      home: Scaffold(
        backgroundColor: game.config.backgroundColor,
        body: ValueListenableBuilder<ShaderPostFx>(
          valueListenable: game.postFx,
          builder: (context, fx, child) =>
              ShaderPostProcessed(fx: fx, child: child!),
          child: GameRunner(game: game),
        ),
      ),
    ),
  );
}
