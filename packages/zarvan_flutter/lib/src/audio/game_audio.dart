import 'audio_manager.dart';
import '../logic/loading_pipeline.dart';

/// The playback calls [GameAudio] needs, so it works over the real
/// [AudioManager] in a game and over a recording fake in tests.
abstract class AudioOutput {
  /// Plays a one-shot sound from [assetPath] with a bus and priority.
  Future<void> playSound(
    String assetPath, {
    double volume = 1.0,
    AudioBus bus = AudioBus.effects,
    int priority = 0,
  });

  /// Starts background music from asset [assetPath].
  Future<void> playMusic(
    String assetPath, {
    double volume = 1.0,
    bool loop = true,
  });

  /// Stops the background music.
  Future<void> stopMusic();

  /// Pauses the background music in place, for when the app loses focus.
  /// Defaults to nothing so existing outputs keep compiling.
  Future<void> pauseMusic() async {}

  /// Continues music paused by [pauseMusic] from where it stopped.
  Future<void> resumeMusic() async {}
}

/// Optional lifecycle controls for outputs that can suspend active effects.
abstract class AudioLifecycleOutput {
  /// Pauses active one-shot effects.
  Future<void> pauseSounds();

  /// Resumes effects paused by [pauseSounds].
  Future<void> resumeSounds();
}

/// Optional asset preloading for outputs with a platform audio cache.
abstract class AudioPreloadOutput {
  /// Loads [assetPaths] into the platform audio cache.
  Future<void> preloadSounds(Iterable<String> assetPaths);
}

/// Optional player warm-up for outputs that can prepare short one-shot voices.
abstract class AudioWarmupOutput {
  /// Prepares up to [playerCount] silent reusable players for these sounds.
  Future<void> warmupSounds(Iterable<String> assetPaths, {int playerCount = 3});
}

/// Optional playback state exposed by a platform audio output.
abstract class AudioStateOutput {
  /// Whether the music player is currently playing.
  bool get musicPlaying;
}

/// Plays sounds and music by short name: `audio.sfx('jump')`,
/// `audio.music('theme')`, instead of passing asset paths through game code.
///
/// Names are checked even when nothing is audible, so a typo fails in a
/// headless test rather than going silently missing on a device. Use
/// [GameAudio.silent] for servers, tests and CLIs: every call validates the
/// name and then does nothing.
///
/// ```dart
/// final audio = GameAudio(
///   AudioManager(),
///   sounds: {'jump': 'sfx/jump.wav'},
///   tracks: {'theme': 'music/theme.mp3'},
/// );
/// audio.sfx('jump');
/// audio.music('theme');
/// ```
class GameAudio {
  final AudioOutput? _output;
  final Map<String, String> sounds;
  final Map<String, String> tracks;

  /// Master volume multiplier for sound effects (0..1).
  double sfxVolume = 1.0;

  /// Master volume multiplier for music (0..1).
  double musicVolume = 1.0;

  String? _currentTrack;
  Future<void> _musicQueue = Future<void>.value();
  bool _musicPaused = false;

  /// Plays through [output] using the given name -> asset path maps.
  GameAudio(
    AudioOutput output, {
    this.sounds = const {},
    this.tracks = const {},
  }) : _output = output;

  /// Validates names but makes no sound.
  GameAudio.silent({this.sounds = const {}, this.tracks = const {}})
    : _output = null;

  /// Builds a loading-pipeline step for selected named sounds and tracks.
  ///
  /// Only the requested names are preloaded, so long music tracks stay lazy
  /// unless the scene needs them immediately. Outputs may implement
  /// [AudioPreloadOutput] and [AudioWarmupOutput] independently; unsupported
  /// capabilities are skipped.
  GameLoadStep preloadStep({
    required String id,
    String label = 'Preparing audio',
    Iterable<String> sounds = const [],
    Iterable<String> tracks = const [],
    List<String> dependsOn = const [],
    double weight = 1,
    int warmupPlayers = 0,
  }) {
    if (warmupPlayers < 0) {
      throw ArgumentError.value(warmupPlayers, 'warmupPlayers');
    }
    final soundNames = List<String>.unmodifiable(sounds);
    final trackNames = List<String>.unmodifiable(tracks);
    return GameLoadStep(
      id: id,
      label: label,
      dependsOn: dependsOn,
      weight: weight,
      run: (context, progress) async {
        context.cancellation.throwIfCancelled();
        final soundPaths = <String>{
          for (final name in soundNames) _lookup(this.sounds, name, 'sound'),
        }.toList(growable: false);
        final trackPaths = <String>{
          for (final name in trackNames) _lookup(this.tracks, name, 'track'),
        }.toList(growable: false);
        final paths = <String>{
          ...soundPaths,
          ...trackPaths,
        }.toList(growable: false);
        final output = _output;
        if (paths.isNotEmpty && output is AudioPreloadOutput) {
          await (output as AudioPreloadOutput).preloadSounds(paths);
          if (warmupPlayers == 0 ||
              soundPaths.isEmpty ||
              output is! AudioWarmupOutput) {
            progress.report(1);
          } else {
            progress.report(.7);
          }
        }
        if (paths.isNotEmpty &&
            warmupPlayers > 0 &&
            soundPaths.isNotEmpty &&
            output is AudioWarmupOutput) {
          await (output as AudioWarmupOutput).warmupSounds(
            soundPaths,
            playerCount: warmupPlayers,
          );
        }
        context.cancellation.throwIfCancelled();
        progress.report(1);
      },
    );
  }

  /// The track started by the last [music] call, or null.
  String? get currentTrack => _currentTrack;

  /// Plays the sound registered as [name] at [volume] (times [sfxVolume]).
  /// Throws an [ArgumentError] listing the known names if [name] is unknown.
  Future<void> sfx(
    String name, {
    double volume = 1.0,
    AudioBus bus = AudioBus.effects,
    int priority = 0,
  }) async {
    final path = _lookup(sounds, name, 'sound');
    await _output?.playSound(
      path,
      volume: volume * sfxVolume,
      bus: bus,
      priority: priority,
    );
  }

  /// Starts the track registered as [name]. Asking for the track that is
  /// already playing does nothing, so scenes can call it on every entry
  /// without restarting the music.
  Future<void> music(
    String name, {
    double volume = 1.0,
    bool loop = true,
  }) async {
    final path = _lookup(tracks, name, 'track');
    // Scene population can run while audioplayers is reporting a transient
    // `stopped` state during a native player/focus handoff. A scene change is
    // not a request to restart the track: restarting here creates an audible
    // gap and can reset the music whenever a menu page is opened. The
    // platform output owns recovery of a genuinely interrupted player.
    if (_currentTrack == name) return;
    _currentTrack = name;
    _musicQueue = _musicQueue.then((_) async {
      if (_currentTrack != name) return;
      try {
        await _output?.playMusic(
          path,
          volume: volume * musicVolume,
          loop: loop,
        );
      } catch (_) {
        if (_currentTrack == name) _currentTrack = null;
        rethrow;
      }
    });
    await _musicQueue;
  }

  /// Crossfades to a named track when backed by [AudioManager].
  /// Outputs without crossfade support start the new track normally.
  Future<void> crossfadeMusic(
    String name, {
    Duration duration = const Duration(milliseconds: 700),
    double volume = 1.0,
    bool loop = true,
  }) async {
    final path = _lookup(tracks, name, 'track');
    if (_currentTrack == name) return;
    _currentTrack = name;
    _musicQueue = _musicQueue.then((_) async {
      if (_currentTrack != name) return;
      final output = _output;
      if (output is AudioManager) {
        await output.crossfadeMusic(
          path,
          duration: duration,
          volume: volume * musicVolume,
          loop: loop,
        );
      } else {
        await output?.playMusic(path, volume: volume * musicVolume, loop: loop);
      }
    });
    await _musicQueue;
  }

  /// Fades out the current track when backed by [AudioManager].
  Future<void> fadeMusicOut({
    Duration duration = const Duration(milliseconds: 500),
  }) async {
    _currentTrack = null;
    _musicQueue = _musicQueue.then((_) async {
      final output = _output;
      if (output is AudioManager) {
        await output.fadeMusicOut(duration: duration);
      } else {
        await output?.stopMusic();
      }
    });
    await _musicQueue;
  }

  /// Stops the music and forgets the current track.
  Future<void> stopMusic() async {
    _musicQueue = _musicQueue.then((_) async {
      await _output?.stopMusic();
      _currentTrack = null;
    });
    await _musicQueue;
  }

  /// Pauses the current music without forgetting it, so [resumeMusic]
  /// continues the same track (an app losing focus must not restart the
  /// theme, nor leave it playing in the background).
  Future<void> pauseMusic() async => _output?.pauseMusic();

  /// Continues music paused by [pauseMusic].
  Future<void> resumeMusic() async {
    if (_currentTrack != null) await _output?.resumeMusic();
  }

  /// Pauses music and active effects as one ordered lifecycle transition.
  Future<void> pauseAll() async {
    _musicPaused = true;
    _musicQueue = _musicQueue.then((_) async {
      await _output?.pauseMusic();
      final lifecycle = _output is AudioLifecycleOutput
          ? _output as AudioLifecycleOutput
          : null;
      await lifecycle?.pauseSounds();
    });
    await _musicQueue;
  }

  /// Resumes audio only after the app is active again.
  Future<void> resumeAll() async {
    _musicPaused = false;
    _musicQueue = _musicQueue.then((_) async {
      if (!_musicPaused) {
        await _output?.resumeMusic();
        final lifecycle = _output is AudioLifecycleOutput
            ? _output as AudioLifecycleOutput
            : null;
        await lifecycle?.resumeSounds();
      }
    });
    await _musicQueue;
  }

  static String _lookup(Map<String, String> map, String name, String kind) {
    final path = map[name];
    if (path != null) return path;
    final known = (map.keys.toList()..sort()).join(', ');
    throw ArgumentError.value(
      name,
      kind,
      'No $kind registered under this name. Known: '
      '${known.isEmpty ? '(none)' : known}.',
    );
  }
}
