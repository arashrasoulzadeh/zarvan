import 'dart:async' show Timer;
import 'dart:math' show cos, exp, sin, pi, sqrt, max, min;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart' show raycastTileMap;
// Hidden -- flutter/widgets.dart's own Velocity (gesture fling
// velocity) would otherwise collide with zarvan_core's component of
// the same name; every use of the physics one below is unambiguous.
import 'package:flutter/widgets.dart' hide Velocity;
import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/scheduler.dart';

import 'backdrop_blur.dart';
import 'camera.dart';
import 'camera_rig.dart';
import 'clip_shape.dart';
import 'parallax_layer.dart';
import 'viewport.dart';
import 'sprite.dart';
import 'sprite_culling.dart';
// Aliased -- `Text` collides with Flutter's own widget of the same
// name, which `package:flutter/widgets.dart` (imported above) already
// brings into scope.
import 'animation_transition.dart';
import 'day_night_cycle.dart';
import 'frame_stats.dart';
import 'particle.dart';
import 'text_painter_cache.dart';
import 'gpu_light_shader.dart';
import 'ambient_lighting_shader.dart';
import 'hud_bar.dart';
import 'shape.dart';
import 'shape_painter.dart';
import 'light2d.dart';
import 'nine_slice_sprite.dart';
import 'normal_mapping_combined_shader.dart';
import 'particle_dot_texture.dart';
import 'screen_tint.dart';
import 'shader_effect.dart';
import 'text.dart' as txt;
import 'colorblind_filter.dart';
import 'debug_memory.dart';
import 'sprite_atlas.dart';
import 'sprite_material.dart';
import 'static_tile_map_cache.dart';
import '../rendering_input_source.dart';

/// The Flutter shell: owns the game loop (Ticker -> `world.step(dt)`),
/// forwards keyboard input, and paints sprites. Contains zero gameplay
/// logic — everything it reads comes from `World` component stores, so a
/// game built on this never has to hand-roll ticker/painter boilerplate
/// (previously duplicated in the CLI template and the stress-test app).
class EngineView extends StatefulWidget {
  final World world;
  final AtlasRegistry atlasRegistry;
  final Camera camera;

  /// Multiplies the rendered width and height of every [Sprite] and frozen
  /// animation-transition sprite. Values from `0` (exclusive) to `1`
  /// (inclusive) trade sprite detail for lower GPU raster cost. Positions,
  /// simulation, and sprite anchor offsets are unchanged. Defaults to `1`.
  final double spriteRenderScale;

  /// Automatically reduce only world-space sprites whose projected bounds
  /// exceed [spriteLodMaxDimensionPx]. Disabled by default; screen-space
  /// sprites and near-viewport layers are left alone. This is a
  /// visual-quality tradeoff, so enable it deliberately and inspect the game
  /// on target devices.
  final bool autoSpriteLod;

  /// Longest projected sprite dimension, in logical pixels, before automatic
  /// LOD starts shrinking it. Only used when [autoSpriteLod] is true.
  final double spriteLodMaxDimensionPx;
  final RenderingInputSource? inputController;
  final TextDirection textDirection;
  final EntityId? cameraFollowEntity;

  /// How the camera follows [cameraFollowEntity]: dead-zone, look-ahead,
  /// easing and level bounds (see `CameraRig`). Null keeps the plain follow.
  final CameraRig? cameraRig;
  final Color backgroundColor;
  final bool paused;

  /// Whether this view advances the `World` (`true`, the default). Set `false` on
  /// every extra view of a world that one other view already steps -- split-screen
  /// draws one world through several cameras, and stepping it once per view would
  /// run the game at N times speed. A non-stepping view still follows its
  /// [cameraFollowEntity] and repaints.
  final bool stepsWorld;

  /// Shows a top-left debug panel: fps, tick count, live entity/sprite/
  /// particle counts, and resident memory (where available — not on
  /// web, `dart:io` has no memory API there, so that line is omitted).
  final bool showFpsOverlay;

  /// Draws collision debug outlines on top of everything else: a
  /// stroked circle for every `Collider` (green), and a stroked border
  /// per solid (red)/one-way (blue)/slope (orange) `TileMap` tile —
  /// "does my hitbox actually match what's drawn," the question this
  /// session's own physics debugging kept answering by hand-deriving
  /// coordinates instead. Doesn't draw `PlatformBody` rectangles —
  /// that's an `zarvan_gameplay` concept `EngineView` (`zarvan_core`
  /// + Flutter only) can't reference without a backward dependency; a
  /// game using `PlatformBody` walls would need its own overlay for
  /// those specifically.
  final bool showColliderDebug;

  /// Overlays Flutter's own built-in `PerformanceOverlay` — two live
  /// bar graphs, UI thread and **raster thread**, each frame's actual
  /// bar height. Exists specifically because [showFpsOverlay]/
  /// [FrameStats] can only ever measure this engine's own Dart-side
  /// work (`world.step`, `CustomPainter.paint` recording draw
  /// commands) — a real investigation found a genuine, sustained
  /// on-device lag whose cost was *entirely* on the raster thread
  /// (Skia/Impeller's GPU command encoding, well past what any
  /// Dart-side `Stopwatch` can see) and needed a raster-thread graph,
  /// not another Dart timer, to actually spot. This is that graph,
  /// exposed as a one-line opt-in instead of every game needing to
  /// know Flutter's `PerformanceOverlay` widget exists or how to wire
  /// it in above an `EngineView`. `false` by default (some real
  /// per-frame cost of its own — Flutter has to actually measure and
  /// draw the bars — so it stays opt-in, not part of
  /// [showFpsOverlay]).
  final bool showPerformanceOverlay;

  /// Called with the tap/click position converted to world coordinates
  /// via `camera.screenToWorld` — how a `Scene.handleTap` implementation
  /// (an ECS menu button, a door tapped in-world) learns where the
  /// player tapped without touching screen coordinates itself. Null (the
  /// default) disables tap handling entirely, so a game with no
  /// tap-driven UI pays nothing for it.
  final void Function(Offset worldPosition)? onWorldTap;

  /// Called the instant a pointer touches down, with its world position.
  /// Unlike [onWorldTap] (which waits for the finger to lift, and drops the
  /// tap if the finger drifts), this fires immediately -- what a fast,
  /// timer-driven UI such as a card bar needs. Null (default) adds no
  /// listener.
  final void Function(Offset worldPosition)? onWorldPointerDown;

  /// Called as a finger drags across the view: on every move with `ended`
  /// false, then once more with `ended` true when it lifts. `worldStart` is
  /// where the drag began and `worldDelta` how far it has gone since, both in
  /// world units, so a carousel can follow the finger live and decide on lift
  /// whether to commit or spring back. A tap is not a drag (Flutter only
  /// starts one after a small slop), and the direction is left to the scene.
  /// Null (the default) leaves drags unhandled, at no cost.
  final void Function(Offset worldStart, Offset worldDelta, bool ended)?
  onWorldDrag;

  /// Called when a mouse wheel or trackpad scroll signal fires over the view,
  /// with the pointer's world position and raw scroll delta in logical pixels.
  /// Null (the default) leaves scroll signals unhandled.
  final void Function(Offset worldPosition, Offset scrollDelta)? onWorldScroll;

  /// When set, decouples simulation from display refresh rate: instead
  /// of calling `world.step(dt)` once per rendered frame with whatever
  /// `dt` that frame happened to take (so physics behavior subtly
  /// differs between e.g. 30fps and 144fps — the same gravity constant
  /// integrated over a bigger or smaller `dt` each tick), real elapsed
  /// time accumulates and `world.step(fixedTimestepSeconds)` runs
  /// however many whole steps fit (capped at 5 per rendered frame, so a
  /// long pause/tab-switch can't spiral into simulating an ever-growing
  /// backlog), each with the exact same `dt` regardless of frame rate.
  /// The leftover fractional step is used to interpolate `Position` for
  /// `Sprite`/`Particle` rendering between the last two simulated
  /// states, so motion still looks smooth at a display rate faster than
  /// the fixed step (60Hz simulation on a 120Hz display, say) instead
  /// of visibly stepping. `null` (default) keeps the original variable-
  /// timestep-per-frame behavior exactly as it was before this existed.
  /// A typical value is `1 / 60`.
  final double? fixedTimestepSeconds;

  /// `1.0` (default) disables the ambient-darkness lighting pass
  /// entirely — the scene renders exactly as before this existed, at
  /// no per-frame cost beyond one comparison. A lower value darkens
  /// the whole scene by that fraction (`0.0` is fully black), with
  /// every `Light2D` entity punching a soft, falling-off-to-nothing
  /// hole back through to the scene's true colors at its `Position` —
  /// see `Light2D`'s doc comment for what this basic version does and
  /// deliberately doesn't do (no colored tint, no shadow casting).
  final double ambientBrightness;

  /// Colour-vision simulation applied to the whole view: `none`, `protanopia`, `deuteranopia` or
  /// `tritanopia` (the values of `PlayerOptions.colorblindMode`).
  final String colorblindMode;

  /// When set, drives the ambient-darkness pass's tint, and *scales*
  /// its brightness, from a looping time-of-day clock and current
  /// weather — see `DayNightCycle`'s own doc comment (`zarvan_rendering`)
  /// for the brightness curve/tint it computes. `advance(dt)` is called
  /// once per tick automatically, the same way `camera.update(dt)`
  /// already is. `null` (default) leaves [ambientBrightness] as the
  /// sole source of ambient darkness, at no per-frame cost beyond one
  /// comparison — fully backward compatible. When both are set, the
  /// effective brightness is `ambientBrightness * dayNightCycle.ambientBrightness`
  /// — [ambientBrightness] stays a real, participating ceiling (a
  /// scene's own tuned baseline for its lights), never silently
  /// discarded; full daylight (`dayNightCycle.ambientBrightness == 1.0`)
  /// reproduces [ambientBrightness] exactly.
  final DayNightCycle? dayNightCycle;

  /// Caps how often a tick (world step + repaint) actually runs, in
  /// frames per second — `null` (default) runs one tick per raw
  /// display callback, whatever the platform's actual refresh rate is
  /// (60Hz, 120Hz, uncapped on some web/desktop configurations). A
  /// ticker callback that arrives sooner than `1 / maxFps` since the
  /// last *processed* one is skipped outright (no world step, no
  /// repaint, negligible cost) rather than accumulated/batched, so
  /// this is a ceiling on frequency, not a guarantee of exactly that
  /// rate on a slower device. Set `60` for a stable, platform-
  /// independent simulation/render rate instead of however fast the
  /// display happens to run.
  final int? maxFps;

  /// When set, filled in with real wall-clock per-phase timing
  /// (`world.step`, paint, lighting) for the most recently rendered
  /// frame — see `FrameStats`'s own doc comment for why this exists.
  /// The timing itself (a couple of `Stopwatch` calls) always runs at
  /// negligible cost regardless; `null` (default) just means nowhere
  /// keeps the result *unless* [showFpsOverlay] is also on, which
  /// needs it for its own readout and uses an internal instance in
  /// that case. Pass your own instance to read/log/export the numbers
  /// yourself instead of (or in addition to) the on-screen overlay —
  /// e.g. print it every N frames, or send it to your own telemetry.
  final FrameStats? frameStats;

  /// Extra margin (screen pixels, before `camera.zoom`) `_collectTileMapItems`
  /// pads its visible-tile culling rect with on all 4 sides, beyond the
  /// existing 1-tile safety margin — `96.0` by default. Exists for two
  /// reasons: (1) a moving camera reveals tiles right at the viewport
  /// edge exactly on the frame they'd otherwise pop in; a buffer keeps
  /// them drawn (harmlessly, just off-screen) slightly before they're
  /// needed. (2) it's what makes the *caching* below actually pay off —
  /// a buffered range is recomputed only when the camera's real visible
  /// rect would no longer fit inside the last-computed buffered one, so
  /// normal-speed panning reuses the same cached tile range across many
  /// frames instead of recomputing it every single one. The recompute,
  /// when it does happen, also extends further in whichever direction
  /// the camera is currently moving (its own real velocity, sampled
  /// once per tick) — a small predictive look-ahead so a fast pan is
  /// less likely to immediately outrun the buffer it just got. `0`
  /// disables both the visual buffer and the caching (recomputes every
  /// frame using just the existing 1-tile margin, the original
  /// behavior). Real ingredients benchmarked together in
  /// `zarvan_gameplay/benchmark/render_pipeline_benchmark_test.dart`.
  final double cullBufferPx;

  /// `false` (default) uses the legacy multi-pass ambient lighting
  /// approach (saveLayer + dark rect + N light hole draws with
  /// BlendMode.dstOut). `true` enables the single-pass shader approach
  /// (`ambient_lighting.frag`) which computes the combined darkness mask
  /// for all lights in one fragment shader invocation — one full-screen
  /// quad draw instead of 1+N draws inside a saveLayer. This avoids the
  /// offscreen render target allocation and composite cost of the
  /// legacy approach. Lights with `castsShadows=true` or `coneAngle!=null`
  /// are NOT supported in the single-pass shader and will fall back to
  /// the legacy path for those specific lights (or be skipped in the
  /// shader pass). The legacy path remains the default for compatibility.
  final bool singlePassLighting;

  /// Resolution scale for the offscreen ambient-lighting darkness layer
  /// (`0.25` to `1.0`). Defaults to `1.0` for exact pixel parity. Setting
  /// `0.5` renders the low-frequency darkness mask at quarter pixel count
  /// (**4× less GPU fillrate**) and upscales smoothly, dramatically improving
  /// multi-light and shadow-heavy mobile scenes.
  final double lightingResolutionScale;

  /// When `true` and [lightingResolutionScale] is left at `1.0`, automatically
  /// drops the offscreen ambient-lighting mask to `0.5×` resolution whenever
  /// more than 8 lights are active (**~11× GPU speedup** verified on SM S731B
  /// with 64 shadowed lights). Defaults to `false` for exact pixel parity.
  final bool autoHalfResLighting;

  /// Let shadow-casting lights use the GPU shadow shader on their own when
  /// that is safe: the shader is loaded, the light blocks only on tile edges
  /// (no `Collider(blocksLight)` entities, no one-way platforms), it uses no
  /// CPU-only feature (`shadowSmoothingSeconds`, `openAirFalloffScale`) and
  /// fewer than 32 edges are near it. Anything else keeps the CPU raycast, so
  /// turning this on never changes what a shadow looks like or drops one.
  /// `Light2D.useGpuShadows` still forces the GPU path.
  final bool autoGpuShadows;

  /// Optional callback invoked after each world step with the time delta
  /// and the world. Useful for scene-specific per-frame logic like
  /// dialogue typewriter effects.
  final void Function(double dt, World world)? onPostTick;

  /// Returns whether another tick is needed after the current frame. When it
  /// returns `false`, the view stops requesting frames until pointer input or
  /// an unpause wakes it. Omit it for the usual continuously animated view.
  final bool Function()? shouldContinueTicking;

  /// Optional scene-owned signal for waking a view that has gone idle.
  final ValueListenable<int>? frameRequests;

  /// `false` (default) hides the auto-tile bitmask debug overlay. `true`
  /// shows the computed 4-direction bitmask (1=N, 2=E, 4=S, 8=W) for
  /// each solid tile cell, drawn as text on top of the tile. Only works
  /// for tiles in `TileMap.solidTileIds` that have autotile variants
  /// generated via `TileMap.withAutotile`. Useful for debugging
  /// autotiling logic and verifying bitmask computation. Text is drawn
  /// in white with black stroke for readability at any zoom.
  final bool showAutoTileBitmask;

  /// When `true`, renderables sharing the same `zIndex` are sorted by their
  /// world Y coordinate (smaller Y drawn behind larger Y) for top-down and
  /// isometric depth ordering. Defaults to `false` (batched fixed order).
  final bool ySort;

  /// Configuration for aspect-ratio and safe-area handling.
  /// When null (default), the game renders full-screen with no letterboxing.
  final ViewportConfig? viewportConfig;

  const EngineView({
    super.key,
    required this.world,
    required this.atlasRegistry,
    required this.camera,
    this.spriteRenderScale = 1.0,
    this.autoSpriteLod = false,
    this.spriteLodMaxDimensionPx = 128.0,
    this.inputController,
    this.textDirection = TextDirection.ltr,
    this.cameraFollowEntity,
    this.cameraRig,
    this.backgroundColor = const Color(0xFF000000),
    this.paused = false,
    this.stepsWorld = true,
    this.showFpsOverlay = false,
    this.showColliderDebug = false,
    this.showPerformanceOverlay = false,
    this.onWorldTap,
    this.onWorldPointerDown,
    this.onWorldDrag,
    this.onWorldScroll,
    this.fixedTimestepSeconds,
    this.ambientBrightness = 1.0,
    this.dayNightCycle,
    this.maxFps,
    this.frameStats,
    this.cullBufferPx = 96.0,
    this.singlePassLighting = false,
    this.lightingResolutionScale = 1.0,
    this.autoHalfResLighting = false,
    this.autoGpuShadows = true,
    this.showAutoTileBitmask = false,
    this.ySort = false,
    this.colorblindMode = 'none',
    this.onPostTick,
    this.shouldContinueTicking,
    this.frameRequests,
    this.viewportConfig,
  }) : assert(spriteRenderScale > 0 && spriteRenderScale <= 1),
       assert(spriteLodMaxDimensionPx > 0);

  @override
  State<EngineView> createState() => _EngineViewState();
}

class _EngineViewState extends State<EngineView>
    with SingleTickerProviderStateMixin {
  // State, not build locals: the view rebuilds every frame, and a drag spans
  // many of them.
  Offset? _dragStart;
  Offset? _dragEnd;

  final _EffectShaderCache _effectShaders = _EffectShaderCache();
  final TextPainterCache _textPainters = TextPainterCache();
  final _StaticTileMapChunkCache _staticTileMapChunkCache =
      _StaticTileMapChunkCache();
  final _ParallaxTileCache _parallaxTileCache = _ParallaxTileCache();

  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  Duration? _nextTickDue;

  /// Wakes the ticker again after it slept between two capped frames.
  Timer? _wakeTimer;

  /// How long before the next capped frame is due the ticker is woken, so a
  /// vsync lands just ahead of it. Sleeping only pays off when the cap leaves
  /// more than this plus about 12 ms between frames (a 30 fps cap).
  static const _wakeLead = Duration(milliseconds: 6);

  /// The first frame after the ticker wakes is stepped even if it lands a few
  /// milliseconds before the virtual clock's due time: the timer already did
  /// the waiting, and skipping it would cost a second wake (two frames per
  /// capped frame, seen as 60 fps under a 30 fps cap on a 120 Hz phone).
  bool _wakeFrame = false;
  // At 60 fps, a 120 Hz display leaves about 10.7 ms after the 6 ms wake
  // lead. Keep this below that interval so the ticker can sleep between
  // processed frames instead of waking and repainting at the display rate.
  static const _minSleep = Duration(milliseconds: 8);
  final FocusNode _focusNode = FocusNode();
  double _fps = 0;
  int? _memoryBytes;
  int _memorySampleCounter = 0;
  final List<double> _recentDts = [];
  double _lastDt = 0;

  /// `widget.frameStats` when given, otherwise an internal instance
  /// used only by [showFpsOverlay]'s own readout -- either way, one
  /// stable object per `State` (not recreated each build), so a
  /// `FrameStats` the painter writes into during `paint()` is still
  /// the same instance the next `build()` reads from.
  late FrameStats _frameStats;

  // Fixed-timestep bookkeeping -- unused (stays at defaults, at no
  // per-frame cost beyond a null check) when `fixedTimestepSeconds` is
  // null.
  double _accumulator = 0;
  final Map<EntityId, Position> _previousPositionsBuffer = {};
  Map<EntityId, Position> _previousPositions = const {};
  double _interpolationAlpha = 1;
  final _RenderFrameState _renderFrame = _RenderFrameState();
  final _FrameRepaintSignal _repaintSignal = _FrameRepaintSignal();
  final ValueNotifier<String> _debugTextNotifier = ValueNotifier<String>('');
  final Float64List _ambientLightData = Float64List(32 * 4);
  final Float64List _ambientLightColorData = Float64List(32 * 4);
  final Float64List _ambientLightFlagData = Float64List(32 * 4);
  final Float64List _ambientLightConeDirData = Float64List(32);

  // Camera-velocity tracking (world units/sec) -- used only to give
  // _collectTileMapItems's culling buffer a little predictive
  // look-ahead in whichever direction the camera is actually moving
  // (see EngineView.cullBufferPx's doc comment). Recomputed once per
  // tick from how far camera.x/y actually moved since last tick, after
  // cameraFollowEntity (if any) has already updated it this frame.
  double? _lastCameraX;
  double? _lastCameraY;
  double _cameraVelocityX = 0;
  double _cameraVelocityY = 0;

  /// Per-`TileMap` cached, buffered visible-tile range -- same `Map`
  /// instance reused every frame (like `_previousPositions` above), so
  /// a fresh `_EnginePainter` each build can still read/update what the
  /// previous frame computed. See `_collectTileMapItems`'s doc comment.
  final Map<EntityId, _TileCullCache> _tileCullCache = {};

  /// Cache of combined normal mapping textures (diffuse left half, normal right half).
  /// Key is "${diffuseAtlasId}:${normalAtlasId}".
  final Map<String, ui.Image> _combinedTextureCache = {};
  final _SpriteBatchPool _spriteBatchPool = _SpriteBatchPool();
  final _MirrorBatchPool _mirrorBatchPool = _MirrorBatchPool();
  final Map<int, List<int>> _spriteIndicesByZ = {};
  final Map<int, List<Position>> _spritePositionsByZ = {};
  final Map<int, _ShapeBucket> _shapeBucketsByZ = {};
  final Map<int, List<int>> _particleIndicesByZ = {};
  final Map<int, List<Position>> _particlePositionsByZ = {};
  final List<_GpuSolidCell> _gpuCellScratch = [];

  /// Viewport manager for aspect-ratio and safe-area handling.
  ViewportManager? _viewportManager;

  /// The latest layout from [_viewportManager], so taps and camera-follow use the drawn area's
  /// own size and origin instead of the whole screen's.
  ViewportLayout? _viewportLayout;

  static const _maxStepsPerFrame = 5;

  @override
  void initState() {
    super.initState();
    _frameStats = widget.frameStats ?? FrameStats();
    widget.frameRequests?.addListener(_wakeTicker);
    // A paused view steps and paints nothing, so there is no reason to wake
    // the CPU every vsync just to return early: a muted ticker schedules no
    // frames at all.
    _ticker = createTicker(_onTick)
      ..muted = widget.paused
      ..start();

    if (widget.viewportConfig != null) {
      _viewportManager = ViewportManager(widget.viewportConfig!);
    }
  }

  @override
  void didUpdateWidget(EngineView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.frameRequests != oldWidget.frameRequests) {
      oldWidget.frameRequests?.removeListener(_wakeTicker);
      widget.frameRequests?.addListener(_wakeTicker);
    }
    if (widget.paused != oldWidget.paused) {
      if (widget.paused) {
        _wakeTimer?.cancel();
        _wakeTimer = null;
        _ticker.muted = true;
      } else {
        _ticker.muted = false;
        if (!_ticker.isActive) _wakeTicker();
      }
    }
    if (widget.frameStats != oldWidget.frameStats) {
      _frameStats = widget.frameStats ?? FrameStats();
    }
    if (widget.viewportConfig != oldWidget.viewportConfig) {
      if (widget.viewportConfig != null) {
        _viewportManager = ViewportManager(widget.viewportConfig!);
      } else {
        _viewportManager = null;
        _viewportLayout = null;
      }
    }
  }

  void _onTick(Duration ticker) {
    if (_frameStats.collectActivityDiagnostics) _frameStats.tickerCallbacks++;
    // The frame's own timestamp, not the ticker's elapsed: a ticker that slept
    // between capped frames restarts at zero, the timestamp keeps counting.
    final elapsed = SchedulerBinding.instance.currentFrameTimeStamp;
    // maxFps caps how often a raw display callback is actually turned
    // into a world step + repaint. This is scheduled against a virtual
    // clock (_nextTickDue) that advances by exactly minInterval every
    // processed frame, rather than comparing against the last
    // *processed* callback's own (jittery) timestamp -- on a display
    // whose refresh interval isn't an exact multiple of minInterval
    // (a 90Hz or 120Hz phone capped to 60fps, e.g.), comparing against
    // the last processed timestamp makes alternating real frame
    // intervals unequal (e.g. ~11ms/~22ms on 90Hz->60fps) even though
    // the long-run average hits 60 -- visible as uneven, "not solid"
    // pacing rather than a real dropped-frame stutter. Anchoring to a
    // virtual clock that ticks forward by a fixed amount each time
    // removes that jitter; a stall (e.g. the app was backgrounded)
    // resyncs the virtual clock to now instead of bursting through a
    // backlog of catch-up frames.
    final maxFps = widget.maxFps;
    if (maxFps != null && maxFps > 0) {
      final minInterval = Duration(microseconds: (1e6 / maxFps).round());
      if (_nextTickDue != null && elapsed < _nextTickDue! && !_wakeFrame) {
        return;
      }
      _wakeFrame = false;
      final due = (_nextTickDue ?? elapsed) + minInterval;
      _nextTickDue = due < elapsed ? elapsed + minInterval : due;
    } else {
      _nextTickDue = null;
    }
    final dt = _lastTick == Duration.zero
        ? 0.0
        : (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (dt <= 0 || dt > 0.25) return;
    _lastDt = dt;
    if (widget.paused) return;
    if (_frameStats.collectActivityDiagnostics) _frameStats.processedTicks++;

    final stepStopwatch = Stopwatch()..start();
    final fixedDt = widget.fixedTimestepSeconds;
    if (!widget.stepsWorld) {
      // A secondary view of a world another view already steps (split-screen):
      // draw it and move its own camera, but never advance the simulation.
      _interpolationAlpha = 1;
    } else if (fixedDt == null || fixedDt <= 0) {
      widget.world.step(dt);
      _interpolationAlpha = 1;
    } else {
      _accumulator += dt;
      var steps = 0;
      while (_accumulator >= fixedDt && steps < _maxStepsPerFrame) {
        final isFinalStep =
            (_accumulator - fixedDt) < fixedDt ||
            steps + 1 == _maxStepsPerFrame;
        if (isFinalStep) {
          _previousPositions = _snapshotPositions();
        }
        widget.world.step(fixedDt);
        _accumulator -= fixedDt;
        steps++;
      }
      // A frame slow enough to hit the cap drops the excess backlog
      // rather than trying to catch up every subsequent frame too --
      // the alternative (never clamping) is the classic "spiral of
      // death" where a slow frame causes more simulation work, which
      // causes the next frame to be slower still.
      if (steps == _maxStepsPerFrame) _accumulator = 0;
      _interpolationAlpha = (_accumulator / fixedDt).clamp(0, 1);
    }
    stepStopwatch.stop();
    _frameStats.stepMs = stepStopwatch.elapsedMicroseconds / 1000;
    _frameStats.frameMs = dt * 1000;
    _frameStats.recordHistory();
    _frameStats.entities = widget.world.entities.count;
    _frameStats.sprites = widget.world.componentsOf<Sprite>().length;
    _frameStats.particles = widget.world.componentsOf<Particle>().length;

    // Call optional post-tick callback for scene-specific logic
    if (widget.stepsWorld) widget.onPostTick?.call(dt, widget.world);

    // Decays/recomputes any active Camera.shake() offset -- called
    // unconditionally (not just when cameraFollowEntity is set), since
    // a static camera still needs to shake on e.g. an explosion.
    widget.camera.update(dt);
    widget.dayNightCycle?.advance(dt);

    if (widget.showFpsOverlay) {
      _recentDts.add(dt);
      if (_recentDts.length > 30) _recentDts.removeAt(0);
      final avgDt = _recentDts.reduce((a, b) => a + b) / _recentDts.length;
      _fps = avgDt > 0 ? 1 / avgDt : 0;

      // Sampling every ~30 ticks (not every frame) since reading RSS
      // is comparatively expensive and this is a debug readout, not
      // something the render loop should pay full cost for.
      _memorySampleCounter++;
      if (_memorySampleCounter >= 30) {
        _memorySampleCounter = 0;
        _memoryBytes = currentMemoryUsageBytes();
      }
    }

    final followId = widget.cameraFollowEntity;
    if (followId != null) {
      final pos = widget.world.componentsOf<Position>().get(followId);
      if (pos != null) {
        final box = context.findRenderObject() as RenderBox?;
        final viewport = _viewportLayout?.contentRect.size ?? box?.size;
        final rig = widget.cameraRig;
        if (rig != null) {
          final v = widget.world.componentsOf<Velocity>().get(followId);
          rig.update(
            widget.camera,
            targetX: pos.x,
            targetY: pos.y,
            velocityX: v?.x ?? 0,
            velocityY: v?.y ?? 0,
            dt: dt,
            viewportSize: viewport,
            defaultBounds: Rect.fromLTWH(
              0,
              0,
              widget.world.width,
              widget.world.height,
            ),
          );
        } else {
          widget.camera.follow(
            pos.x,
            pos.y,
            viewportSize: viewport,
            worldWidth: widget.world.width,
            worldHeight: widget.world.height,
          );
        }
      }
      final vel = widget.world.componentsOf<Velocity>().get(followId);
      _frameStats.followedSpeed = vel == null
          ? null
          : sqrt(vel.x * vel.x + vel.y * vel.y);
    } else {
      _frameStats.followedSpeed = null;
    }

    // After camera.follow() above has settled this tick's real
    // position -- so a followed player's own speed doesn't get
    // double-counted as camera lag on top of its own motion.
    if (dt > 0) {
      final lastX = _lastCameraX;
      final lastY = _lastCameraY;
      if (lastX != null && lastY != null) {
        _cameraVelocityX = (widget.camera.x - lastX) / dt;
        _cameraVelocityY = (widget.camera.y - lastY) / dt;
      }
      _lastCameraX = widget.camera.x;
      _lastCameraY = widget.camera.y;
    }

    // Fired last, once every field above has this tick's real value --
    // see FrameStats.onSpike's own doc comment for why this exists
    // (catches every spiking frame directly, with no sampling gap, as
    // opposed to a periodic logging Timer that can miss one entirely).
    if (_frameStats.frameMs > _frameStats.spikeThresholdMs) {
      _frameStats.onSpike?.call(_frameStats);
    }

    _renderFrame
      ..previousPositions = _previousPositions
      ..interpolationAlpha = _interpolationAlpha
      ..frameDtSeconds = _lastDt
      ..cameraVelocityX = _cameraVelocityX
      ..cameraVelocityY = _cameraVelocityY;
    if (widget.showFpsOverlay) {
      _debugTextNotifier.value = _debugText();
    }
    _repaintSignal.markNeedsPaint();
    if (widget.shouldContinueTicking?.call() == false) {
      _wakeTimer?.cancel();
      _wakeTimer = null;
      _wakeFrame = false;
      _nextTickDue = null;
      _lastTick = Duration.zero;
      _ticker.stop();
      return;
    }
    _sleepUntilNextFrame(elapsed);
  }

  void _wakeTicker() {
    if (!mounted || widget.paused || _ticker.isActive) return;
    if (_frameStats.collectActivityDiagnostics) _frameStats.explicitWakes++;
    _wakeTimer?.cancel();
    _wakeTimer = null;
    _lastTick = Duration.zero;
    _nextTickDue = null;
    _wakeFrame = true;
    _ticker.start();
    _repaintSignal.markNeedsPaint();
  }

  /// Under a `maxFps` cap that leaves room between frames, stops the ticker
  /// until the next frame is due. A vsync ticker would otherwise wake the app
  /// at the display's rate (120 Hz) just to skip most of them, and each wake
  /// still presents a frame; seen on a 120 Hz phone as ~120 frames/s under a
  /// 30 fps cap.
  void _sleepUntilNextFrame(Duration now) {
    final due = _nextTickDue;
    if (due == null) return;
    final maxFps = widget.maxFps;
    final views = SchedulerBinding.instance.platformDispatcher.views;
    if (maxFps != null && views.isNotEmpty) {
      final refreshRate = views.first.display.refreshRate;
      if (refreshRate > 0 && maxFps >= refreshRate) return;
    }
    final delay = due - now - _wakeLead;
    if (delay < _minSleep) return;
    _ticker.stop();
    _wakeTimer?.cancel();
    if (_frameStats.collectActivityDiagnostics) _frameStats.scheduledSleeps++;
    _wakeTimer = Timer(delay, () {
      if (_frameStats.collectActivityDiagnostics) _frameStats.timerWakeups++;
      _wakeTimer = null;
      _wakeFrame = true;
      if (mounted && !_ticker.isActive) _ticker.start();
    });
  }

  /// Reuses [_previousPositionsBuffer] to avoid reallocating a full map and
  /// `Position` wrapper per entity on every fixed-timestep frame. Only
  /// fixed-timestep mode calls this, and only right before the final sub-step.
  Map<EntityId, Position> _snapshotPositions() {
    final positions = widget.world.componentsOf<Position>();
    final snapshot = _previousPositionsBuffer;
    for (var i = 0; i < positions.length; i++) {
      final entity = positions.entityAt(i);
      final p = positions.denseAt(i);
      final existing = snapshot[entity];
      if (existing != null) {
        existing
          ..x = p.x
          ..y = p.y;
      } else {
        snapshot[entity] = Position(p.x, p.y);
      }
    }
    if (snapshot.length > positions.length) {
      snapshot.removeWhere((id, _) => positions.get(id) == null);
    }
    return snapshot;
  }

  @override
  void dispose() {
    _wakeTimer?.cancel();
    widget.frameRequests?.removeListener(_wakeTicker);
    _ticker.dispose();
    _repaintSignal.dispose();
    _debugTextNotifier.dispose();
    _focusNode.dispose();
    _effectShaders.dispose();
    _textPainters.dispose();
    _staticTileMapChunkCache.dispose();
    _parallaxTileCache.dispose();
    for (final bucket in _shapeBucketsByZ.values) {
      bucket.disposeCache();
    }
    _shapeBucketsByZ.clear();
    for (final image in _combinedTextureCache.values) {
      image.dispose();
    }
    _combinedTextureCache.clear();
    super.dispose();
  }

  /// fps/tick/entity-sprite-particle counts, plus memory where
  /// available (not on web — see `debug_memory.dart`). Reads
  /// `componentsOf<TileMap>`/`componentsOf<Particle>` the same as the painter
  /// does, so it assumes the same `registerCoreComponents`/
  /// `registerFlutterComponents` precondition `EngineView` already has.
  String _debugText() {
    final world = widget.world;
    return [
      'fps: ${_fps.toStringAsFixed(0)}',
      'tick: ${world.tick}',
      'entities: ${world.entities.count}',
      'sprites: ${world.componentsOf<Sprite>().length}',
      'particles: ${world.componentsOf<Particle>().length}',
      if (_memoryBytes case final mem?)
        'mem: ${(mem / (1024 * 1024)).toStringAsFixed(1)} MB',
      // One line per FrameStats field here (unlike FrameStats.toString()
      // itself, which stays a single line -- that's also what the
      // `debugPrint('DIAG $_frameStats')`-style console logging reads,
      // where one line per log entry is what actually matters) --
      // packed onto one line this overlay routinely ran past the
      // viewport's right edge and overlapped the counters above it.
      'frame: ${_frameStats.frameMs.toStringAsFixed(2)}ms',
      'step: ${_frameStats.stepMs.toStringAsFixed(2)}ms',
      'paint: ${_frameStats.paintMs.toStringAsFixed(2)}ms',
      'light: ${_frameStats.lightingMs.toStringAsFixed(2)}ms',
      'speed: ${_frameStats.followedSpeed == null ? 'n/a' : _frameStats.followedSpeed!.toStringAsFixed(1)}',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.inputController;
    _renderFrame
      ..previousPositions = _previousPositions
      ..interpolationAlpha = _interpolationAlpha
      ..frameDtSeconds = _lastDt
      ..cameraVelocityX = _cameraVelocityX
      ..cameraVelocityY = _cameraVelocityY;
    if (widget.showFpsOverlay) {
      _debugTextNotifier.value = _debugText();
    }
    final painter = _EnginePainter(
      world: widget.world,
      atlasRegistry: widget.atlasRegistry,
      camera: widget.camera,
      spriteRenderScale: widget.spriteRenderScale,
      autoSpriteLod: widget.autoSpriteLod,
      spriteLodMaxDimensionPx: widget.spriteLodMaxDimensionPx,
      backgroundColor: widget.backgroundColor,
      showColliderDebug: widget.showColliderDebug,
      previousPositions: _previousPositions,
      interpolationAlpha: _interpolationAlpha,
      ambientBrightness: widget.ambientBrightness,
      dayNightCycle: widget.dayNightCycle,
      frameDtSeconds: _lastDt,
      frameStats: _frameStats,
      cullBufferPx: widget.cullBufferPx,
      cameraVelocityX: _cameraVelocityX,
      cameraVelocityY: _cameraVelocityY,
      tileCullCache: _tileCullCache,
      staticTileMapChunkCache: _staticTileMapChunkCache,
      parallaxTileCache: _parallaxTileCache,
      singlePassLighting: widget.singlePassLighting,
      lightingResolutionScale: widget.lightingResolutionScale,
      autoHalfResLighting: widget.autoHalfResLighting,
      autoGpuShadows: widget.autoGpuShadows,
      showAutoTileBitmask: widget.showAutoTileBitmask,
      ySort: widget.ySort,
      combinedTextureCache: _combinedTextureCache,
      spriteBatchPool: _spriteBatchPool,
      mirrorBatchPool: _mirrorBatchPool,
      spriteIndicesByZ: _spriteIndicesByZ,
      spritePositionsByZ: _spritePositionsByZ,
      shapeBucketsByZ: _shapeBucketsByZ,
      particleIndicesByZ: _particleIndicesByZ,
      particlePositionsByZ: _particlePositionsByZ,
      gpuCellScratch: _gpuCellScratch,
      effectShaders: _effectShaders,
      textPainters: _textPainters,
      textDirection: widget.textDirection,
      repaint: _repaintSignal,
      frameState: _renderFrame,
      ambientLightData: _ambientLightData,
      ambientLightColorData: _ambientLightColorData,
      ambientLightFlagData: _ambientLightFlagData,
      ambientLightConeDirData: _ambientLightConeDirData,
    );

    Widget child;

    if (_viewportManager != null) {
      // Use LayoutBuilder to get screen size and apply viewport layout
      child = LayoutBuilder(
        builder: (context, constraints) {
          final screenSize = Size(constraints.maxWidth, constraints.maxHeight);
          final safeArea = MediaQuery.of(context).padding;
          final safeAreaRRect = ui.RRect.fromLTRBAndCorners(
            safeArea.left,
            safeArea.top,
            constraints.maxWidth - safeArea.right,
            constraints.maxHeight - safeArea.bottom,
          );

          final layout = _viewportManager!.computeLayout(
            screenSize,
            safeAreaRRect,
          );
          _viewportLayout = layout;
          if (widget.viewportConfig!.fitWorld && widget.world.width > 0) {
            final byWidth = layout.contentRect.width / widget.world.width;
            final byHeight = layout.contentRect.height / widget.world.height;
            widget.camera.zoom = widget.viewportConfig!.fillScreen
                ? (byWidth < byHeight ? byWidth : byHeight)
                : byWidth;
          }

          // Build the game content with letterboxing
          return Stack(
            children: [
              // Letterbox/pillarbox background
              if (layout.isLetterboxed || layout.isPillarboxed)
                Positioned.fill(
                  child: ColoredBox(
                    color: Color(widget.viewportConfig!.letterboxColorArgb),
                  ),
                ),
              // Game content clipped to viewport
              Positioned(
                left: layout.contentRect.left,
                top: layout.contentRect.top,
                width: layout.contentRect.width,
                height: layout.contentRect.height,
                child: ClipRect(
                  child: CustomPaint(
                    painter: painter,
                    size: layout.contentRect.size,
                  ),
                ),
              ),
              // FPS overlay (on top of everything)
              if (widget.showFpsOverlay)
                Positioned(
                  left: layout.contentRect.left + 4,
                  top: layout.contentRect.top + 4,
                  child: ValueListenableBuilder<String>(
                    valueListenable: _debugTextNotifier,
                    builder: (_, value, __) => Text(
                      value,
                      style: const TextStyle(
                        color: Color(0xFF00FF00),
                        fontSize: 12,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    } else {
      // No viewport config - original behavior
      child = CustomPaint(painter: painter, size: Size.infinite);
    }

    child = colorblindFiltered(widget.colorblindMode, child);

    if (widget.showFpsOverlay) {
      child = Stack(
        children: [
          child,
          Positioned(
            left: 4,
            top: 4,
            child: ValueListenableBuilder<String>(
              valueListenable: _debugTextNotifier,
              builder: (_, value, __) => Text(
                value,
                style: const TextStyle(
                  color: Color(0xFF00FF00),
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (controller != null) {
      child = Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: (node, event) => controller.handleKeyEvent(event),
        child: child,
      );
    }

    final onWorldTap = widget.onWorldTap;
    final onWorldDrag = widget.onWorldDrag;
    final onWorldPointerDown = widget.onWorldPointerDown;
    final onWorldScroll = widget.onWorldScroll;
    if (onWorldTap != null ||
        onWorldDrag != null ||
        onWorldPointerDown != null ||
        onWorldScroll != null) {
      Offset toWorld(Offset local) {
        final box = context.findRenderObject() as RenderBox?;
        final layout = _viewportLayout;
        return layout == null
            ? widget.camera.screenToWorld(local, box?.size ?? Size.zero)
            : widget.camera.screenToWorld(
                layout.screenToContent(local),
                layout.contentRect.size,
              );
      }

      if (onWorldPointerDown != null || onWorldScroll != null) {
        child = Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: onWorldPointerDown == null
              ? null
              : (event) {
                  _wakeTicker();
                  onWorldPointerDown(toWorld(event.localPosition));
                },
          onPointerSignal: onWorldScroll == null
              ? null
              : (event) {
                  if (event is PointerScrollEvent) {
                    _wakeTicker();
                    onWorldScroll(
                      toWorld(event.localPosition),
                      event.scrollDelta,
                    );
                  }
                },
          child: child,
        );
      }

      child = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: onWorldTap == null
            ? null
            : (details) {
                _wakeTicker();
                onWorldTap(toWorld(details.localPosition));
              },
        onPanStart: onWorldDrag == null
            ? null
            : (details) {
                _wakeTicker();
                _dragStart = _dragEnd = details.localPosition;
              },
        onPanUpdate: onWorldDrag == null
            ? null
            : (details) {
                _wakeTicker();
                final start = _dragStart;
                if (start == null) return;
                _dragEnd = details.localPosition;
                final from = toWorld(start);
                onWorldDrag(from, toWorld(_dragEnd!) - from, false);
              },
        onPanEnd: onWorldDrag == null
            ? null
            : (_) {
                _wakeTicker();
                final start = _dragStart, end = _dragEnd;
                _dragStart = _dragEnd = null;
                if (start == null || end == null) return;
                final from = toWorld(start);
                onWorldDrag(from, toWorld(end) - from, true);
              },
        child: child,
      );
    }

    if (!widget.showPerformanceOverlay) return child;

    // Flutter's own bar-graph widget, not this engine's -- see
    // EngineView.showPerformanceOverlay's doc comment for why a raster-
    // thread graph specifically (not another Dart-side FrameStats
    // number) is what this adds. Needs an explicit height (Flutter's
    // own convention -- see its docs/examples): tall enough for both
    // bars to actually be readable, not so tall it eats the screen.
    return Stack(
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SizedBox(height: 150, child: PerformanceOverlay.allEnabled()),
        ),
      ],
    );
  }
}

/// One live `FragmentShader` per shader-effect entity, reused every frame:
/// creating a native shader for every effect on every frame (dozens in a busy
/// scene) costs allocations and garbage-collection pauses that showed up as
/// frame spikes on a real device. Only the uniforms change per frame. Lives in
/// the view's `State`, because the painter itself is rebuilt every frame.
class _EffectShaderCache {
  final Map<int, ({EffectShader kind, ui.FragmentShader shader})> _byEntity =
      {};

  /// The cached shader for [entity], made on first use; null while the
  /// program is still compiling.
  ui.FragmentShader? shaderFor(int entity, EffectShader kind) {
    final cached = _byEntity[entity];
    if (cached != null && identical(cached.kind, kind)) return cached.shader;
    final fresh = kind.shader();
    if (fresh == null) return null;
    cached?.shader.dispose();
    _byEntity[entity] = (kind: kind, shader: fresh);
    return fresh;
  }

  /// Disposes the shaders of entities that no longer have an effect.
  void prune(ComponentStore<ShaderEffect> effects) {
    if (_byEntity.isEmpty) return;
    final live = <int>{
      for (var i = 0; i < effects.length; i++) effects.entityAt(i),
    };
    _byEntity.removeWhere((entity, entry) {
      if (live.contains(entity)) return false;
      entry.shader.dispose();
      return true;
    });
  }

  void dispose() {
    for (final e in _byEntity.values) {
      e.shader.dispose();
    }
    _byEntity.clear();
  }
}

class _EnginePainter extends CustomPainter {
  final World world;
  final AtlasRegistry atlasRegistry;
  final Camera camera;
  final double spriteRenderScale;
  final bool autoSpriteLod;
  final double spriteLodMaxDimensionPx;
  final Color backgroundColor;
  final TextDirection textDirection;
  final bool showColliderDebug;

  /// Positions as of just before the most recently simulated fixed
  /// step — empty (the default) when `EngineView.fixedTimestepSeconds`
  /// is null, in which case [interpolationAlpha] is always `1` and
  /// [_interpolated] is exactly equivalent to reading `Position`
  /// directly. See `EngineView.fixedTimestepSeconds`'s doc comment.
  final Map<EntityId, Position> previousPositions;
  final double interpolationAlpha;
  final double ambientBrightness;

  /// When set, overrides [ambientBrightness]/a plain black overlay with
  /// this clock's computed brightness and ARGB tint — see
  /// `EngineView.dayNightCycle`'s own doc comment.
  final DayNightCycle? dayNightCycle;

  /// [ambientBrightness] scaled by [dayNightCycle]'s own computed
  /// brightness (`1.0`, a no-op multiplier, when no cycle is set) —
  /// what every ambient-darkness site below should actually read.
  /// Deliberately a *multiply*, not a full override: an earlier version
  /// of this let [dayNightCycle] replace [ambientBrightness] outright,
  /// which silently discarded a scene's own tuned baseline (found live
  /// -- `test_game`'s prison level ships `ambientBrightness: 0.25`,
  /// carefully tuned against its torches/lava-glow lights; a
  /// `dayNightCycle` reaching deep night (brightness ~0.18, *brighter*
  /// than 0.25) would have made the whole level lighter than its
  /// authored baseline, not darker as intended, purely because 0.25 was
  /// discarded rather than participating). Multiplying instead means
  /// [ambientBrightness] acts as a scene-authored ceiling the cycle can
  /// only ever dim *further*, in proportion — never silently replaced,
  /// and full daylight (`dayNightCycle.ambientBrightness == 1.0`)
  /// reproduces the original baseline exactly (`x * 1.0 == x`).
  double get _effectiveAmbientBrightness =>
      ambientBrightness * (dayNightCycle?.ambientBrightness ?? 1.0);

  /// [dayNightCycle]'s computed tint when set (else plain black
  /// `0xFF000000`, matching the overlay's pre-`DayNightCycle` behavior
  /// exactly), further scaled toward black by [ambientBrightness].
  ///
  /// `DayNightCycle.ambientColorArgb` already scales its own hue by the
  /// *cycle's* brightness (see that getter's doc comment) — but it has
  /// no way to know about this scene's *own* [ambientBrightness]
  /// ceiling, which [_effectiveAmbientBrightness] above also folds in.
  /// Without this second scaling, color and the alpha actually used for
  /// the overlay could still desync: e.g. a scene-tuned
  /// `ambientBrightness: 0.25` combined with a cycle brightness of
  /// ~0.8 gives a *combined* brightness of ~0.2 (correctly dark, per
  /// `_effectiveAmbientBrightness`) — but the cycle's own tint, scaled
  /// only by its own ~0.8, would still read as a fairly bright color.
  /// Composited at the correctly-high alpha that ~0.2 combined
  /// brightness produces, that still-bright tint could end up visibly
  /// *brighter* than an area a light had actually revealed back to the
  /// scene's true (but comparatively dim) colors — the same on-screen
  /// inversion `DayNightCycle.ambientColorArgb`'s own fix addressed,
  /// caught again here once a scene supplies both a `dayNightCycle`
  /// *and* a non-default `ambientBrightness` together (prison.level.json's
  /// combination, real DIAG evidence of the fix in
  /// `day_night_cycle_view_test.dart`).
  int get _effectiveAmbientColorArgb {
    final cycle = dayNightCycle;
    if (cycle == null) return 0xFF000000;
    return (Color.lerp(
              const Color(0xFF000000),
              Color(cycle.ambientColorArgb),
              ambientBrightness.clamp(0, 1),
            ) ??
            const Color(0xFF000000))
        .toARGB32();
  }

  /// [_effectiveAmbientBrightness] below this actually darkens
  /// something visible; at or above it, the ambient overlay's alpha
  /// (`(1 - brightness) * 255`, rounded to the nearest 8-bit channel
  /// value Skia can even represent) rounds to exactly `0` — fully
  /// transparent, pixel-identical to never having drawn it. `1.0` (a
  /// plain `< 1.0` check) would still pay for the entire pass
  /// (`saveLayer`, every light's reveal/tint/shadow-cast gradient —
  /// real, measured GPU cost; see this repo's own on-device raster-
  /// thread profiling in `TODO.md`) for brightness values indistinguishable
  /// from `1.0` in the final image, e.g. `0.999` (common right at a
  /// `DayNightCycle`'s dawn/dusk transition, or `EngineView.ambientBrightness`
  /// combined with a cycle briefly near its own peak). `0.5 / 255`
  /// below `1.0` is the exact boundary where that rounding starts to
  /// matter, not a hand-tuned guess.
  static const double _ambientBrightnessSkipThreshold = 1.0 - 0.5 / 255;

  /// Real wall-clock seconds since the last rendered frame — used only
  /// to advance `Light2D.shadowSmoothingSeconds`' exponential smoothing
  /// at the actual render frame rate (not the simulation's fixed/
  /// variable tick rate, which can differ). `0` (the default) makes
  /// every smoothed ray jump straight to its raw value the first time
  /// it's read, same as smoothing being off.
  final double frameDtSeconds;

  /// Written into (not read from) during [paint] — see `FrameStats`'s
  /// own doc comment. Never null in practice (`_EngineViewState`
  /// always supplies at least its own internal instance), but kept
  /// nullable so a painter built without one (e.g. directly in a
  /// test) doesn't need to fabricate one just to satisfy this field.
  final FrameStats? frameStats;

  /// See `EngineView.cullBufferPx`'s own doc comment.
  final double cullBufferPx;

  /// World units/sec, sampled once per tick by `_EngineViewState` — see
  /// `EngineView.cullBufferPx`'s doc comment on the predictive
  /// look-ahead these drive.
  final double cameraVelocityX;
  final double cameraVelocityY;

  /// Same `Map` instance across every frame's fresh `_EnginePainter` —
  /// see `EngineView.cullBufferPx`'s doc comment and `_TileCullCache`.
  final Map<EntityId, _TileCullCache> tileCullCache;

  final _StaticTileMapChunkCache? staticTileMapChunkCache;
  final _ParallaxTileCache? parallaxTileCache;

  /// `true` enables the single-pass shader approach for ambient lighting
  /// (see `EngineView.singlePassLighting`). When enabled, the legacy
  /// multi-pass approach is skipped and `ambient_lighting.frag` computes
  /// the combined darkness mask in one fragment shader pass.
  final bool singlePassLighting;
  final double lightingResolutionScale;
  final bool autoHalfResLighting;

  /// See `EngineView.autoGpuShadows`.
  final bool autoGpuShadows;

  /// `true` enables the auto-tile bitmask debug overlay, showing the
  /// computed 4-direction bitmask (1=N, 2=E, 4=S, 8=W) for each solid
  /// tile cell as text on top of the tile. Only works for tiles in
  /// `TileMap.solidTileIds` that have autotile variants generated via
  /// `TileMap.withAutotile`. Text is drawn in white with black stroke
  /// for readability at any zoom.
  final bool showAutoTileBitmask;
  final bool ySort;

  /// Cache of combined normal mapping textures (diffuse left half, normal right half).
  /// Key is "${diffuseAtlasId}:${normalAtlasId}".
  final Map<String, ui.Image> combinedTextureCache;
  final _SpriteBatchPool? spriteBatchPool;
  final _MirrorBatchPool? mirrorBatchPool;
  final Map<int, List<int>>? spriteIndicesByZ;
  final Map<int, List<Position>>? spritePositionsByZ;
  final Map<int, _ShapeBucket>? shapeBucketsByZ;
  final Map<int, List<int>>? particleIndicesByZ;
  final Map<int, List<Position>>? particlePositionsByZ;
  final List<_GpuSolidCell>? gpuCellScratch;
  final _EffectShaderCache effectShaders;
  final TextPainterCache textPainters;
  final _RenderFrameState? frameState;
  final Float64List? ambientLightData;
  final Float64List? ambientLightColorData;
  final Float64List? ambientLightFlagData;
  final Float64List? ambientLightConeDirData;

  Map<EntityId, Position> get _prevPositions =>
      frameState?.previousPositions ?? previousPositions;
  double get _interpAlpha =>
      frameState?.interpolationAlpha ?? interpolationAlpha;
  double get _frameDt => frameState?.frameDtSeconds ?? frameDtSeconds;
  double get _camVelX => frameState?.cameraVelocityX ?? cameraVelocityX;
  double get _camVelY => frameState?.cameraVelocityY ?? cameraVelocityY;

  _EnginePainter({
    required this.world,
    required this.atlasRegistry,
    required this.camera,
    this.spriteRenderScale = 1.0,
    this.autoSpriteLod = false,
    this.spriteLodMaxDimensionPx = 128.0,
    required this.backgroundColor,
    this.textDirection = TextDirection.ltr,
    this.showColliderDebug = false,
    this.previousPositions = const {},
    this.interpolationAlpha = 1,
    this.ambientBrightness = 1.0,
    this.dayNightCycle,
    this.frameDtSeconds = 0,
    this.frameStats,
    this.cullBufferPx = 96.0,
    this.cameraVelocityX = 0,
    this.cameraVelocityY = 0,
    required this.tileCullCache,
    this.staticTileMapChunkCache,
    this.parallaxTileCache,
    this.singlePassLighting = false,
    this.lightingResolutionScale = 1.0,
    this.autoHalfResLighting = false,
    this.autoGpuShadows = true,
    this.showAutoTileBitmask = false,
    this.ySort = false,
    required this.combinedTextureCache,
    this.spriteBatchPool,
    this.mirrorBatchPool,
    this.spriteIndicesByZ,
    this.spritePositionsByZ,
    this.shapeBucketsByZ,
    this.particleIndicesByZ,
    this.particlePositionsByZ,
    this.gpuCellScratch,
    required this.effectShaders,
    required this.textPainters,
    Listenable? repaint,
    this.frameState,
    this.ambientLightData,
    this.ambientLightColorData,
    this.ambientLightFlagData,
    this.ambientLightConeDirData,
  }) : super(repaint: repaint);

  /// [current]'s position blended with wherever that entity was just
  /// before the last fixed step, by [interpolationAlpha] — smooths
  /// motion between simulated states when rendering happens more often
  /// than the fixed step runs. Falls back to [current] outright for an
  /// entity with no recorded previous position (just spawned this
  /// frame, or fixed-timestep mode isn't in use at all).
  Offset _interpolated(EntityId entity, Position current) {
    final alpha = _interpAlpha;
    if (alpha >= 1.0) return Offset(current.x, current.y);
    final prevMap = _prevPositions;
    if (prevMap.isEmpty) return Offset(current.x, current.y);
    final prev = prevMap[entity];
    if (prev == null) return Offset(current.x, current.y);
    return Offset(
      prev.x + (current.x - prev.x) * alpha,
      prev.y + (current.y - prev.y) * alpha,
    );
  }

  final List<_ClipShapeInfo> _clipReveals = [];
  final List<_ClipShapeInfo> _clipCutouts = [];
  final List<_ClipShapeInfo> _clipGlobalRevealTextures = [];
  final Map<double, Path> _cutoutsBySoftness = {};

  @override
  void paint(Canvas canvas, Size size) {
    final paintStopwatch = Stopwatch()..start();
    spriteBatchPool?.reset();
    mirrorBatchPool?.reset();
    final stats = frameStats;
    if (stats?.collectSpriteDiagnostics == true) {
      stats!
        ..spriteCandidates = 0
        ..spritesVisible = 0
        ..spritesCulled = 0
        ..estimatedSpriteCoverageRatio = 0
        ..spriteDrawCalls = 0;
    }
    frameStats?.lightingMs =
        0; // accumulated across every _drawLighting call this frame
    final positions = world.componentsOf<Position>();
    final clipShapes = world.componentsOf<ClipShape>();
    final reveals = _clipReveals..clear();
    final cutouts = _clipCutouts..clear();
    Map<int, List<_ClipShapeInfo>>? scopedClips;
    for (var i = 0; i < clipShapes.length; i++) {
      final entity = clipShapes.entityAt(i);
      final shape = clipShapes.denseAt(i);
      final worldPos = positions.get(entity);
      if (worldPos == null) continue;
      final info = _ClipShapeInfo(
        shape,
        camera.worldToScreen(worldPos.x, worldPos.y, size),
      );
      final target = shape.targetEntityId;
      if (target != null) {
        ((scopedClips ??= {})[target] ??= []).add(info);
      } else {
        (shape.mode == ClipShapeMode.reveal ? reveals : cutouts).add(info);
      }
    }

    // Collect light render info early so normal-mapped sprites can use it
    final lights = _collectLightRenderInfo(size, positions);

    // "reveal" has to *clip drawing as it happens* (a real Canvas is
    // immediate-mode -- there's no way to retroactively confine
    // already-drawn pixels to a region after the fact), so it wraps
    // the entire body below in a save/clipPath/restore, applied before
    // a single pixel of it is drawn. "cutout" is the opposite problem
    // -- it has to *erase* pixels the body below is about to draw, so
    // it wraps that same body in an extra saveLayer, punching holes
    // (`BlendMode.dstOut`, same technique `_drawLighting`'s own
    // darkness pass already uses) once everything is on the layer,
    // right before compositing it back. Both are skipped entirely
    // (i.e. free) whenever no `ClipShape` of that mode exists.
    if (cutouts.isNotEmpty) canvas.saveLayer(Offset.zero & size, Paint());

    canvas.save();
    final globalRevealTextures = _clipGlobalRevealTextures..clear();
    if (reveals.isNotEmpty) {
      final combined = Path();
      var hasPathReveal = false;
      for (final info in reveals) {
        if (info.shape.maskTextureAssetId != null) {
          globalRevealTextures.add(info);
        } else {
          combined.addPath(_clipShapePath(info), Offset.zero);
          hasPathReveal = true;
        }
      }
      if (hasPathReveal) {
        canvas.clipPath(combined);
      }
    }
    if (globalRevealTextures.isNotEmpty) {
      canvas.saveLayer(Offset.zero & size, Paint());
    }

    canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor);

    final items = <_DrawItem>[];
    var order = 0;
    order = _collectParallaxItems(items, order, size, positions);
    order = _collectTileMapItems(items, order, size, positions);
    order = _collectAnimationTransitionItems(items, order, size, positions);
    order = _collectSpriteItems(items, order, size, positions, lights);
    order = _collectNormalMappedSpriteItems(
      items,
      order,
      size,
      positions,
      lights,
    );
    order = _collectParticleItems(items, order, size, positions);
    order = _collectTextItems(items, order, size, positions);
    order = _collectHudBarItems(items, order, size, positions);
    order = _collectShapeItems(items, order, size, positions);
    order = _collectShaderEffectItems(items, order, size, positions);
    _collectNineSliceItems(items, order, positions);

    // Stable by construction (`order` is a strictly increasing
    // tie-breaker assigned in the engine's original draw order --
    // parallax, then tiles, then sprites, then particles, each in
    // ComponentStore order) -- ties at the same zIndex (the default:
    // everything at 0) reproduce that original order exactly.
    var needsSort = false;
    for (var i = 1; i < items.length; i++) {
      final previous = items[i - 1];
      final current = items[i];
      if (previous.zIndex > current.zIndex ||
          (previous.zIndex == current.zIndex &&
              ((ySort && previous.sortY > current.sortY) ||
                  (!ySort && previous.order > current.order) ||
                  (ySort &&
                      previous.sortY == current.sortY &&
                      previous.order > current.order)))) {
        needsSort = true;
        break;
      }
    }
    if (needsSort) {
      items.sort((a, b) {
        final byZ = a.zIndex.compareTo(b.zIndex);
        if (byZ != 0) return byZ;
        if (ySort) {
          final byY = a.sortY.compareTo(b.sortY);
          if (byY != 0) return byY;
        }
        return a.order.compareTo(b.order);
      });
    }

    if (scopedClips != null) {
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final eid = item.entityId;
        if (eid == null) continue;
        final masks = scopedClips[eid];
        if (masks == null || masks.isEmpty) continue;
        final inner = item.paint;
        items[i] = _DrawItem(
          item.zIndex,
          item.order,
          (canvas) => _paintWithScopedClips(canvas, size, masks, inner),
          sortY: item.sortY,
          entityId: eid,
        );
      }
    }

    // Coalesce consecutive untinted single-image sprite batches across
    // z-layers (e.g. z-sort stress scenes with hundreds of z bands sharing
    // one atlas). Preserves exact painter's order because batches append in
    // sorted z/order sequence and no other draw items intervene.
    if (items.length > 1) {
      final hasBlur = _hasActiveBackdropBlur();
      if (!hasBlur) {
        var write = 0;
        final mergedPaint = Paint();
        for (var i = 0; i < items.length; i++) {
          final startItem = items[i];
          final img = startItem.mergeImage;
          final firstBatch = startItem.mergeBatch;
          if (img == null || firstBatch == null) {
            items[write++] = startItem;
            continue;
          }
          var end = i + 1;
          while (end < items.length &&
              identical(items[end].mergeImage, img) &&
              items[end].mergeBatch != null) {
            end++;
          }
          if (end - i == 1) {
            items[write++] = startItem;
            continue;
          }
          final merged = spriteBatchPool?.acquire() ?? _SpriteBatch();
          for (var j = i; j < end; j++) {
            merged.appendFrom(items[j].mergeBatch!);
          }
          items[write++] = _DrawItem(
            startItem.zIndex,
            startItem.order,
            (canvas) {
              canvas.drawRawAtlas(
                img,
                merged.transforms,
                merged.rects,
                null,
                null,
                null,
                mergedPaint,
              );
            },
            sortY: startItem.sortY,
            mergeImage: img,
            mergeBatch: merged,
          );
          i = end - 1;
        }
        if (write < items.length) {
          items.length = write;
        }
      }
    }

    // Skip the whole ambient-darkness/lighting pass (a real, measured
    // GPU cost -- see the doc comment on _ambientBrightnessSkipThreshold)
    // whenever it would end up doing nothing visible anyway. A plain
    // `< 1.0` would still run the full pass (saveLayer, reveal
    // gradients, the works) for e.g. brightness 0.999, even though the
    // resulting darkness overlay rounds to fully-transparent (alpha 0)
    // once quantized to an 8-bit color channel -- pixel-identical to
    // not drawing it at all, just paid for anyway.
    if (_effectiveAmbientBrightness < _ambientBrightnessSkipThreshold) {
      _paintZBanded(canvas, size, positions, items, precomputedLights: lights);
    } else {
      _paintItems(canvas, size, items);
    }

    _drawScreenTint(canvas, size);

    // Drawn last (on top of everything else) and outside the z-sorted
    // item list entirely -- debug outlines are diagnostic, not part of
    // the game's actual draw order, so they always win regardless of
    // any zIndex a real renderable happens to have.
    if (showColliderDebug) {
      _drawColliderDebug(canvas, size, positions);
      _drawTileMapDebug(canvas, size, positions);
    }

    if (globalRevealTextures.isNotEmpty) {
      final maskPaint = Paint()..blendMode = BlendMode.dstIn;
      for (final info in globalRevealTextures) {
        _drawMaskTexture(canvas, info, maskPaint);
      }
      canvas.restore();
    }

    canvas.restore(); // undo the reveal clip (a no-op if none applied)

    if (cutouts.isNotEmpty) {
      // Group cutouts sharing the same blur softness into one Path so Impeller
      // runs one MaskFilter.blur pass per softness level instead of one per shape.
      final bySoftness = _cutoutsBySoftness..clear();
      final texCutouts = <_ClipShapeInfo>[];
      for (final info in cutouts) {
        if (info.shape.maskTextureAssetId != null) {
          texCutouts.add(info);
          continue;
        }
        final s = info.shape.softness > 0 ? info.shape.softness * camera.zoom : 0.0;
        (bySoftness[s] ??= Path()).addPath(_clipShapePath(info), Offset.zero);
      }
      final paint = Paint()..blendMode = BlendMode.dstOut;
      for (final entry in bySoftness.entries) {
        paint.maskFilter = entry.key > 0
            ? ui.MaskFilter.blur(ui.BlurStyle.normal, entry.key)
            : null;
        canvas.drawPath(entry.value, paint);
      }
      if (texCutouts.isNotEmpty) {
        paint.maskFilter = null;
        for (final info in texCutouts) {
          _drawMaskTexture(canvas, info, paint);
        }
      }
      canvas.restore(); // composite the holed layer back
    }
    paintStopwatch.stop();
    frameStats?.paintMs = paintStopwatch.elapsedMicroseconds / 1000;
  }

  void _paintWithScopedClips(
    Canvas canvas,
    Size size,
    List<_ClipShapeInfo> masks,
    void Function(Canvas) paint,
  ) {
    final scopedReveals = <_ClipShapeInfo>[];
    final scopedCutouts = <_ClipShapeInfo>[];
    for (final info in masks) {
      (info.shape.mode == ClipShapeMode.reveal ? scopedReveals : scopedCutouts)
          .add(info);
    }
    final needsLayer =
        scopedCutouts.isNotEmpty ||
        scopedReveals.any((m) => m.shape.maskTextureAssetId != null);
    if (needsLayer) canvas.saveLayer(Offset.zero & size, Paint());
    canvas.save();
    final pathReveals = Path();
    var hasPathReveal = false;
    final texReveals = <_ClipShapeInfo>[];
    for (final info in scopedReveals) {
      if (info.shape.maskTextureAssetId != null) {
        texReveals.add(info);
      } else {
        pathReveals.addPath(_clipShapePath(info), Offset.zero);
        hasPathReveal = true;
      }
    }
    if (hasPathReveal) canvas.clipPath(pathReveals);
    paint(canvas);
    canvas.restore();
    if (texReveals.isNotEmpty) {
      final revealPaint = Paint()..blendMode = BlendMode.dstIn;
      for (final info in texReveals) {
        _drawMaskTexture(canvas, info, revealPaint);
      }
    }
    if (scopedCutouts.isNotEmpty) {
      final cutPaint = Paint()..blendMode = BlendMode.dstOut;
      for (final info in scopedCutouts) {
        if (info.shape.maskTextureAssetId != null) {
          cutPaint.maskFilter = null;
          _drawMaskTexture(canvas, info, cutPaint);
        } else {
          final s =
              info.shape.softness > 0 ? info.shape.softness * camera.zoom : 0.0;
          cutPaint.maskFilter = s > 0
              ? ui.MaskFilter.blur(ui.BlurStyle.normal, s)
              : null;
          canvas.drawPath(_clipShapePath(info), cutPaint);
        }
      }
    }
    if (needsLayer) canvas.restore();
  }

  void _drawMaskTexture(Canvas canvas, _ClipShapeInfo info, Paint paint) {
    final assetId = info.shape.maskTextureAssetId;
    if (assetId == null || !atlasRegistry.has(assetId)) return;
    final img = atlasRegistry.resolve(assetId).image;
    final w = info.shape.width * camera.zoom;
    final h = info.shape.height * camera.zoom;
    final dst = Rect.fromCenter(center: info.screenPos, width: w, height: h);
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    canvas.drawImageRect(img, src, dst, paint);
  }

  /// The screen-space `Path` for one `ClipShape` — a closed polygon (when
  /// `polygon` has `>= 3` vertices), circle (`addOval`), or rectangle
  /// (`addRect`) centered on [_ClipShapeInfo.screenPos], scaled by
  /// `Camera.zoom`.
  Path _clipShapePath(_ClipShapeInfo info) =>
      clipShapeToPath(info.shape, info.screenPos, camera.zoom);

  /// Draws [items] in order; with an active `BackdropBlur` the ones below its
  bool _hasActiveBackdropBlur() {
    final blurs = world.componentsOf<BackdropBlur>();
    for (var i = 0; i < blurs.length; i++) {
      if (blurs.denseAt(i).sigma > 0) return true;
    }
    return false;
  }

  /// `belowZIndex` go through one blurred layer first.
  void _paintItems(Canvas canvas, Size size, List<_DrawItem> items) {
    final blurs = world.componentsOf<BackdropBlur>();
    BackdropBlur? blur;
    for (var i = 0; i < blurs.length; i++) {
      if (blurs.denseAt(i).sigma > 0) {
        blur = blurs.denseAt(i);
        break;
      }
    }
    var index = 0;
    final blurSigma = blur == null ? 0.0 : blur.sigma * camera.zoom;
    if (blur != null && blurSigma > 0.05) {
      final sigma = blurSigma;
      canvas.saveLayer(
        Offset.zero & size,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.clamp,
          ),
      );
      while (index < items.length && items[index].zIndex < blur.belowZIndex) {
        items[index].paint(canvas);
        index++;
      }
      canvas.restore();
    }
    for (; index < items.length; index++) {
      items[index].paint(canvas);
    }
  }

  /// Splits [items] into z-bands at every `Light2D.minZIndex`/
  /// `maxZIndex` boundary and draws + lights each band in isolation
  /// (its own `saveLayer`/`restore`) before the next band's content is
  /// drawn on top — see `Light2D.minZIndex`'s doc comment for why: a
  /// light scoped to one band must only darken/reveal that band's own
  /// content, never anything drawn before or after it in z-order. No
  /// light in [items]' world using `minZIndex`/`maxZIndex` collapses
  /// this back to exactly one band covering everything, i.e. the
  /// original single full-screen pass — this path costs nothing extra
  /// for a game that never sets those fields.
  void _paintZBanded(
    Canvas canvas,
    Size size,
    ComponentStore<Position> positions,
    List<_DrawItem> items, {
    List<_LightRenderInfo>? precomputedLights,
  }) {
    final lights = world.componentsOf<Light2D>();
    final boundaries = <int>{};
    for (var i = 0; i < lights.length; i++) {
      final light = lights.denseAt(i);
      if (light.minZIndex != null) boundaries.add(light.minZIndex!);
      if (light.maxZIndex != null) boundaries.add(light.maxZIndex! + 1);
    }

    if (boundaries.isEmpty) {
      _paintItems(canvas, size, items);
      _drawLighting(
        canvas,
        size,
        positions,
        precomputedLights: precomputedLights,
      );
      return;
    }

    final fullRect = Offset.zero & size;
    final sorted = boundaries.toList()..sort();
    final edges = [_negInfZ, ...sorted, _posInfZ];

    var itemIndex = 0;
    for (var b = 0; b < edges.length - 1; b++) {
      final start = edges[b];
      final end = edges[b + 1];
      // A representative z within this band, used to test each light's
      // range against it -- valid because bands are cut exactly at the
      // points where light coverage can change, so every z inside one
      // band gives the same answer for every light.
      final bandZ = start == _negInfZ ? end - 1 : start;

      canvas.saveLayer(fullRect, Paint());
      while (itemIndex < items.length && items[itemIndex].zIndex < end) {
        items[itemIndex].paint(canvas);
        itemIndex++;
      }
      _drawLighting(
        canvas,
        size,
        positions,
        precomputedLights: precomputedLights,
        lightFilter: (light) =>
            bandZ >= (light.minZIndex ?? _negInfZ) &&
            bandZ <= (light.maxZIndex ?? _posInfZ),
      );
      canvas.restore();
    }
  }

  static const int _negInfZ = -1 << 30;
  static const int _posInfZ = 1 << 30;

  /// Ambient-darkness lighting pass (see `EngineView.ambientBrightness`
  /// and `Light2D`'s doc comments) — drawn as its own layer entirely on
  /// top of the already-composited scene rather than woven into the
  /// z-sorted item list, since it darkens *everything* underneath it
  /// regardless of that content's own zIndex, which a z-sorted item
  /// can't express. `saveLayer` isolates the darkness rect + light
  /// holes from the rest of the canvas so `BlendMode.dstOut` only
  /// erases within this layer (the black rect just drawn), not
  /// anything drawn before `paint` even started this pass; `restore`
  /// then composites the resulting mask (opaque black where dark,
  /// transparent where a light reached) back over the real scene with
  /// normal alpha blending, which is what actually darkens it.
  ///
  /// [lightFilter], when given (by `_paintZBanded`, scoping this call to
  /// one z-band), skips any light it returns `false` for — `null` (the
  /// plain, unbanded path) includes every light, identical to before
  /// z-scoped lights existed.
  ///
  /// Whenever [lightFilter] is given, the darkness rect below composites
  /// with `BlendMode.srcATop` instead of the default `srcOver` — src-atop
  /// only paints where the destination *already has* alpha, at that
  /// alpha's own strength, so this pass darkens only pixels `_paintZBanded`
  /// already drew into this band's layer and leaves the rest of it fully
  /// transparent. Plain `srcOver` (used for the unbanded, single-pass
  /// call, where "the destination" is the whole already-drawn scene, which
  /// covers 100% of the screen) would otherwise have this band's darkness
  /// rect blanket the *entire* screen in opaque black regardless of
  /// whether this band drew anything there — silently erasing whatever
  /// every other band composited before or after it. Caught by a real
  /// pixel-sampling test (not just "renders without crashing"): a
  /// zIndex-1 sprite outside a zIndex-0-scoped light's range was
  /// correctly left dark, but so was the zIndex-0 sprite the light was
  /// actually supposed to reveal, because the zIndex-1 band's own (empty
  /// there) darkness rect painted over the whole canvas afterward.
  List<_LightRenderInfo> _collectLightRenderInfo(
    Size size,
    ComponentStore<Position> positions,
  ) {
    final lights = world.componentsOf<Light2D>();
    final infos = <_LightRenderInfo>[];
    if (lights.length == 0) return infos;
    final fullRect = Offset.zero & size;
    for (var i = 0; i < lights.length; i++) {
      final entity = lights.entityAt(i);
      final light = lights.denseAt(i);
      final rawPos = positions.get(entity);
      if (rawPos == null) continue;
      if (light.radius <= 0 || light.intensity <= 0.004) continue;

      // Same interpolation `Sprite`/`Particle` rendering already gets
      // -- without this, a light attached to a moving entity would
      // visibly lag/step relative to that entity's own smoothly-
      // interpolated sprite whenever fixedTimestepSeconds is set,
      // since Position alone (the fixed-step *simulation* value) can
      // be one whole fixed step behind the render frame.
      final interpolated = _interpolated(entity, rawPos);
      final worldPos = Position(interpolated.dx, interpolated.dy);
      final screenPos = camera.worldToScreen(worldPos.x, worldPos.y, size);
      final screenRadius = light.radius * camera.zoom;
      if (!_circleIntersectsRect(screenPos, screenRadius, fullRect)) continue;
      final probe = _LightRenderInfo(light, screenPos, screenRadius, null, worldPos);
      final useGpu = _useGpuShadowsFor(light, entity, probe, size);
      final gpuSegments = useGpu ? probe.gpuSegments : null;
      final clipPath = _lightClipPath(
        light,
        worldPos,
        size,
        entity,
        useGpu: useGpu,
      );
      infos.add(
        _LightRenderInfo(
          light,
          screenPos,
          screenRadius,
          clipPath,
          worldPos,
          useGpu: useGpu,
          gpuSegments: gpuSegments,
        ),
      );
    }
    return infos;
  }

  /// Whether [light] draws its shadow with the GPU shader this frame: forced
  /// by `Light2D.useGpuShadows`, or chosen automatically when
  /// [autoGpuShadows] is on and the GPU result would match the CPU one (see
  /// `EngineView.autoGpuShadows`).
  bool _useGpuShadowsFor(
    Light2D light,
    EntityId lightEntity,
    _LightRenderInfo probe,
    Size size,
  ) {
    if (!light.castsShadows) return false;
    if (light.useGpuShadows) return true;
    // Features only the CPU raycast implements: the GPU shader would
    // silently ignore them, so a light that uses one stays on the CPU.
    if (!autoGpuShadows ||
        light.blockOneWayPlatforms ||
        light.shadowSmoothingSeconds != 0 ||
        light.openAirFalloffScale != 1.0) {
      return false;
    }
    if (!GpuLightShader.isReady) {
      GpuLightShader.warmUp(); // load now; the CPU path covers until ready
      return false;
    }
    if (_collectLightBlockingColliders(lightEntity).isNotEmpty) return false;
    final segments = _gpuLightSegmentsFor(probe, size);
    probe.gpuSegments = segments;
    return segments.length < _gpuMaxSegments * 2;
  }

  /// Draws one `Light2D.useGpuShadows` light with the `light_shadow.frag`
  /// shader, occluded by nearby solid tile edges.
  ///
  /// With [revealDarkness] the disc is drawn inside the ambient-darkness
  /// layer with `BlendMode.dstOut`, white and fully opaque, so it lifts the
  /// darkness exactly where a CPU light would, minus the shadowed pixels.
  /// Without it the light's own colour is added over the scene (the tint).
  /// An earlier version drew every GPU light as an additive white glow over
  /// the scene and never lifted the darkness, so an untinted light showed as
  /// a solid white disc (confirmed on a Samsung SM-S731B, release build).
  static int _lastGpuSegmentCount = _gpuMaxSegments;

  void _drawGpuLight(
    Canvas canvas,
    _LightRenderInfo info,
    Size size, {
    required bool revealDarkness,
  }) {
    // A degenerate uRadius (0, negative, NaN/Infinity) is undefined behavior
    // on the GPU, not a clean no-op, so it must never reach the shader.
    if (!info.screenRadius.isFinite || info.screenRadius <= 0) return;
    if (!info.screenPos.dx.isFinite || !info.screenPos.dy.isFinite) return;

    final segments = info.gpuSegments ??= _gpuLightSegmentsFor(info, size);
    final segmentCount = segments.length ~/ 2;

    // Fast path: an unoccluded GPU light produces the exact same radial falloff
    // as a CPU gradient circle without invoking the ray-segment shader.
    if (segmentCount == 0 && revealDarkness) {
      final intensity = info.light.intensity.clamp(0.0, 1.0);
      canvas.drawCircle(
        info.screenPos,
        info.screenRadius,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = ui.Gradient.radial(
            info.screenPos,
            info.screenRadius,
            _falloffColors(Color.fromRGBO(255, 255, 255, intensity)),
            _falloffStops,
          ),
      );
      return;
    }

    final shader = GpuLightShader.shader();
    if (shader == null) return;

    final color = revealDarkness
        ? const Color(0xFFFFFFFF)
        : Color(info.light.colorArgb);

    var u = 0;
    shader
      ..setFloat(u++, size.width)
      ..setFloat(u++, size.height)
      ..setFloat(u++, info.screenPos.dx)
      ..setFloat(u++, info.screenPos.dy)
      ..setFloat(u++, info.screenRadius)
      ..setFloat(u++, info.light.intensity.clamp(0.0, 1.0))
      ..setFloat(u++, color.r)
      ..setFloat(u++, color.g)
      ..setFloat(u++, color.b)
      ..setFloat(u++, color.a)
      ..setFloat(u++, segmentCount.toDouble());
    for (var i = 0; i < segmentCount; i++) {
      final a = segments[i * 2];
      final b = segments[i * 2 + 1];
      shader
        ..setFloat(u++, a.dx)
        ..setFloat(u++, a.dy)
        ..setFloat(u++, b.dx)
        ..setFloat(u++, b.dy);
    }
    // Only zero slots that were populated by the previous call instead of
    // writing all 128 floats for every light.
    if (_lastGpuSegmentCount > segmentCount) {
      for (var i = segmentCount; i < _lastGpuSegmentCount; i++) {
        shader
          ..setFloat(u++, 0)
          ..setFloat(u++, 0)
          ..setFloat(u++, 0)
          ..setFloat(u++, 0);
      }
    }
    _lastGpuSegmentCount = segmentCount;

    // Draw a circle instead of a square bounding rect to skip ~27% wasted
    // corner fragment shader invocations.
    canvas.drawCircle(
      info.screenPos,
      info.screenRadius,
      Paint()
        ..shader = shader
        ..blendMode = revealDarkness ? BlendMode.dstOut : BlendMode.screen,
    );
  }

  /// correctly left dark, but so was the zIndex-0 sprite the light was
  /// actually supposed to reveal, because the zIndex-1 band's own (empty
  /// there) darkness rect painted over the whole canvas afterward.
  void _drawLighting(
    Canvas canvas,
    Size size,
    ComponentStore<Position> positions, {
    List<_LightRenderInfo>? precomputedLights,
    bool Function(Light2D)? lightFilter,
  }) {
    final lightingStopwatch = Stopwatch()..start();
    final lights = world.componentsOf<Light2D>();
    final fullRect = Offset.zero & size;

    // Single-pass shader path: enabled when singlePassLighting=true,
    // not z-banded (lightFilter==null), and no lights use features the
    // shader doesn't support (castsShadows, coneAngle, useGpuShadows).
    // Falls back to legacy multi-pass otherwise.
    final bool useSinglePass =
        singlePassLighting &&
        lightFilter == null &&
        !_hasUnsupportedLights(lights, lightFilter);

    if (useSinglePass) {
      _drawLightingSinglePass(canvas, size, positions, lights, lightFilter);
      lightingStopwatch.stop();
      final stats = frameStats;
      if (stats != null)
        stats.lightingMs += lightingStopwatch.elapsedMicroseconds / 1000;
      return;
    }

    // Reuse light render info collected earlier in paint() so shadow-casting
    // raycasts and tile-edge extraction never run twice in one frame.
    final List<_LightRenderInfo> infos;
    if (precomputedLights != null) {
      infos = lightFilter == null
          ? precomputedLights
          : [
              for (final info in precomputedLights)
                if (lightFilter(info.light)) info,
            ];
    } else {
      infos = _collectLightRenderInfo(size, positions);
    }

    final configuredScale = lightingResolutionScale.clamp(0.25, 1.0);
    final lightScale = (autoHalfResLighting &&
            configuredScale >= 0.999 &&
            infos.length > 8)
        ? 0.5
        : configuredScale;
    final useScaledLayer = lightScale < 0.999 && lightFilter == null;
    if (useScaledLayer) {
      final invScale = 1.0 / lightScale;
      final scaledRect = Rect.fromLTWH(
        0,
        0,
        size.width * lightScale,
        size.height * lightScale,
      );
      canvas.save();
      canvas.scale(invScale, invScale);
      canvas.saveLayer(scaledRect, Paint());
      canvas.scale(lightScale, lightScale);
    } else {
      canvas.saveLayer(
        fullRect,
        lightFilter != null
            ? (Paint()..blendMode = BlendMode.srcATop)
            : Paint(),
      );
    }
    canvas.drawRect(
      fullRect,
      Paint()
        ..color = Color(
          _effectiveAmbientColorArgb,
        ).withValues(alpha: (1 - _effectiveAmbientBrightness).clamp(0, 1)),
    );

    for (final info in infos) {
      // GPU lights apply occlusion in their own shader. An unshadowed CPU
      // reveal here would illuminate the pixels their shader blocks, so they
      // punch through the darkness with the shadowed disc instead.
      if (info.useGpu) {
        _drawGpuLight(canvas, info, size, revealDarkness: true);
        continue;
      }
      final intensity = info.light.intensity.clamp(0.0, 1.0);
      final revealPaint = Paint()
        ..blendMode = BlendMode.dstOut
        ..shader = ui.Gradient.radial(
          info.screenPos,
          info.screenRadius,
          _falloffColors(Color.fromRGBO(255, 255, 255, intensity)),
          _falloffStops,
        )
        ..maskFilter = _shadowEdgeMaskFilter(info);
      _drawLightGradientCircle(canvas, info, revealPaint);
    }

    canvas.restore();
    if (useScaledLayer) canvas.restore();

    // Color tint: additive, drawn *after* the darkness mask is
    // composited back onto the real scene (BlendMode.plus needs the
    // scene's actual colors underneath it, not the black mask) --
    // skipped per-light whenever colorArgb's alpha is 0 (the default),
    // so a game that never sets a tint pays nothing for this pass.
    for (final info in infos) {
      if (info.useGpu) continue;
      final tintColor = Color(info.light.colorArgb);
      if (tintColor.a == 0) continue;

      final tintPaint = Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          info.screenPos,
          info.screenRadius,
          _falloffColors(tintColor),
          _falloffStops,
        );
      _drawLightGradientCircle(canvas, info, tintPaint);
    }

    // Overbright glow: also additive (BlendMode.plus, same reasoning
    // as the tint pass above -- needs the real scene colors
    // underneath), but plain white and independent of colorArgb, so
    // overlapping lights' glows genuinely stack past what the
    // brightness-reveal pass alone can reach (that pass only ever
    // erases darkness back to the scene's *original* brightness, which
    // can't make an overlap area brighter than either light manages
    // alone -- see Light2D.overbrightIntensity's doc comment). Skipped
    // per-light whenever overbrightIntensity is 0 (the default), so a
    // game that never sets it pays nothing extra.
    for (final info in infos) {
      if (info.useGpu) continue;
      final peak = info.light.overbrightIntensity.clamp(0.0, 1.0);
      if (peak == 0) continue;

      final overbrightPaint = Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          info.screenPos,
          info.screenRadius,
          _falloffColors(Color.fromRGBO(255, 255, 255, peak)),
          _falloffStops,
        );
      _drawLightGradientCircle(canvas, info, overbrightPaint);
    }

    // GPU-shader shadow-casting tint pass: an untinted GPU light only reveals
    // darkness (above), exactly like a CPU light; a tinted one also adds its
    // colour on top, occluded by the same segments. BlendMode.screen keeps
    // overlapping tints bounded (src + dst - src*dst never exceeds white).
    for (final info in infos) {
      if (!info.useGpu) continue;
      if (Color(info.light.colorArgb).a == 0) continue;
      _drawGpuLight(canvas, info, size, revealDarkness: false);
    }
    lightingStopwatch.stop();
    final stats = frameStats;
    if (stats != null)
      stats.lightingMs += lightingStopwatch.elapsedMicroseconds / 1000;
  }

  /// Returns true if any light in [lights] uses features not supported
  /// by the single-pass shader (castsShadows, coneAngle, useGpuShadows).
  /// Such lights require the legacy multi-pass path.
  bool _hasUnsupportedLights(
    ComponentStore<Light2D> lights,
    bool Function(Light2D)? lightFilter,
  ) {
    for (var i = 0; i < lights.length; i++) {
      final light = lights.denseAt(i);
      if (lightFilter != null && !lightFilter(light)) continue;
      // ambient_lighting.frag only ever computes a darkness-reveal mask
      // (see its own header comment) — it packs uLightColors but never
      // reads them, so a tinted light's colorArgb alpha silently did
      // nothing under the single-pass path. Route it through the
      // legacy multi-pass path instead, which has a real additive
      // tint pass, same as the other per-light features the shader
      // doesn't support.
      if (light.castsShadows ||
          light.coneAngle != null ||
          light.useGpuShadows ||
          Color(light.colorArgb).a > 0) {
        return true;
      }
    }
    return false;
  }

  /// Single-pass ambient lighting using `ambient_lighting.frag` shader.
  /// Computes the combined darkness mask for all lights in one fragment
  /// shader invocation, drawing a single full-screen quad instead of
  /// 1 (dark rect) + N (light holes) draws inside a saveLayer.
  void _drawLightingSinglePass(
    Canvas canvas,
    Size size,
    ComponentStore<Position> positions,
    ComponentStore<Light2D> lights,
    bool Function(Light2D)? lightFilter,
  ) {
    final shader = AmbientLightingShader.shader();
    if (shader == null) {
      // Shader not ready yet — silently skip this frame, legacy path
      // would have been used if singlePassLighting was false.
      return;
    }

    final fullRect = Offset.zero & size;
    const int maxLights = 32;

    // Pack light data into reusable uniform arrays (avoids 416-double alloc/frame).
    final lightData = ambientLightData ?? Float64List(maxLights * 4);
    final lightColorData = ambientLightColorData ?? Float64List(maxLights * 4);
    final lightFlagData = ambientLightFlagData ?? Float64List(maxLights * 4);
    final lightConeDirData = ambientLightConeDirData ?? Float64List(maxLights);
    lightData.fillRange(0, lightData.length, 0.0);
    lightColorData.fillRange(0, lightColorData.length, 0.0);
    lightFlagData.fillRange(0, lightFlagData.length, 0.0);
    lightConeDirData.fillRange(0, lightConeDirData.length, 0.0);

    int lightCount = 0;
    for (var i = 0; i < lights.length && lightCount < maxLights; i++) {
      final entity = lights.entityAt(i);
      final light = lights.denseAt(i);
      if (lightFilter != null && !lightFilter(light)) continue;
      final rawPos = positions.get(entity);
      if (rawPos == null) continue;
      if (light.radius <= 0 || light.intensity <= 0) continue;

      // Same interpolation as legacy path
      final interpolated = _interpolated(entity, rawPos);
      final worldPos = Position(interpolated.dx, interpolated.dy);
      final screenPos = camera.worldToScreen(worldPos.x, worldPos.y, size);
      final screenRadius = light.radius * camera.zoom;

      // Viewport culling
      if (!_circleIntersectsRect(screenPos, screenRadius, fullRect)) continue;

      final baseIdx = lightCount * 4;
      lightData[baseIdx] = screenPos.dx;
      lightData[baseIdx + 1] = screenPos.dy;
      lightData[baseIdx + 2] = screenRadius;
      lightData[baseIdx + 3] = light.intensity.clamp(0.0, 1.0);

      final color = Color(light.colorArgb);
      lightColorData[baseIdx] = color.r;
      lightColorData[baseIdx + 1] = color.g;
      lightColorData[baseIdx + 2] = color.b;
      lightColorData[baseIdx + 3] = color.a;

      // Flags: x=castsShadows (unsupported, always 0 here), y=hasCone, z=coneAngle, w=reserved
      // Since we filtered out castsShadows and coneAngle, these are all 0.
      // But we keep the structure for future extension.
      lightFlagData[baseIdx] = 0.0; // castsShadows
      lightFlagData[baseIdx + 1] = 0.0; // hasCone
      lightFlagData[baseIdx + 2] = 0.0; // coneAngle
      lightFlagData[baseIdx + 3] = 0.0; // reserved

      lightConeDirData[lightCount] = 0.0; // coneDirection

      lightCount++;
    }

    if (lightCount == 0) {
      // No visible lights — draw plain ambient darkness
      canvas.drawRect(
        fullRect,
        Paint()
          ..color = Color(
            _effectiveAmbientColorArgb,
          ).withValues(alpha: (1 - _effectiveAmbientBrightness).clamp(0, 1)),
      );
      return;
    }

    // Set shader uniforms
    final ambientColor = Color(_effectiveAmbientColorArgb);
    var u = 0;
    shader
      ..setFloat(u++, size.width)
      ..setFloat(u++, size.height)
      ..setFloat(u++, ambientColor.r)
      ..setFloat(u++, ambientColor.g)
      ..setFloat(u++, ambientColor.b)
      ..setFloat(u++, ambientColor.a)
      ..setFloat(u++, _effectiveAmbientBrightness.clamp(0.0, 1.0))
      ..setFloat(u++, lightCount.toDouble());

    // uLights[32] - vec4(pos.x, pos.y, radius, intensity)
    for (int i = 0; i < maxLights; i++) {
      final base = i * 4;
      shader
        ..setFloat(u++, lightData[base])
        ..setFloat(u++, lightData[base + 1])
        ..setFloat(u++, lightData[base + 2])
        ..setFloat(u++, lightData[base + 3]);
    }

    // uLightColors[32] - vec4(r, g, b, a)
    for (int i = 0; i < maxLights; i++) {
      final base = i * 4;
      shader
        ..setFloat(u++, lightColorData[base])
        ..setFloat(u++, lightColorData[base + 1])
        ..setFloat(u++, lightColorData[base + 2])
        ..setFloat(u++, lightColorData[base + 3]);
    }

    // uLightFlags[32] - vec4(castsShadows, hasCone, coneAngle, reserved)
    for (int i = 0; i < maxLights; i++) {
      final base = i * 4;
      shader
        ..setFloat(u++, lightFlagData[base])
        ..setFloat(u++, lightFlagData[base + 1])
        ..setFloat(u++, lightFlagData[base + 2])
        ..setFloat(u++, lightFlagData[base + 3]);
    }

    // uLightConeDirs[32] - float
    for (int i = 0; i < maxLights; i++) {
      shader.setFloat(u++, lightConeDirData[i]);
    }

    // Draw full-screen quad with the shader
    canvas.drawRect(fullRect, Paint()..shader = shader);
  }

  static const int _gpuMaxSegments = 32;

  /// Up to [_gpuMaxSegments] world-solid-tile *boundary* edges near
  /// [info]'s light, as consecutive screen-space `(a, b)` `Offset`
  /// pairs, for `Light2D.useGpuShadows`'s shader to test ray-segment
  /// occlusion against. "Boundary" means a solid tile's edge is only
  /// emitted when the neighboring cell across it is *not* solid (off
  /// the map counts as not solid too) — skips the interior edges
  /// shared between two adjacent solid tiles, which would otherwise
  /// vastly over-count segments for a dense solid block (a light deep
  /// inside a thick wall region would blow the segment budget on
  /// interior edges nothing ever actually needs to occlude against).
  /// Solid cells are visited nearest-to-the-light first so a light
  /// whose local area has more boundary edges than the budget allows
  /// still gets the closest, most visually-significant ones rather
  /// than an arbitrary subset.
  List<Offset> _gpuLightSegmentsFor(_LightRenderInfo info, Size size) {
    final tileMaps = world.componentsOf<TileMap>();
    final mapPositions = world.componentsOf<Position>();
    final segments = <Offset>[];
    final maxOffsets = _gpuMaxSegments * 2;
    final candidates = gpuCellScratch ?? <_GpuSolidCell>[];
    final hasRotation = camera.rotation != 0;
    final camX = camera.x;
    final camY = camera.y;
    final camZoom = camera.zoom;
    final halfW = size.width * 0.5;
    final halfH = size.height * 0.5;
    final lx = info.worldPos.x;
    final ly = info.worldPos.y;
    final lr = info.light.radius;

    void emitEdge(double ax, double ay, double bx, double by) {
      if (hasRotation) {
        segments
          ..add(camera.worldToScreen(ax, ay, size))
          ..add(camera.worldToScreen(bx, by, size));
      } else {
        segments
          ..add(Offset((ax - camX) * camZoom + halfW, (ay - camY) * camZoom + halfH))
          ..add(Offset((bx - camX) * camZoom + halfW, (by - camY) * camZoom + halfH));
      }
    }

    for (var m = 0; m < tileMaps.length && segments.length < maxOffsets; m++) {
      final mapEntity = tileMaps.entityAt(m);
      final map = tileMaps.denseAt(m);
      final origin = mapPositions.get(mapEntity);
      final ox = origin?.x ?? 0.0;
      final oy = origin?.y ?? 0.0;
      final tw = map.tileWidth;
      final th = map.tileHeight;

      final minCol = ((lx - lr - ox) / tw).floor().clamp(0, map.cols - 1);
      final maxCol = ((lx + lr - ox) / tw).ceil().clamp(0, map.cols - 1);
      final minRow = ((ly - lr - oy) / th).floor().clamp(0, map.rows - 1);
      final maxRow = ((ly + lr - oy) / th).ceil().clamp(0, map.rows - 1);

      candidates.clear();
      for (var row = minRow; row <= maxRow; row++) {
        final cy = oy + (row + 0.5) * th;
        final dy = cy - ly;
        final dySq = dy * dy;
        for (var col = minCol; col <= maxCol; col++) {
          if (!map.isSolid(col, row)) continue;
          final cx = ox + (col + 0.5) * tw;
          final dx = cx - lx;
          candidates.add(_GpuSolidCell(col, row, dx * dx + dySq));
        }
      }
      if (candidates.length > 1) {
        candidates.sort((a, b) => a.distSq.compareTo(b.distSq));
      }

      for (var c = 0; c < candidates.length && segments.length < maxOffsets; c++) {
        final cell = candidates[c];
        final col = cell.col;
        final row = cell.row;
        final left = ox + col * tw;
        final right = left + tw;
        final top = oy + row * th;
        final bottom = top + th;

        if (!map.isSolid(col, row - 1) && segments.length < maxOffsets) {
          emitEdge(left, top, right, top);
        }
        if (!map.isSolid(col, row + 1) && segments.length < maxOffsets) {
          emitEdge(left, bottom, right, bottom);
        }
        if (!map.isSolid(col - 1, row) && segments.length < maxOffsets) {
          emitEdge(left, top, left, bottom);
        }
        if (!map.isSolid(col + 1, row) && segments.length < maxOffsets) {
          emitEdge(right, top, right, bottom);
        }
      }
    }

    return segments;
  }

  /// Draws [paint] (already carrying its radial gradient/blend mode) as
  /// a circle at [info]'s screen position/radius, clipped to
  /// [info.clipPath] first when one exists (a shadow-casting/cone
  /// light's visibility polygon) -- the exact same
  /// save/clipPath/drawCircle/restore-or-not shape the reveal, tint,
  /// and overbright passes all need, factored out so a third
  /// (overbright) pass didn't triplicate it.
  void _drawLightGradientCircle(
    Canvas canvas,
    _LightRenderInfo info,
    Paint paint,
  ) {
    if (info.clipPath == null) {
      canvas.drawCircle(info.screenPos, info.screenRadius, paint);
    } else {
      canvas.save();
      canvas.clipPath(info.clipPath!);
      canvas.drawCircle(info.screenPos, info.screenRadius, paint);
      canvas.restore();
    }
  }

  /// Draws one full-viewport rect per `ScreenTint` entity, normal
  /// (`SrcOver`) blending — see `ScreenTint`'s doc comment for why this
  /// runs after the lighting pass (so a tint isn't itself darkened) and
  /// why multiple entities are allowed to layer. Skips a fully
  /// transparent tint (`colorArgb`'s alpha `0`, the common case for a
  /// `ScreenTintStep` mid-fade-in) entirely rather than drawing a
  /// no-op rect every frame.
  void _drawScreenTint(Canvas canvas, Size size) {
    final tints = world.componentsOf<ScreenTint>();
    if (tints.length == 0) return;
    final fullRect = Offset.zero & size;
    for (var i = 0; i < tints.length; i++) {
      final color = Color(tints.denseAt(i).colorArgb);
      if (color.a == 0) continue;
      canvas.drawRect(fullRect, Paint()..color = color);
    }
  }

  /// Radial-gradient stop positions shared by the reveal and tint
  /// passes, paired with [_falloffFractions] (that stop's alpha as a
  /// fraction of the center's) — a *plateau*, not a curve that starts
  /// dimming the instant it leaves the center: full strength held flat
  /// out to 60% of the radius (the light's actual body reads as a real,
  /// solidly-lit area, not something hazy from its own center), then
  /// falls off only over the remaining 40%, landing at fully faded
  /// right at the edge. Two earlier attempts got this wrong in
  /// opposite directions: a flat 2-stop linear dim faded from the
  /// center outward (read as artificial/washed-out); a quadratic-ish
  /// curve that dimmed immediately from the peak, however smooth,
  /// still read as the *light itself* being soft/hazy rather than a
  /// real light with a soft *edge* — the actual, explicit ask. Softness
  /// belongs at the boundary (here, plus the separate edge blur from
  /// `Light2D.shadowEdgeSoftness` for a shadow-casting/cone light's
  /// polygon), not smeared across the whole radius. `ui.Gradient.radial`
  /// only interpolates linearly *between* stops, so the falloff portion
  /// is sampled at a few points to still read as a smooth transition
  /// rather than one visible linear kink.
  static const List<double> _falloffStops = [0.0, 0.6, 0.8, 0.92, 1.0];
  static const List<double> _falloffFractions = [1.0, 1.0, 0.7, 0.25, 0.0];

  /// Builds the gradient color list for [_falloffStops] from [peak] (the
  /// color at the light's exact center, alpha included) — each stop's
  /// alpha is `peak`'s own alpha scaled by that stop's
  /// [_falloffFractions] entry, so the *hue* stays constant across the
  /// gradient (only how much of it shows through varies) while the
  /// *shape* follows the shared falloff curve. Used for both the reveal
  /// pass (`peak` = opaque-ish white scaled by `intensity`) and the
  /// tint pass (`peak` = the light's own `colorArgb`), so a recolor of
  /// either never has to touch the falloff math itself.
  List<Color> _falloffColors(Color peak) => [
    for (final fraction in _falloffFractions)
      peak.withValues(alpha: peak.a * fraction),
  ];

  /// A blur on shadow-casting/cone lights' reveal and tint paints
  /// softens the visibility polygon's straight, faceted edges (a
  /// side effect of approximating a curve with `shadowRayCount`
  /// straight segments) into a gentler gradient instead of a hard,
  /// jagged cutoff — purely cosmetic, applied once per light per frame
  /// (not per sampled ray), so it doesn't scale with `shadowRayCount`
  /// the way the raycasting itself does. Blur radius comes from
  /// `Light2D.shadowEdgeSoftness` (scaled by `Camera.zoom`, so it stays
  /// a consistent *screen*-space softness regardless of zoom level);
  /// `null` (no blur at all) for a plain circular light, which has no
  /// polygon edge to soften, or a light with `shadowEdgeSoftness <= 0`
  /// (a deliberately hard edge).
  ui.MaskFilter? _shadowEdgeMaskFilter(_LightRenderInfo info) {
    if (info.clipPath == null) return null;
    final softness = info.light.shadowEdgeSoftness * camera.zoom;
    if (softness <= 0) return null;
    return ui.MaskFilter.blur(ui.BlurStyle.normal, softness);
  }

  /// `null` for a plain full-circle light (the fast path — no
  /// cone, no shadow casting: the gradient's own falloff already does
  /// all the work `drawCircle` needs). Otherwise, a fan-shaped `Path`
  /// from the light's screen position out to `rayCount` sampled points
  /// around its `coneAngle` (or the full circle, if shadow-casting with
  /// no cone) — each point at [Light2D.radius] normally, or wherever a
  /// `raycastTileMap` hit stops it short when [Light2D.castsShadows] is
  /// on, giving a real (if coarsely sampled) visibility polygon instead
  /// of a light shining through walls.
  ///
  /// When `light.shadowSmoothingSeconds > 0`, each ray's raw distance
  /// is exponentially smoothed toward `light.smoothedShadowDistances`
  /// (that light's own persisted per-ray cache, reused frame to frame)
  /// instead of used directly — see `Light2D.shadowSmoothingSeconds`'s
  /// doc comment for why: a light re-raycasting from scratch every
  /// frame as it moves can have a ray's hit tile change in a small
  /// discrete jump right as the light crosses a tile boundary, which
  /// otherwise reads as the polygon's edge visibly popping.
  Path? _lightClipPath(
    Light2D light,
    Position worldPos,
    Size size,
    EntityId lightEntity, {
    required bool useGpu,
  }) {
    final hasCone = light.coneAngle != null;
    if (!hasCone && !light.castsShadows) return null;

    final rayCount = light.shadowRayCount < 3 ? 3 : light.shadowRayCount;
    final sweep = hasCone ? light.coneAngle! : 2 * pi;
    final startAngle = hasCone ? light.coneDirection - sweep / 2 : 0.0;

    final smoothingSeconds = light.shadowSmoothingSeconds;
    final smoothing = smoothingSeconds > 0 && _frameDt > 0;
    if (smoothing && light.smoothedShadowDistances.length != rayCount + 1) {
      light.smoothedShadowDistances = List<double>.filled(
        rayCount + 1,
        light.radius,
      );
    }
    // 1 - e^(-dt/tau): the fraction of the gap to the raw value closed
    // this frame, framerate-independent (a slow frame catches up
    // proportionally more than a fast one, instead of a fixed
    // per-frame blend factor that would smooth more at high framerates
    // and less at low ones for the same tau).
    final smoothingAlpha = smoothing
        ? 1 - exp(-_frameDt / smoothingSeconds)
        : 1.0;

    // See Light2D.cacheShadowGeometry's doc comment: this only ever
    // skips the raycastTileMap sweep itself (world-space, camera-
    // independent) -- the screen-space Path below is always rebuilt
    // fresh every frame from whichever distances (cached or freshly
    // raycast) end up in `rawDistances`, so panning/zooming the camera
    // while a cache hit is in effect still looks correct.
    final cacheHit =
        light.cacheShadowGeometry &&
        light.cachedShadowDistances != null &&
        light.cachedShadowDistances!.length == rayCount + 1 &&
        light.cachedShadowWorldX == worldPos.x &&
        light.cachedShadowWorldY == worldPos.y &&
        light.cachedShadowRadius == light.radius &&
        light.cachedShadowConeAngle == light.coneAngle &&
        light.cachedShadowConeDirection == light.coneDirection &&
        light.cachedShadowRayCount == rayCount &&
        light.cachedShadowBlockOneWay == light.blockOneWayPlatforms &&
        light.cachedShadowCastsShadows == light.castsShadows &&
        light.cachedShadowOpenAirFalloffScale == light.openAirFalloffScale;

    final List<double> rawDistances;
    if (cacheHit) {
      rawDistances = light.cachedShadowDistances!;
    } else {
      // Collected once per light, not once per ray -- a per-ray scan
      // of the *entire* Collider store (this repo's own test_game has
      // ~15-20 of them: player, enemies, every coin) multiplied by
      // shadowRayCount (up to 64) turned into a real, measured frame-
      // rate regression the moment more than one shadow-casting light
      // was on screen at once, even with zero entities actually tagged
      // blocksLight -- the short-circuiting `if (!blocksLight) continue`
      // still means walking the whole store that many times over.
      // useGpuShadows takes over the actual raycastTileMap sweep this
      // light would otherwise run here (see the GPU-shadow pass in
      // _drawLighting) -- the CPU reveal/tint path below still runs
      // for it, but as a plain circle/cone, not a duplicated sweep of
      // its own. Enabling useGpuShadows is meant to *replace* the CPU
      // sweep's cost for that light, not add the GPU pass on top of it.
      final skipCpuRaycast = useGpu;
      final blockers = light.castsShadows && !skipCpuRaycast
          ? _collectLightBlockingColliders(lightEntity)
          : const <_LightBlocker>[];
      rawDistances = List<double>.filled(rayCount + 1, 0);
      for (var i = 0; i <= rayCount; i++) {
        final angle = startAngle + sweep * i / rayCount;
        if (!light.castsShadows || skipCpuRaycast) {
          rawDistances[i] = light.radius;
          continue;
        }
        final hitDist = _raycastLightDistance(
          worldPos,
          angle,
          light.radius,
          light.blockOneWayPlatforms,
          blockers,
        );
        // A ray that reached the light's full radius without hitting
        // anything is genuinely open air along that direction -- pull
        // it in to openAirFalloffScale * radius instead. A ray that
        // *did* hit a surface short of the radius is left exactly as
        // raycast, so the light still fully reaches whatever it's
        // actually illuminating.
        rawDistances[i] = hitDist >= light.radius
            ? light.radius * light.openAirFalloffScale
            : hitDist;
      }
      if (light.cacheShadowGeometry) {
        light.cachedShadowDistances = rawDistances;
        light.cachedShadowWorldX = worldPos.x;
        light.cachedShadowWorldY = worldPos.y;
        light.cachedShadowRadius = light.radius;
        light.cachedShadowConeAngle = light.coneAngle;
        light.cachedShadowConeDirection = light.coneDirection;
        light.cachedShadowRayCount = rayCount;
        light.cachedShadowBlockOneWay = light.blockOneWayPlatforms;
        light.cachedShadowCastsShadows = light.castsShadows;
        light.cachedShadowOpenAirFalloffScale = light.openAirFalloffScale;
      }
    }

    final path = Path();
    final camX = camera.x;
    final camY = camera.y;
    final camZoom = camera.zoom;
    final halfW = size.width / 2;
    final halfH = size.height / 2;
    final shakeOffset = camera.shakeOffset;
    final camOffsetX = shakeOffset.dx * camZoom + halfW;
    final camOffsetY = shakeOffset.dy * camZoom + halfH;
    path.moveTo(
      (worldPos.x - camX) * camZoom + camOffsetX,
      (worldPos.y - camY) * camZoom + camOffsetY,
    );

    for (var i = 0; i <= rayCount; i++) {
      final angle = startAngle + sweep * i / rayCount;
      final rawDist = rawDistances[i];
      double dist;
      if (smoothing) {
        final prev = light.smoothedShadowDistances[i];
        dist = prev + (rawDist - prev) * smoothingAlpha;
        light.smoothedShadowDistances[i] = dist;
      } else {
        dist = rawDist;
      }
      final worldPointX = worldPos.x + cos(angle) * dist;
      final worldPointY = worldPos.y + sin(angle) * dist;
      path.lineTo(
        (worldPointX - camX) * camZoom + camOffsetX,
        (worldPointY - camY) * camZoom + camOffsetY,
      );
    }
    path.close();
    return path;
  }

  /// Every `Collider(blocksLight: true)` entity's position/radius,
  /// collected once per light per frame (not once per *ray* — see
  /// `_raycastLightDistance`'s call site for why that distinction is
  /// what actually matters) — [lightEntity] excluded so a light never
  /// self-shadows at zero distance if it also happens to carry a
  /// light-blocking `Collider` (e.g. a torch prop that's also solid).
  /// Empty (allocates nothing but a `const []`, effectively) the
  /// common case: no entity in the world is tagged at all.
  List<_LightBlocker> _collectLightBlockingColliders(EntityId lightEntity) {
    final colliders = world.componentsOf<Collider>();
    if (colliders.length == 0) return const [];
    final positions = world.componentsOf<Position>();
    final blockers = <_LightBlocker>[];
    for (var c = 0; c < colliders.length; c++) {
      final entity = colliders.entityAt(c);
      if (entity == lightEntity) continue;
      final collider = colliders.denseAt(c);
      if (!collider.blocksLight) continue;
      final pos = positions.get(entity);
      if (pos == null) continue;
      blockers.add(_LightBlocker(pos.x, pos.y, collider.radius));
    }
    return blockers;
  }

  /// How far a light at [worldPos] can see along [angle] before the
  /// nearest solid tile in any `TileMap`, or the nearest entry in
  /// [blockers], blocks it — capped at [maxRadius] when nothing blocks
  /// it at all. [blockOneWay] forwards straight to `raycastTileMap`'s
  /// own parameter of the same name (see `Light2D.blockOneWayPlatforms`'s
  /// doc comment for why a light would want this on).
  double _raycastLightDistance(
    Position worldPos,
    double angle,
    double maxRadius,
    bool blockOneWay,
    List<_LightBlocker> blockers,
  ) {
    final toX = worldPos.x + cos(angle) * maxRadius;
    final toY = worldPos.y + sin(angle) * maxRadius;
    var nearest = maxRadius;

    final tileMaps = world.componentsOf<TileMap>();
    final mapPositions = world.componentsOf<Position>();
    for (var m = 0; m < tileMaps.length; m++) {
      final mapEntity = tileMaps.entityAt(m);
      final map = tileMaps.denseAt(m);
      final origin = mapPositions.get(mapEntity) ?? Position(0, 0);
      final hit = raycastTileMap(
        map,
        origin,
        worldPos.x,
        worldPos.y,
        toX,
        toY,
        blockOneWay: blockOneWay,
      );
      if (hit != null && hit.distance < nearest) {
        nearest = hit.distance;
      }
    }

    if (blockers.isNotEmpty) {
      final dirX = cos(angle);
      final dirY = sin(angle);
      for (final blocker in blockers) {
        final hitDist = _rayCircleDistance(
          worldPos.x,
          worldPos.y,
          dirX,
          dirY,
          blocker.x,
          blocker.y,
          blocker.radius,
        );
        if (hitDist != null && hitDist < nearest) {
          nearest = hitDist;
        }
      }
    }

    return nearest;
  }

  /// Standard ray-vs-circle intersection: the distance from
  /// `(originX, originY)` along the unit direction `(dirX, dirY)` to
  /// the nearest point where it enters the circle at
  /// `(circleX, circleY)` radius [radius], or `null` if the ray misses
  /// it entirely (or the origin already starts inside it, treated the
  /// same as a miss -- a light's own position is never occluded by
  /// something it's already overlapping).
  double? _rayCircleDistance(
    double originX,
    double originY,
    double dirX,
    double dirY,
    double circleX,
    double circleY,
    double radius,
  ) {
    final ocX = originX - circleX;
    final ocY = originY - circleY;
    final b = ocX * dirX + ocY * dirY;
    final c = ocX * ocX + ocY * ocY - radius * radius;
    if (c < 0) return null; // origin already inside the circle
    final discriminant = b * b - c;
    if (discriminant < 0) return null;
    final t = -b - sqrt(discriminant);
    return t >= 0 ? t : null;
  }

  /// Whether a circle at [center] with [radius] overlaps [rect] at all
  /// — the closest point on the (clamped) rect to [center] is within
  /// [radius]. Used to cull a `Light2D` whose screen-space circle
  /// can't reach the visible viewport before doing any of the more
  /// expensive per-light work (shadow raycasting in particular).
  bool _circleIntersectsRect(Offset center, double radius, Rect rect) {
    final closestX = center.dx.clamp(rect.left, rect.right);
    final closestY = center.dy.clamp(rect.top, rect.bottom);
    final dx = center.dx - closestX;
    final dy = center.dy - closestY;
    return dx * dx + dy * dy <= radius * radius;
  }

  /// A stroked circle at every `Collider`'s actual radius — see
  /// `EngineView.showColliderDebug`'s doc comment for why (and what
  /// this deliberately doesn't cover). Every circle shares one `Path`
  /// (via `addOval`) stroked in a single `drawPath` call instead of one
  /// `drawCircle` command per collider — every circle already shares
  /// the same `Paint`, so batching them costs nothing in fidelity and
  /// avoids a real per-frame cost this debug overlay would otherwise
  /// add for a level with many colliders left on during iteration (the
  /// same batching principle `_collectSpriteItems`'s `Canvas.drawAtlas`
  /// path already applies to regular sprites).
  void _drawColliderDebug(
    Canvas canvas,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final colliders = world.componentsOf<Collider>();
    if (colliders.length == 0) return;
    final paint = Paint()
      ..color = const Color(0xFF00FF00)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path();
    for (var i = 0; i < colliders.length; i++) {
      final entity = colliders.entityAt(i);
      final pos = positions.get(entity);
      if (pos == null) continue;
      final screenPos = camera.worldToScreen(pos.x, pos.y, size);
      final radius = colliders.denseAt(i).radius * camera.zoom;
      path.addOval(Rect.fromCircle(center: screenPos, radius: radius));
    }
    canvas.drawPath(path, paint);
  }

  /// A stroked border per solid (red)/one-way (blue)/slope (orange)
  /// tile, on top of `_collectTileMapItems`'s filled color — makes a
  /// tile's exact collision boundary unambiguous even when its fill
  /// color is hard to tell apart from a neighboring tile at a glance.
  /// Every tile of the same collision kind shares that kind's `Path`
  /// (`addRect` per tile), stroked in one `drawPath` call per kind (at
  /// most 3 draw calls total, not one per solid/one-way/slope tile) —
  /// same batching reasoning as `_drawColliderDebug`.
  void _drawTileMapDebug(
    Canvas canvas,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final tileMaps = world.componentsOf<TileMap>();
    final solidPath = Path();
    final oneWayPath = Path();
    final slopePath = Path();
    var hasSolid = false;
    var hasOneWay = false;
    var hasSlope = false;

    for (var m = 0; m < tileMaps.length; m++) {
      final mapEntity = tileMaps.entityAt(m);
      final map = tileMaps.denseAt(m);
      final origin = positions.get(mapEntity) ?? Position(0, 0);

      for (var row = 0; row < map.rows; row++) {
        for (var col = 0; col < map.cols; col++) {
          final tileId = map.tileAt(col, row);
          if (tileId == 0) continue;

          final isSolid = map.solidTileIds.contains(tileId);
          final isOneWay = map.oneWayTileIds.contains(tileId);
          final isSlope =
              map.slopeUpRightTileIds.contains(tileId) ||
              map.slopeUpLeftTileIds.contains(tileId);
          if (!isSolid && !isOneWay && !isSlope) continue;

          final left = origin.x + col * map.tileWidth;
          final top = origin.y + row * map.tileHeight;
          final screenPos = camera.worldToScreen(left, top, size);
          final rect = Rect.fromLTWH(
            screenPos.dx,
            screenPos.dy,
            map.tileWidth * camera.zoom,
            map.tileHeight * camera.zoom,
          );
          if (isSolid) {
            solidPath.addRect(rect);
            hasSolid = true;
          } else if (isOneWay) {
            oneWayPath.addRect(rect);
            hasOneWay = true;
          } else {
            slopePath.addRect(rect);
            hasSlope = true;
          }
        }
      }
    }

    void strokeBatch(Path path, Color color) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    if (hasSolid) strokeBatch(solidPath, const Color(0xFFFF3B30));
    if (hasOneWay) strokeBatch(oneWayPath, const Color(0xFF3B82F6));
    if (hasSlope) strokeBatch(slopePath, const Color(0xFFFF9500));
  }

  /// Draws the auto-tile bitmask debug overlay on top of tiles.
  /// Shows the 4-direction bitmask (1=N, 2=E, 4=S, 8=W) as text
  /// centered on each solid tile that has autotile variants.
  void _drawAutoTileBitmaskOverlay(
    Canvas canvas,
    Size size,
    TileMap map,
    Position origin,
    int minCol,
    int maxCol,
    int minRow,
    int maxRow,
  ) {
    if (!showAutoTileBitmask) return;

    for (var row = minRow; row <= maxRow; row++) {
      for (var col = minCol; col <= maxCol; col++) {
        final tileId = map.tileAt(col, row);
        if (tileId == 0) continue;

        // Only show bitmask for solid tiles that have autotile variants
        if (!map.solidTileIds.contains(tileId)) continue;

        final bitmask = map.collisionGroupAt(col, row);
        if (bitmask <= 0) continue; // 0 means no collision / empty

        final left = origin.x + col * map.tileWidth;
        final top = origin.y + row * map.tileHeight;
        final screenPos = camera.worldToScreen(left, top, size);

        final textPainter = TextPainter(
          text: TextSpan(
            text: bitmask.toString(),
            style: TextStyle(
              color: const Color(0xFFFFFFFF),
              fontSize: 10 / camera.zoom,
              fontWeight: FontWeight.bold,
              shadows: [
                const Shadow(
                  color: Color(0xFF000000),
                  offset: Offset(0.5, 0.5),
                  blurRadius: 1.0,
                ),
              ],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        final dx = screenPos.dx - textPainter.width / 2;
        final dy = screenPos.dy - textPainter.height / 2;
        textPainter.paint(canvas, Offset(dx, dy));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EnginePainter oldDelegate) => true;

  /// Collects one `_DrawItem` per shared-atlas batch (plus one per
  /// non-batchable fallback sprite), grouped by `Sprite.zIndex` first so
  /// items land in the right slot once `paint()` sorts everything —
  /// batching only ever combines sprites that already share both a
  /// `zIndex` and an atlas, so it can't smear a sprite across the wrong
  /// z-slot.
  ///
  /// Batching itself: `Canvas.drawAtlas` draws many sprites from one
  /// source image in a single call with no per-sprite canvas state
  /// changes — meaningfully cheaper than a `save`/`translate`/`scale`/
  /// `drawImageRect`/`restore` sequence per sprite at sprite-heavy
  /// scenes. `RSTransform` (what `drawAtlas` takes per sprite) only
  /// supports one *positive, uniform* scale factor, not independent X/Y
  /// scale — so a sprite with `scaleX != scaleY`, or a negative one (the
  /// standard way `FacingSystem` flips a sprite horizontally), can't be
  /// expressed that way and falls back to the original per-sprite
  /// `drawImageRect` path instead. Tinted sprites (hit flashes) do batch:
  /// `drawAtlas` takes a colour per sprite and modulates it.
  double _automaticLodScale({
    required double width,
    required double height,
    required double rotation,
    required double zoom,
    required Size viewportSize,
    double? cosR,
    double? sinR,
  }) {
    if (!autoSpriteLod) return 1.0;
    final scaledWidth = width * zoom * spriteRenderScale;
    final scaledHeight = height * zoom * spriteRenderScale;
    final double longestSide;
    final double projectedWidth;
    final double projectedHeight;
    if (rotation == 0) {
      longestSide = max(scaledWidth, scaledHeight);
      projectedWidth = scaledWidth;
      projectedHeight = scaledHeight;
    } else {
      final cosRotation = (cosR ?? cos(rotation)).abs();
      final sinRotation = (sinR ?? sin(rotation)).abs();
      projectedWidth = scaledWidth * cosRotation + scaledHeight * sinRotation;
      projectedHeight = scaledWidth * sinRotation + scaledHeight * cosRotation;
      longestSide = max(projectedWidth, projectedHeight);
    }
    // Fit/contain layouts can leave a full-screen background slightly inside
    // the viewport bounds. Keep near-viewport layers at their authored size
    // so LOD does not turn them into a small centered image with empty edges.
    if (projectedWidth >= viewportSize.width * 0.8 &&
        projectedHeight >= viewportSize.height * 0.8) {
      return 1.0;
    }
    if (longestSide <= spriteLodMaxDimensionPx || longestSide <= 0) {
      return 1.0;
    }
    return spriteLodMaxDimensionPx / longestSide;
  }

  double _effectiveSpriteRenderScale(
    Sprite sprite,
    Rect srcRect,
    double zoom,
    Size viewportSize, {
    double? cosR,
    double? sinR,
  }) {
    if (sprite.screenSpace) return spriteRenderScale;
    return spriteRenderScale *
        _automaticLodScale(
          width: srcRect.width * sprite.scaleX.abs(),
          height: srcRect.height * sprite.scaleY.abs(),
          rotation: sprite.rotation,
          zoom: zoom,
          viewportSize: viewportSize,
          cosR: cosR,
          sinR: sinR,
        );
  }

  int _collectSpriteItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
    List<_LightRenderInfo> lights,
  ) {
    final sprites = world.componentsOf<Sprite>();
    final spriteCount = sprites.length;
    if (spriteCount == 0) return order;
    final materials = world.componentsOf<SpriteMaterial>();
    final hasMaterials = materials.length > 0;
    final collectDiagnostics = frameStats?.collectSpriteDiagnostics == true;
    final stats = frameStats;

    final cameraX = camera.x;
    final cameraY = camera.y;
    final cameraZoom = camera.zoom;
    final cameraShake = camera.shakeOffset;
    final shakeFreeFromZ = camera.shakeFreeFromZ;
    final prevPositions = _prevPositions;
    final interpAlpha = _interpAlpha;
    final useInterp = interpAlpha < 1.0 && prevPositions.isNotEmpty;
    final halfW = size.width * 0.5;
    final halfH = size.height * 0.5;
    final viewW = size.width;
    final viewH = size.height;
    final shakeDx = cameraShake.dx * cameraZoom;
    final shakeDy = cameraShake.dy * cameraZoom;
    final hasShake = shakeDx != 0 || shakeDy != 0;
    final canSkipRenderScale = !autoSpriteLod && spriteRenderScale == 1.0;
    final buffer = cullBufferPx;
    final doYSort = ySort;

    // Single-pass z-bucketed batching: eliminates the second full pass over
    // sprites and intermediate indicesByZ/positionsByZ list copies.
    final groupsByZ = <int, _ZSpriteBatchGroup>{};
    int? lastZ;
    int? lastGroupZ;
    _ZSpriteBatchGroup? lastGroup;
    var lastZNoShake = false;
    String? lastAtlasId;
    var lastAtlasOk = false;
    SpriteAtlas? lastAtlas;
    String? lastRegion;
    Rect? lastSrcRect;
    var lastSourceRadius = 0.0;

    for (var i = 0; i < spriteCount; i++) {
      final sprite = sprites.denseAt(i);
      // Skip normal-mapped sprites (handled separately)
      if (sprite.normalAtlasId != null) continue;
      final entity = sprites.entityAt(i);
      final pos = positions.get(entity);
      if (pos == null) continue;

      final atlasId = sprite.atlasId;
      if (!identical(atlasId, lastAtlasId)) {
        lastAtlasId = atlasId;
        lastAtlasOk = atlasRegistry.has(atlasId);
        if (lastAtlasOk) {
          lastAtlas = atlasRegistry.resolve(atlasId);
        } else {
          lastAtlas = null;
        }
        lastRegion = null;
      }
      if (!lastAtlasOk) continue;
      if (collectDiagnostics) stats!.spriteCandidates++;

      final region = sprite.region;
      if (!identical(region, lastRegion) && region != lastRegion) {
        lastRegion = region;
        final rect = lastAtlas!.regionFor(region);
        lastSrcRect = rect;
        lastSourceRadius = sqrt(
              rect.width * rect.width + rect.height * rect.height,
            ) *
            0.5;
      }
      final atlas = lastAtlas!;
      final srcRect = lastSrcRect!;

      final double worldX;
      final double worldY;
      if (useInterp) {
        final previousPosition = prevPositions[entity];
        if (previousPosition == null) {
          worldX = pos.x;
          worldY = pos.y;
        } else {
          worldX =
              previousPosition.x + (pos.x - previousPosition.x) * interpAlpha;
          worldY =
              previousPosition.y + (pos.y - previousPosition.y) * interpAlpha;
        }
      } else {
        worldX = pos.x;
        worldY = pos.y;
      }

      final z = sprite.zIndex;
      if (z != lastZ) {
        lastZ = z;
        lastZNoShake = shakeFreeFromZ != null && z >= shakeFreeFromZ;
      }

      final anchorX = worldX + sprite.offsetX * sprite.scaleX;
      final anchorY = worldY + sprite.offsetY * sprite.scaleY;
      final isScreenSpace = sprite.screenSpace;
      final zoom = isScreenSpace ? 1.0 : cameraZoom;
      final double screenX;
      final double screenY;
      if (isScreenSpace) {
        screenX = anchorX;
        screenY = anchorY;
      } else {
        screenX = (anchorX - cameraX) * cameraZoom +
            halfW +
            (lastZNoShake || !hasShake ? 0 : shakeDx);
        screenY = (anchorY - cameraY) * cameraZoom +
            halfH +
            (lastZNoShake || !hasShake ? 0 : shakeDy);
      }
      final rot = sprite.rotation;
      double? cosR;
      double? sinR;
      final double renderScale;
      if (canSkipRenderScale) {
        renderScale = 1.0;
      } else {
        if (autoSpriteLod && rot != 0 && !isScreenSpace) {
          cosR = cos(rot);
          sinR = sin(rot);
        }
        renderScale = _effectiveSpriteRenderScale(
          sprite,
          srcRect,
          zoom,
          size,
          cosR: cosR,
          sinR: sinR,
        );
      }
      final absScaleX = sprite.scaleX < 0 ? -sprite.scaleX : sprite.scaleX;
      final absScaleY = sprite.scaleY < 0 ? -sprite.scaleY : sprite.scaleY;
      final cullRadius =
          lastSourceRadius *
          (absScaleX > absScaleY ? absScaleX : absScaleY) *
          renderScale *
          zoom;
      final cullReach = cullRadius + buffer;
      if (!(screenX + cullReach > 0 &&
          screenY + cullReach > 0 &&
          screenX - cullReach < viewW &&
          screenY - cullReach < viewH)) {
        if (collectDiagnostics) stats!.spritesCulled++;
        continue;
      }
      if (collectDiagnostics) {
        stats!.spritesVisible++;
        if (viewW > 0 && viewH > 0) {
          stats.estimatedSpriteCoverageRatio +=
              srcRect.width *
              absScaleX *
              renderScale *
              zoom *
              srcRect.height *
              absScaleY *
              renderScale *
              zoom /
              (viewW * viewH);
        }
      }

      if (z != lastGroupZ) {
        lastGroupZ = z;
        lastGroup = groupsByZ[z] ??= _ZSpriteBatchGroup();
      }
      final group = lastGroup!;

      if (doYSort ||
          sprite.clipTop > 0 ||
          sprite.clipBottom < 1 ||
          (hasMaterials && (materials.get(entity)?.enabled ?? false))) {
        (group.fallbackIndices ??= []).add(i);
        continue;
      }
      // Mirrored and non-uniformly scaled sprites cannot use `drawRawAtlas`,
      // so batch them through one `drawVertices` call per image instead of
      // per-sprite `save/translate/rotate/scale/drawImageRect/restore`.
      final needsQuadBatch =
          sprite.scaleX != sprite.scaleY || sprite.scaleX <= 0;
      final tint = sprite.tintArgb;
      if (needsQuadBatch) {
        if (sprite.scaleX == 0 || sprite.scaleY == 0) continue;
        (group.mirroredByImage ??= {})
            .putIfAbsent(
              atlas.image,
              () => mirrorBatchPool?.acquire() ?? _MirrorBatch(),
            )
            .add(
              srcRect,
              rotation: rot,
              scale: absScaleX * renderScale * zoom,
              scaleY: absScaleY * renderScale * zoom,
              flipX: sprite.scaleX < 0,
              flipY: sprite.scaleY < 0,
              translateX: screenX,
              translateY: screenY,
              colorArgb: tint,
            );
        continue;
      }
      final image = atlas.image;
      final _SpriteBatch batch;
      if (tint != null) {
        if (identical(image, group.lastTintedImage)) {
          batch = group.lastTintedBatch!;
        } else {
          final target = (group.tintedByImage ??= {});
          batch = target[image] ??= (spriteBatchPool?.acquire() ?? _SpriteBatch());
          group.lastTintedImage = image;
          group.lastTintedBatch = batch;
        }
      } else {
        if (identical(image, group.lastUntintedImage)) {
          batch = group.lastUntintedBatch!;
        } else {
          final target = (group.batchesByImage ??= {});
          batch = target[image] ??= (spriteBatchPool?.acquire() ?? _SpriteBatch());
          group.lastUntintedImage = image;
          group.lastUntintedBatch = batch;
        }
      }
      batch.add(
        srcRect,
        rotation: rot,
        scale: sprite.scaleX * renderScale * zoom,
        translateX: screenX,
        translateY: screenY,
        colorArgb: tint,
        cosR: cosR,
        sinR: sinR,
      );
    }

    final batchPaint = Paint();
    for (final zEntry in groupsByZ.entries) {
      final z = zEntry.key;
      final group = zEntry.value;
      final batchesByImage = group.batchesByImage;
      final tintedByImage = group.tintedByImage;
      final mirroredByImage = group.mirroredByImage;
      final fallbackIndices = group.fallbackIndices;
      if (collectDiagnostics) {
        stats!.spriteDrawCalls +=
            (batchesByImage?.length ?? 0) +
            (tintedByImage?.length ?? 0) +
            (mirroredByImage?.length ?? 0) +
            (fallbackIndices?.length ?? 0);
      }
      if (batchesByImage != null ||
          tintedByImage != null ||
          mirroredByImage != null) {
        ui.Image? mergeImage;
        _SpriteBatch? mergeBatch;
        if (batchesByImage != null &&
            batchesByImage.length == 1 &&
            tintedByImage == null &&
            mirroredByImage == null) {
          final only = batchesByImage.entries.first;
          mergeImage = only.key;
          mergeBatch = only.value;
        }
        items.add(
          _DrawItem(
            z,
            order++,
            (canvas) {
              if (batchesByImage != null) {
                for (final entry in batchesByImage.entries) {
                  canvas.drawRawAtlas(
                    entry.key,
                    entry.value.transforms,
                    entry.value.rects,
                    null,
                    null,
                    null,
                    batchPaint,
                  );
                }
              }
              if (tintedByImage != null) {
                for (final entry in tintedByImage.entries) {
                  canvas.drawRawAtlas(
                    entry.key,
                    entry.value.transforms,
                    entry.value.rects,
                    entry.value.colors,
                    BlendMode.modulate,
                    null,
                    batchPaint,
                  );
                }
              }
              if (mirroredByImage != null) {
                for (final entry in mirroredByImage.entries) {
                  entry.value.draw(canvas, entry.key);
                }
              }
            },
            mergeImage: mergeImage,
            mergeBatch: mergeBatch,
          ),
        );
      }
      if (fallbackIndices != null) {
        for (var j = 0; j < fallbackIndices.length; j++) {
          final i = fallbackIndices[j];
          final entity = sprites.entityAt(i);
          final sortY = positions.get(entity)?.y ?? 0.0;
          items.add(
            _DrawItem(
              z,
              order++,
              (canvas) =>
                  _paintSpriteIndividually(canvas, size, positions, sprites, i),
              sortY: sortY,
              entityId: entity,
            ),
          );
        }
      }
    }
    return order;
  }

  void _paintSpriteIndividually(
    Canvas canvas,
    Size size,
    ComponentStore<Position> positions,
    ComponentStore<Sprite> sprites,
    int i,
  ) {
    final entity = sprites.entityAt(i);
    final sprite = sprites.denseAt(i);
    final pos = positions.get(entity)!;
    final atlas = atlasRegistry.resolve(sprite.atlasId);
    final srcRect = atlas.regionFor(sprite.region);
    final renderScale = _effectiveSpriteRenderScale(
      sprite,
      srcRect,
      sprite.screenSpace ? 1.0 : camera.zoom,
      size,
    );
    final worldPos = _interpolated(entity, pos);
    final anchorPos = Offset(
      worldPos.dx + sprite.offsetX * sprite.scaleX,
      worldPos.dy + sprite.offsetY * sprite.scaleY,
    );
    final screenPos = sprite.screenSpace
        ? anchorPos
        : camera.worldToScreen(
            anchorPos.dx,
            anchorPos.dy,
            size,
            zIndex: sprite.zIndex,
          );
    final zoom = sprite.screenSpace ? 1.0 : camera.zoom;

    canvas.save();
    canvas.translate(screenPos.dx, screenPos.dy);
    if (sprite.rotation != 0) canvas.rotate(sprite.rotation);
    canvas.scale(
      sprite.scaleX * renderScale * zoom,
      sprite.scaleY * renderScale * zoom,
    );
    final clipTop = sprite.clipTop.clamp(0.0, 1.0).toDouble();
    final clipBottom = sprite.clipBottom.clamp(0.0, 1.0).toDouble();
    if (clipBottom <= clipTop) {
      canvas.restore();
      return;
    }
    if (clipTop > 0 || clipBottom < 1) {
      final top = -srcRect.height / 2 + srcRect.height * clipTop;
      final bottom = -srcRect.height / 2 + srcRect.height * clipBottom;
      canvas.clipRect(
        Rect.fromLTRB(-srcRect.width / 2, top, srcRect.width / 2, bottom),
      );
    }
    final destRect = ui.Rect.fromCenter(
      center: Offset.zero,
      width: srcRect.width,
      height: srcRect.height,
    );
    final tint = sprite.tintArgb;
    final mat = world.getComponent<SpriteMaterial>(entity);
    if (mat != null &&
        mat.enabled &&
        mat.shaderAssetId.isNotEmpty &&
        (mat.uniforms.isEmpty || mat.uniforms[0] < 0.999)) {
      final shader = EffectShader.forAsset(mat.shaderAssetId).shader();
      if (shader != null) {
        final iw = atlas.image.width.toDouble();
        final ih = atlas.image.height.toDouble();
        final drawW = srcRect.width * sprite.scaleX.abs() * renderScale * zoom;
        final drawH = srcRect.height * sprite.scaleY.abs() * renderScale * zoom;
        final screenRect = ui.Rect.fromCenter(
          center: screenPos,
          width: drawW,
          height: drawH,
        );
        shader
          ..setFloat(0, screenRect.left) // uOrigin.x
          ..setFloat(1, screenRect.top) // uOrigin.y
          ..setFloat(2, screenRect.width) // uSize.x
          ..setFloat(3, screenRect.height) // uSize.y
          ..setFloat(4, srcRect.left / iw) // uAtlasRect.x
          ..setFloat(5, srcRect.top / ih) // uAtlasRect.y
          ..setFloat(6, srcRect.width / iw) // uAtlasRect.z
          ..setFloat(7, srcRect.height / ih) // uAtlasRect.w
          ..setImageSampler(0, atlas.image);
        mat.applyUniforms(shader, startIndex: 8);
        final matPaint = Paint()
          ..shader = shader
          ..blendMode = mat.blendMode;
        if (tint != null) {
          matPaint.colorFilter = ColorFilter.mode(
            Color(tint),
            BlendMode.modulate,
          );
        }
        // Draw in untransformed screen space so FlutterFragCoord() matches uOrigin/uSize 1:1
        canvas.restore();
        canvas.drawRect(screenRect, matPaint);
        return;
      }
    }
    final paint = Paint();
    if (tint != null) {
      paint.colorFilter = ColorFilter.mode(Color(tint), BlendMode.modulate);
    }
    canvas.drawImageRect(atlas.image, srcRect, destRect, paint);
    canvas.restore();
  }

  /// Collects and draws sprites that have a normal map atlas using the
  /// normal mapping shader for per-pixel Lambertian lighting.
  /// These are drawn individually (not batched) since each needs
  /// custom shader uniforms for lights and normal texture.
  int _collectNormalMappedSpriteItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
    List<_LightRenderInfo> lights,
  ) {
    final sprites = world.componentsOf<Sprite>();
    if (sprites.length == 0 || lights.isEmpty) return order;

    // Collect indices of sprites with normal maps
    final normalMappedIndices = <int>[];
    final indicesByZ = <int, List<int>>{};
    for (var i = 0; i < sprites.length; i++) {
      final entity = sprites.entityAt(i);
      final sprite = sprites.denseAt(i);
      if (sprite.normalAtlasId == null ||
          !atlasRegistry.has(sprite.normalAtlasId!))
        continue;
      final pos = positions.get(entity);
      if (pos == null || !atlasRegistry.has(sprite.atlasId)) continue;
      normalMappedIndices.add(i);
      (indicesByZ[sprite.zIndex] ??= []).add(i);
    }

    if (normalMappedIndices.isEmpty) return order;

    // For each z-index, render normal-mapped sprites
    for (final zEntry in indicesByZ.entries) {
      final z = zEntry.key;

      for (final i in zEntry.value) {
        final entity = sprites.entityAt(i);
        final sprite = sprites.denseAt(i);
        final pos = positions.get(entity)!;
        final atlas = atlasRegistry.resolve(sprite.atlasId);
        final normalAtlas = atlasRegistry.resolve(sprite.normalAtlasId!);
        final srcRect = atlas.regionFor(sprite.region);
        final normalSrcRect = normalAtlas.regionFor(sprite.region);
        final worldPos = _interpolated(entity, pos);
        final anchorPos = Offset(
          worldPos.dx + sprite.offsetX * sprite.scaleX,
          worldPos.dy + sprite.offsetY * sprite.scaleY,
        );
        final screenPos = sprite.screenSpace
            ? anchorPos
            : camera.worldToScreen(
                anchorPos.dx,
                anchorPos.dy,
                size,
                zIndex: sprite.zIndex,
              );
        final zoom = sprite.screenSpace ? 1.0 : camera.zoom;
        final renderScale = _effectiveSpriteRenderScale(
          sprite,
          srcRect,
          zoom,
          size,
        );

        // Find lights that affect this sprite (within radius of sprite bounds)
        final spriteHalfWidth =
            srcRect.width * sprite.scaleX.abs() * renderScale * zoom * 0.5;
        final spriteHalfHeight =
            srcRect.height * sprite.scaleY.abs() * renderScale * zoom * 0.5;
        final affectingLights = <_LightRenderInfo>[];
        for (final light in lights) {
          final dx = (light.screenPos.dx - screenPos.dx).abs();
          final dy = (light.screenPos.dy - screenPos.dy).abs();
          if (dx <= light.screenRadius + spriteHalfWidth &&
              dy <= light.screenRadius + spriteHalfHeight) {
            affectingLights.add(light);
          }
        }

        if (affectingLights.isEmpty) {
          // No lights affecting this sprite, render normally
          items.add(
            _DrawItem(
              z,
              order++,
              (canvas) =>
                  _paintSpriteIndividually(canvas, size, positions, sprites, i),
              sortY: worldPos.dy,
            ),
          );
          continue;
        }

        // Create combined texture (diffuse left half, normal map right half)
        final combinedImage = _getCombinedTexture(
          sprite.atlasId,
          sprite.normalAtlasId!,
          atlas.image,
          normalAtlas.image,
        );

        // Render with normal mapping shader
        items.add(
          _DrawItem(
            z,
            order++,
            (canvas) => _paintNormalMappedSprite(
              canvas,
              size,
              sprite,
              combinedImage,
              srcRect,
              normalSrcRect,
              screenPos,
              zoom,
              renderScale,
              worldPos,
              affectingLights,
            ),
            sortY: worldPos.dy,
          ),
        );
      }
    }
    return order;
  }

  void _paintNormalMappedSprite(
    Canvas canvas,
    Size size,
    Sprite sprite,
    ui.Image combinedImage,
    ui.Rect srcRect,
    ui.Rect normalSrcRect,
    Offset screenPos,
    double zoom,
    double renderScale,
    Offset worldPos,
    List<_LightRenderInfo> lights,
  ) {
    final shader = NormalMappingCombinedShader.shader();
    if (shader == null) {
      // Shader not loaded yet, fall back to normal rendering
      _paintSpriteIndividuallyWithImages(
        canvas,
        size,
        sprite,
        combinedImage,
        srcRect,
        screenPos,
        zoom,
        renderScale,
      );
      return;
    }

    // Prepare light uniforms (max 8 lights)
    final lightCount = lights.length.clamp(0, 8);
    const maxLights = 8;
    final lightData = List<double>.filled(maxLights * 4, 0.0);
    final lightColorData = List<double>.filled(maxLights * 4, 0.0);
    final lightFalloffData = List<double>.filled(maxLights, 0.0);

    for (var i = 0; i < lightCount; i++) {
      final light = lights[i];
      final baseIdx = i * 4;
      lightData[baseIdx] = light.screenPos.dx;
      lightData[baseIdx + 1] = light.screenPos.dy;
      lightData[baseIdx + 2] = light.screenRadius;
      lightData[baseIdx + 3] = light.light.intensity.clamp(0.0, 1.0);

      final color = Color(light.light.colorArgb);
      lightColorData[baseIdx] = color.r;
      lightColorData[baseIdx + 1] = color.g;
      lightColorData[baseIdx + 2] = color.b;
      lightColorData[baseIdx + 3] = color.a;

      lightFalloffData[i] = 0.0; // Smooth falloff (same as ambient)
    }

    var u = 0;
    shader
      ..setFloat(u++, size.width)
      ..setFloat(u++, size.height)
      ..setFloat(u++, lightCount.toDouble());

    // uLights[8] - vec4(pos.x, pos.y, radius, intensity)
    for (int i = 0; i < maxLights; i++) {
      final base = i * 4;
      shader
        ..setFloat(u++, lightData[base])
        ..setFloat(u++, lightData[base + 1])
        ..setFloat(u++, lightData[base + 2])
        ..setFloat(u++, lightData[base + 3]);
    }

    // uLightColors[8] - vec4(r, g, b, a)
    for (int i = 0; i < maxLights; i++) {
      final base = i * 4;
      shader
        ..setFloat(u++, lightColorData[base])
        ..setFloat(u++, lightColorData[base + 1])
        ..setFloat(u++, lightColorData[base + 2])
        ..setFloat(u++, lightColorData[base + 3]);
    }

    // uLightFalloff[8] - float
    for (int i = 0; i < maxLights; i++) {
      shader..setFloat(u++, lightFalloffData[i]);
    }

    // uCameraPos - vec2
    shader
      ..setFloat(u++, camera.x)
      ..setFloat(u++, camera.y);

    // uCameraZoom - float
    shader..setFloat(u++, camera.zoom);

    // uSpriteWorldPos - vec2
    shader
      ..setFloat(u++, worldPos.dx)
      ..setFloat(u++, worldPos.dy);

    // uSpriteScale - vec2
    shader
      ..setFloat(u++, sprite.scaleX * renderScale)
      ..setFloat(u++, sprite.scaleY * renderScale);

    // uSpriteRotation - float
    shader..setFloat(u++, sprite.rotation);

    // uIsScreenSpace - float (0 or 1)
    shader..setFloat(u++, sprite.screenSpace ? 1.0 : 0.0);

    // uSpriteScreenRect - vec4 (left, top, right, bottom)
    final destRect = ui.Rect.fromCenter(
      center: Offset.zero,
      width: srcRect.width * sprite.scaleX.abs() * renderScale * zoom,
      height: srcRect.height * sprite.scaleY.abs() * renderScale * zoom,
    );
    final left = screenPos.dx + destRect.left;
    final top = screenPos.dy + destRect.top;
    final right = screenPos.dx + destRect.right;
    final bottom = screenPos.dy + destRect.bottom;
    shader
      ..setFloat(u++, left)
      ..setFloat(u++, top)
      ..setFloat(u++, right)
      ..setFloat(u++, bottom);

    // Set combined texture (diffuse in left half, normal map in right half)
    shader.setImageSampler(0, combinedImage);

    // Draw a rect covering the sprite area with the shader
    canvas.save();
    canvas.translate(screenPos.dx, screenPos.dy);
    if (sprite.rotation != 0) canvas.rotate(sprite.rotation);
    canvas.scale(
      sprite.scaleX * renderScale * zoom,
      sprite.scaleY * renderScale * zoom,
    );
    canvas.drawRect(
      ui.Rect.fromCenter(
        center: Offset.zero,
        width: srcRect.width,
        height: srcRect.height,
      ),
      Paint()..shader = shader,
    );
    canvas.restore();
  }

  /// Creates or retrieves a combined texture for normal mapping.
  /// The combined texture has the diffuse map in the LEFT HALF and the
  /// normal map in the RIGHT HALF. This works around Flutter's
  /// single-texture FragmentShader limitation.
  ui.Image _getCombinedTexture(
    String diffuseAtlasId,
    String normalAtlasId,
    ui.Image diffuseImage,
    ui.Image normalImage,
  ) {
    // The key includes the source images' identity so a hot-reloaded atlas
    // (same id, new image) misses the cache instead of drawing the stale
    // combined texture; the superseded entry for this id pair is evicted.
    final prefix = '$diffuseAtlasId:$normalAtlasId:';
    final key =
        '$prefix${identityHashCode(diffuseImage)}:${identityHashCode(normalImage)}';
    final cached = combinedTextureCache[key];
    if (cached != null) return cached;
    for (final stale
        in combinedTextureCache.keys
            .where((k) => k.startsWith(prefix))
            .toList()) {
      combinedTextureCache.remove(stale)?.dispose();
    }

    // Create combined image: diffuse on left, normal on right
    final width = max(diffuseImage.width, normalImage.width) * 2;
    final height = max(diffuseImage.height, normalImage.height);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final halfWidth = (width / 2).toDouble();
    final heightD = height.toDouble();

    // Draw diffuse in left half
    canvas.drawImageRect(
      diffuseImage,
      ui.Rect.fromLTWH(
        0,
        0,
        diffuseImage.width.toDouble(),
        diffuseImage.height.toDouble(),
      ),
      ui.Rect.fromLTWH(0, 0, halfWidth, heightD),
      Paint(),
    );

    // Draw normal map in right half
    canvas.drawImageRect(
      normalImage,
      ui.Rect.fromLTWH(
        0,
        0,
        normalImage.width.toDouble(),
        normalImage.height.toDouble(),
      ),
      ui.Rect.fromLTWH(halfWidth, 0, halfWidth, heightD),
      Paint(),
    );

    final picture = recorder.endRecording();
    final combinedImage = picture.toImageSync(width, height);
    picture.dispose();
    combinedTextureCache[key] = combinedImage;
    return combinedImage;
  }

  void _paintSpriteIndividuallyWithImages(
    Canvas canvas,
    Size size,
    Sprite sprite,
    ui.Image diffuseImage,
    ui.Rect srcRect,
    Offset screenPos,
    double zoom,
    double renderScale,
  ) {
    canvas.save();
    canvas.translate(screenPos.dx, screenPos.dy);
    if (sprite.rotation != 0) canvas.rotate(sprite.rotation);
    canvas.scale(
      sprite.scaleX * renderScale * zoom,
      sprite.scaleY * renderScale * zoom,
    );
    final destRect = ui.Rect.fromCenter(
      center: Offset.zero,
      width: srcRect.width,
      height: srcRect.height,
    );
    canvas.drawImageRect(diffuseImage, srcRect, destRect, Paint());
    canvas.restore();
  }

  /// Collects one `_DrawItem` per `AnimationTransition` — the frozen
  /// outgoing frame of a crossfading animation (see
  /// `AnimationState.crossfadeSeconds`), drawn at the same world
  /// `Position` fading out via `alpha`. Collected (and thus drawn)
  /// *before* `_collectSpriteItems` so the incoming, real `Sprite`
  /// lands on top of the fading-out ghost within their shared default
  /// zIndex, without needing this to be batched — one instance per
  /// crossfading entity for a brief window is nowhere near the volume
  /// `_collectSpriteItems`'s `drawAtlas` batching exists for.
  int _collectAnimationTransitionItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final transitions = world.componentsOf<AnimationTransition>();
    for (var i = 0; i < transitions.length; i++) {
      final entity = transitions.entityAt(i);
      final transition = transitions.denseAt(i);
      final pos = positions.get(entity);
      if (pos == null || !atlasRegistry.has(transition.atlasId)) continue;

      items.add(
        _DrawItem(
          transition.zIndex,
          order++,
          (canvas) {
          final atlas = atlasRegistry.resolve(transition.atlasId);
          final srcRect = atlas.regionFor(transition.region);
          final renderScale =
              spriteRenderScale *
              _automaticLodScale(
                width: srcRect.width * transition.scaleX.abs(),
                height: srcRect.height * transition.scaleY.abs(),
                rotation: transition.rotation,
                zoom: camera.zoom,
                viewportSize: size,
              );
          final screenPos = camera.worldToScreen(pos.x, pos.y, size);

          canvas.save();
          canvas.translate(screenPos.dx, screenPos.dy);
          if (transition.rotation != 0) canvas.rotate(transition.rotation);
          canvas.scale(
            transition.scaleX * renderScale * camera.zoom,
            transition.scaleY * renderScale * camera.zoom,
          );
          final destRect = ui.Rect.fromCenter(
            center: Offset.zero,
            width: srcRect.width,
            height: srcRect.height,
          );
          canvas.drawImageRect(
            atlas.image,
            srcRect,
            destRect,
            Paint()..color = Color.fromRGBO(255, 255, 255, transition.alpha),
          );
          canvas.restore();
        },
          sortY: pos.y,
          entityId: entity,
        ),
      );
    }
    return order;
  }

  /// Collects one `_DrawItem` per `Particle` (from `ParticleSystem`),
  /// grouped by `Particle.zIndex` — defaults land after sprites, the
  /// common case for hit sparks/dust/collect flair sitting above
  /// gameplay art rather than under it. A particle with its own
  /// `Sprite` component (the game attached one for a textured look)
  /// draws that region scaled by `Particle.scale`; otherwise a plain
  /// circle of `Particle.colorArgb`. Both fade via `Particle.alpha` —
  /// for the sprite case that relies on the paint's alpha channel
  /// modulating the whole `drawImageRect` call, the standard Flutter
  /// trick for compositing an image at partial opacity without a
  /// `saveLayer` per particle.
  ///
  /// Plain-circle particles (no `Sprite`) batch into one
  /// `Canvas.drawAtlas` call per `zIndex` via `ParticleDotTexture` —
  /// meaningfully cheaper than one `drawCircle`/`Paint` pair per
  /// particle once an emitter has more than a handful active at once
  /// (a torch alone can easily have 30-50), the same reasoning
  /// `_collectSpriteItems`'s own batching already applies to sprites.
  /// Falls back to individual `drawCircle` calls for any particle whose
  /// `zIndex` batch runs before `ParticleDotTexture.image()` has
  /// finished its one-time async generation (typically resolved within
  /// the first frame or two) — never blocks or skips a particle, just
  /// draws it the slower way that one frame.
  static const Rect _particleDotRect = Rect.fromLTWH(
    0,
    0,
    ParticleDotTexture.size * 1.0,
    ParticleDotTexture.size * 1.0,
  );

  int _collectParticleItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final particles = world.componentsOf<Particle>();
    if (particles.length == 0) return order;

    // Skipped entirely (not just an empty per-particle lookup) when no
    // particle in the world could possibly have a Sprite attached --
    // the common case, since ParticleSystem itself never attaches one.
    final sprites = world.componentsOf<Sprite>();
    final anySpriteParticles = sprites.length > 0;

    final indicesByZ = particleIndicesByZ ?? <int, List<int>>{};
    final positionsByZ = particlePositionsByZ ?? <int, List<Position>>{};
    if (particleIndicesByZ != null) {
      for (final list in indicesByZ.values) {
        list.clear();
      }
      for (final list in positionsByZ.values) {
        list.clear();
      }
    }
    int? lastZ;
    List<int>? lastZIndices;
    List<Position>? lastZPositions;
    for (var i = 0; i < particles.length; i++) {
      final entity = particles.entityAt(i);
      final particle = particles.denseAt(i);
      final pos = positions.get(entity);
      if (pos == null) continue;
      final alpha = particle.alpha.clamp(0.0, 1.0);
      if (alpha <= 0 || particle.scale <= 0) continue;
      final z = particle.zIndex;
      if (z != lastZ) {
        lastZ = z;
        lastZIndices = indicesByZ[z] ??= [];
        lastZPositions = positionsByZ[z] ??= [];
      }
      lastZIndices!.add(i);
      lastZPositions!.add(pos);
    }

    final dot = ParticleDotTexture.image();
    final prevPositions = _prevPositions;
    final interpAlpha = _interpAlpha;
    final useInterp = interpAlpha < 1.0 && prevPositions.isNotEmpty;
    final hasRotation = camera.rotation != 0;
    final cameraX = camera.x;
    final cameraY = camera.y;
    final cameraZoom = camera.zoom;
    final halfW = size.width * 0.5;
    final halfH = size.height * 0.5;
    final viewW = size.width;
    final viewH = size.height;
    const dotSize = ParticleDotTexture.size;
    const invHalfDot = 1.0 / (dotSize / 2);
    final dotPaint = Paint();

    for (final zEntry in indicesByZ.entries) {
      final zIndices = zEntry.value;
      if (zIndices.isEmpty) continue;
      final z = zEntry.key;
      final zPositions = positionsByZ[z]!;
      _SpriteBatch? batch;
      List<int>? individual;

      for (var k = 0; k < zIndices.length; k++) {
        final i = zIndices[k];
        final entity = particles.entityAt(i);
        final sprite = anySpriteParticles ? sprites.get(entity) : null;
        final particle = particles.denseAt(i);
        if (dot == null ||
            (sprite != null && atlasRegistry.has(sprite.atlasId)) ||
            (particle.trailEnabled &&
                particle.trailPoints != null &&
                particle.trailPoints!.length >= 2)) {
          (individual ??= []).add(i);
          continue;
        }

        final pos = zPositions[k];
        final double wx;
        final double wy;
        if (useInterp) {
          final prev = prevPositions[entity];
          if (prev == null) {
            wx = pos.x;
            wy = pos.y;
          } else {
            wx = prev.x + (pos.x - prev.x) * interpAlpha;
            wy = prev.y + (pos.y - prev.y) * interpAlpha;
          }
        } else {
          wx = pos.x;
          wy = pos.y;
        }
        final double screenX;
        final double screenY;
        if (hasRotation) {
          final sp = camera.worldToScreen(wx, wy, size);
          screenX = sp.dx;
          screenY = sp.dy;
        } else {
          screenX = (wx - cameraX) * cameraZoom + halfW;
          screenY = (wy - cameraY) * cameraZoom + halfH;
        }
        final radius = 4 * particle.scale * cameraZoom;
        if (screenX + radius <= 0 ||
            screenY + radius <= 0 ||
            screenX - radius >= viewW ||
            screenY - radius >= viewH) {
          continue;
        }

        final alpha = particle.alpha.clamp(0.0, 1.0);
        final argb = particle.resolvedColorArgb;
        final scaledA = (((argb >>> 24) & 0xFF) * alpha).round().clamp(0, 255);
        final b = batch ??= (spriteBatchPool?.acquire() ?? _SpriteBatch());
        b.add(
          _particleDotRect,
          rotation: 0,
          scale: radius * invHalfDot,
          translateX: screenX,
          translateY: screenY,
          colorArgb: (scaledA << 24) | (argb & 0x00FFFFFF),
        );
      }

      if (batch != null && batch._count > 0) {
        final b = batch;
        items.add(
          _DrawItem(z, order++, (canvas) {
            canvas.drawRawAtlas(
              dot!,
              b.transforms,
              b.rects,
              b.colors,
              BlendMode.modulate,
              null,
              dotPaint,
            );
          }),
        );
      }
      if (individual != null) {
        for (var j = 0; j < individual.length; j++) {
          final idx = individual[j];
          items.add(
            _DrawItem(
              z,
              order++,
              (canvas) => _paintParticleIndividually(
                canvas,
                size,
                positions,
                particles,
                sprites,
                idx,
              ),
            ),
          );
        }
      }
    }
    return order;
  }

  void _paintParticleIndividually(
    Canvas canvas,
    Size size,
    ComponentStore<Position> positions,
    ComponentStore<Particle> particles,
    ComponentStore<Sprite> sprites,
    int i,
  ) {
    final entity = particles.entityAt(i);
    final particle = particles.denseAt(i);
    final pos = positions.get(entity)!;
    final worldPos = _interpolated(entity, pos);
    final screenPos = camera.worldToScreen(worldPos.dx, worldPos.dy, size);
    final alpha = particle.alpha.clamp(0.0, 1.0);

    final sprite = sprites.get(entity);
    if (sprite != null && atlasRegistry.has(sprite.atlasId)) {
      final atlas = atlasRegistry.resolve(sprite.atlasId);
      final srcRect = atlas.regionFor(sprite.region);
      final destRect = ui.Rect.fromCenter(
        center: screenPos,
        width: srcRect.width * particle.scale * camera.zoom,
        height: srcRect.height * particle.scale * camera.zoom,
      );
      canvas.drawImageRect(
        atlas.image,
        srcRect,
        destRect,
        Paint()..color = Color.fromRGBO(255, 255, 255, alpha),
      );
    } else {
      final base = Color(particle.resolvedColorArgb);
      final trail = particle.trailPoints;
      if (particle.trailEnabled && trail != null && trail.length >= 2) {
        final len = trail.length;
        final head = particle.trailWriteIndex;
        final trailPaint = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = (2.2 * particle.scale * camera.zoom).clamp(1.0, 6.0);
        for (var t = 0; t < len - 1; t++) {
          final i0 = len < particle.trailLength ? t : (head + t) % len;
          final i1 = len < particle.trailLength ? t + 1 : (head + t + 1) % len;
          final p0 = camera.worldToScreen(trail[i0].$1, trail[i0].$2, size);
          final p1 = camera.worldToScreen(trail[i1].$1, trail[i1].$2, size);
          final frac = (t + 1) / len;
          trailPaint.color = base.withValues(alpha: alpha * base.a * frac * 0.65);
          canvas.drawLine(p0, p1, trailPaint);
        }
      }
      canvas.drawCircle(
        screenPos,
        4 * particle.scale * camera.zoom,
        Paint()..color = base.withValues(alpha: alpha * base.a),
      );
    }
  }

  /// Glacier-ice [ColorFilter] matrix matching `sprite_frost.frag`'s
  /// `iceMatrixGrade()` 1:1 (clean balanced luminance, zero brightness pop).
  static ColorFilter _iceColorFilter(double rawFrost) {
    final t = rawFrost.clamp(0.0, 1.0);
    final s = 1.0 - t * 0.84; // -> 0.16
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final tr = 1.0 - t * 0.20; // -> 0.80
    final tg = 1.0 - t * 0.04; // -> 0.96
    final tb = 1.0 + t * 0.18; // -> 1.18
    final offR = 0.0;
    final offG = t * 5.1; // 0.02 * 255
    final offB = t * 15.3; // 0.06 * 255
    return ColorFilter.matrix(<double>[
      (lr * (1 - s) + s) * tr, (lg * (1 - s)) * tr,     (lb * (1 - s)) * tr,     0, offR,
      (lr * (1 - s)) * tg,     (lg * (1 - s) + s) * tg, (lb * (1 - s)) * tg,     0, offG,
      (lr * (1 - s)) * tb,     (lg * (1 - s)) * tb,     (lb * (1 - s) + s) * tb, 0, offB,
      0,                       0,                       0,                       1, 0,
    ]);
  }

  /// Returns a glacier-ice [ColorFilter] when [entity] carries an enabled
  /// [SpriteMaterial] with a non-zero frost uniform (`uniforms[0] > 0.001`).
  /// Used by [ParallaxLayer] passes where a single atlas UV rect does not
  /// cover repeated/batched geometry.
  ColorFilter? _frostColorFilterFor(EntityId entity) {
    final mat = world.getComponent<SpriteMaterial>(entity);
    if (mat == null || !mat.enabled || mat.uniforms.isEmpty) return null;
    final t = mat.uniforms[0].clamp(0.0, 1.0);
    if (t <= 0.001) return null;
    return _iceColorFilter(t);
  }

  /// Collects one `_DrawItem` per `ParallaxLayer`, defaulting to before
  /// tiles/sprites/particles (see `Sprite.zIndex`). Each layer's screen
  /// anchor scales the camera by `scrollFactorX`/`Y` instead of using it
  /// 1:1 like `worldToScreen` does for regular sprites — that scaled-
  /// down camera movement is the entire parallax effect. `tileX`/`tileY`
  /// repeat the region across the viewport by drawing it at every
  /// `_tileStarts` offset instead of once, so one authored strip covers
  /// arbitrarily wide/tall scrolling.
  int _collectParallaxItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final layers = world.componentsOf<ParallaxLayer>();
    if (layers.length == 0) return order;

    for (var i = 0; i < layers.length; i++) {
      final entity = layers.entityAt(i);
      final layer = layers.denseAt(i);
      if (!atlasRegistry.has(layer.atlasId)) continue;

      items.add(
        _DrawItem(layer.zIndex, order++, (canvas) {
          final pMat = world.getComponent<SpriteMaterial>(entity);
          final pRadial =
              pMat != null &&
              pMat.enabled &&
              pMat.shaderAssetId.isNotEmpty &&
              pMat.uniforms.length >= 5 &&
              pMat.uniforms[0] < 0.999;
          final pShader = pRadial
              ? EffectShader.forAsset(pMat.shaderAssetId).shader()
              : null;
          final useShader = pRadial && pShader != null;
          final frostFilter = useShader ? null : _frostColorFilterFor(entity);
          if (frostFilter != null) {
            canvas.saveLayer(
              Offset.zero & size,
              Paint()..colorFilter = frostFilter,
            );
          }
          try {
          final atlas = atlasRegistry.resolve(layer.atlasId);
          final srcRect = atlas.regionFor(layer.region);
          final tileWidth = srcRect.width * camera.zoom;
          // fitHeight stretches to exactly the viewport height instead of
          // native size * zoom -- see ParallaxLayer.fitHeight's doc
          // comment for why (a one-off vista image can't be tiled without
          // stacking duplicate copies of its own sky-to-ground
          // composition, so it needs guaranteed single-draw coverage
          // instead).
          final tileHeight = layer.fitHeight
              ? size.height
              : srcRect.height * camera.zoom;
          if (tileWidth <= 0 || tileHeight <= 0) return;

          final pos = positions.get(entity) ?? Position(0, 0);
          final anchorX =
              (pos.x - camera.x * layer.scrollFactorX) * camera.zoom +
              size.width / 2;
          // fitHeight also forces the top edge to the screen's top (0),
          // ignoring Position.y/scrollFactorY -- a stretched-to-cover
          // background has nothing meaningful left to scroll vertically.
          final anchorY = layer.fitHeight
              ? 0.0
              : (pos.y - camera.y * layer.scrollFactorY) * camera.zoom +
                    size.height / 2;

          final xs = layer.tileX
              ? _tileStarts(anchorX, tileWidth, size.width)
              : [anchorX];
          final ys = layer.tileY && !layer.fitHeight
              ? _tileStarts(anchorY, tileHeight, size.height)
              : [anchorY];

          if (useShader) {
            final iw = atlas.image.width.toDouble();
            final ih = atlas.image.height.toDouble();
            pShader.setImageSampler(0, atlas.image);
            final wave = pMat.uniforms[0];
            final time = pMat.uniforms[1];
            final px = pMat.uniforms[2];
            final py = pMat.uniforms[3];
            final maxR = pMat.uniforms[4];
            for (final y in ys) {
              for (final x in xs) {
                final dst = Rect.fromLTWH(x, y, tileWidth + 1, tileHeight);
                pShader
                  ..setFloat(0, dst.left)
                  ..setFloat(1, dst.top)
                  ..setFloat(2, dst.width)
                  ..setFloat(3, dst.height)
                  ..setFloat(4, srcRect.left / iw)
                  ..setFloat(5, srcRect.top / ih)
                  ..setFloat(6, srcRect.width / iw)
                  ..setFloat(7, srcRect.height / ih)
                  ..setFloat(8, wave)
                  ..setFloat(9, time)
                  ..setFloat(10, px)
                  ..setFloat(11, py)
                  ..setFloat(12, maxR);
                canvas.drawRect(dst, Paint()..shader = pShader);
              }
            }
            return;
          }

          final tileCount = xs.length * ys.length;
          if (tileCount == 1) {
            canvas.drawImageRect(
              atlas.image,
              srcRect,
              // +1px so fractional tile widths (non-integer zoom) don't leave
              // a hairline gap between adjacent tiles while scrolling.
              Rect.fromLTWH(xs[0], ys[0], tileWidth + 1, tileHeight),
              Paint(),
            );
            return;
          }
          // Heavy repeating parallax layers (e.g. a small tile zoomed out
          // across the viewport) collapse thousands of quads into a single
          // drawRect backed by a hardware-wrapped ImageShader.
          final pCache = parallaxTileCache;
          if (tileCount > 64 &&
              (layer.tileX || (layer.tileY && !layer.fitHeight)) &&
              pCache != null) {
            final tileImage = pCache.imageFor(
              layer.atlasId,
              layer.region,
              atlas.image,
              srcRect,
            );
            if (tileImage != null) {
              final scX = tileWidth / srcRect.width;
              final scY = tileHeight / srcRect.height;
              final matrix = Float64List.fromList([
                scX, 0, 0, 0,
                0, scY, 0, 0,
                0, 0, 1, 0,
                anchorX, anchorY, 0, 1,
              ]);
              final destRect = Rect.fromLTWH(
                layer.tileX ? 0.0 : anchorX,
                (layer.tileY && !layer.fitHeight) ? 0.0 : anchorY,
                layer.tileX ? size.width : tileWidth,
                (layer.tileY && !layer.fitHeight) ? size.height : tileHeight,
              );
              final shader = ui.ImageShader(
                tileImage,
                layer.tileX ? TileMode.repeated : TileMode.clamp,
                (layer.tileY && !layer.fitHeight)
                    ? TileMode.repeated
                    : TileMode.clamp,
                matrix,
              );
              canvas.drawRect(destRect, Paint()..shader = shader);
              shader.dispose();
              return;
            }
          }
          // Batch repeated parallax tiles into one drawVertices call instead of
          // issuing hundreds/thousands of individual drawImageRect calls.
          final batch = mirrorBatchPool?.acquire() ?? _MirrorBatch();
          final drawW = tileWidth + 1;
          final scX = drawW / srcRect.width;
          final scY = tileHeight / srcRect.height;
          final halfDrawW = drawW * 0.5;
          final halfDrawH = tileHeight * 0.5;
          for (final y in ys) {
            final cy = y + halfDrawH;
            for (final x in xs) {
              batch.add(
                srcRect,
                rotation: 0,
                scale: scX,
                scaleY: scY,
                flipX: false,
                flipY: false,
                translateX: x + halfDrawW,
                translateY: cy,
              );
            }
          }
          batch.draw(canvas, atlas.image);
          } finally {
            if (frostFilter != null) canvas.restore();
          }
        }),
      );
    }
    return order;
  }

  /// Every `tileSize`-spaced offset from at-or-before 0 up to
  /// [viewportSize], starting from [anchor] — i.e. the set of positions
  /// to draw one tile at so the whole viewport is covered with no gaps,
  /// regardless of how far [anchor] has scrolled. Dart's `%` is floored
  /// (always non-negative for a positive divisor), so this works the
  /// same for a negative [anchor] as a positive one.
  List<double> _tileStarts(
    double anchor,
    double tileSize,
    double viewportSize,
  ) {
    var start = anchor % tileSize;
    if (start > 0) start -= tileSize;
    return [for (var x = start; x < viewportSize; x += tileSize) x];
  }

  /// Collects one `_DrawItem` per `TileMap`, grouped by `TileMap.zIndex`
  /// (defaults to before sprites/particles, same as before this became
  /// z-sortable). Each tile id with an entry in `TileMap.regionByTileId`
  /// (and a loaded `TileMap.atlasId`) draws that atlas region as its
  /// actual texture via `drawImageRect` — the same region-in-an-atlas
  /// mechanism `Sprite` uses, just applied per grid cell instead of per
  /// entity. Any tile id without one (including every tile in a level
  /// that never sets `atlasId` at all, i.e. every level before this
  /// existed) falls back to one placeholder color per collision kind —
  /// solid (opaque dark gray, the default/fallback), one-way
  /// (translucent blue), slope (orange), and ladder (translucent tan,
  /// so a non-solid, walk-through ladder doesn't visually read as a
  /// wall the player can't actually pass through) — so a level can mix
  /// textured and flat-color tiles freely (texture the visible terrain,
  /// leave an invisible trigger-marker id as plain color) rather than
  /// needing to texture every tile id or none.
  ///
  /// `TileMap.backgroundTiles`/`foregroundTiles`, when set, draw as a
  /// second/third full pass under/over the main layer respectively
  /// (same texture-or-flat-color resolution, just never contributing a
  /// collision-kind color since those layers are purely visual). Every
  /// tile id drawn (main, background, or foreground) is first resolved
  /// through `TileMap.currentTileId` so an animated id shows its
  /// current frame's texture — collision itself always keys off the
  /// *base* id regardless of which frame is currently on screen.
  int _collectTileMapItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final tileMaps = world.componentsOf<TileMap>();
    final staticCache = staticTileMapChunkCache;
    final staticCacheStore = staticCache != null
        ? world.componentsOf<StaticTileMapCache>()
        : null;
    Set<EntityId>? liveStaticMaps;
    for (var m = 0; m < tileMaps.length; m++) {
      final mapEntity = tileMaps.entityAt(m);
      final map = tileMaps.denseAt(m);
      final cacheConfig = staticCacheStore?.get(mapEntity);
      if (cacheConfig != null &&
          map.tileAnimations.isEmpty &&
          !showAutoTileBitmask &&
          staticCache != null) {
        (liveStaticMaps ??= <EntityId>{}).add(mapEntity);
      }

      items.add(
        _DrawItem(map.zIndex, order++, (canvas) {
          if (map.cols == 0 || map.rows == 0) return; // degenerate empty map
          // Per-tile radial frost/thaw mode when SpriteMaterial provides:
          // [uWave (0 frozen..1 warm), uTime, playerScreenX, playerScreenY, maxRadius]
          final mapMat = world.getComponent<SpriteMaterial>(mapEntity);
          final perTileFrost =
              mapMat != null &&
              mapMat.enabled &&
              mapMat.shaderAssetId.isNotEmpty &&
              mapMat.uniforms.length >= 5 &&
              mapMat.uniforms[0] < 0.999;
          final frostShader = perTileFrost
              ? EffectShader.forAsset(mapMat.shaderAssetId).shader()
              : null;
          final wave = perTileFrost ? mapMat.uniforms[0] : 1.0;
          final frostTime = perTileFrost ? mapMat.uniforms[1] : 0.0;
          final playerSX = perTileFrost ? mapMat.uniforms[2] : size.width * 0.5;
          final playerSY = perTileFrost ? mapMat.uniforms[3] : size.height * 0.5;
          final maxWaveR = perTileFrost
              ? (mapMat.uniforms[4] > 1.0 ? mapMat.uniforms[4] : 460.0)
              : 460.0;

          final origin = positions.get(mapEntity) ?? Position(0, 0);

          // Cull to the tiles actually on screen -- a map far bigger than
          // the viewport (the common case once a level has any real
          // size) would otherwise walk every single tile every frame
          // regardless of how few are visible. `screenToWorld` gives the
          // world-space rect the viewport currently shows.
          final topLeftWorld = camera.screenToWorld(Offset.zero, size);
          final bottomRightWorld = camera.screenToWorld(
            Offset(size.width, size.height),
            size,
          );
          final realRect = Rect.fromPoints(topLeftWorld, bottomRightWorld);

          // Reuse the last computed range outright when it's still valid
          // -- same zoom, same map origin (a moving-platform TileMap
          // would otherwise reuse a stale range), and the real visible
          // rect still fits entirely inside the buffered rect that range
          // was computed for. This is what turns "recompute the visible
          // tile range every single frame" into "recompute it only when
          // the camera's pan/zoom has actually outrun its buffer" --
          // see EngineView.cullBufferPx's doc comment.
          final cached = tileCullCache[mapEntity];
          final int minCol, maxCol, minRow, maxRow;
          if (cached != null &&
              cached.zoom == camera.zoom &&
              cached.originX == origin.x &&
              cached.originY == origin.y &&
              cached.bufferedWorldRect.left <= realRect.left &&
              cached.bufferedWorldRect.top <= realRect.top &&
              cached.bufferedWorldRect.right >= realRect.right &&
              cached.bufferedWorldRect.bottom >= realRect.bottom) {
            minCol = cached.minCol;
            maxCol = cached.maxCol;
            minRow = cached.minRow;
            maxRow = cached.maxRow;
          } else {
            // World-space buffer -- cullBufferPx is a *screen*-pixel
            // margin, so it's divided by zoom to stay a consistent
            // on-screen size regardless of how zoomed in/out the camera
            // is. Extended further in whichever direction the camera is
            // currently moving (its real per-tick velocity) as a small
            // predictive look-ahead, so a fast, sustained pan is less
            // likely to immediately outrun the buffer it was just given.
            final bufferWorld = cullBufferPx / camera.zoom;
            const predictSeconds = 0.25;
            final aheadX = (_camVelX * predictSeconds).abs();
            final aheadY = (_camVelY * predictSeconds).abs();
            final buffered = Rect.fromLTRB(
              realRect.left - bufferWorld - (_camVelX < 0 ? aheadX : 0),
              realRect.top - bufferWorld - (_camVelY < 0 ? aheadY : 0),
              realRect.right + bufferWorld + (_camVelX > 0 ? aheadX : 0),
              realRect.bottom +
                  bufferWorld +
                  (_camVelY > 0 ? aheadY : 0),
            );
            // Plus the original 1-tile safety margin, same reasoning as
            // before this cache existed: a tile straddling the buffered
            // rect's own edge should still get drawn.
            final rawMinCol = ((buffered.left - origin.x) / map.tileWidth).floor() - 1;
            final rawMaxCol = ((buffered.right - origin.x) / map.tileWidth).ceil() + 1;
            final rawMinRow = ((buffered.top - origin.y) / map.tileHeight).floor() - 1;
            final rawMaxRow = ((buffered.bottom - origin.y) / map.tileHeight).ceil() + 1;
            if (rawMaxCol < 0 ||
                rawMinCol >= map.cols ||
                rawMaxRow < 0 ||
                rawMinRow >= map.rows) {
              return;
            }
            minCol = rawMinCol.clamp(0, map.cols - 1);
            maxCol = rawMaxCol.clamp(0, map.cols - 1);
            minRow = rawMinRow.clamp(0, map.rows - 1);
            maxRow = rawMaxRow.clamp(0, map.rows - 1);
            tileCullCache[mapEntity] = _TileCullCache(
              buffered,
              camera.zoom,
              origin.x,
              origin.y,
              minCol,
              maxCol,
              minRow,
              maxRow,
            );
          }

          // Resolved once per TileMap (not per tile) -- a missing/
          // not-yet-loaded atlas just means every tile in this map falls
          // back to its flat debug color, same as a level authored with
          // no atlasId at all.
          final atlas = map.atlasId != null && atlasRegistry.has(map.atlasId!)
              ? atlasRegistry.resolve(map.atlasId!)
              : null;

          // Keep chunk rasterization zoom-independent so smooth camera zoom
          // reuses cached chunks instead of evicting and re-rasterizing the
          // entire visible map every frame. Textured maps use 1:1 native scale
          // (GPU bilinear filtering handles zoom for free); flat-color debug
          // maps keep a bounded DPR scale for crisp edges.
          final rasterScale = cacheConfig == null
              ? 0.0
              : (atlas != null
                    ? 1.0
                    : (ui
                                  .PlatformDispatcher
                                  .instance
                                  .implicitView
                                  ?.devicePixelRatio ??
                              1.0)
                          .clamp(1.0, 2.0));
          final cacheable =
              !perTileFrost &&
              cacheConfig != null &&
              map.tileAnimations.isEmpty &&
              !showAutoTileBitmask &&
              staticCache != null &&
              rasterScale > 0 &&
              staticCache.canCache(
                map.tileWidth * cacheConfig.chunkSizeCells * rasterScale,
                map.tileHeight * cacheConfig.chunkSizeCells * rasterScale,
              );

          if (cacheable) {
            final config = cacheConfig;
            final cache = staticCache;
            final chunkCells = config.chunkSizeCells;
            final minChunkRow = minRow ~/ chunkCells;
            final maxChunkRow = maxRow ~/ chunkCells;
            final minChunkCol = minCol ~/ chunkCells;
            final maxChunkCol = maxCol ~/ chunkCells;
            final tileW = map.tileWidth;
            final tileH = map.tileHeight;
            final zoom = camera.zoom;
            final atlasImage = atlas?.image;
            // Keep the map's original layer-major compositing order. Combining
            // all three layers into each chunk would let a later chunk's
            // background cover a translucent foreground tile in an earlier
            // chunk.
            for (var layer = 0; layer < 3; layer++) {
              if (layer == 0 && map.backgroundTiles == null) continue;
              if (layer == 2 && map.foregroundTiles == null) continue;
              for (
                var chunkRow = minChunkRow;
                chunkRow <= maxChunkRow;
                chunkRow++
              ) {
                final startRow = chunkRow * chunkCells;
                final endRow = min(startRow + chunkCells, map.rows);
                final chunkHeight = (endRow - startRow) * tileH;
                final pixelHeight = max(1, (chunkHeight * rasterScale).ceil());
                final worldTop = origin.y + startRow * tileH;
                final drawHeight = chunkHeight * zoom;
                for (
                  var chunkCol = minChunkCol;
                  chunkCol <= maxChunkCol;
                  chunkCol++
                ) {
                  final startCol = chunkCol * chunkCells;
                  final endCol = min(startCol + chunkCells, map.cols);
                  final chunkWidth = (endCol - startCol) * tileW;
                  final pixelWidth = max(1, (chunkWidth * rasterScale).ceil());
                  final image = cache.imageFor(
                    entity: mapEntity,
                    map: map,
                    revision: config.revision,
                    chunkSizeCells: chunkCells,
                    atlasImage: atlasImage,
                    rasterScale: rasterScale,
                    chunkCol: chunkCol,
                    chunkRow: chunkRow,
                    layer: layer,
                    pixelWidth: pixelWidth,
                    pixelHeight: pixelHeight,
                    build: () => _rasterizeTileMapChunk(
                      map,
                      atlas,
                      startCol: startCol,
                      startRow: startRow,
                      endCol: endCol,
                      endRow: endRow,
                      layer: layer,
                      pixelWidth: pixelWidth,
                      pixelHeight: pixelHeight,
                      rasterScale: rasterScale,
                    ),
                  );
                  if (image == null) continue;
                  final worldLeft = origin.x + startCol * tileW;
                  final screen = camera.worldToScreen(
                    worldLeft,
                    worldTop,
                    size,
                    zIndex: map.zIndex,
                  );
                  canvas.drawImageRect(
                    image,
                    Rect.fromLTWH(
                      0,
                      0,
                      image.width.toDouble(),
                      image.height.toDouble(),
                    ),
                    Rect.fromLTWH(
                      screen.dx,
                      screen.dy,
                      chunkWidth * zoom,
                      drawHeight,
                    ),
                    Paint(),
                  );
                }
              }
            }
            return;
          }

          // Batch uniform-scale atlas tiles per layer into one drawRawAtlas
          // call using the frame-scoped _SpriteBatchPool; fall back to
          // drawImageRect / drawRect (flushing any pending batch first to keep
          // exact painter's order) for non-uniform or untextured tiles.
          final tileScreenW = map.tileWidth * camera.zoom;
          final tileScreenH = map.tileHeight * camera.zoom;
          final originScreen = camera.worldToScreen(origin.x, origin.y, size);
          final tilePaint = Paint();
          final frozenTilePaint = perTileFrost
              ? (Paint()..colorFilter = _iceColorFilter(1.0))
              : tilePaint;
          final fallbackPaint = Paint();
          final layerBatch = atlas != null
              ? (spriteBatchPool?.acquire() ?? _SpriteBatch())
              : null;
          final frozenBatch = (atlas != null && perTileFrost)
              ? (spriteBatchPool?.acquire() ?? _SpriteBatch())
              : null;
          final activeShaderTiles = perTileFrost
              ? <(Rect src, Rect dst, double frost)>[]
              : null;
          final crystalGlints = perTileFrost
              ? <(double x, double y, double w, double h, double phase)>[]
              : null;

          void flushLayerBatch() {
            if (layerBatch != null && layerBatch._count > 0) {
              canvas.drawRawAtlas(
                atlas!.image,
                layerBatch.transforms,
                layerBatch.rects,
                null,
                null,
                null,
                tilePaint,
              );
              layerBatch.reset();
            }
            if (frozenBatch != null && frozenBatch._count > 0) {
              canvas.drawRawAtlas(
                atlas!.image,
                frozenBatch.transforms,
                frozenBatch.rects,
                null,
                null,
                null,
                frozenTilePaint,
              );
              frozenBatch.reset();
            }
            if (activeShaderTiles != null && activeShaderTiles.isNotEmpty) {
              if (frostShader != null && atlas != null) {
                final iw = atlas.image.width.toDouble();
                final ih = atlas.image.height.toDouble();
                frostShader.setImageSampler(0, atlas.image);
                for (final t in activeShaderTiles) {
                  frostShader
                    ..setFloat(0, t.$2.left)
                    ..setFloat(1, t.$2.top)
                    ..setFloat(2, t.$2.width)
                    ..setFloat(3, t.$2.height)
                    ..setFloat(4, t.$1.left / iw)
                    ..setFloat(5, t.$1.top / ih)
                    ..setFloat(6, t.$1.width / iw)
                    ..setFloat(7, t.$1.height / ih)
                    ..setFloat(8, wave)
                    ..setFloat(9, frostTime)
                    ..setFloat(10, playerSX)
                    ..setFloat(11, playerSY)
                    ..setFloat(12, maxWaveR);
                  canvas.drawRect(t.$2, Paint()..shader = frostShader);
                }
              } else if (atlas != null) {
                for (final t in activeShaderTiles) {
                  canvas.drawImageRect(
                    atlas.image,
                    t.$1,
                    t.$2,
                    Paint()..colorFilter = _iceColorFilter(t.$3),
                  );
                }
              }
              activeShaderTiles.clear();
            }
            if (crystalGlints != null && crystalGlints.isNotEmpty) {
              final rimPaint = Paint()..color = const Color(0x88E2F6FF);
              final glintPaint = Paint();
              for (final g in crystalGlints) {
                // Crisp frost cap along each frozen tile's top edge
                canvas.drawRect(Rect.fromLTWH(g.$1, g.$2, g.$3, 1.5), rimPaint);
                // Subtle individual diagonal crystalline sparkle
                final tw = ((sin(frostTime * 2.2 + g.$5 * 19.0) + 1.0) * 0.5);
                if (g.$5 > 0.68 && tw > 0.55) {
                  glintPaint.color = Color.fromRGBO(230, 248, 255, (tw - 0.55) * 1.4);
                  canvas.drawRect(
                    Rect.fromLTWH(
                      g.$1 + g.$3 * (0.2 + g.$5 * 0.55),
                      g.$2 + g.$4 * (0.2 + (1.0 - g.$5) * 0.45),
                      2.0,
                      2.0,
                    ),
                    glintPaint,
                  );
                }
              }
              crystalGlints.clear();
            }
          }

          void drawTile(
            int rawTileId,
            int col,
            int row,
            int layerIdx,
            Color Function() colorFallback,
          ) {
            if (rawTileId == 0) return;
            final tileId = map.currentTileId(rawTileId);
            final screenX = originScreen.dx + col * tileScreenW;
            final screenY = originScreen.dy + row * tileScreenH;

            final regionName = map.regionByTileId[tileId];
            final region = atlas != null && regionName != null
                ? atlas.regions[regionName]
                : null;
            if (region != null) {
              if (perTileFrost) {
                final cx = screenX + tileScreenW * 0.5;
                final cy = screenY + tileScreenH * 0.5;
                final dist = sqrt(
                  (cx - playerSX) * (cx - playerSX) +
                      (cy - playerSY) * (cy - playerSY),
                );
                final distNorm = dist / maxWaveR;
                final waveR = -0.34 + 1.68 * wave;
                // Wide margin guarantees every tile near the blurry wave edge uses the
                // exact continuous radial shader — ZERO seam between batch & shader!
                final inWarm = distNorm < waveR - 0.36;
                final inFrozen = distNorm > waveR + 0.36;
                if (!inWarm && !inFrozen) {
                  activeShaderTiles!.add((
                    region,
                    Rect.fromLTWH(screenX, screenY, tileScreenW, tileScreenH),
                    ((distNorm - (waveR - 0.24)) / 0.48).clamp(0.0, 1.0),
                  ));
                  return;
                }
                final sx = region.width > 0 ? tileScreenW / region.width : 1.0;
                final sy = region.height > 0 ? tileScreenH / region.height : 1.0;
                if (inFrozen &&
                    frozenBatch != null &&
                    (sx - sy).abs() < 1e-4) {
                  frozenBatch.add(
                    region,
                    rotation: 0,
                    scale: sx,
                    translateX: screenX + tileScreenW * 0.5,
                    translateY: screenY + tileScreenH * 0.5,
                  );
                  return;
                }
              }
              if (layerBatch != null && region.width > 0 && region.height > 0) {
                final sx = tileScreenW / region.width;
                final sy = tileScreenH / region.height;
                if ((sx - sy).abs() < 1e-4) {
                  layerBatch.add(
                    region,
                    rotation: 0,
                    scale: sx,
                    translateX: screenX + tileScreenW * 0.5,
                    translateY: screenY + tileScreenH * 0.5,
                  );
                  return;
                }
              }
              flushLayerBatch();
              canvas.drawImageRect(
                atlas!.image,
                region,
                Rect.fromLTWH(screenX, screenY, tileScreenW, tileScreenH),
                tilePaint,
              );
              return;
            }

            flushLayerBatch();
            fallbackPaint.color = colorFallback();
            canvas.drawRect(
              Rect.fromLTWH(screenX, screenY, tileScreenW, tileScreenH),
              fallbackPaint,
            );
          }

          const backgroundForegroundFallback = Color(0xFF4A4A4A);

          if (map.backgroundTiles != null) {
            for (var row = minRow; row <= maxRow; row++) {
              for (var col = minCol; col <= maxCol; col++) {
                drawTile(
                  map.backgroundTileAt(col, row),
                  col,
                  row,
                  0,
                  () => backgroundForegroundFallback,
                );
              }
            }
            flushLayerBatch();
          }

          for (var row = minRow; row <= maxRow; row++) {
            for (var col = minCol; col <= maxCol; col++) {
              final tileId = map.tileAt(col, row);
              drawTile(tileId, col, row, 1, () {
                return map.oneWayTileIds.contains(tileId)
                    ? const Color(0x8899CCFF)
                    : (map.slopeUpRightTileIds.contains(tileId) ||
                          map.slopeUpLeftTileIds.contains(tileId))
                    ? const Color(0xFFC08040)
                    : map.ladderTileIds.contains(tileId)
                    ? const Color(0x88C09050)
                    : const Color(0xFF4A4A4A);
              });
            }
          }
          flushLayerBatch();

          // Draw auto-tile bitmask debug overlay on top of main tiles
          if (showAutoTileBitmask) {
            _drawAutoTileBitmaskOverlay(
              canvas,
              size,
              map,
              origin,
              minCol,
              maxCol,
              minRow,
              maxRow,
            );
          }

          if (map.foregroundTiles != null) {
            for (var row = minRow; row <= maxRow; row++) {
              for (var col = minCol; col <= maxCol; col++) {
                drawTile(
                  map.foregroundTileAt(col, row),
                  col,
                  row,
                  2,
                  () => backgroundForegroundFallback,
                );
              }
            }
            flushLayerBatch();
          }
        }),
      );
    }
    staticCache?.retainOnly(liveStaticMaps ?? const <EntityId>{});
    return order;
  }

  ui.Image? _rasterizeTileMapChunk(
    TileMap map,
    SpriteAtlas? atlas, {
    required int startCol,
    required int startRow,
    required int endCol,
    required int endRow,
    required int layer,
    required int pixelWidth,
    required int pixelHeight,
    required double rasterScale,
  }) {
    final recorder = ui.PictureRecorder();
    final chunkCanvas = Canvas(recorder)..scale(rasterScale);
    final tilePaint = Paint();
    final fallbackPaint = Paint();
    var hasPixels = false;

    void drawTile(
      int rawTileId,
      int col,
      int row,
      Color Function() colorFallback,
    ) {
      if (rawTileId == 0) return;
      hasPixels = true;
      final tileId = map.currentTileId(rawTileId);
      final destRect = Rect.fromLTWH(
        (col - startCol) * map.tileWidth,
        (row - startRow) * map.tileHeight,
        map.tileWidth,
        map.tileHeight,
      );
      final regionName = map.regionByTileId[tileId];
      final region = atlas != null && regionName != null
          ? atlas.regions[regionName]
          : null;
      if (region != null) {
        chunkCanvas.drawImageRect(atlas!.image, region, destRect, tilePaint);
      } else {
        chunkCanvas.drawRect(destRect, fallbackPaint..color = colorFallback());
      }
    }

    const backgroundForegroundFallback = Color(0xFF4A4A4A);
    for (var row = startRow; row < endRow; row++) {
      for (var col = startCol; col < endCol; col++) {
        switch (layer) {
          case 0:
            drawTile(
              map.backgroundTileAt(col, row),
              col,
              row,
              () => backgroundForegroundFallback,
            );
          case 1:
            final tileId = map.tileAt(col, row);
            drawTile(tileId, col, row, () {
              return map.oneWayTileIds.contains(tileId)
                  ? const Color(0x8899CCFF)
                  : (map.slopeUpRightTileIds.contains(tileId) ||
                        map.slopeUpLeftTileIds.contains(tileId))
                  ? const Color(0xFFC08040)
                  : map.ladderTileIds.contains(tileId)
                  ? const Color(0x88C09050)
                  : const Color(0xFF4A4A4A);
            });
          case 2:
            drawTile(
              map.foregroundTileAt(col, row),
              col,
              row,
              () => backgroundForegroundFallback,
            );
        }
      }
    }

    final picture = recorder.endRecording();
    if (!hasPixels) {
      picture.dispose();
      return null;
    }
    try {
      return picture.toImageSync(pixelWidth, pixelHeight);
    } finally {
      picture.dispose();
    }
  }

  /// Collects one `_DrawItem` per `Text` — drawn fresh every frame via
  /// `TextPainter`, not batched (unlike sprites), since text doesn't
  /// share a source image the way atlas-based sprites do. `screenSpace`
  /// text skips the camera transform entirely (`Position` is already in
  /// viewport pixels); world-space text goes through `camera.worldToScreen`
  /// like a `Sprite`, so it scrolls/zooms with everything else.
  int _collectTextItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final texts = world.componentsOf<txt.Text>();
    for (var i = 0; i < texts.length; i++) {
      final entity = texts.entityAt(i);
      final text = texts.denseAt(i);
      if (text.alpha <= 0) continue;
      final pos = positions.get(entity);
      if (pos == null) continue;
      final screenPos = text.screenSpace
          ? Offset(pos.x, pos.y)
          : camera.worldToScreen(pos.x, pos.y, size, zIndex: text.zIndex);
      if (!text.screenSpace) {
        final margin = cullBufferPx + (text.maxWidth ?? 256.0) * camera.zoom;
        if (screenPos.dx < -margin ||
            screenPos.dx > size.width + margin ||
            screenPos.dy < -margin ||
            screenPos.dy > size.height + margin) {
          continue;
        }
      }

      items.add(
        _DrawItem(
          text.zIndex,
          order++,
          (canvas) {
          final scale = text.screenSpace ? 1.0 : camera.zoom;
          final effectiveFontSize = text.fontSize * scale * text.textScale;
          final fontFamily =
              text.fontFamily ?? 'packages/zarvan_rendering/EngineDefault';
          final maxWidthPx = text.maxWidth == null
              ? double.infinity
              : text.maxWidth! * scale;
          final baseColor = Color(text.colorArgb);
          final color = text.alpha >= 1.0
              ? baseColor
              : baseColor.withValues(alpha: baseColor.a * text.alpha);
          final key = (
            text.text,
            effectiveFontSize,
            color.toARGB32(),
            fontFamily,
            text.shadowArgb,
            text.rtl,
            textDirection,
            text.align,
            maxWidthPx,
          );
          final painter = textPainters.obtain(
            key,
            () =>
                TextPainter(
                  text: TextSpan(
                    text: text.text,
                    style: TextStyle(
                      color: color,
                      fontSize: effectiveFontSize,
                      // No fontFamily means "whatever the platform's default
                      // is" — fine on mobile/desktop (the OS always has one)
                      // but on Flutter Web's CanvasKit renderer that can mean
                      // *no usable typeface at all*: layout still succeeds
                      // (painter.width/height are sane) but nothing actually
                      // paints, invisibly. Pin to the font this package bundles
                      // (pubspec.yaml's `fonts:`) so `Text` never depends on
                      // that resolution succeeding.
                      // A font declared in a dependency package's pubspec.yaml
                      // is only resolvable under this prefixed family name —
                      // even from code inside that same package — per Flutter's
                      // asset-bundling convention for package-provided fonts.
                      fontFamily:
                          text.fontFamily ??
                          'packages/zarvan_rendering/EngineDefault',
                      shadows: text.shadowArgb == null
                          ? null
                          : [
                              Shadow(
                                color: Color(text.shadowArgb!),
                                offset: Offset(
                                  effectiveFontSize * 0.08,
                                  effectiveFontSize * 0.08,
                                ),
                              ),
                            ],
                    ),
                  ),
                  // Per-text override first, else locale-aware direction so
                  // Persian/Arabic shape correctly; bitmask debug glyphs stay
                  // LTR on purpose (ASCII digits).
                  textDirection: switch (text.rtl) {
                    true => TextDirection.rtl,
                    false => TextDirection.ltr,
                    null => textDirection,
                  },
                  // Wrapped lines follow the component's alignment inside its
                  // box, not just the box itself.
                  textAlign: switch (text.align) {
                    txt.TextAlignment.left => TextAlign.left,
                    txt.TextAlignment.center => TextAlign.center,
                    txt.TextAlignment.right => TextAlign.right,
                  },
                )..layout(
                  maxWidth: text.maxWidth == null
                      ? double.infinity
                      : text.maxWidth! * scale,
                ),
          );
          final dx = switch (text.align) {
            txt.TextAlignment.left => 0.0,
            txt.TextAlignment.center => -painter.width / 2,
            txt.TextAlignment.right => -painter.width,
          };
          final paintOffset = Offset(
            screenPos.dx + dx,
            screenPos.dy - painter.height / 2,
          );
          painter.paint(canvas, paintOffset);
        },
          sortY: pos.y,
          entityId: entity,
        ),
      );
    }
    return order;
  }

  /// Collects one `_DrawItem` per `HudBar`. `screenSpace` (default
  /// `true`, unchanged behavior) draws at raw viewport pixels, never
  /// transformed by the camera; `false` goes through
  /// `camera.worldToScreen` like a world-space `Sprite`, scaled by
  /// `camera.zoom` — see `HudBar.screenSpace`'s doc comment. Either
  /// way: a background rect at [HudBar.width]/`.height` plus a
  /// foreground rect scaled to `HudBar.fraction`.
  int _collectHudBarItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final bars = world.componentsOf<HudBar>();
    if (bars.length == 0) return order;
    Map<int, List<({double x, double y, double w, double h, double fraction, int bg, int fg})>>? byZ;
    for (var i = 0; i < bars.length; i++) {
      final entity = bars.entityAt(i);
      final bar = bars.denseAt(i);
      final pos = positions.get(entity);
      if (pos == null) continue;
      final worldPos = _interpolated(entity, pos);
      final screenPos = bar.screenSpace
          ? worldPos
          : camera.worldToScreen(
              worldPos.dx,
              worldPos.dy,
              size,
              zIndex: bar.zIndex,
            );
      final zoom = bar.screenSpace ? 1.0 : camera.zoom;
      final barW = bar.width * zoom;
      final barH = bar.height * zoom;
      if (!bar.screenSpace) {
        if (screenPos.dx + barW < -cullBufferPx ||
            screenPos.dx > size.width + cullBufferPx ||
            screenPos.dy + barH < -cullBufferPx ||
            screenPos.dy > size.height + cullBufferPx) {
          continue;
        }
      }
      ((byZ ??= {})[bar.zIndex] ??= []).add((
        x: screenPos.dx,
        y: screenPos.dy,
        w: barW,
        h: barH,
        fraction: bar.fraction,
        bg: bar.backgroundColorArgb,
        fg: bar.fillColorArgb,
      ));
    }
    if (byZ == null) return order;
    final hudPaint = Paint();
    for (final entry in byZ.entries) {
      final batch = entry.value;
      if (ySort && batch.length > 1) {
        batch.sort((a, b) => a.y.compareTo(b.y));
      }
      final batchSortY = batch.isEmpty ? 0.0 : batch.last.y;
      items.add(
        _DrawItem(
          entry.key,
          order++,
          (canvas) {
          final vBatch = _ShapeBatch.shared..reset()..attachSink(canvas, hudPaint);
          for (var i = 0; i < batch.length; i++) {
            final b = batch[i];
            final hh = b.h * 0.5;
            final cy = b.y + hh;
            vBatch.addQuad(b.x + b.w * 0.5, cy, b.w * 0.5, hh, 0, b.bg);
            if (b.fraction > 0) {
              final fw = b.w * b.fraction;
              vBatch.addQuad(b.x + fw * 0.5, cy, fw * 0.5, hh, 0, b.fg);
            }
          }
          vBatch.flush(canvas, hudPaint);
          vBatch.detachSink();
        },
          sortY: batchSortY,
        ),
      );
    }
    return order;
  }

  /// Collects one `_DrawItem` per `Shape`, centred on its `Position`;
  /// `screenSpace` ignores the camera, otherwise `camera.zoom` scales it.
  int _collectShapeItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final shapes = world.componentsOf<Shape>();
    if (shapes.length == 0) return order;
    final byZ = shapeBucketsByZ ?? <int, _ShapeBucket>{};
    if (shapeBucketsByZ != null) {
      for (final bucket in byZ.values) {
        bucket.reset();
      }
    }
    final prevPositions = _prevPositions;
    final interpAlpha = _interpAlpha;
    final useInterp = interpAlpha < 1.0 && prevPositions.isNotEmpty;
    final cameraX = camera.x;
    final cameraY = camera.y;
    final cameraZoom = camera.zoom;
    final cameraShake = camera.shakeOffset;
    final shakeFreeFromZ = camera.shakeFreeFromZ;
    final hasRotation = camera.rotation != 0;
    final shakeDx = cameraShake.dx * cameraZoom;
    final shakeDy = cameraShake.dy * cameraZoom;
    final hasShake = shakeDx != 0 || shakeDy != 0;
    final halfW = size.width * 0.5;
    final halfH = size.height * 0.5;
    final viewW = size.width;
    final viewH = size.height;
    final buffer = cullBufferPx;
    final doYSort = ySort;
    int? lastZ;
    _ShapeBucket? lastBucket;
    var anyVisible = false;

    for (var i = 0; i < shapes.length; i++) {
      final entity = shapes.entityAt(i);
      final shape = shapes.denseAt(i);
      final pos = positions.get(entity);
      if (pos == null) continue;
      final double wx;
      final double wy;
      if (useInterp) {
        final prev = prevPositions[entity];
        if (prev == null) {
          wx = pos.x;
          wy = pos.y;
        } else {
          wx = prev.x + (pos.x - prev.x) * interpAlpha;
          wy = prev.y + (pos.y - prev.y) * interpAlpha;
        }
      } else {
        wx = pos.x;
        wy = pos.y;
      }
      final z = shape.zIndex;
      final double cx;
      final double cy;
      final double zoom;
      if (shape.screenSpace) {
        cx = wx;
        cy = wy;
        zoom = 1.0;
      } else if (hasRotation) {
        final screen = camera.worldToScreen(wx, wy, size, zIndex: z);
        cx = screen.dx;
        cy = screen.dy;
        zoom = cameraZoom;
      } else {
        final still = shakeFreeFromZ != null && z >= shakeFreeFromZ;
        cx = (wx - cameraX) * cameraZoom +
            halfW +
            (still || !hasShake ? 0 : shakeDx);
        cy = (wy - cameraY) * cameraZoom +
            halfH +
            (still || !hasShake ? 0 : shakeDy);
        zoom = cameraZoom;
      }
      final halfSpanW = shape.width * zoom * 0.5;
      final halfSpanH = shape.height * zoom * 0.5;
      final reachX = halfSpanW + buffer + shape.strokeWidth * zoom;
      final reachY = halfSpanH + buffer + shape.strokeWidth * zoom;
      if (cx + reachX <= 0 ||
          cy + reachY <= 0 ||
          cx - reachX >= viewW ||
          cy - reachY >= viewH) {
        continue;
      }
      anyVisible = true;
      if (z != lastZ) {
        lastZ = z;
        lastBucket = byZ[z] ??= _ShapeBucket();
      }
      lastBucket!.add(shape, cx, cy, zoom, doYSort ? wy : 0.0);
    }
    if (!anyVisible) return order;
    final shapePaint = Paint();
    for (final entry in byZ.entries) {
      final bucket = entry.value;
      if (bucket.count == 0) continue;
      if (doYSort && bucket.count > 1) {
        bucket.sortByY();
      }
      items.add(
        _DrawItem(entry.key, order++, (canvas) {
          final n = bucket.count;
          final cacheEligible = n >= 256;
          int hash = 0;
          if (cacheEligible) {
            hash = bucket.computeFingerprint();
            final cached = bucket.cachedChunks;
            if (cached != null &&
                bucket.cachedCount == n &&
                bucket.cachedHash == hash) {
              shapePaint
                ..shader = null
                ..style = PaintingStyle.fill
                ..color = const Color(0xFFFFFFFF);
              for (var c = 0; c < cached.length; c++) {
                canvas.drawVertices(cached[c], BlendMode.srcOver, shapePaint);
              }
              return;
            }
            bucket.disposeCache();
          }
          List<ui.Vertices>? captured = cacheEligible ? <ui.Vertices>[] : null;
          final vBatch = _ShapeBatch.shared
            ..reset()
            ..attachSink(canvas, shapePaint, captureInto: captured);
          final bucketShapes = bucket.shapes;
          final centers = bucket.centers;
          final zooms = bucket.zooms;
          var allBatched = true;
          for (var i = 0; i < n; i++) {
            final shape = bucketShapes[i];
            final cx = centers[i * 2];
            final cy = centers[i * 2 + 1];
            final zoom = zooms[i];
            final added = _tryBatchShapeXY(
              vBatch,
              shape,
              cx,
              cy,
              zoom,
            );
            if (!added) {
              allBatched = false;
              if (captured != null) {
                for (var c = 0; c < captured.length; c++) {
                  captured[c].dispose();
                }
                captured = null;
                vBatch.disableCapture();
              }
              if (vBatch.hasVertices) {
                vBatch.flush(canvas, shapePaint);
              }
              paintShape(
                canvas,
                shape,
                Offset(cx, cy),
                zoom,
                paint: shapePaint,
              );
            }
          }
          if (vBatch.hasVertices) {
            vBatch.flush(canvas, shapePaint);
          }
          vBatch.detachSink();
          if (allBatched && captured != null && captured.isNotEmpty) {
            bucket.cachedChunks = captured;
            bucket.cachedCount = n;
            bucket.cachedHash = hash;
          }
        }),
      );
    }
    return order;
  }

  /// Collects one `_DrawItem` per `ShaderEffect`: its fragment shader painted
  /// into the effect's rect (world space, scaled by the camera zoom); a `glow`
  /// is blended additively. Skipped until the shader has compiled.
  int _collectShaderEffectItems(
    List<_DrawItem> items,
    int order,
    Size size,
    ComponentStore<Position> positions,
  ) {
    final effects = world.componentsOf<ShaderEffect>();
    for (var i = 0; i < effects.length; i++) {
      final entity = effects.entityAt(i);
      final fx = effects.denseAt(i);
      final pos = positions.get(entity);
      final isCustom = fx.shaderAsset != null;
      final isShine = fx.kind == ShaderEffect.shine;
      // Glows and shines are additive and take one colour whose alpha is the
      // intensity; the portal and orb (both a rect filled from a picture,
      // just masked differently) take three.
      final isGlow = fx.kind == ShaderEffect.glow || isShine;
      final isOrb = fx.kind == ShaderEffect.orb;
      final isAurora = fx.kind == ShaderEffect.aurora;
      final isOrnate = fx.kind == ShaderEffect.ornate;
      final isPortrait = EffectShader.forKind(fx.kind) != null;
      final isVeil =
          fx.kind == ShaderEffect.veil ||
          fx.kind == ShaderEffect.ink ||
          fx.kind == ShaderEffect.kashi ||
          fx.kind == ShaderEffect.curtain;
      final isPicture =
          isCustom ||
          fx.kind == ShaderEffect.portal ||
          isOrb ||
          isAurora ||
          isOrnate ||
          isPortrait ||
          isVeil;
      if (pos == null || (!isPicture && !isGlow)) continue;
      final center = camera.worldToScreen(
        pos.x,
        pos.y,
        size,
        zIndex: fx.zIndex,
      );
      items.add(
        _DrawItem(
          fx.zIndex,
          order++,
          (canvas) {
          // An effect wholly off the screen (a cloud drifting out, a panel
          // being faded) costs a full fragment pass for nothing: skip it.
          if (!shaderEffectOnScreen(
            Rect.fromCenter(
              center: center,
              width: fx.width * camera.zoom,
              height: fx.height * camera.zoom,
            ),
            size,
          )) {
            return;
          }
          final effectShader = isCustom
              ? EffectShader.forAsset(fx.shaderAsset!)
              : (isShine
                    ? EffectShader.shine
                    : isGlow
                    ? EffectShader.glow
                    : isOrb
                    ? EffectShader.orb
                    : isAurora
                    ? EffectShader.aurora
                    : isOrnate
                    ? EffectShader.ornate
                    : isPortrait
                    ? EffectShader.forKind(fx.kind)!
                    : isVeil
                    ? (fx.kind == ShaderEffect.ink
                          ? EffectShader.ink
                          : fx.kind == ShaderEffect.kashi
                          ? EffectShader.kashi
                          : fx.kind == ShaderEffect.curtain
                          ? EffectShader.curtain
                          : EffectShader.veil)
                    : EffectShader.portal);
          final shader = effectShaders.shaderFor(entity, effectShader);
          if (shader == null) return;
          ui.Image? img(int i) =>
              i < fx.images.length && atlasRegistry.has(fx.images[i])
              ? atlasRegistry.resolve(fx.images[i]).image
              : null;
          final first = img(0), second = img(1);
          final rect = Rect.fromCenter(
            center: center,
            width: fx.width * camera.zoom,
            height: fx.height * camera.zoom,
          );
          shader
            ..setFloat(0, rect.left)
            ..setFloat(1, rect.top)
            ..setFloat(2, rect.width)
            ..setFloat(3, rect.height)
            ..setFloat(4, shaderClock.elapsedMicroseconds / 1e6 * fx.speed)
            // How many pictures, how soft, and what share of the image's
            // width the picture's aspect crops to (it keeps its shape).
            ..setFloat(5, first == null ? 0 : (second == null ? 1 : 2))
            ..setFloat(6, isShine ? fx.period : fx.blur)
            ..setFloat(
              7,
              first == null
                  ? 1
                  : (fx.width / fx.height) * first.height / first.width,
            );
          var k = 8;
          if (isGlow) {
            final col = Color(fx.coreArgb);
            shader
              ..setFloat(k++, col.r)
              ..setFloat(k++, col.g)
              ..setFloat(k++, col.b)
              ..setFloat(k++, fx.intensity);
          } else {
            for (final argb in [fx.rimArgb, fx.armArgb, fx.coreArgb]) {
              final col = Color(argb);
              shader
                ..setFloat(k++, col.r)
                ..setFloat(k++, col.g)
                ..setFloat(k++, col.b)
                ..setFloat(k++, col.a);
            }
            if (isCustom || isPortrait || isVeil) {
              for (var n = 0; n < 4; n++) {
                shader.setFloat(k++, n < fx.params.length ? fx.params[n] : 0);
              }
            } else if (isOrnate) {
              shader
                ..setFloat(k++, fx.border * camera.zoom)
                ..setFloat(k++, fx.detail * camera.zoom)
                ..setFloat(k++, fx.rimGlow * camera.zoom)
                ..setFloat(k++, fx.intensity)
                ..setFloat(k++, fx.saturation);
            } else if (!isOrb && !isShine && !isAurora) {
              shader
                ..setFloat(k++, fx.detail)
                ..setFloat(k++, fx.rimGlow)
                ..setFloat(k++, fx.saturation)
                ..setFloat(k++, fx.border);
            }
          }
          if (!isCustom && !isAurora && !isOrnate && !isPortrait && !isVeil) {
            shader
              ..setImageSampler(0, first ?? blankShaderImage())
              ..setImageSampler(1, second ?? first ?? blankShaderImage());
          }
          if (fx.rotation != 0) {
            canvas.save();
            canvas.translate(center.dx, center.dy);
            canvas.rotate(fx.rotation);
            canvas.translate(-center.dx, -center.dy);
          }
          canvas.drawRect(
            rect,
            Paint()
              ..shader = shader
              ..blendMode = isGlow ? BlendMode.plus : BlendMode.srcOver,
          );
          if (fx.rotation != 0) canvas.restore();
        },
          sortY: pos.y,
          entityId: entity,
        ),
      );
    }
    effectShaders.prune(effects);
    return order;
  }

  /// Collects one `_DrawItem` per `NineSliceSprite` — always screen
  /// space, same reasoning as `HudBar`. Draws 9 `drawImageRect` calls
  /// (corners at native size, edges/center stretched) rather than
  /// `Canvas.drawImageNine`, since that method always nine-slices the
  /// *whole* source image with no sub-rect parameter — useless against
  /// a shared atlas where the region is one packed rect within a much
  /// bigger image. A destination cell that would come out zero or
  /// negative size (e.g. `width`/`height` smaller than the insets sum
  /// to) is skipped rather than handed to `drawImageRect`.
  int _collectNineSliceItems(
    List<_DrawItem> items,
    int order,
    ComponentStore<Position> positions,
  ) {
    final sprites = world.componentsOf<NineSliceSprite>();
    if (sprites.length == 0) return order;
    Map<int, List<({NineSliceSprite nine, double x, double y})>>? byZ;
    for (var i = 0; i < sprites.length; i++) {
      final entity = sprites.entityAt(i);
      final nine = sprites.denseAt(i);
      final pos = positions.get(entity);
      if (pos == null || !atlasRegistry.has(nine.atlasId)) continue;
      ((byZ ??= {})[nine.zIndex] ??= []).add((nine: nine, x: pos.x, y: pos.y));
    }
    if (byZ == null) return order;
    for (final entry in byZ.entries) {
      final list = entry.value;
      if (ySort && list.length > 1) {
        list.sort((a, b) => a.y.compareTo(b.y));
      }
      final listSortY = list.isEmpty ? 0.0 : list.last.y;
      items.add(
        _DrawItem(
          entry.key,
          order++,
          (canvas) {
          // Batch all 9 sub-rects sharing an atlas image into one drawVertices call.
          Map<ui.Image, _MirrorBatch>? batches;
          ui.Image? currentImg;
          _MirrorBatch? currentBatch;
          for (var i = 0; i < list.length; i++) {
            final rec = list[i];
            final nine = rec.nine;
            final atlas = atlasRegistry.resolve(nine.atlasId);
            final img = atlas.image;
            final src = atlas.regionFor(nine.region);
            final _MirrorBatch batch;
            if (identical(img, currentImg)) {
              batch = currentBatch!;
            } else {
              batch = (batches ??= {})[img] ??=
                  (mirrorBatchPool?.acquire() ?? _MirrorBatch());
              currentImg = img;
              currentBatch = batch;
            }
            final il = nine.insetLeft, it = nine.insetTop;
            final ir = nine.insetRight, ib = nine.insetBottom;
            final sx0 = src.left, sx1 = sx0 + il, sx2 = src.right - ir, sx3 = src.right;
            final sy0 = src.top, sy1 = sy0 + it, sy2 = src.bottom - ib, sy3 = src.bottom;
            final dx0 = rec.x, dx1 = dx0 + il, dx2 = dx0 + nine.width - ir, dx3 = dx0 + nine.width;
            final dy0 = rec.y, dy1 = dy0 + it, dy2 = dy0 + nine.height - ib, dy3 = dy0 + nine.height;
            void quad(double sl, double st, double sr, double sb, double dl, double dt, double dr, double db) {
              final dw = dr - dl, dh = db - dt;
              final sw = sr - sl, sh = sb - st;
              if (dw <= 0 || dh <= 0 || sw <= 0 || sh <= 0) return;
              batch.add(
                Rect.fromLTRB(sl, st, sr, sb),
                rotation: 0,
                scale: dw / sw,
                scaleY: dh / sh,
                flipX: false,
                flipY: false,
                translateX: dl + dw * 0.5,
                translateY: dt + dh * 0.5,
              );
            }
            quad(sx0, sy0, sx1, sy1, dx0, dy0, dx1, dy1);
            quad(sx1, sy0, sx2, sy1, dx1, dy0, dx2, dy1);
            quad(sx2, sy0, sx3, sy1, dx2, dy0, dx3, dy1);
            quad(sx0, sy1, sx1, sy2, dx0, dy1, dx1, dy2);
            quad(sx1, sy1, sx2, sy2, dx1, dy1, dx2, dy2);
            quad(sx2, sy1, sx3, sy2, dx2, dy1, dx3, dy2);
            quad(sx0, sy2, sx1, sy3, dx0, dy2, dx1, dy3);
            quad(sx1, sy2, sx2, sy3, dx1, dy2, dx2, dy3);
            quad(sx2, sy2, sx3, sy3, dx2, dy2, dx3, dy3);
          }
          if (batches != null) {
            for (final b in batches.entries) {
              b.value.draw(canvas, b.key);
            }
          }
        },
          sortY: listSortY,
        ),
      );
    }
    return order;
  }
}

/// One item in the z-sorted draw list `_EnginePainter.paint` builds —
/// see its doc comment and `Sprite.zIndex` for the full ordering rule.
/// [order] is a tie-breaker for items sharing the same [zIndex],
/// assigned in the engine's original fixed draw order (parallax, tiles,
/// sprites, particles) so the common case (everything at the default
/// zIndex 0) renders identically to before z-index existed.
class _DrawItem {
  final int zIndex;
  final int order;
  final double sortY;
  final int? entityId;
  final ui.Image? mergeImage;
  final _SpriteBatch? mergeBatch;
  final void Function(Canvas canvas) paint;
  _DrawItem(
    this.zIndex,
    this.order,
    this.paint, {
    this.sortY = 0.0,
    this.entityId,
    this.mergeImage,
    this.mergeBatch,
  });
}

/// Builds a screen-space [Path] for [shape] centered at [screenPos] scaled by
/// [zoom]. Prefers [ClipShape.polygon] when it has at least 3 vertices;
/// otherwise builds a circle or rectangle.
Path clipShapeToPath(ClipShape shape, Offset screenPos, double zoom) {
  final path = Path();
  final poly = shape.polygon;
  if (poly != null && poly.length >= 3) {
    path.moveTo(screenPos.dx + poly[0].$1 * zoom, screenPos.dy + poly[0].$2 * zoom);
    for (var i = 1; i < poly.length; i++) {
      path.lineTo(
        screenPos.dx + poly[i].$1 * zoom,
        screenPos.dy + poly[i].$2 * zoom,
      );
    }
    path.close();
    return path;
  }
  if (shape.isCircle) {
    path.addOval(Rect.fromCircle(center: screenPos, radius: shape.radius * zoom));
  } else {
    path.addRect(
      Rect.fromCenter(
        center: screenPos,
        width: shape.width * zoom,
        height: shape.height * zoom,
      ),
    );
  }
  return path;
}

/// One light's precomputed render data for `_EnginePainter._drawLighting`
/// — [clipPath] is computed once (raycasting, if the light casts
/// shadows, included) and reused for both the brightness-reveal and
/// color-tint passes.
/// One `TileMap` entity's cached, buffered visible-tile range — see
/// `EngineView.cullBufferPx`'s doc comment. [bufferedWorldRect] is the
/// padded world-space rect this range was computed against; a later
/// frame reuses [minCol]/[maxCol]/[minRow]/[maxRow] outright as long as
/// its own real (unbuffered) visible rect still fits entirely inside
/// [bufferedWorldRect] at the same [zoom] and map [origin] — recomputes
/// (a fresh, re-buffered rect) the moment any of those stop holding.
class _TileCullCache {
  final Rect bufferedWorldRect;
  final double zoom;
  final double originX;
  final double originY;
  final int minCol;
  final int maxCol;
  final int minRow;
  final int maxRow;

  _TileCullCache(
    this.bufferedWorldRect,
    this.zoom,
    this.originX,
    this.originY,
    this.minCol,
    this.maxCol,
    this.minRow,
    this.maxRow,
  );
}

class _ParallaxTileCache {
  static const _maxEntries = 32;
  final Map<String, _ParallaxTileEntry> _entries = {};

  ui.Image? imageFor(
    String atlasId,
    String region,
    ui.Image source,
    Rect srcRect,
  ) {
    // Full-image regions can be wrapped directly with zero copy.
    if (srcRect.left == 0 &&
        srcRect.top == 0 &&
        srcRect.width == source.width.toDouble() &&
        srcRect.height == source.height.toDouble()) {
      return source;
    }
    final key = '$atlasId|$region';
    final existing = _entries[key];
    if (existing != null &&
        identical(existing.source, source) &&
        existing.srcRect == srcRect) {
      return existing.image;
    }
    final w = srcRect.width.round();
    final h = srcRect.height.round();
    if (w <= 0 || h <= 0 || w > 4096 || h > 4096) return null;
    if (existing != null) {
      existing.image.dispose();
      _entries.remove(key);
    } else if (_entries.length >= _maxEntries) {
      final oldestKey = _entries.keys.first;
      _entries.remove(oldestKey)?.image.dispose();
    }
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawImageRect(
      source,
      srcRect,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint(),
    );
    final picture = recorder.endRecording();
    final cropped = picture.toImageSync(w, h);
    picture.dispose();
    _entries[key] = _ParallaxTileEntry(source, srcRect, cropped);
    return cropped;
  }

  void dispose() {
    for (final entry in _entries.values) {
      entry.image.dispose();
    }
    _entries.clear();
  }
}

class _ParallaxTileEntry {
  _ParallaxTileEntry(this.source, this.srcRect, this.image);
  final ui.Image source;
  final Rect srcRect;
  final ui.Image image;
}

class _StaticTileMapChunkCache {
  static const _maxBytes = 32 * 1024 * 1024;
  static const _maxDimension = 4096;

  final Map<EntityId, _StaticTileMapState> _maps = {};
  int _bytes = 0;
  int _clock = 0;

  bool canCache(double pixelWidth, double pixelHeight) {
    if (!pixelWidth.isFinite || !pixelHeight.isFinite) return false;
    if (pixelWidth <= 0 || pixelHeight <= 0) return false;
    final rasterWidth = pixelWidth.ceil();
    final rasterHeight = pixelHeight.ceil();
    if (rasterWidth > _maxDimension || rasterHeight > _maxDimension) {
      return false;
    }
    return rasterWidth * rasterHeight * 4 <= _maxBytes;
  }

  ui.Image? imageFor({
    required EntityId entity,
    required TileMap map,
    required int revision,
    required int chunkSizeCells,
    required ui.Image? atlasImage,
    required double rasterScale,
    required int chunkCol,
    required int chunkRow,
    required int layer,
    required int pixelWidth,
    required int pixelHeight,
    required ui.Image? Function() build,
  }) {
    var state = _maps[entity];
    if (state == null ||
        !identical(state.map, map) ||
        state.revision != revision ||
        state.chunkSizeCells != chunkSizeCells ||
        !identical(state.atlasImage, atlasImage) ||
        state.rasterScale != rasterScale) {
      _removeMap(entity);
      state = _StaticTileMapState(
        map,
        revision,
        chunkSizeCells,
        atlasImage,
        rasterScale,
      );
      _maps[entity] = state;
    }

    final columns = (map.cols + chunkSizeCells - 1) ~/ chunkSizeCells;
    final key = (chunkRow * columns + chunkCol) * 3 + layer;
    final cached = state.chunks[key];
    if (cached != null) {
      cached.lastUsed = ++_clock;
      return cached.image;
    }

    final image = build();
    if (image == null) return null;
    final bytes = image.width * image.height * 4;
    while (_bytes + bytes > _maxBytes) {
      if (!_evictLeastRecentlyUsed()) {
        image.dispose();
        return null;
      }
    }
    state.chunks[key] = _CachedStaticTileChunk(image, bytes, ++_clock);
    _bytes += bytes;
    return image;
  }

  void retainOnly(Set<EntityId> entities) {
    for (final entity in _maps.keys.toList()) {
      if (!entities.contains(entity)) _removeMap(entity);
    }
  }

  bool _evictLeastRecentlyUsed() {
    EntityId? oldestEntity;
    int? oldestKey;
    _CachedStaticTileChunk? oldest;
    for (final entry in _maps.entries) {
      for (final chunk in entry.value.chunks.entries) {
        final value = chunk.value;
        if (oldest == null || value.lastUsed < oldest.lastUsed) {
          oldestEntity = entry.key;
          oldestKey = chunk.key;
          oldest = value;
        }
      }
    }
    if (oldest == null) return false;
    _maps[oldestEntity]!.chunks.remove(oldestKey);
    _bytes -= oldest.byteLength;
    oldest.image.dispose();
    return true;
  }

  void _removeMap(EntityId entity) {
    final state = _maps.remove(entity);
    if (state == null) return;
    for (final chunk in state.chunks.values) {
      _bytes -= chunk.byteLength;
      chunk.image.dispose();
    }
  }

  void dispose() {
    for (final entity in _maps.keys.toList()) {
      _removeMap(entity);
    }
  }
}

class _StaticTileMapState {
  _StaticTileMapState(
    this.map,
    this.revision,
    this.chunkSizeCells,
    this.atlasImage,
    this.rasterScale,
  );

  final TileMap map;
  final int revision;
  final int chunkSizeCells;
  final ui.Image? atlasImage;
  final double rasterScale;
  final Map<int, _CachedStaticTileChunk> chunks = {};
}

class _CachedStaticTileChunk {
  _CachedStaticTileChunk(this.image, this.byteLength, this.lastUsed);

  final ui.Image image;
  final int byteLength;
  int lastUsed;
}

class _RenderFrameState {
  Map<EntityId, Position> previousPositions = const {};
  double interpolationAlpha = 1;
  double frameDtSeconds = 0;
  double cameraVelocityX = 0;
  double cameraVelocityY = 0;
}

class _FrameRepaintSignal extends ChangeNotifier {
  void markNeedsPaint() => notifyListeners();
}

class _LightRenderInfo {
  final Light2D light;
  final Offset screenPos;
  final double screenRadius;
  final Path? clipPath;
  final Position worldPos;

  /// Whether this light's shadow is drawn by the GPU shader this frame
  /// (forced or chosen automatically) and needs no CPU raycast.
  final bool useGpu;

  /// Cached screen-space solid-tile boundary segments for this frame so
  /// `_gpuLightSegmentsFor` is computed at most once per light per frame.
  List<Offset>? gpuSegments;
  _LightRenderInfo(
    this.light,
    this.screenPos,
    this.screenRadius,
    this.clipPath,
    this.worldPos, {
    this.useGpu = false,
    this.gpuSegments,
  });
}

/// One `Collider(blocksLight: true)` entity's world-space position/
/// radius, snapshotted once per light per frame by
/// `_collectLightBlockingColliders` — see that method's doc comment
/// for why collecting these once per *light* instead of once per *ray*
/// is what actually matters here.
class _LightBlocker {
  final double x;
  final double y;
  final double radius;
  _LightBlocker(this.x, this.y, this.radius);
}

/// One solid `TileMap` cell candidate for `_gpuLightSegmentsFor`'s
/// nearest-first boundary-edge walk.
class _GpuSolidCell {
  final int col;
  final int row;
  final double distSq;
  _GpuSolidCell(this.col, this.row, this.distSq);
}

/// One `ClipShape`'s precomputed screen position, alongside the shape
/// itself — computed once in `paint()` and reused by `_clipShapePath`.
class _ClipShapeInfo {
  final ClipShape shape;
  final Offset screenPos;
  _ClipShapeInfo(this.shape, this.screenPos);
}

/// One `Canvas.drawRawAtlas` call's worth of sprites sharing a source
/// image — see `_EnginePainter._collectSpriteItems`.
///
/// Typed buffers instead of a list of `RSTransform`/`Rect`/`Color` objects:
/// a sprite-heavy frame otherwise allocates three objects per sprite, every
/// frame, only to have the engine copy them into these same arrays.
class _SpriteBatch {
  var _count = 0;
  var _hasColors = false;
  var _transforms = Float32List(64 * 4);
  var _rects = Float32List(64 * 4);
  Int32List? _colors;

  /// Appends one sprite. The transform is `RSTransform.fromComponents` with
  /// the anchor at the source rect's centre, written straight into the buffer.
  void add(
    Rect src, {
    required double rotation,
    required double scale,
    required double translateX,
    required double translateY,
    int? colorArgb,
    double? cosR,
    double? sinR,
  }) {
    if ((_count + 1) * 4 > _transforms.length) {
      _transforms = _grow(_transforms);
      _rects = _grow(_rects);
    }
    final c = rotation == 0 ? scale : (cosR ?? cos(rotation)) * scale;
    final s = rotation == 0 ? 0.0 : (sinR ?? sin(rotation)) * scale;
    final anchorX = src.width / 2;
    final anchorY = src.height / 2;
    final o = _count * 4;
    _transforms[o] = c;
    _transforms[o + 1] = s;
    _transforms[o + 2] = translateX + -c * anchorX + s * anchorY;
    _transforms[o + 3] = translateY + -s * anchorX - c * anchorY;
    _rects[o] = src.left;
    _rects[o + 1] = src.top;
    _rects[o + 2] = src.right;
    _rects[o + 3] = src.bottom;
    if (colorArgb != null) {
      _hasColors = true;
      var colors = _colors ??= Int32List(_transforms.length ~/ 4);
      if (colors.length * 4 < _transforms.length) {
        colors = _colors = Int32List(_transforms.length ~/ 4)
          ..setRange(0, colors.length, colors);
      }
      colors[_count] = colorArgb;
    }
    _count++;
  }

  void appendFrom(_SpriteBatch other) {
    final otherCount = other._count;
    if (otherCount == 0) return;
    final newCount = _count + otherCount;
    final needed = newCount * 4;
    if (needed > _transforms.length) {
      var cap = _transforms.length;
      while (cap < needed) {
        cap *= 2;
      }
      _transforms = Float32List(cap)..setRange(0, _count * 4, _transforms);
      _rects = Float32List(cap)..setRange(0, _count * 4, _rects);
    }
    _transforms.setRange(_count * 4, needed, other._transforms);
    _rects.setRange(_count * 4, needed, other._rects);
    _count = newCount;
  }

  static Float32List _grow(Float32List old) =>
      Float32List(old.length * 2)..setRange(0, old.length, old);

  void reset() {
    _count = 0;
    _hasColors = false;
  }

  Float32List get transforms =>
      Float32List.sublistView(_transforms, 0, _count * 4);
  Float32List get rects => Float32List.sublistView(_rects, 0, _count * 4);
  Int32List? get colors => (!_hasColors || _colors == null)
      ? null
      : Int32List.sublistView(_colors!, 0, _count);
}

/// Frame-scoped pool of [_SpriteBatch] buffers owned by `_EngineViewState`.
/// Eliminates per-frame `Float32List`/`Int32List` reallocation and repeated
/// doubling copies on sprite- and particle-heavy scenes.
class _ZSpriteBatchGroup {
  Map<ui.Image, _SpriteBatch>? batchesByImage;
  Map<ui.Image, _SpriteBatch>? tintedByImage;
  Map<ui.Image, _MirrorBatch>? mirroredByImage;
  List<int>? fallbackIndices;
  ui.Image? lastUntintedImage;
  _SpriteBatch? lastUntintedBatch;
  ui.Image? lastTintedImage;
  _SpriteBatch? lastTintedBatch;
}

class _SpriteBatchPool {
  final List<_SpriteBatch> _pool = [];
  int _used = 0;

  void reset() {
    _used = 0;
  }

  _SpriteBatch acquire() {
    if (_used < _pool.length) {
      final batch = _pool[_used++];
      batch.reset();
      return batch;
    }
    final batch = _SpriteBatch();
    _pool.add(batch);
    _used++;
    return batch;
  }
}

// Mirrors follow the same frame lifetime as ordinary sprite batches.
/// Pooled flat-buffer storage for visible [Shape] instances in one `zIndex`
/// band — avoids allocating a Dart record and two `Offset` objects per shape
/// every frame.
class _ShapeBucket {
  final List<Shape> shapes = [];
  Float32List centers = Float32List(128);
  Float32List zooms = Float32List(64);
  Float32List sortYs = Float32List(64);
  int count = 0;

  List<ui.Vertices>? cachedChunks;
  int cachedCount = -1;
  int cachedHash = 0;

  void reset() {
    shapes.clear();
    count = 0;
  }

  void disposeCache() {
    final chunks = cachedChunks;
    if (chunks != null) {
      for (var i = 0; i < chunks.length; i++) {
        chunks[i].dispose();
      }
      cachedChunks = null;
    }
    cachedCount = -1;
    cachedHash = 0;
  }

  int computeFingerprint() {
    var h = 0x811c9dc5;
    final n = count;
    final cBits = centers.buffer.asUint32List(0, n * 2);
    final zBits = zooms.buffer.asUint32List(0, n);
    final sList = shapes;
    h = _mix(h, n);
    for (var i = 0; i < n; i++) {
      final s = sList[i];
      h = _mix(h, s.kind.index);
      h = _mix(h, s.colorArgb);
      h = _mix(h, (s.alpha * 1024.0).round());
      h = _mix(h, cBits[i * 2]);
      h = _mix(h, cBits[i * 2 + 1]);
      h = _mix(h, zBits[i]);
      h = _mix(h, (s.width * 64.0).round());
      h = _mix(h, (s.height * 64.0).round());
      final rot = s.rotation;
      if (rot != 0) h = _mix(h, (rot * 1024.0).round());
      final stroke = s.strokeWidth;
      if (stroke != 0) h = _mix(h, (stroke * 64.0).round());
      if (s.isDashed) {
        h = _mix(h, (s.dashLength * 64.0).round());
        h = _mix(h, (s.gapLength * 64.0).round());
      }
    }
    return h;
  }

  @pragma('vm:prefer-inline')
  static int _mix(int hash, int value) {
    hash ^= value;
    return (hash * 0x01000193) & 0x3fffffff;
  }

  @pragma('vm:prefer-inline')
  void add(Shape shape, double cx, double cy, double zoom, double sortY) {
    final i = count;
    if (i == zooms.length) {
      final nextCap = zooms.length * 2;
      centers = Float32List(nextCap * 2)..setRange(0, i * 2, centers);
      zooms = Float32List(nextCap)..setRange(0, i, zooms);
      sortYs = Float32List(nextCap)..setRange(0, i, sortYs);
    }
    shapes.add(shape);
    centers[i * 2] = cx;
    centers[i * 2 + 1] = cy;
    zooms[i] = zoom;
    sortYs[i] = sortY;
    count = i + 1;
  }

  void sortByY() {
    final n = count;
    if (n <= 1) return;
    final indices = List<int>.generate(n, (i) => i);
    final ys = sortYs;
    indices.sort((a, b) => ys[a].compareTo(ys[b]));
    final nextShapes = List<Shape>.generate(n, (i) => shapes[indices[i]]);
    final nextCenters = Float32List(centers.length);
    final nextZooms = Float32List(zooms.length);
    final nextYs = Float32List(sortYs.length);
    for (var i = 0; i < n; i++) {
      final src = indices[i];
      nextCenters[i * 2] = centers[src * 2];
      nextCenters[i * 2 + 1] = centers[src * 2 + 1];
      nextZooms[i] = zooms[src];
      nextYs[i] = ys[src];
    }
    shapes
      ..clear()
      ..addAll(nextShapes);
    centers = nextCenters;
    zooms = nextZooms;
    sortYs = nextYs;
  }
}

/// Batches small solid/ring vector shapes into indexed `Canvas.drawVertices`
/// calls (preserving exact painter's-algorithm order) instead of issuing
/// thousands of individual `drawCircle`/`drawPath`/`drawRRect` calls.
class _ShapeBatch {
  static final _ShapeBatch shared = _ShapeBatch();
  static const int _circleSegments = 12;
  static const int _maxVertsPerChunk = 65532;
  static const List<double> _cos = [
    1.0,
    0.8660254037844386,
    0.5,
    0.0,
    -0.5,
    -0.8660254037844386,
    -1.0,
    -0.8660254037844386,
    -0.5,
    0.0,
    0.5,
    0.8660254037844386,
  ];
  static const List<double> _sin = [
    0.0,
    0.5,
    0.8660254037844386,
    1.0,
    0.8660254037844386,
    0.5,
    0.0,
    -0.5,
    -0.8660254037844386,
    -1.0,
    -0.8660254037844386,
    -0.5,
  ];

  // Unified indexed geometry buffer so mixed quads/circles/rings/outlines
  // preserve exact painter's order in a single drawVertices call per 60k verts.
  Float32List _pos = Float32List(2048);
  Int32List _col = Int32List(1024);
  Uint16List _idx = Uint16List(3072);
  int _vertCount = 0;
  int _idxCount = 0;

  // Flush target used only when a single batch exceeds Uint16 index capacity.
  Canvas? _activeCanvas;
  Paint? _activePaint;
  List<ui.Vertices>? _captureChunks;

  bool get hasVertices => _idxCount > 0;

  void reset() {
    _vertCount = 0;
    _idxCount = 0;
  }

  /// Optional flush sink for huge mixed scenes (>65k vertices per z-layer) so
  /// chunk flushes happen automatically while preserving exact painter's order.
  void attachSink(
    Canvas canvas,
    Paint paint, {
    List<ui.Vertices>? captureInto,
  }) {
    _activeCanvas = canvas;
    _activePaint = paint;
    _captureChunks = captureInto;
  }

  void disableCapture() {
    _captureChunks = null;
  }

  void detachSink() {
    _activeCanvas = null;
    _activePaint = null;
    _captureChunks = null;
  }

  @pragma('vm:prefer-inline')
  void _ensure(int extraVerts, int extraIndices) {
    if (_vertCount + extraVerts > _maxVertsPerChunk && _activeCanvas != null) {
      flush(_activeCanvas!, _activePaint!);
    }
    final neededVerts = _vertCount + extraVerts;
    if (neededVerts > _col.length) {
      var cap = _col.length;
      while (cap < neededVerts) {
        cap *= 2;
      }
      _pos = Float32List(cap * 2)..setRange(0, _vertCount * 2, _pos);
      _col = Int32List(cap)..setRange(0, _vertCount, _col);
    }
    final neededIdx = _idxCount + extraIndices;
    if (neededIdx > _idx.length) {
      var cap = _idx.length;
      while (cap < neededIdx) {
        cap *= 2;
      }
      _idx = Uint16List(cap)..setRange(0, _idxCount, _idx);
    }
  }

  @pragma('vm:prefer-inline')
  int _vert(double x, double y, int color) {
    final v = _vertCount++;
    _pos[v * 2] = x;
    _pos[v * 2 + 1] = y;
    _col[v] = color;
    return v;
  }

  @pragma('vm:prefer-inline')
  void _quad(
    double x0,
    double y0,
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
    int color,
  ) {
    final base = _vertCount;
    final p = base * 2;
    _pos[p] = x0;
    _pos[p + 1] = y0;
    _pos[p + 2] = x1;
    _pos[p + 3] = y1;
    _pos[p + 4] = x2;
    _pos[p + 5] = y2;
    _pos[p + 6] = x3;
    _pos[p + 7] = y3;
    _col[base] = color;
    _col[base + 1] = color;
    _col[base + 2] = color;
    _col[base + 3] = color;
    _vertCount = base + 4;
    final o = _idxCount;
    _idx[o] = base;
    _idx[o + 1] = base + 1;
    _idx[o + 2] = base + 2;
    _idx[o + 3] = base;
    _idx[o + 4] = base + 2;
    _idx[o + 5] = base + 3;
    _idxCount = o + 6;
  }

  void addQuad(
    double cx,
    double cy,
    double hw,
    double hh,
    double rot,
    int color,
  ) {
    _ensure(4, 6);
    final c = rot == 0 ? 1.0 : cos(rot);
    final s = rot == 0 ? 0.0 : sin(rot);
    final x0 = cx - hw * c + hh * s, y0 = cy - hw * s - hh * c;
    final x1 = cx + hw * c + hh * s, y1 = cy + hw * s - hh * c;
    final x2 = cx + hw * c - hh * s, y2 = cy + hw * s + hh * c;
    final x3 = cx - hw * c - hh * s, y3 = cy - hw * s + hh * c;
    _quad(x0, y0, x1, y1, x2, y2, x3, y3, color);
  }

  void addOutlinedQuad(
    double cx,
    double cy,
    double hw,
    double hh,
    double stroke,
    double rot,
    int color,
  ) {
    final ihw = hw - stroke;
    final ihh = hh - stroke;
    if (ihw <= 0 || ihh <= 0) {
      addQuad(cx, cy, hw, hh, rot, color);
      return;
    }
    // 8 indexed verts + 24 indices instead of 24 unindexed verts (-67%).
    _ensure(8, 24);
    final c = rot == 0 ? 1.0 : cos(rot);
    final s = rot == 0 ? 0.0 : sin(rot);
    final b = _vertCount;
    _vert(cx - hw * c + hh * s, cy - hw * s - hh * c, color);
    _vert(cx + hw * c + hh * s, cy + hw * s - hh * c, color);
    _vert(cx + hw * c - hh * s, cy + hw * s + hh * c, color);
    _vert(cx - hw * c - hh * s, cy - hw * s + hh * c, color);
    _vert(cx - ihw * c + ihh * s, cy - ihw * s - ihh * c, color);
    _vert(cx + ihw * c + ihh * s, cy + ihw * s - ihh * c, color);
    _vert(cx + ihw * c - ihh * s, cy + ihw * s + ihh * c, color);
    _vert(cx - ihw * c - ihh * s, cy - ihw * s + ihh * c, color);
    var o = _idxCount;
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) & 3;
      _idx[o++] = b + i;
      _idx[o++] = b + j;
      _idx[o++] = b + 4 + j;
      _idx[o++] = b + i;
      _idx[o++] = b + 4 + j;
      _idx[o++] = b + 4 + i;
    }
    _idxCount = o;
  }

  void addOutlinedDiamond(
    double cx,
    double cy,
    double hw,
    double hh,
    double stroke,
    double rot,
    int color,
  ) {
    final ihw = hw - stroke;
    final ihh = hh - stroke;
    if (ihw <= 0 || ihh <= 0) {
      addDiamond(cx, cy, hw, hh, rot, color);
      return;
    }
    // 8 indexed verts + 24 indices instead of 24 unindexed verts (-67%).
    _ensure(8, 24);
    final c = rot == 0 ? 1.0 : cos(rot);
    final s = rot == 0 ? 0.0 : sin(rot);
    final b = _vertCount;
    _vert(cx + hh * s, cy - hh * c, color);
    _vert(cx + hw * c, cy + hw * s, color);
    _vert(cx - hh * s, cy + hh * c, color);
    _vert(cx - hw * c, cy - hw * s, color);
    _vert(cx + ihh * s, cy - ihh * c, color);
    _vert(cx + ihw * c, cy + ihw * s, color);
    _vert(cx - ihh * s, cy + ihh * c, color);
    _vert(cx - ihw * c, cy - ihw * s, color);
    var o = _idxCount;
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) & 3;
      _idx[o++] = b + i;
      _idx[o++] = b + j;
      _idx[o++] = b + 4 + j;
      _idx[o++] = b + i;
      _idx[o++] = b + 4 + j;
      _idx[o++] = b + 4 + i;
    }
    _idxCount = o;
  }

  void addDiamond(
    double cx,
    double cy,
    double hw,
    double hh,
    double rot,
    int color,
  ) {
    _ensure(4, 6);
    final c = rot == 0 ? 1.0 : cos(rot);
    final s = rot == 0 ? 0.0 : sin(rot);
    final x0 = cx + hh * s, y0 = cy - hh * c;
    final x1 = cx + hw * c, y1 = cy + hw * s;
    final x2 = cx - hh * s, y2 = cy + hh * c;
    final x3 = cx - hw * c, y3 = cy - hw * s;
    _quad(x0, y0, x1, y1, x2, y2, x3, y3, color);
  }

  void addCircle(double cx, double cy, double r, int color) {
    // Sub-7px circles are visually identical at 6 segments; sub-11px at 8.
    // Indexed fan: 7/9/13 verts vs 36 unindexed (-64% to -81%).
    final int segs;
    if (r <= 4.5) {
      segs = 6;
    } else if (r <= 6.5) {
      segs = 8;
    } else {
      segs = _circleSegments;
    }
    _ensure(segs + 1, segs * 3);
    final center = _vert(cx, cy, color);
    final ringStart = center + 1;
    if (segs == 8) {
      const d = 0.7071067811865476;
      _vert(cx + r, cy, color);
      _vert(cx + d * r, cy + d * r, color);
      _vert(cx, cy + r, color);
      _vert(cx - d * r, cy + d * r, color);
      _vert(cx - r, cy, color);
      _vert(cx - d * r, cy - d * r, color);
      _vert(cx, cy - r, color);
      _vert(cx + d * r, cy - d * r, color);
    } else {
      final step = segs == 6 ? 2 : 1;
      for (var i = 0; i < _circleSegments; i += step) {
        _vert(cx + _cos[i] * r, cy + _sin[i] * r, color);
      }
    }
    var o = _idxCount;
    for (var k = 0; k < segs; k++) {
      final next = (k + 1) == segs ? 0 : k + 1;
      _idx[o++] = center;
      _idx[o++] = ringStart + k;
      _idx[o++] = ringStart + next;
    }
    _idxCount = o;
  }

  void addDashedSegment(
    double x0,
    double y0,
    double x1,
    double y1,
    double stroke,
    double dash,
    double gap,
    int color,
  ) {
    final dx = x1 - x0;
    final dy = y1 - y0;
    final len = sqrt(dx * dx + dy * dy);
    if (len <= 0.001 || dash <= 0) return;
    final inv = 1.0 / len;
    final ux = dx * inv, uy = dy * inv;
    final nx = -uy * stroke * 0.5, ny = ux * stroke * 0.5;
    final step = dash + gap;
    var d = 0.0;
    while (d < len) {
      final end = (d + dash < len) ? d + dash : len;
      final ax = x0 + ux * d, ay = y0 + uy * d;
      final bx = x0 + ux * end, by = y0 + uy * end;
      _ensure(4, 6);
      _quad(
        ax + nx,
        ay + ny,
        bx + nx,
        by + ny,
        bx - nx,
        by - ny,
        ax - nx,
        ay - ny,
        color,
      );
      d += step;
    }
  }

  void addDashedCircle(
    double cx,
    double cy,
    double r,
    double stroke,
    double dash,
    double gap,
    int color,
  ) {
    final circ = 2.0 * pi * r;
    if (r <= 0 || circ <= 0 || dash <= 0) return;
    final step = dash + gap;
    var d = 0.0;
    while (d < circ) {
      final end = (d + dash < circ) ? d + dash : circ;
      final a0 = d / r;
      final a1 = end / r;
      final x0 = cx + cos(a0) * r, y0 = cy + sin(a0) * r;
      final x1 = cx + cos(a1) * r, y1 = cy + sin(a1) * r;
      final dx = x1 - x0, dy = y1 - y0;
      final l = sqrt(dx * dx + dy * dy);
      if (l > 0.001) {
        final nx = -dy / l * stroke * 0.5, ny = dx / l * stroke * 0.5;
        _ensure(4, 6);
        _quad(
          x0 + nx,
          y0 + ny,
          x1 + nx,
          y1 + ny,
          x1 - nx,
          y1 - ny,
          x0 - nx,
          y0 - ny,
          color,
        );
      }
      d += step;
    }
  }

  void addRibbon(
    List<double> pts,
    double cx,
    double cy,
    double scale,
    double stroke,
    double rot,
    int color,
  ) {
    final vertCount = pts.length ~/ 2;
    if (vertCount < 2) return;
    final c = rot == 0 ? 1.0 : cos(rot);
    final s = rot == 0 ? 0.0 : sin(rot);
    final halfW = stroke * 0.5;
    double px(int i) => cx + (pts[i * 2] * c - pts[i * 2 + 1] * s) * scale;
    double py(int i) => cy + (pts[i * 2] * s + pts[i * 2 + 1] * c) * scale;
    var x0 = px(0);
    var y0 = py(0);
    for (var i = 1; i < vertCount; i++) {
      final x1 = px(i);
      final y1 = py(i);
      final dx = x1 - x0;
      final dy = y1 - y0;
      final len = sqrt(dx * dx + dy * dy);
      if (len > 0.001) {
        final inv = halfW / len;
        final nx = -dy * inv;
        final ny = dx * inv;
        _ensure(4, 6);
        _quad(
          x0 + nx,
          y0 + ny,
          x1 + nx,
          y1 + ny,
          x1 - nx,
          y1 - ny,
          x0 - nx,
          y0 - ny,
          color,
        );
      }
      x0 = x1;
      y0 = y1;
    }
  }

  void addRing(double cx, double cy, double rOuter, double rInner, int color) {
    // Indexed ring: 12/16/24 verts vs 72 unindexed (-67% to -83%).
    final int segs;
    if (rOuter <= 4.5) {
      segs = 6;
    } else if (rOuter <= 6.5) {
      segs = 8;
    } else {
      segs = _circleSegments;
    }
    _ensure(segs * 2, segs * 6);
    final outerStart = _vertCount;
    final innerStart = outerStart + segs;
    if (segs == 8) {
      const d = 0.7071067811865476;
      _vert(cx + rOuter, cy, color);
      _vert(cx + d * rOuter, cy + d * rOuter, color);
      _vert(cx, cy + rOuter, color);
      _vert(cx - d * rOuter, cy + d * rOuter, color);
      _vert(cx - rOuter, cy, color);
      _vert(cx - d * rOuter, cy - d * rOuter, color);
      _vert(cx, cy - rOuter, color);
      _vert(cx + d * rOuter, cy - d * rOuter, color);
      _vert(cx + rInner, cy, color);
      _vert(cx + d * rInner, cy + d * rInner, color);
      _vert(cx, cy + rInner, color);
      _vert(cx - d * rInner, cy + d * rInner, color);
      _vert(cx - rInner, cy, color);
      _vert(cx - d * rInner, cy - d * rInner, color);
      _vert(cx, cy - rInner, color);
      _vert(cx + d * rInner, cy - d * rInner, color);
    } else {
      final step = segs == 6 ? 2 : 1;
      for (var i = 0; i < _circleSegments; i += step) {
        _vert(cx + _cos[i] * rOuter, cy + _sin[i] * rOuter, color);
      }
      for (var i = 0; i < _circleSegments; i += step) {
        _vert(cx + _cos[i] * rInner, cy + _sin[i] * rInner, color);
      }
    }
    var o = _idxCount;
    for (var k = 0; k < segs; k++) {
      final next = (k + 1) == segs ? 0 : k + 1;
      _idx[o++] = outerStart + k;
      _idx[o++] = outerStart + next;
      _idx[o++] = innerStart + next;
      _idx[o++] = outerStart + k;
      _idx[o++] = innerStart + next;
      _idx[o++] = innerStart + k;
    }
    _idxCount = o;
  }

  void flush(Canvas canvas, Paint paint) {
    if (_idxCount == 0) return;
    paint
      ..shader = null
      ..style = PaintingStyle.fill
      ..color = const Color(0xFFFFFFFF);
    final verts = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(_pos, 0, _vertCount * 2),
      colors: Int32List.sublistView(_col, 0, _vertCount),
      indices: Uint16List.sublistView(_idx, 0, _idxCount),
    );
    canvas.drawVertices(verts, BlendMode.srcOver, paint);
    final capture = _captureChunks;
    if (capture != null) {
      capture.add(verts);
    } else {
      verts.dispose();
    }
    _vertCount = 0;
    _idxCount = 0;
  }
}

bool _tryBatchShapeXY(
  _ShapeBatch batch,
  Shape shape,
  double centerX,
  double centerY,
  double scale,
) {
  final alpha = shape.alpha.clamp(0.0, 1.0);
  if (alpha <= 0) return true;
  final w = shape.width * scale;
  final h = shape.height * scale;
  // Keep large shapes on exact anti-aliased Canvas primitives.
  if (w > 32 || h > 32) return false;

  final base = shape.colorArgb;
  final color = alpha >= 1.0
      ? base
      : (((((base >> 24) & 0xFF) * alpha).round() << 24) |
            (base & 0x00FFFFFF));
  final stroke = shape.strokeWidth * scale;

  if (shape.isDashed) {
    final dash = shape.dashLength * scale;
    final gap = shape.gapLength * scale;
    final lineW = stroke > 0 ? stroke : 1.0;
    final hw = w * 0.5 - lineW * 0.5;
    final hh = h * 0.5 - lineW * 0.5;
    if (hw <= 0 || hh <= 0) return true;
    switch (shape.kind) {
      case ShapeKind.circle:
      case ShapeKind.ring:
        batch.addDashedCircle(centerX, centerY, hw, lineW, dash, gap, color);
        return true;
      case ShapeKind.roundedRect:
        final c = shape.rotation == 0 ? 1.0 : cos(shape.rotation);
        final s = shape.rotation == 0 ? 0.0 : sin(shape.rotation);
        final x0 = centerX - hw * c + hh * s, y0 = centerY - hw * s - hh * c;
        final x1 = centerX + hw * c + hh * s, y1 = centerY + hw * s - hh * c;
        final x2 = centerX + hw * c - hh * s, y2 = centerY + hw * s + hh * c;
        final x3 = centerX - hw * c - hh * s, y3 = centerY - hw * s + hh * c;
        batch.addDashedSegment(x0, y0, x1, y1, lineW, dash, gap, color);
        batch.addDashedSegment(x1, y1, x2, y2, lineW, dash, gap, color);
        batch.addDashedSegment(x2, y2, x3, y3, lineW, dash, gap, color);
        batch.addDashedSegment(x3, y3, x0, y0, lineW, dash, gap, color);
        return true;
      case ShapeKind.diamond:
        final c = shape.rotation == 0 ? 1.0 : cos(shape.rotation);
        final s = shape.rotation == 0 ? 0.0 : sin(shape.rotation);
        final x0 = centerX + hh * s, y0 = centerY - hh * c;
        final x1 = centerX + hw * c, y1 = centerY + hw * s;
        final x2 = centerX - hh * s, y2 = centerY + hh * c;
        final x3 = centerX - hw * c, y3 = centerY - hw * s;
        batch.addDashedSegment(x0, y0, x1, y1, lineW, dash, gap, color);
        batch.addDashedSegment(x1, y1, x2, y2, lineW, dash, gap, color);
        batch.addDashedSegment(x2, y2, x3, y3, lineW, dash, gap, color);
        batch.addDashedSegment(x3, y3, x0, y0, lineW, dash, gap, color);
        return true;
      case ShapeKind.ribbon:
      case ShapeKind.polygon:
      case ShapeKind.cubicBezier:
      case ShapeKind.texturedPolygon:
        return false;
    }
  }

  switch (shape.kind) {
    case ShapeKind.diamond:
      if (stroke > 0) {
        batch.addOutlinedDiamond(
          centerX,
          centerY,
          w * 0.5,
          h * 0.5,
          stroke,
          shape.rotation,
          color,
        );
        return true;
      }
      batch.addDiamond(
        centerX,
        centerY,
        w * 0.5,
        h * 0.5,
        shape.rotation,
        color,
      );
      return true;
    case ShapeKind.roundedRect:
      if (shape.cornerRadius * scale > 0.5 && (w > 16 || h > 16)) return false;
      if (stroke > 0) {
        batch.addOutlinedQuad(
          centerX,
          centerY,
          w * 0.5,
          h * 0.5,
          stroke,
          shape.rotation,
          color,
        );
        return true;
      }
      batch.addQuad(
        centerX,
        centerY,
        w * 0.5,
        h * 0.5,
        shape.rotation,
        color,
      );
      return true;
    case ShapeKind.circle:
      final rOuter = w * 0.5;
      if (stroke > 0) {
        final rInner = rOuter - stroke;
        if (rInner <= 0) {
          batch.addCircle(centerX, centerY, rOuter, color);
        } else {
          batch.addRing(centerX, centerY, rOuter, rInner, color);
        }
        return true;
      }
      batch.addCircle(centerX, centerY, rOuter, color);
      return true;
    case ShapeKind.ring:
      final lineW = stroke > 1.0 ? stroke : 1.0;
      final rOuter = w * 0.5;
      final rInner = rOuter - lineW;
      if (rInner <= 0) {
        batch.addCircle(centerX, centerY, rOuter, color);
      } else {
        batch.addRing(centerX, centerY, rOuter, rInner, color);
      }
      return true;
    case ShapeKind.polygon:
    case ShapeKind.cubicBezier:
    case ShapeKind.texturedPolygon:
      return false;
    case ShapeKind.ribbon:
      final pts = shape.points;
      if (pts == null || pts.length < 4) return true;
      final lineW = stroke > 1.0 ? stroke : 1.0;
      batch.addRibbon(
        pts,
        centerX,
        centerY,
        scale,
        lineW,
        shape.rotation,
        color,
      );
      return true;
  }
}

class _MirrorBatchPool {
  final List<_MirrorBatch> _pool = [];
  int _used = 0;

  void reset() => _used = 0;

  _MirrorBatch acquire() {
    if (_used == _pool.length) _pool.add(_MirrorBatch());
    final batch = _pool[_used++]..reset();
    return batch;
  }
}

/// Horizontally mirrored sprites sharing a source image, drawn with one
/// `Canvas.drawVertices` call per batch of quads with reversed texture coordinates.
class _MirrorBatch {
  /// Sprites per `drawVertices` call: indices are 16-bit.
  static const _maxPerCall = 16000;

  var _count = 0;
  var _positions = Float32List(32 * 8);
  var _texCoords = Float32List(32 * 8);
  Int32List? _colors;

  static Uint16List _indices = Uint16List(0);

  void reset() => _count = 0;

  void add(
    Rect src, {
    required double rotation,
    required double scale,
    double? scaleY,
    bool flipX = true,
    bool flipY = false,
    required double translateX,
    required double translateY,
    int? colorArgb,
  }) {
    if ((_count + 1) * 8 > _positions.length) {
      _positions = _grow(_positions);
      _texCoords = _grow(_texCoords);
    }
    final c = rotation == 0 ? 1.0 : cos(rotation);
    final s = rotation == 0 ? 0.0 : sin(rotation);
    final hw = src.width / 2 * scale;
    final hh = src.height / 2 * (scaleY ?? scale);
    final o = _count * 8;
    // Corners (clockwise from top-left) in the sprite's local frame, rotated
    // about its centre.
    const corners = [-1.0, -1.0, 1.0, -1.0, 1.0, 1.0, -1.0, 1.0];
    for (var k = 0; k < 4; k++) {
      final lx = corners[k * 2] * hw;
      final ly = corners[k * 2 + 1] * hh;
      _positions[o + k * 2] = translateX + lx * c - ly * s;
      _positions[o + k * 2 + 1] = translateY + lx * s + ly * c;
      _texCoords[o + k * 2] = flipX
          ? (corners[k * 2] < 0 ? src.right : src.left)
          : (corners[k * 2] < 0 ? src.left : src.right);
      _texCoords[o + k * 2 + 1] = flipY
          ? (corners[k * 2 + 1] < 0 ? src.bottom : src.top)
          : (corners[k * 2 + 1] < 0 ? src.top : src.bottom);
    }
    // Always carry colours: one image's batch can mix tinted and plain
    // sprites, and a plain one must modulate by white, not by 0.
    var colors = _colors ??= Int32List(_positions.length ~/ 2);
    if (colors.length * 2 < _positions.length) {
      colors = _colors = Int32List(_positions.length ~/ 2)
        ..setRange(0, colors.length, colors);
    }
    colors.fillRange(_count * 4, _count * 4 + 4, colorArgb ?? 0xFFFFFFFF);
    _count++;
  }

  static Float32List _grow(Float32List old) =>
      Float32List(old.length * 2)..setRange(0, old.length, old);

  static Uint16List _indicesFor(int sprites) {
    if (_indices.length < sprites * 6) {
      final next = Uint16List(sprites * 6);
      for (var i = 0; i < sprites; i++) {
        final v = i * 4;
        next.setRange(i * 6, i * 6 + 6, [v, v + 1, v + 2, v, v + 2, v + 3]);
      }
      _indices = next;
    }
    return _indices;
  }

  void draw(Canvas canvas, ui.Image image) {
    final shader = ui.ImageShader(
      image,
      TileMode.clamp,
      TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.none,
    );
    final paint = Paint()..shader = shader;
    for (var from = 0; from < _count; from += _maxPerCall) {
      final n = (_count - from) < _maxPerCall ? _count - from : _maxPerCall;
      final vertices = ui.Vertices.raw(
        ui.VertexMode.triangles,
        Float32List.sublistView(_positions, from * 8, (from + n) * 8),
        textureCoordinates: Float32List.sublistView(
          _texCoords,
          from * 8,
          (from + n) * 8,
        ),
        colors: _colors == null
            ? null
            : Int32List.sublistView(_colors!, from * 4, (from + n) * 4),
        indices: Uint16List.sublistView(_indicesFor(n), 0, n * 6),
      );
      canvas.drawVertices(vertices, BlendMode.modulate, paint);
      // On web the recorded picture reads these CanvasKit objects at playback,
      // after this call returns; disposing here trips an assertion every frame
      // and aborts the whole paint (a left-facing hero erased the HUD too).
      if (!kIsWeb) vertices.dispose();
    }
    if (!kIsWeb) shader.dispose();
  }
}

/// Renders [world] once, off screen, and returns it as PNG bytes of exactly
/// [width] x [height] pixels -- for share cards, store screenshots and
/// anything else that needs a picture of a scene the player is not looking
/// at.
///
/// Uses the same painter as [EngineView], so shapes, text, sprites and tiles
/// look identical. The world is only read: nothing is stepped, no system
/// runs and no component changes, so it is safe to call on a live world
/// (build a dedicated card world instead when the picture should differ from
/// the screen). [camera] defaults to a fresh `Camera()` (origin at the
/// image centre, zoom 1). Async GPU readback means this must run with real
/// Flutter bindings (in widget tests, inside `tester.runAsync`).
Future<Uint8List> captureWorldToPng(
  World world, {
  required int width,
  required int height,
  AtlasRegistry? atlasRegistry,
  Camera? camera,
  Color backgroundColor = const Color(0xFF000000),
}) async {
  final painter = _EnginePainter(
    world: world,
    atlasRegistry: atlasRegistry ?? AtlasRegistry(),
    camera: camera ?? Camera(),
    spriteRenderScale: 1.0,
    backgroundColor: backgroundColor,
    tileCullCache: {},
    combinedTextureCache: {},
    effectShaders: _EffectShaderCache(),
    textPainters: TextPainterCache(capacity: 64),
  );
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), Size(width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}
