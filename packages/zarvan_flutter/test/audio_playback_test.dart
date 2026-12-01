import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:zarvan_core/zarvan_core.dart' show Position;
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('xyz.luan/audioplayers');
  const global = MethodChannel('xyz.luan/audioplayers.global');
  late Directory tmp;
  late AudioCache oldCache;
  late List<MethodCall> calls;
  late List<String> players;

  Future<void> event(String id, String type, [Object? value]) async {
    final done = Completer<void>();
    messenger.handlePlatformMessage(
      'xyz.luan/audioplayers/events/$id',
      const StandardMethodCodec().encodeSuccessEnvelope({
        'event': type,
        'value': value,
      }),
      (_) => done.complete(),
    );
    await done.future;
    await Future<void>.delayed(Duration.zero);
  }

  setUp(() {
    calls = [];
    players = [];
    tmp = Directory.systemTemp.createTempSync('audio_playback_');
    final asset = File('${tmp.path}/tone.wav')..writeAsBytesSync([0, 1, 2, 3]);
    oldCache = AudioCache.instance;
    AudioCache.instance = AudioCache()..loadedFiles['tone.wav'] = asset.uri;
    messenger.setMockMethodCallHandler(global, (_) async => null);
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final args = (call.arguments as Map).cast<String, dynamic>();
      final id = args['playerId'] as String;
      if (call.method == 'create') {
        players.add(id);
        messenger.setMockMethodCallHandler(
          MethodChannel('xyz.luan/audioplayers/events/$id'),
          (_) async => null,
        );
      }
      if (call.method == 'setSourceUrl') {
        scheduleMicrotask(() => event(id, 'audio.onPrepared', true));
      }
      if (call.method == 'getCurrentPosition' || call.method == 'getDuration')
        return 0;
      return null;
    });
  });

  tearDown(() async {
    await Future<void>.delayed(Duration.zero);
    for (final id in players) {
      messenger.setMockMethodCallHandler(
        MethodChannel('xyz.luan/audioplayers/events/$id'),
        null,
      );
    }
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(global, null);
    AudioCache.instance = oldCache;
    tmp.deleteSync(recursive: true);
  });

  test(
    'music forwards volume, loop mode and stop to the persistent player',
    () async {
      final audio = AudioManager();
      await audio.playMusic('tone.wav', volume: 0.4);
      await audio.setMusicVolume(0.2);
      await audio.stopMusic();
      await audio.playMusic('tone.wav', loop: false);
      expect(players, hasLength(1));
      final releases = calls
          .where((c) => c.method == 'setReleaseMode')
          .map((c) => (c.arguments as Map)['releaseMode']);
      expect(
        releases,
        containsAllInOrder(['ReleaseMode.loop', 'ReleaseMode.release']),
      );
      expect(
        calls
            .where((c) => c.method == 'setVolume')
            .map((c) => (c.arguments as Map)['volume']),
        containsAllInOrder([0.4, 0.2, 1.0]),
      );
      expect(calls.where((c) => c.method == 'stop'), isNotEmpty);
      audio.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(calls.where((c) => c.method == 'dispose'), hasLength(1));
    },
  );

  test('crossfades music on a second player and can fade it out', () async {
    final audio = AudioManager();
    await audio.crossfadeMusic(
      'tone.wav',
      duration: Duration.zero,
      volume: 0.6,
    );
    expect(players, hasLength(2));
    expect(
      calls
          .where((c) => c.method == 'setVolume')
          .map((c) => (c.arguments as Map)['volume']),
      contains(0.6),
    );
    await audio.fadeMusicOut(duration: Duration.zero);
    expect(calls.where((c) => c.method == 'stop'), hasLength(4));
    audio.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 10));
  });

  test('crossfade and fade-out ramp volume over time', () async {
    final audio = AudioManager();
    await audio.crossfadeMusic(
      'tone.wav',
      duration: const Duration(milliseconds: 60),
      volume: 0.6,
    );

    final musicVolumes = calls
        .where((c) => c.method == 'setVolume')
        .map((c) => ((c.arguments as Map)['volume'] as num).toDouble())
        .toList();
    expect(musicVolumes, contains(0.6));
    expect(musicVolumes.any((volume) => volume > 0 && volume < 0.6), isTrue);

    calls.clear();
    await audio.fadeMusicOut(duration: const Duration(milliseconds: 60));
    final fadeVolumes = calls
        .where((c) => c.method == 'setVolume')
        .map((c) => ((c.arguments as Map)['volume'] as num).toDouble())
        .toList();
    expect(fadeVolumes, contains(0.0));
    expect(fadeVolumes.any((volume) => volume > 0 && volume < 0.6), isTrue);
    expect(calls.where((c) => c.method == 'stop'), isNotEmpty);
    audio.dispose();
  });

  test(
    'sound buses set mix volume and higher priority replaces a sound',
    () async {
      final audio = AudioManager();
      await audio.setBusVolume(AudioBus.ui, 0.25);
      await audio.playSound('tone.wav', volume: 0.8, bus: AudioBus.ui);
      expect(
        (calls.lastWhere((c) => c.method == 'setVolume').arguments
            as Map)['volume'],
        0.2,
      );

      for (var i = 1; i < 32; i++) {
        await audio.playSound('tone.wav', priority: 0);
      }
      final countAtLimit = players.length;
      await audio.playSound('tone.wav', priority: -1);
      expect(
        players,
        hasLength(countAtLimit),
        reason: 'lower priority is dropped',
      );
      await audio.playSound('tone.wav', priority: 1);
      expect(players, hasLength(countAtLimit + 1));
      audio.dispose();
    },
  );

  test('following positional sound updates pan as source moves', () async {
    final audio = AudioManager();
    final source = Position(50, 0);
    final listener = Position(0, 0);
    await audio.playFollowingSound(
      'tone.wav',
      sourceAt: () => source,
      listenerAt: () => listener,
      maxDistance: 100,
      updateInterval: const Duration(milliseconds: 10),
    );
    final id = players.last;
    source.x = -50;
    await Future<void>.delayed(const Duration(milliseconds: 25));
    expect(
      (calls.lastWhere((c) => c.method == 'setBalance').arguments
          as Map)['balance'],
      -0.5,
    );
    await event(id, 'audio.onComplete');
    audio.dispose();
  });

  test('the idle pool size is configurable and warm-up fills it', () async {
    final audio = AudioManager(maxPoolSize: 12);
    expect(audio.maxPoolSize, 12);
    expect(AudioManager().maxPoolSize, 8);
    await audio.warmupSounds(['tone.wav'], playerCount: 12);
    expect(audio.idlePlayers, 12);
    await audio.warmupSounds(['tone.wav'], playerCount: 5);
    expect(audio.idlePlayers, 12, reason: 'never grows past the pool size');
    await audio.playSound('tone.wav');
    expect(audio.idlePlayers, 11, reason: 'a warm player is reused');
    audio.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 10));
  });

  test(
    'completed sounds reuse players and excess idle players are disposed',
    () async {
      final audio = AudioManager();
      for (var i = 0; i < 9; i++) {
        await audio.playSound('tone.wav', volume: 0.6);
      }
      expect(players, hasLength(10)); // one music player and nine active sounds
      final effects = players.skip(1).toList();
      for (final id in effects) {
        await event(id, 'audio.onComplete');
      }
      expect(
        calls
            .where((c) => c.method == 'dispose')
            .map((c) => (c.arguments as Map)['playerId']),
        [effects.last],
      );
      await audio.playPositionalSound(
        'tone.wav',
        sourceX: 50,
        sourceY: 0,
        listenerX: 0,
        listenerY: 0,
        maxDistance: 100,
        volume: 0.8,
      );
      expect(players, hasLength(10));
      final balance = calls.lastWhere((c) => c.method == 'setBalance');
      expect((balance.arguments as Map)['balance'], 0.5);
      final volume = calls.lastWhere((c) => c.method == 'setVolume');
      expect((volume.arguments as Map)['volume'], 0.4);
      await event(effects[7], 'audio.onComplete');
      audio.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(calls.where((c) => c.method == 'dispose'), hasLength(10));
    },
  );

  test(
    'a rapid burst above the old ceiling still creates every sound',
    () async {
      final audio = AudioManager();
      for (var i = 0; i < 16; i++) {
        await audio.playSound('tone.wav');
      }
      // One persistent music player plus every concurrent SFX player.
      expect(players, hasLength(17));
      audio.dispose();
    },
  );
}
