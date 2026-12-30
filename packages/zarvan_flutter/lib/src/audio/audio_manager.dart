import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart' show AssetBundle;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

import 'package:zarvan_core/zarvan_core.dart';

import 'audio_bus_graph.dart';
import 'game_audio.dart'
    show
        AudioLifecycleOutput,
        AudioOutput,
        AudioPreloadOutput,
        AudioWarmupOutput,
        AudioStateOutput;
import 'reverb_zone.dart';

/// Independent sound-effect groups with their own mix level.
enum AudioBus {
  /// General gameplay effects.
  effects,

  /// Interface feedback such as button and menu sounds.
  ui,

  /// Spoken dialogue and voice-over.
  voice,
}

class _ActiveSound {
  const _ActiveSound(this.priority, this.bus, this.volume, this.onFinished);

  final int priority;
  final AudioBus bus;
  final double volume;
  final void Function()? onFinished;
}

/// Volume/stereo-balance for a sound at [sourceX]/[sourceY] as heard from
/// [listenerX]/[listenerY] (typically the camera's world position) —
/// pure math, no `audioplayers` dependency, so it's directly unit-
/// testable independently of platform playback.
///
/// Volume falls off linearly to `0` at [maxDistance] world units away
/// (clamped, never negative) and scales [baseVolume]. Balance is the
/// horizontal offset as a fraction of [maxDistance], clamped to
/// `audioplayers`' `[-1.0, 1.0]` (full left/right) range — vertical
/// offset doesn't affect stereo balance, since panning is left/right
/// only.
({double volume, double balance}) positionalAudioParams({
  required double sourceX,
  required double sourceY,
  required double listenerX,
  required double listenerY,
  double maxDistance = 800,
  double baseVolume = 1.0,
}) {
  final dx = sourceX - listenerX;
  final dy = sourceY - listenerY;
  final distance = math.sqrt(dx * dx + dy * dy);
  final falloff = (1.0 - distance / maxDistance).clamp(0.0, 1.0);
  final balance = (dx / maxDistance).clamp(-1.0, 1.0);
  return (volume: baseVolume * falloff, balance: balance);
}

/// Distance attenuation model for spatial audio.
enum AttenuationModel {
  /// Linear falloff: volume = base * (1 - distance / maxDistance)
  linear,

  /// Inverse square falloff: volume = base / (1 + distance^2)
  inverseSquare,

  /// Logarithmic falloff: volume = base * max(0, 1 - log(distance + 1) / log(maxDistance + 1))
  logarithmic,

  /// Custom curve via callback
  custom,
}

/// Parameters for spatial audio calculation.
class SpatialAudioParams {
  final double volume;
  final double balance;
  final double lowPassFrequency; // Hz, 0 = no filter
  final double reverbSend; // 0..1, amount sent to reverb
  final double dopplerShift; // pitch multiplier

  SpatialAudioParams({
    required this.volume,
    required this.balance,
    this.lowPassFrequency = 0.0,
    this.reverbSend = 0.0,
    this.dopplerShift = 1.0,
  });
}

/// Configuration for spatial audio calculation.
class SpatialAudioConfig {
  final double maxDistance;
  final AttenuationModel attenuation;
  final double baseVolume;
  final double minVolume;
  final bool enableOcclusion;
  final double occlusionLowPassFreq; // Hz when fully occluded
  final double occlusionVolumeReduction; // 0..1 volume reduction when occluded
  final bool enableDoppler;
  final double dopplerFactor; // 1.0 = realistic, 0.5 = half, etc.
  final double speedOfSound; // world units per second
  /// Optional attenuation callback used when [attenuation] is
  /// [AttenuationModel.custom]. Returns a multiplier in `[0.0, 1.0]`.
  final double Function(double distance, double maxDistance)? customAttenuation;

  const SpatialAudioConfig({
    this.maxDistance = 800.0,
    this.attenuation = AttenuationModel.linear,
    this.baseVolume = 1.0,
    this.minVolume = 0.0,
    this.enableOcclusion = false,
    this.occlusionLowPassFreq = 500.0, // Hz
    this.occlusionVolumeReduction = 0.5,
    this.enableDoppler = false,
    this.dopplerFactor = 1.0,
    this.speedOfSound = 34300.0, // world units per second (343 m/s * 100)
    this.customAttenuation,
  });
}

/// Checks if there's a clear line of sight between source and listener.
/// Returns true if unobstructed, false if blocked by solid tiles.
Future<bool> checkLineOfSight({
  required TileMap tileMap,
  required Position tileMapOrigin,
  required double sourceX,
  required double sourceY,
  required double listenerX,
  required double listenerY,
}) async {
  // Simple raycast - check if any solid tiles block the path
  final dx = listenerX - sourceX;
  final dy = listenerY - sourceY;
  final distance = math.sqrt(dx * dx + dy * dy);

  if (distance == 0) return true;

  final steps = (distance / (tileMap.tileWidth * 0.5)).ceil();
  for (int i = 1; i <= steps; i++) {
    final t = i / steps;
    final checkX = sourceX + dx * t;
    final checkY = sourceY + dy * t;

    final col = ((checkX - tileMapOrigin.x) / tileMap.tileWidth).floor();
    final row = ((checkY - tileMapOrigin.y) / tileMap.tileHeight).floor();

    if (col < 0 || col >= tileMap.cols || row < 0 || row >= tileMap.rows) {
      continue;
    }

    if (tileMap.solidTileIds.contains(tileMap.tileAt(col, row))) {
      return false;
    }
  }
  return true;
}

/// Calculates spatial audio parameters with advanced features.
SpatialAudioParams calculateSpatialAudioParams({
  required double sourceX,
  required double sourceY,
  required double listenerX,
  required double listenerY,
  double sourceVelocityX = 0.0,
  double sourceVelocityY = 0.0,
  double listenerVelocityX = 0.0,
  double listenerVelocityY = 0.0,
  SpatialAudioConfig config = const SpatialAudioConfig(),
  TileMap? tileMap,
  Position? tileMapOrigin,
}) {
  final dx = sourceX - listenerX;
  final dy = sourceY - listenerY;
  final distance = math.sqrt(dx * dx + dy * dy);

  // Volume attenuation
  double falloff;
  switch (config.attenuation) {
    case AttenuationModel.linear:
      falloff = (1.0 - distance / config.maxDistance).clamp(0.0, 1.0);
      break;
    case AttenuationModel.inverseSquare:
      falloff =
          1.0 /
          (1.0 +
              (distance * distance) /
                  (config.maxDistance * config.maxDistance));
      break;
    case AttenuationModel.logarithmic:
      falloff =
          (1.0 - math.log(distance + 1) / math.log(config.maxDistance + 1))
              .clamp(0.0, 1.0);
      break;
    case AttenuationModel.custom:
      final fn = config.customAttenuation;
      falloff = fn != null ? fn(distance, config.maxDistance).clamp(0.0, 1.0) : 1.0;
      break;
  }

  double volume = (config.baseVolume * falloff).clamp(
    config.minVolume,
    config.baseVolume,
  );

  // Stereo balance (horizontal only)
  final balance = (dx / config.maxDistance).clamp(-1.0, 1.0);

  // Occlusion check
  double lowPassFrequency = 0.0;
  double reverbSend = 0.0;

  if (config.enableOcclusion && tileMap != null && tileMapOrigin != null) {
    // Note: In real implementation, this would be async. For now, we'll
    // compute a simplified occlusion based on distance and tile checks.
    // Real implementation would raycast asynchronously.
    final hasLineOfSight = checkLineOfSightSync(
      tileMap: tileMap,
      tileMapOrigin: tileMapOrigin,
      sourceX: sourceX,
      sourceY: sourceY,
      listenerX: listenerX,
      listenerY: listenerY,
    );

    if (!hasLineOfSight) {
      lowPassFrequency = config.occlusionLowPassFreq;
      volume *= (1.0 - config.occlusionVolumeReduction);
    }
  }

  // Doppler effect
  double dopplerShift = 1.0;
  if (config.enableDoppler && config.speedOfSound > 0) {
    // Relative velocity along the line of sight
    final distance = math.sqrt(dx * dx + dy * dy);
    if (distance > 0) {
      final sourceVelAlong =
          (sourceVelocityX * dx + sourceVelocityY * dy) / distance;
      final listenerVelAlong =
          (listenerVelocityX * dx + listenerVelocityY * dy) / distance;
      final relativeVel = listenerVelAlong - sourceVelAlong;
      dopplerShift =
          (config.speedOfSound + config.dopplerFactor * relativeVel) /
          config.speedOfSound;
      dopplerShift = dopplerShift.clamp(0.1, 3.0); // Clamp to reasonable range
    }
  }

  // Simple reverb send based on distance (farther = more reverb)
  reverbSend = (distance / config.maxDistance).clamp(0.0, 1.0) * 0.5;

  return SpatialAudioParams(
    volume: volume,
    balance: balance,
    lowPassFrequency: lowPassFrequency,
    reverbSend: reverbSend,
    dopplerShift: dopplerShift,
  );
}

/// Synchronous line-of-sight check for occlusion (simplified).
bool checkLineOfSightSync({
  required TileMap tileMap,
  required Position tileMapOrigin,
  required double sourceX,
  required double sourceY,
  required double listenerX,
  required double listenerY,
}) {
  final dx = listenerX - sourceX;
  final dy = listenerY - sourceY;
  final distance = math.sqrt(dx * dx + dy * dy);

  if (distance == 0) return true;

  final tileSize = math.min(tileMap.tileWidth, tileMap.tileHeight);
  final steps = (distance / (tileSize * 0.5)).ceil();

  for (int i = 1; i <= steps; i++) {
    final t = i / steps;
    final checkX = sourceX + dx * t;
    final checkY = sourceY + dy * t;

    final col = ((checkX - tileMapOrigin.x) / tileMap.tileWidth).floor();
    final row = ((checkY - tileMapOrigin.y) / tileMap.tileHeight).floor();

    if (col < 0 || col >= tileMap.cols || row < 0 || row >= tileMap.rows) {
      continue;
    }

    if (tileMap.solidTileIds.contains(tileMap.tileAt(col, row))) {
      return false;
    }
  }
  return true;
}

/// An [AudioPlayer] without the position updater `audioplayers` installs by
/// default. That updater ticks on every frame while a sound plays so it can
/// emit `onPositionChanged`, which the engine never listens to; on a 120 Hz
/// phone it kept the whole app rendering ~120 frames/s for as long as music
/// played, whatever `maxFps` said.
AudioPlayer createEnginePlayer() => AudioPlayer()..positionUpdater = null;

/// Sound effect + music playback. Kept out of zarvan_core the same way
/// rendering/input are — it's a platform capability, not simulation
/// state. The recommended pattern is to listen on `world.events`
/// (games already emit their own domain events, e.g. a `CollisionEvent`
/// or a game-defined `EnemyDefeatedEvent`) and call `playSound` from
/// that listener, rather than triggering audio from inside a System —
/// keeps simulation logic decoupled from playback.
///
/// One-shot sound effects reuse a pooled `AudioPlayer` (see
/// [maxPoolSize]) instead of constructing a fresh one per call —
/// constructing an `AudioPlayer` sets up real platform-channel/native
/// player state on every platform `audioplayers` supports, which is
/// real, avoidable overhead for a rapidly-repeated short SFX (a coin
/// pickup, a jump) at the trigger rates a fast platformer can hit
/// (several within one second). A player returns to the pool the
/// instant its current sound finishes, ready for the next `playSound`
/// call to reuse rather than allocate a new one; only once the pool is
/// full does an extra concurrent sound still get its own short-lived
/// player (disposed on completion instead of pooled), so a burst of
/// simultaneous overlapping SFX still all play correctly, just without
/// the pooling benefit past [maxPoolSize] of them at once. Music
/// still uses a single persistent player since a game typically has
/// one music track playing at a time. Playback pauses while the app is
/// unfocused and resumes when it returns.
class AudioManager
    with WidgetsBindingObserver
    implements
        AudioOutput,
        AudioLifecycleOutput,
        AudioPreloadOutput,
        AudioWarmupOutput,
        AudioStateOutput {
  /// [maxPoolSize] is how many idle one-shot players are kept ready.
  AudioManager({this.maxPoolSize = 8, AssetBundle? assetBundle})
    : assetBundle = assetBundle,
      assert(maxPoolSize > 0) {
    _attachMusicStateListener();
    final binding = WidgetsBinding.instance;
    _appFocused =
        binding.lifecycleState == null ||
        binding.lifecycleState == AppLifecycleState.resumed;
    binding.addObserver(this);
  }

  AudioPlayer _music = createEnginePlayer();
  AudioPlayer? _musicNext;
  static final _musicContext = AudioContextConfig(
    focus: AudioContextConfigFocus.gain,
  ).build();
  static final _sfxContext = AudioContextConfig(
    focus: AudioContextConfigFocus.mixWithOthers,
  ).build();
  late final StreamSubscription<PlayerState> _musicStateSubscription = _music
      .onPlayerStateChanged
      .listen((state) {
        _primaryMusicPlaying = state == PlayerState.playing;
      });
  StreamSubscription<PlayerState>? _musicNextStateSubscription;
  bool _primaryMusicPlaying = false;
  bool _nextMusicPlaying = false;
  Timer? _musicTransitionTimer;
  Completer<void>? _musicTransitionCompleter;
  int _musicRequest = 0;
  double _currentMusicVolume = 1.0;

  @override
  bool get musicPlaying => _primaryMusicPlaying || _nextMusicPlaying;

  void _attachMusicStateListener() {
    _musicStateSubscription;
  }

  /// Idle, ready-to-reuse `AudioPlayer`s — populated as sounds finish
  /// playing (see [playSound]), drained (LIFO, so the most recently
  /// used player -- warmest in whatever native/platform-channel sense
  /// that matters -- is reused first) by the next `playSound` call.
  final List<AudioPlayer> _pool = [];

  /// Caps how many idle players stay pooled at once — bounds the pool's
  /// own resource footprint for a game that had one unusually large
  /// burst of overlapping sounds early on; an extra completed player
  /// past this cap is disposed instead of pooled. `8` is a generous
  /// guess at "more concurrent one-shot SFX than a typical 2D game
  /// actually overlaps at once," not a measured/tuned value. A game with
  /// rapid, overlapping notes (a piano board) raises it via the constructor
  /// so every voice it needs stays preloaded instead of being created -- and
  /// paying the platform-channel setup cost -- mid-play.
  final int maxPoolSize;

  /// Optional bundle used for sounds stored in a ZARVAN asset pack.
  /// Paths use the same `audio/foo.wav` form as [AssetSource]; bundle lookup
  /// uses Flutter's `assets/audio/foo.wav` key. Without a bundle, legacy loose
  /// Flutter assets keep working.
  AssetBundle? assetBundle;
  final Map<String, Future<Uint8List>> _packedAudioCache = {};

  /// Uses [bundle] to resolve Zarvan packed assets for future audio loads.
  /// Existing cached bytes are cleared so a changed bundle cannot reuse stale
  /// audio data.
  void bindAssetBundle(AssetBundle? bundle) {
    if (identical(assetBundle, bundle)) return;
    assetBundle = bundle;
    _packedAudioCache.clear();
  }

  /// Idle players currently waiting in the pool, for tests and diagnostics.
  int get idlePlayers => _pool.length;
  // Keep a generous concurrent ceiling so rapid UI/gameplay bursts are not
  // silently dropped. Idle players are still bounded by [maxPoolSize].
  static const _maxConcurrentSounds = 32;
  int _activeSounds = 0;
  bool _disposed = false;
  bool _soundsPaused = false;
  bool _appFocused = true;
  Future<void> _lifecycleQueue = Future<void>.value();
  ({String path, double volume, bool loop})? _deferredMusic;
  final Set<AudioPlayer> _activePlayers = <AudioPlayer>{};
  final Map<AudioPlayer, _ActiveSound> _activeSoundsByPlayer = {};

  /// Volume multipliers for sound-effect buses. Set them with
  /// [setBusVolume] to update sounds that are already playing.
  final Map<AudioBus, double> busVolumes = {
    AudioBus.effects: 1,
    AudioBus.ui: 1,
    AudioBus.voice: 1,
  };

  /// Configurable hierarchical mixer graph with attachable DSP effects.
  final AudioBusGraph busGraph = AudioBusGraph();

  /// Optional scene reverb zone manager queried during
  /// [playAdvancedPositionalSound].
  ReverbZoneManager? reverbZones;

  /// Optional DSP backend hook receiving per-sound filter, reverb send, and
  /// reverb zone parameters when sounds are triggered.
  AudioDspBackend? dspBackend;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final focused = state == AppLifecycleState.resumed;
    if (_disposed || focused == _appFocused) return;
    _appFocused = focused;
    _lifecycleQueue = _lifecycleQueue.catchError((Object _) {}).then((_) async {
      if (_disposed) return;
      if (_appFocused) {
        await _resumeAfterFocus();
      } else {
        await _pauseForFocus();
      }
    });
    unawaited(_lifecycleQueue);
  }

  Future<void> _pauseForFocus() async {
    final next = _musicNext;
    await Future.wait([
      _music.pause(),
      if (next != null) next.pause(),
      pauseSounds(),
    ]);
  }

  Future<void> _resumeAfterFocus() async {
    final next = _musicNext;
    await Future.wait([
      _music.resume(),
      if (next != null) next.resume(),
      resumeSounds(),
    ]);
    final deferred = _deferredMusic;
    _deferredMusic = null;
    if (deferred != null && _appFocused) {
      await playMusic(
        deferred.path,
        volume: deferred.volume,
        loop: deferred.loop,
      );
    }
  }

  /// Plays a one-shot effect. Higher [priority] cues can replace lower
  /// priority active sounds when the concurrency limit is reached.
  @override
  Future<void> playSound(
    String assetPath, {
    double volume = 1.0,
    AudioBus bus = AudioBus.effects,
    int priority = 0,
  }) async {
    await _play(assetPath, volume: volume, bus: bus, priority: priority);
  }

  /// Plays a one-shot effect with a clamped playback-rate / [pitch] (`0.5..2.0`).
  Future<void> playSoundWithPitch(
    String assetPath, {
    double volume = 1.0,
    double pitch = 1.0,
    AudioBus bus = AudioBus.effects,
    int priority = 0,
  }) async {
    await _play(
      assetPath,
      volume: volume,
      pitch: pitch.clamp(0.5, 2.0),
      bus: bus,
      priority: priority,
    );
  }

  /// Changes one effects bus and applies the new level to active sounds.
  Future<void> setBusVolume(AudioBus bus, double volume) async {
    final level = volume.clamp(0.0, 1.0);
    busVolumes[bus] = level;
    busGraph.setVolume(bus.name, level);
    await Future.wait([
      for (final entry in _activeSoundsByPlayer.entries)
        if (entry.value.bus == bus)
          entry.key.setVolume(
            (entry.value.volume * _resolvedBusGain(bus)).clamp(0.0, 1.0),
          ),
    ]);
  }

  double _resolvedBusGain(AudioBus bus) {
    final legacy = busVolumes[bus] ?? 1.0;
    final graphGain = busGraph.effectiveGain(bus.name);
    // Keep legacy busVolumes authoritative when master/ancestors are unity;
    // otherwise respect ancestor mute/solo/gain from busGraph.
    return (busGraph[bus.name]?.volume == legacy) ? graphGain : legacy;
  }

  @override
  Future<void> preloadSounds(Iterable<String> assetPaths) async {
    if (_disposed) return;
    final bundle = assetBundle;
    if (bundle != null) {
      await Future.wait([
        for (final path in assetPaths)
          _loadPackedAudio(
            bundle,
            path,
          ).then<void>((_) {}, onError: (_, __) {}),
      ]);
      return;
    }
    await Future.wait([
      for (final path in assetPaths)
        AudioCache.instance
            .loadPath(path)
            .then<void>((_) {}, onError: (_, __) {}),
    ]);
  }

  /// Warms a small number of native one-shot players so the first interaction
  /// does not pay the platform-channel/player setup cost. The players are
  /// silent and stopped immediately, then kept in the normal idle pool.
  Future<void> warmupSounds(
    Iterable<String> assetPaths, {
    int playerCount = 3,
  }) async {
    if (_disposed || playerCount <= 0) return;
    final paths = assetPaths.toList(growable: false);
    if (paths.isEmpty) return;
    for (var i = 0; i < playerCount && _pool.length < maxPoolSize; i++) {
      final player = createEnginePlayer();
      try {
        await player.setReleaseMode(ReleaseMode.release);
        await player.setAudioContext(_sfxContext);
        await player.setVolume(0);
        await player.play(await _sourceFor(paths[i % paths.length]));
        await player.stop();
        _pool.add(player);
      } catch (_) {
        await player.dispose();
      }
    }
  }

  /// Plays a one-shot sound panned/attenuated by [sourceX]/[sourceY]'s
  /// distance from [listenerX]/[listenerY] — see [positionalAudioParams]
  /// for the (separately unit-tested) math. Computed once at trigger
  /// time, not re-evaluated per frame — a short SFX has finished playing
  /// long before its source or the listener could move meaningfully, so
  /// there's nothing to gain from tracking it live, only per-frame cost
  /// for every currently-playing sound (see TODO.md's note on this).
  Future<void> playPositionalSound(
    String assetPath, {
    required double sourceX,
    required double sourceY,
    required double listenerX,
    required double listenerY,
    double maxDistance = 800,
    double volume = 1.0,
    AudioBus bus = AudioBus.effects,
    int priority = 0,
  }) async {
    final params = positionalAudioParams(
      sourceX: sourceX,
      sourceY: sourceY,
      listenerX: listenerX,
      listenerY: listenerY,
      maxDistance: maxDistance,
      baseVolume: volume,
    );
    await _play(
      assetPath,
      volume: params.volume,
      balance: params.balance,
      bus: bus,
      priority: priority,
    );
  }

  /// Plays an effect while recalculating its distance and pan as its source
  /// or listener moves. The tracking timer ends when the effect completes.
  Future<void> playFollowingSound(
    String assetPath, {
    required Position Function() sourceAt,
    required Position Function() listenerAt,
    double maxDistance = 800,
    double volume = 1.0,
    AudioBus bus = AudioBus.effects,
    int priority = 0,
    Duration updateInterval = const Duration(milliseconds: 50),
  }) async {
    Timer? tracking;
    final source = sourceAt();
    final listener = listenerAt();
    final initial = positionalAudioParams(
      sourceX: source.x,
      sourceY: source.y,
      listenerX: listener.x,
      listenerY: listener.y,
      maxDistance: maxDistance,
      baseVolume: volume,
    );
    final player = await _play(
      assetPath,
      volume: initial.volume,
      balance: initial.balance,
      bus: bus,
      priority: priority,
      onFinished: () => tracking?.cancel(),
    );
    if (player == null) return;
    tracking = Timer.periodic(updateInterval, (_) {
      final nextSource = sourceAt();
      final nextListener = listenerAt();
      final params = positionalAudioParams(
        sourceX: nextSource.x,
        sourceY: nextSource.y,
        listenerX: nextListener.x,
        listenerY: nextListener.y,
        maxDistance: maxDistance,
        baseVolume: volume,
      );
      final effectVolume = params.volume;
      _activeSoundsByPlayer[player] = _ActiveSound(
        priority,
        bus,
        effectVolume,
        () => tracking?.cancel(),
      );
      unawaited(
        player.setVolume(
          (effectVolume * (busVolumes[bus] ?? 1.0)).clamp(0.0, 1.0),
        ),
      );
      unawaited(player.setBalance(params.balance));
    });
  }

  /// Plays a sound with advanced spatial audio features including occlusion,
  /// Doppler effect, and configurable attenuation.
  ///
  /// Note: the current `audioplayers` backend applies volume, stereo balance,
  /// and Doppler playback rate (`pitch`). `lowPassFrequency` and `reverbSend`
  /// are computed by [calculateSpatialAudioParams] as data contracts but are
  /// not applied as live DSP filters.
  Future<void> playAdvancedPositionalSound(
    String assetPath, {
    required double sourceX,
    required double sourceY,
    required double listenerX,
    required double listenerY,
    double sourceVelocityX = 0.0,
    double sourceVelocityY = 0.0,
    double listenerVelocityX = 0.0,
    double listenerVelocityY = 0.0,
    SpatialAudioConfig config = const SpatialAudioConfig(),
    TileMap? tileMap,
    Position? tileMapOrigin,
    AudioBus bus = AudioBus.effects,
    int priority = 0,
  }) async {
    final params = calculateSpatialAudioParams(
      sourceX: sourceX,
      sourceY: sourceY,
      listenerX: listenerX,
      listenerY: listenerY,
      sourceVelocityX: sourceVelocityX,
      sourceVelocityY: sourceVelocityY,
      listenerVelocityX: listenerVelocityX,
      listenerVelocityY: listenerVelocityY,
      config: config,
      tileMap: tileMap,
      tileMapOrigin: tileMapOrigin,
    );
    final zoneParams = reverbZones?.getParametersAt(sourceX, sourceY);
    final effectiveReverbSend = zoneParams != null && zoneParams.wetLevel > 0
        ? math.max(params.reverbSend, zoneParams.wetLevel)
        : params.reverbSend;
    dspBackend?.applySoundDsp(
      assetPath: assetPath,
      busName: bus.name,
      lowPassFrequency: params.lowPassFrequency,
      reverbSend: effectiveReverbSend,
      reverbZone: zoneParams,
    );
    await _play(
      assetPath,
      volume: params.volume,
      balance: params.balance,
      pitch: params.dopplerShift,
      lowPassFrequency: params.lowPassFrequency,
      reverbSend: effectiveReverbSend,
      bus: bus,
      priority: priority,
    );
  }

  Future<AudioPlayer?> _play(
    String assetPath, {
    double volume = 1.0,
    double balance = 0.0,
    double pitch = 1.0,
    double lowPassFrequency = 0.0,
    double reverbSend = 0.0,
    AudioBus bus = AudioBus.effects,
    int priority = 0,
    void Function()? onFinished,
  }) async {
    if (_disposed || !_appFocused || _soundsPaused) return null;
    if (_activeSounds >= _maxConcurrentSounds) {
      final weakest = _activeSoundsByPlayer.entries
          .fold<MapEntry<AudioPlayer, _ActiveSound>?>(
            null,
            (current, entry) =>
                current == null || entry.value.priority < current.value.priority
                ? entry
                : current,
          );
      if (weakest == null || priority <= weakest.value.priority) return null;
      _activeSoundsByPlayer.remove(weakest.key);
      _activePlayers.remove(weakest.key);
      _activeSounds = math.max(0, _activeSounds - 1);
      weakest.value.onFinished?.call();
      unawaited(weakest.key.stop().whenComplete(weakest.key.dispose));
    }
    final player = _pool.isNotEmpty ? _pool.removeLast() : createEnginePlayer();
    _activeSounds++;
    _activePlayers.add(player);
    final requestedVolume = volume;
    _activeSoundsByPlayer[player] = _ActiveSound(
      priority,
      bus,
      requestedVolume,
      onFinished,
    );
    var returned = false;
    late final StreamSubscription<void> subscription;
    subscription = player.onPlayerComplete.listen((_) {
      if (returned) return;
      returned = true;
      _activeSounds = math.max(0, _activeSounds - 1);
      _activePlayers.remove(player);
      _activeSoundsByPlayer.remove(player);
      onFinished?.call();
      subscription.cancel();
      if (!_disposed && _pool.length < maxPoolSize) {
        _pool.add(player);
      } else {
        unawaited(player.dispose());
      }
    });
    try {
      await player.stop();
      await player.setReleaseMode(ReleaseMode.release);
      await player.setAudioContext(_sfxContext);
      await player.setVolume(
        (requestedVolume * (busVolumes[bus] ?? 1.0)).clamp(0.0, 1.0),
      );
      await player.setBalance(balance.clamp(-1.0, 1.0));
      if (pitch != 1.0) {
        await player.setPlaybackRate(pitch.clamp(0.5, 2.0));
      }
      await player.play(await _sourceFor(assetPath));
      return player;
    } catch (_) {
      if (!returned) {
        returned = true;
        _activeSounds = math.max(0, _activeSounds - 1);
        _activePlayers.remove(player);
        _activeSoundsByPlayer.remove(player);
        onFinished?.call();
        await subscription.cancel();
        await player.dispose();
      }
      return null;
    }
  }

  @override
  Future<void> playMusic(
    String assetPath, {
    double volume = 1.0,
    bool loop = true,
  }) async {
    if (!_appFocused) {
      _deferredMusic = (path: assetPath, volume: volume, loop: loop);
      return;
    }
    final request = ++_musicRequest;
    _cancelMusicTransition();
    await _musicNext?.stop();
    await _music.stop();
    if (request != _musicRequest) return;
    await _music.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.release);
    await _music.setAudioContext(_musicContext);
    await _music.setVolume(volume.clamp(0.0, 1.0));
    await _music.play(await _sourceFor(assetPath));
    _currentMusicVolume = volume.clamp(0.0, 1.0);
  }

  /// Crossfades from the current track to [assetPath] over [duration].
  /// With no current track, this fades the new track in from silence.
  Future<void> crossfadeMusic(
    String assetPath, {
    Duration duration = const Duration(milliseconds: 700),
    double volume = 1.0,
    bool loop = true,
  }) async {
    if (!_appFocused) {
      _deferredMusic = (path: assetPath, volume: volume, loop: loop);
      return;
    }
    final request = ++_musicRequest;
    _cancelMusicTransition();
    final oldPlayer = _music;
    final nextPlayer = _musicNext ??= createEnginePlayer();
    _musicNextStateSubscription ??= nextPlayer.onPlayerStateChanged.listen((
      state,
    ) {
      _nextMusicPlaying = state == PlayerState.playing;
    });
    final oldVolume = musicPlaying ? _currentMusicVolume : 0.0;
    await nextPlayer.stop();
    await nextPlayer.setReleaseMode(
      loop ? ReleaseMode.loop : ReleaseMode.release,
    );
    await nextPlayer.setAudioContext(_musicContext);
    await nextPlayer.setVolume(0);
    await nextPlayer.play(await _sourceFor(assetPath));
    if (request != _musicRequest) return;

    if (duration <= Duration.zero) {
      await nextPlayer.setVolume(volume.clamp(0.0, 1.0));
      await oldPlayer.stop();
    } else {
      await _rampMusic(oldPlayer, nextPlayer, oldVolume, volume, duration);
      if (request != _musicRequest) return;
      await oldPlayer.stop();
    }
    _music = nextPlayer;
    _musicNext = oldPlayer;
    _currentMusicVolume = volume.clamp(0.0, 1.0);
  }

  /// Fades the current music to silence, then stops it.
  Future<void> fadeMusicOut({
    Duration duration = const Duration(milliseconds: 500),
  }) async {
    final request = ++_musicRequest;
    _deferredMusic = null;
    _cancelMusicTransition();
    if (duration <= Duration.zero) {
      await stopMusic();
      return;
    }
    final player = _music;
    final startVolume = _currentMusicVolume;
    await _rampMusic(player, null, startVolume, 0, duration);
    if (request != _musicRequest) return;
    await player.stop();
    _currentMusicVolume = 0;
  }

  Future<void> _rampMusic(
    AudioPlayer fromPlayer,
    AudioPlayer? toPlayer,
    double fromVolume,
    double toVolume,
    Duration duration,
  ) async {
    final done = Completer<void>();
    _musicTransitionCompleter = done;
    final watch = Stopwatch()..start();
    _musicTransitionTimer = Timer.periodic(const Duration(milliseconds: 20), (
      timer,
    ) {
      final t = (watch.elapsedMicroseconds / duration.inMicroseconds).clamp(
        0.0,
        1.0,
      );
      unawaited(fromPlayer.setVolume((fromVolume * (1 - t)).clamp(0.0, 1.0)));
      if (toPlayer != null) {
        unawaited(toPlayer.setVolume((toVolume * t).clamp(0.0, 1.0)));
      }
      if (t >= 1) {
        timer.cancel();
        _musicTransitionTimer = null;
        _musicTransitionCompleter = null;
        done.complete();
      }
    });
    await done.future;
  }

  void _cancelMusicTransition() {
    _musicTransitionTimer?.cancel();
    _musicTransitionTimer = null;
    final done = _musicTransitionCompleter;
    _musicTransitionCompleter = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  Future<Source> _sourceFor(String assetPath) async {
    final bundle = assetBundle;
    if (bundle == null) return AssetSource(assetPath);
    final bytes = await _loadPackedAudio(bundle, assetPath);
    return BytesSource(bytes, mimeType: _audioMimeType(assetPath));
  }

  Future<Uint8List> _loadPackedAudio(AssetBundle bundle, String assetPath) =>
      _packedAudioCache.putIfAbsent(assetPath, () async {
        final data = await bundle.load('assets/$assetPath');
        return Uint8List.sublistView(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      });

  String? _audioMimeType(String path) {
    final extension = path.split('.').last.toLowerCase();
    return switch (extension) {
      'wav' => 'audio/wav',
      'mp3' => 'audio/mpeg',
      'ogg' => 'audio/ogg',
      'm4a' => 'audio/mp4',
      _ => null,
    };
  }

  @override
  Future<void> stopMusic() {
    _musicRequest++;
    _deferredMusic = null;
    _cancelMusicTransition();
    final next = _musicNext;
    return Future.wait<void>([_music.stop(), if (next != null) next.stop()]);
  }

  @override
  Future<void> pauseMusic() => Future.wait<void>([
    _music.pause(),
    if (_musicNext != null) _musicNext!.pause(),
  ]);

  @override
  Future<void> resumeMusic() => Future.wait<void>([
    _music.resume(),
    if (_musicNext != null) _musicNext!.resume(),
  ]);

  @override
  Future<void> pauseSounds() async {
    _soundsPaused = true;
    await Future.wait([for (final player in _activePlayers) player.pause()]);
  }

  @override
  Future<void> resumeSounds() async {
    _soundsPaused = false;
    await Future.wait([for (final player in _activePlayers) player.resume()]);
  }

  Future<void> setMusicVolume(double volume) {
    _currentMusicVolume = volume.clamp(0.0, 1.0);
    return Future.wait<void>([
      _music.setVolume(_currentMusicVolume),
      if (_musicNext != null) _musicNext!.setVolume(_currentMusicVolume),
    ]);
  }

  /// Adjusts the active background music playback rate / pitch (`0.5..2.0`).
  Future<void> setMusicPlaybackRate(double rate) {
    final safeRate = rate.clamp(0.5, 2.0);
    return Future.wait<void>([
      _music.setPlaybackRate(safeRate).catchError((_) {}),
      if (_musicNext != null)
        _musicNext!.setPlaybackRate(safeRate).catchError((_) {}),
    ]);
  }

  void dispose() {
    _disposed = true;
    _cancelMusicTransition();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_musicStateSubscription.cancel());
    unawaited(_musicNextStateSubscription?.cancel() ?? Future<void>.value());
    _music.dispose();
    _musicNext?.dispose();
    for (final entry in _activeSoundsByPlayer.entries) {
      entry.value.onFinished?.call();
      unawaited(entry.key.dispose());
    }
    _activeSoundsByPlayer.clear();
    _activePlayers.clear();
    _activeSounds = 0;
    for (final player in _pool) {
      player.dispose();
    }
    _pool.clear();
  }
}
