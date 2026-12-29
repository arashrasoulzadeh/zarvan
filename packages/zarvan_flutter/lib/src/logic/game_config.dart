import 'dart:convert';

import 'package:flutter/services.dart';

/// Screen orientation lock for a game. `auto` leaves the device's default
/// (usually all orientations) in place — most 2D platformers want
/// `landscape`, most puzzle/vertical games want `portrait`.
enum GameOrientation { portrait, landscape, auto }

/// Whether to overlay touch controls (`OnScreenControls`). `auto` shows
/// them on Android/iOS and hides them elsewhere (desktop/web assume a
/// keyboard) — override with `on`/`off` for a game that wants touch
/// controls everywhere (e.g. testing them in a browser) or nowhere
/// (e.g. a game with no player-controlled movement at all).
enum OnScreenControlsMode { auto, on, off }

/// Declarative, JSON-serializable game settings — the first piece of the
/// "content is data, not code" principle: an agent (or a human) can
/// change orientation, world size, or the title by editing a file, no
/// Dart required. Loaded once at startup by `runGame`/`GameRunner`.
class GameConfig {
  final String title;
  final GameOrientation orientation;
  final double worldWidth;
  final double worldHeight;
  final Color backgroundColor;
  final bool showFpsOverlay;

  /// Log build- and raster-thread frame times (percentiles and the share of
  /// janky frames) every few seconds, in any build mode: the way to find out
  /// what shaders really cost on a device. Read them with
  /// `adb logcat -s flutter`. See `FrameTimingLogger`.
  final bool logFrameTimings;

  /// See `EngineView.showColliderDebug`'s doc comment — a stroked
  /// outline per `Collider`/solid-or-one-way-or-slope tile, on top of
  /// everything else. Off by default; a game typically only flips this
  /// on for local development (e.g. via a debug build flag), not in a
  /// shipped `game_config.json`.
  final bool showColliderDebug;

  /// See `EngineView.showPerformanceOverlay`'s doc comment — Flutter's
  /// own UI-thread/raster-thread bar graphs. Off by default, same
  /// reasoning as [showColliderDebug]: a real per-frame cost of its
  /// own, so a shipped `game_config.json` typically leaves this off and
  /// only flips it on locally while chasing a specific perf report.
  final bool showPerformanceOverlay;

  /// See `EngineView.showAutoTileBitmask`'s doc comment — the debug
  /// overlay showing each auto-tiled cell's computed bitmask. Off by
  /// default, same reasoning as [showColliderDebug]. Composes with
  /// `Scene.showAutoTileBitmask` via OR in `GameRunner` — set this
  /// globally for a level-authoring build, or leave it off here and
  /// flip it per-scene instead.
  final bool showAutoTileBitmask;

  /// `false` (default — the system status bar/navigation bar stay
  /// visible, unchanged from before this existed). `true` hides them
  /// (`SystemUiMode.immersiveSticky` on Android/iOS — a swipe from the
  /// screen edge still temporarily reveals them, rather than locking
  /// the user out of system gestures entirely) so the game draws under
  /// the whole screen instead of the OS status bar visibly overlapping
  /// the game's own UI — e.g. `showFpsOverlay`'s top-left readout or a
  /// screen-space HUD sitting right underneath the clock/battery icons
  /// on a real device. No effect on desktop/web, which don't have an
  /// overlaid system status bar to hide in the first place.
  final bool fullscreen;

  final bool pauseOnBackground;
  final OnScreenControlsMode onScreenControls;

  /// See `EngineView.ambientBrightness`'s doc comment — `1.0` (default)
  /// disables the lighting pass entirely; a lower value darkens the
  /// scene, revealed again through each `Light2D` entity.
  final double ambientBrightness;

  /// See `EngineView.spriteRenderScale` — render sprites at this fraction
  /// of their authored width and height to trade visual detail for lower
  /// raster cost. The default `1.0` preserves existing output.
  final double spriteRenderScale;

  /// Opt-in world-space size-based sprite LOD. Defaults to `false` because
  /// shrinking art can change a game's intended look. See
  /// `EngineView.autoSpriteLod`.
  final bool autoSpriteLod;

  /// Maximum projected sprite dimension in logical pixels before LOD starts.
  /// Used only when [autoSpriteLod] is enabled.
  final double spriteLodMaxDimensionPx;

  /// See `EngineView.maxFps`'s doc comment — `null` (default) runs at
  /// however fast the platform's raw display callback fires; set `60`
  /// for a stable, platform-independent rate instead of whatever a
  /// given device's actual refresh rate happens to be.
  final int? maxFps;

  /// Simulation step in seconds (typically `1 / 60`); see
  /// `EngineView.fixedTimestepSeconds`. `null` (default) steps once per rendered
  /// frame with that frame's duration. Set it for anything that must behave
  /// identically on every device - platform physics, and above all lockstep
  /// multiplayer, rollback and replays, which are only reproducible when every
  /// step has exactly the same `dt`.
  final double? fixedTimestepSeconds;

  /// See `EngineView.singlePassLighting`'s doc comment — `false` (default)
  /// uses the legacy multi-pass lighting (saveLayer + dark rect + N light
  /// holes). `true` enables the single-pass shader approach
  /// (`ambient_lighting.frag`) which computes the combined darkness mask
  /// for all lights in one fragment shader invocation.
  final bool singlePassLighting;

  /// Enables adaptive offscreen shader resolution scaling via
  /// `AdaptiveResolutionScaler` from `zarvan_core`. Defaults to `false` so
  /// existing games preserve their exact output until opted in.
  final bool adaptiveShaderResolution;

  /// Lowest resolution multiplier permitted when [adaptiveShaderResolution]
  /// is enabled. Must satisfy `0 < adaptiveShaderMinScale <= 1.0`.
  final double adaptiveShaderMinScale;

  /// Atlas id under which `GameRunner` auto-registers a single packed
  /// sprite sheet (see [packedAtlasImage]/[packedAtlasManifest]) into
  /// *every* `Scene`'s `AtlasRegistry`, produced ahead of time by
  /// `zarvan pack-assets` from a directory of individual level
  /// image assets — fewer atlas image decodes and fewer texture binds
  /// per frame than one atlas per source image. `null` (default, all
  /// three fields) means no packed atlas is registered at all, the
  /// original per-scene `loadAssets` behavior. All three fields are
  /// meaningless unless set together; a `Scene` that already registers
  /// something under this same id in its own `loadAssets` wins (the
  /// auto-registration skips an id `AtlasRegistry.has` already, so an
  /// individual scene can still opt out or override). Whether this
  /// auto-registration actually runs is additionally gated by the
  /// `USE_PACKED_ATLAS` compile-time flag (see `runGame`'s doc
  /// comment) — set here so it's still data, not code, but overridable
  /// per build without editing this file (e.g. `--dart-define
  /// USE_PACKED_ATLAS=false` while iterating on art, where reloading
  /// individual images per scene is more convenient than re-running
  /// the packer on every change).
  final String? packedAtlasId;

  /// Bundled asset path to the packed image `zarvan pack-assets`
  /// wrote (its `--output-image`, e.g. `assets/packed/atlas.png`) —
  /// must be declared under `flutter.assets` in `pubspec.yaml` like any
  /// other bundled asset. See [packedAtlasId].
  final String? packedAtlasImage;

  /// Bundled asset path to the packed manifest `zarvan pack-assets`
  /// wrote (its `--output-manifest`) — the same
  /// `{"regions": {"name": {"x","y","w","h"}}}` shape
  /// `SpriteAtlas.fromManifest` already reads for a hand-authored atlas.
  /// See [packedAtlasId].
  final String? packedAtlasManifest;

  /// Project-relative directory of source images for the packed atlas.
  /// When set (together with [packedAtlasImage]), `zarvan build-release`
  /// runs `zarvan pack-assets` on it before building, so the atlas is made
  /// by the build and never by hand. Ignored at runtime.
  final String? packedAtlasSource;

  const GameConfig({
    this.title = 'Game',
    this.orientation = GameOrientation.auto,
    required this.worldWidth,
    required this.worldHeight,
    this.backgroundColor = const Color(0xFF000000),
    this.showFpsOverlay = false,
    this.logFrameTimings = false,
    this.showColliderDebug = false,
    this.showPerformanceOverlay = false,
    this.showAutoTileBitmask = false,
    this.fullscreen = false,
    this.pauseOnBackground = true,
    this.onScreenControls = OnScreenControlsMode.auto,
    this.ambientBrightness = 1.0,
    this.spriteRenderScale = 1.0,
    this.autoSpriteLod = false,
    this.spriteLodMaxDimensionPx = 128.0,
    this.maxFps,
    this.fixedTimestepSeconds,
    this.singlePassLighting = false,
    this.adaptiveShaderResolution = false,
    this.adaptiveShaderMinScale = 0.65,
    this.packedAtlasId,
    this.packedAtlasImage,
    this.packedAtlasManifest,
    this.packedAtlasSource,
  }) : assert(spriteRenderScale > 0 && spriteRenderScale <= 1),
       assert(spriteLodMaxDimensionPx > 0),
       assert(adaptiveShaderMinScale > 0 && adaptiveShaderMinScale <= 1);

  Map<String, dynamic> toJson() => {
    'title': title,
    'orientation': orientation.name,
    'worldWidth': worldWidth,
    'worldHeight': worldHeight,
    'backgroundColor': backgroundColor.toARGB32(),
    'showFpsOverlay': showFpsOverlay,
    'logFrameTimings': logFrameTimings,
    'showColliderDebug': showColliderDebug,
    'showPerformanceOverlay': showPerformanceOverlay,
    'showAutoTileBitmask': showAutoTileBitmask,
    'fullscreen': fullscreen,
    'pauseOnBackground': pauseOnBackground,
    'onScreenControls': onScreenControls.name,
    'ambientBrightness': ambientBrightness,
    'spriteRenderScale': spriteRenderScale,
    'autoSpriteLod': autoSpriteLod,
    'spriteLodMaxDimensionPx': spriteLodMaxDimensionPx,
    'singlePassLighting': singlePassLighting,
    'adaptiveShaderResolution': adaptiveShaderResolution,
    'adaptiveShaderMinScale': adaptiveShaderMinScale,
    if (maxFps != null) 'maxFps': maxFps,
    if (fixedTimestepSeconds != null)
      'fixedTimestepSeconds': fixedTimestepSeconds,
    if (packedAtlasId != null) 'packedAtlasId': packedAtlasId,
    if (packedAtlasImage != null) 'packedAtlasImage': packedAtlasImage,
    if (packedAtlasManifest != null) 'packedAtlasManifest': packedAtlasManifest,
    if (packedAtlasSource != null) 'packedAtlasSource': packedAtlasSource,
  };

  factory GameConfig.fromJson(Map<String, dynamic> json) => GameConfig(
    title: json['title'] as String? ?? 'Game',
    orientation: GameOrientation.values.firstWhere(
      (o) => o.name == json['orientation'],
      orElse: () => GameOrientation.auto,
    ),
    worldWidth: (json['worldWidth'] as num).toDouble(),
    worldHeight: (json['worldHeight'] as num).toDouble(),
    backgroundColor: json['backgroundColor'] != null
        ? Color(json['backgroundColor'] as int)
        : const Color(0xFF000000),
    showFpsOverlay: json['showFpsOverlay'] as bool? ?? false,
    logFrameTimings: json['logFrameTimings'] as bool? ?? false,
    showColliderDebug: json['showColliderDebug'] as bool? ?? false,
    showPerformanceOverlay: json['showPerformanceOverlay'] as bool? ?? false,
    showAutoTileBitmask: json['showAutoTileBitmask'] as bool? ?? false,
    fullscreen: json['fullscreen'] as bool? ?? false,
    pauseOnBackground: json['pauseOnBackground'] as bool? ?? true,
    onScreenControls: OnScreenControlsMode.values.firstWhere(
      (m) => m.name == json['onScreenControls'],
      orElse: () => OnScreenControlsMode.auto,
    ),
    ambientBrightness: (json['ambientBrightness'] as num?)?.toDouble() ?? 1.0,
    spriteRenderScale: (json['spriteRenderScale'] as num?)?.toDouble() ?? 1.0,
    autoSpriteLod: json['autoSpriteLod'] as bool? ?? false,
    spriteLodMaxDimensionPx:
        (json['spriteLodMaxDimensionPx'] as num?)?.toDouble() ?? 128.0,
    maxFps: (json['maxFps'] as num?)?.toInt(),
    fixedTimestepSeconds: (json['fixedTimestepSeconds'] as num?)?.toDouble(),
    singlePassLighting: json['singlePassLighting'] as bool? ?? false,
    adaptiveShaderResolution:
        json['adaptiveShaderResolution'] as bool? ?? false,
    adaptiveShaderMinScale:
        (json['adaptiveShaderMinScale'] as num?)?.toDouble() ?? 0.65,
    packedAtlasId: json['packedAtlasId'] as String?,
    packedAtlasImage: json['packedAtlasImage'] as String?,
    packedAtlasManifest: json['packedAtlasManifest'] as String?,
    packedAtlasSource: json['packedAtlasSource'] as String?,
  );

  /// Loads a `GameConfig` from a bundled JSON asset, e.g.
  /// `assets/game_config.json` declared in the game's `pubspec.yaml`.
  static Future<GameConfig> loadFromAsset(String assetPath) async {
    final raw = await rootBundle.loadString(assetPath);
    return GameConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> applyOrientation() {
    switch (orientation) {
      case GameOrientation.portrait:
        return SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
      case GameOrientation.landscape:
        return SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      case GameOrientation.auto:
        // Leave the platform / native manifest orientation policy untouched
        // instead of overriding Activity orientation at startup.
        return Future<void>.value();
    }
  }

  /// Applies [fullscreen] — `SystemUiMode.immersiveSticky` (status/
  /// navigation bars hidden, revealed temporarily by a swipe from the
  /// screen edge) when `true`, `SystemUiMode.edgeToEdge` (the platform
  /// default — bars visible) when `false`.
  Future<void> applyFullscreen() {
    return SystemChrome.setEnabledSystemUIMode(
      fullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }
}
