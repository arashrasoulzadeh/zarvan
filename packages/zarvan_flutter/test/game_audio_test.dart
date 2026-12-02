import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:zarvan_core/zarvan_core.dart';

class _Recorder implements AudioOutput {
  final calls = <String>[];
  @override
  Future<void> playSound(
    String assetPath, {
    double volume = 1.0,
    AudioBus bus = AudioBus.effects,
    int priority = 0,
  }) async => calls.add('sfx $assetPath $volume $bus $priority');
  @override
  Future<void> playMusic(
    String assetPath, {
    double volume = 1.0,
    bool loop = true,
  }) async => calls.add('music $assetPath $volume $loop');
  @override
  Future<void> stopMusic() async => calls.add('stop');
  @override
  Future<void> pauseMusic() async => calls.add('pause');
  @override
  Future<void> resumeMusic() async => calls.add('resume');
}

class _PreloadRecorder extends _Recorder
    implements AudioPreloadOutput, AudioWarmupOutput {
  final preloaded = <String>[];
  final warmed = <String>[];
  int? playerCount;

  @override
  Future<void> preloadSounds(Iterable<String> assetPaths) async {
    preloaded.addAll(assetPaths);
  }

  @override
  Future<void> warmupSounds(
    Iterable<String> assetPaths, {
    int playerCount = 3,
  }) async {
    warmed.addAll(assetPaths);
    this.playerCount = playerCount;
  }
}

class _AudioScene extends Scene {
  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {}
}

void main() {
  GameAudio make(_Recorder r) => GameAudio(
    r,
    sounds: {'jump': 'sfx/jump.wav'},
    tracks: {'theme': 'music/theme.mp3', 'boss': 'music/boss.mp3'},
  );

  test('names resolve to asset paths with master volumes applied', () async {
    final r = _Recorder();
    final audio = make(r)
      ..sfxVolume = 0.5
      ..musicVolume = 0.5;
    await audio.sfx('jump', volume: 0.5);
    await audio.music('theme', loop: false);
    expect(r.calls, [
      'sfx sfx/jump.wav 0.25 AudioBus.effects 0',
      'music music/theme.mp3 0.5 false',
    ]);
  });

  test(
    'pause and resume keep the track; resume is a no-op with none',
    () async {
      final r = _Recorder();
      final audio = make(r);
      await audio.resumeMusic();
      expect(r.calls, isEmpty);
      await audio.music('theme');
      await audio.pauseMusic();
      await audio.resumeMusic();
      expect(audio.currentTrack, 'theme');
      expect(r.calls.skip(1), ['pause', 'resume']);
    },
  );

  test('asking for the playing track does not restart it', () async {
    final r = _Recorder();
    final audio = make(r);
    await audio.music('theme');
    await audio.music('theme');
    await audio.music('boss');
    expect(r.calls.where((c) => c.startsWith('music')), hasLength(2));
    expect(audio.currentTrack, 'boss');
    await audio.stopMusic();
    expect(audio.currentTrack, isNull);
    await audio.music('boss');
    expect(r.calls.where((c) => c.startsWith('music')), hasLength(3));
  });

  test('sfx forwards its bus and priority', () async {
    final r = _Recorder();
    await make(r).sfx('jump', bus: AudioBus.ui, priority: 5);
    expect(r.calls, ['sfx sfx/jump.wav 1.0 AudioBus.ui 5']);
  });

  test('crossfade and fade-out have a fallback for basic outputs', () async {
    final r = _Recorder();
    final audio = make(r);
    await audio.crossfadeMusic('boss');
    await audio.fadeMusicOut(duration: Duration.zero);
    expect(r.calls, ['music music/boss.mp3 1.0 true', 'stop']);
    expect(audio.currentTrack, isNull);
  });

  test(
    'unknown names throw listing the known ones, even when silent',
    () async {
      final audio = GameAudio.silent(sounds: {'jump': 'x'});
      await audio.sfx('jump');
      expect(
        () => audio.sfx('jmup'),
        throwsA(
          isA<ArgumentError>().having((e) => '$e', 'msg', contains('jump')),
        ),
      );
      expect(() => audio.music('theme'), throwsArgumentError);
    },
  );

  test('AudioManager can be used as the output', () {
    expect(<AudioManager>[], isA<List<AudioOutput>>());
  });

  test(
    'preloadStep warms only selected names and reports completion',
    () async {
      final output = _PreloadRecorder();
      final audio = GameAudio(
        output,
        sounds: {'jump': 'sfx/jump.wav', 'confirm': 'sfx/confirm.wav'},
        tracks: {'cave': 'music/cave.mp3', 'menu': 'music/menu.mp3'},
      );
      final network = GameNetwork();
      final context = GameLoadingContext(
        scene: _AudioScene(),
        world: World(width: 20, height: 20),
        gameState: GameState(),
        assetBundle: rootBundle,
        network: network,
        cancellation: GameLoadingCancellation(),
      );
      double? reported;
      final step = audio.preloadStep(
        id: 'audio',
        sounds: const ['jump', 'confirm'],
        tracks: const ['cave'],
        warmupPlayers: 2,
      );

      await step.run(
        context,
        GameLoadingStepProgress((value) => reported = value),
      );

      expect(output.preloaded, [
        'sfx/jump.wav',
        'sfx/confirm.wav',
        'music/cave.mp3',
      ]);
      expect(output.warmed, ['sfx/jump.wav', 'sfx/confirm.wav']);
      expect(output.playerCount, 2);
      expect(reported, 1);
      network.dispose();
    },
  );
}
