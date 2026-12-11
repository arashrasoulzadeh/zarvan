import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

class _Bundle extends CachingAssetBundle {
  _Bundle(this.files);
  final Map<String, List<int>> files;
  final loads = <String>[];

  @override
  Future<ByteData> load(String key) async {
    loads.add(key);
    final bytes = files[key];
    if (bytes == null) throw FlutterError('missing $key');
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

class _RemoteTestScene extends Scene {
  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {}
}

void main() {
  test(
    'loads shared and selected scene files and falls back to loose assets',
    () async {
      final sharedPack = ZarvanAssetArchive.encode({
        'assets/shared.json': [1],
      });
      final roomPack = ZarvanAssetArchive.encode({
        'assets/room.json': [2],
      });
      final birdPack = ZarvanAssetArchive.encode({
        'assets/birds.json': [4],
      });
      final source = _Bundle({
        'assets/packs/catalog.json': utf8.encode(
          jsonEncode({
            'version': 1,
            'packs': {
              'shared': 'assets/packs/shared.zarvanasset',
              'scene:room': 'assets/packs/room.zarvanasset',
              'group:birds': 'assets/packs/groups/birds.zarvanasset',
            },
            'assets': {
              'assets/shared.json': 'shared',
              'assets/room.json': 'scene:room',
              'assets/birds.json': 'group:birds',
            },
          }),
        ),
        'assets/packs/shared.zarvanasset': sharedPack,
        'assets/packs/room.zarvanasset': roomPack,
        'assets/packs/groups/birds.zarvanasset': birdPack,
        'assets/loose.json': [3],
      });

      final root = await ZarvanPackAssetBundle.tryLoad(source);
      final bundle = await root!.forScene('room');
      expect(
        source.loads,
        isNot(contains('assets/packs/groups/birds.zarvanasset')),
      );
      expect((await bundle.load('assets/shared.json')).getUint8(0), 1);
      expect((await bundle.load('assets/room.json')).getUint8(0), 2);
      expect((await bundle.load('assets/birds.json')).getUint8(0), 4);
      expect(source.loads, contains('assets/packs/groups/birds.zarvanasset'));
      expect((await bundle.load('assets/loose.json')).getUint8(0), 3);
    },
  );

  test('preloads and retains every local pack when requested', () async {
    final packs = <String, String>{
      'shared': 'assets/packs/shared.zarvanasset',
      'scene:room': 'assets/packs/room.zarvanasset',
    };
    final files = <String, List<int>>{
      for (final entry in packs.entries)
        entry.value: ZarvanAssetArchive.encode({}),
    };
    final assets = <String, String>{};
    for (var i = 0; i < 6; i++) {
      final id = 'group:g$i';
      final path = 'assets/packs/groups/g$i.zarvanasset';
      final asset = 'assets/g$i.json';
      packs[id] = path;
      assets[asset] = id;
      files[path] = ZarvanAssetArchive.encode({
        asset: [i],
      });
    }
    files['assets/packs/catalog.json'] = utf8.encode(
      jsonEncode({'version': 1, 'packs': packs, 'assets': assets}),
    );
    final source = _Bundle(files);
    final root = await ZarvanPackAssetBundle.tryLoad(source);
    final bundle = await root!.forScene('room');

    final stats = await bundle.preloadAll();
    bundle.releaseScene();
    final otherView = await root.forScene('room');

    expect(stats.packCount, packs.length);
    expect(stats.byteLength, greaterThan(0));
    for (var i = 0; i < 6; i++) {
      expect(source.loads, contains('assets/packs/groups/g$i.zarvanasset'));
      expect((await otherView.load('assets/g$i.json')).getUint8(0), i);
    }
    expect(
      source.loads.where((path) => path.endsWith('.zarvanasset')).length,
      packs.length,
    );
  });

  test('local pack loads retry after failure and explicit release', () async {
    const shared = 'assets/packs/shared.zarvanasset';
    const room = 'assets/packs/room.zarvanasset';
    const asset = 'assets/room.json';
    final source = _Bundle({
      'assets/packs/catalog.json': utf8.encode(
        jsonEncode({
          'version': 1,
          'packs': {'shared': shared, 'scene:room': room},
          'assets': {asset: 'scene:room'},
        }),
      ),
      shared: ZarvanAssetArchive.encode({}),
    });
    final root = (await ZarvanPackAssetBundle.tryLoad(source))!;
    await expectLater(root.forScene('room'), throwsA(isA<FlutterError>()));
    source.files[room] = ZarvanAssetArchive.encode({asset: [7]});
    final scene = await root.forScene('room');
    expect((await scene.load(asset)).getUint8(0), 7);
    root.releasePack('scene:room');
    expect((await scene.load(asset)).getUint8(0), 7);
    expect(source.loads.where((path) => path == shared).length, 1);
    expect(source.loads.where((path) => path == room).length, 3);
  });

  test('cancelled scene preparation stops before the next pack', () async {
    const shared = 'assets/packs/shared.zarvanasset';
    const room = 'assets/packs/room.zarvanasset';
    final source = _Bundle({
      'assets/packs/catalog.json': utf8.encode(
        jsonEncode({
          'version': 1,
          'packs': {'shared': shared, 'scene:room': room},
          'assets': {},
        }),
      ),
      shared: ZarvanAssetArchive.encode({}),
      room: ZarvanAssetArchive.encode({}),
    });
    final root = (await ZarvanPackAssetBundle.tryLoad(source))!;
    final cancellation = GameLoadingCancellation();
    await expectLater(
      root.forScene(
        'room',
        cancellation: cancellation,
        onProgress: (label) {
          if (label == 'Loaded shared asset pack') cancellation.cancel();
        },
      ),
      throwsA(isA<GameLoadingCancelledException>()),
    );
    expect(source.loads, isNot(contains(room)));
    await root.forScene('room');
    expect(source.loads.where((path) => path == shared).length, 1);
    expect(source.loads, contains(room));
  });

  test('local scene archives release only after the last owner exits', () async {
    const shared = 'assets/packs/shared.zarvanasset';
    const room = 'assets/packs/room.zarvanasset';
    const asset = 'assets/room.json';
    final source = _Bundle({
      'assets/packs/catalog.json': utf8.encode(
        jsonEncode({
          'version': 1,
          'packs': {'shared': shared, 'scene:room': room},
          'assets': {asset: 'scene:room'},
        }),
      ),
      shared: ZarvanAssetArchive.encode({}),
      room: ZarvanAssetArchive.encode({asset: [7]}),
    });
    final root = (await ZarvanPackAssetBundle.tryLoad(source))!;
    final first = await root.forScene('room');
    final second = await root.forScene('room');
    first.releaseScene();
    first.releaseScene();
    await expectLater(first.load(asset), throwsStateError);
    expect((await second.load(asset)).getUint8(0), 7);
    expect(source.loads.where((path) => path == room).length, 1);
    second.releaseScene();

    final cancellation = GameLoadingCancellation();
    await expectLater(
      root.forScene(
        'room',
        cancellation: cancellation,
        onProgress: (label) {
          if (label == 'Loaded scene:room asset pack') cancellation.cancel();
        },
      ),
      throwsA(isA<GameLoadingCancelledException>()),
    );
    final third = await root.forScene('room');
    expect((await third.load(asset)).getUint8(0), 7);
    expect(source.loads.where((path) => path == room).length, 3);
    expect(source.loads.where((path) => path == shared).length, 1);
    third.releaseScene();
  });

  test('returns null when an old project has no pack catalog', () async {
    expect(await ZarvanPackAssetBundle.tryLoad(_Bundle({})), isNull);
  });

  test(
    'persists remote chunks through the cross-platform cache adapter',
    () async {
      SharedPreferences.setMockInitialValues({});
      final cache = await SharedPreferencesZarvanAssetPackCache.create();
      final hash = List.filled(64, 'a').join();
      await cache.write(hash, [4, 5, 6]);
      expect(await cache.read(hash), orderedEquals([4, 5, 6]));
      await cache.remove(hash);
      expect(await cache.read(hash), isNull);
    },
  );

  test(
    'downloads remote pack ranges and serves packed files with fallback',
    () async {
      final packBytes = ZarvanAssetArchive.encode({
        'assets/remote.json': utf8.encode('{"value":7}'),
      });
      const chunkSize = 32;
      final chunks = <ZarvanRemotePackChunk>[];
      for (var offset = 0; offset < packBytes.length; offset += chunkSize) {
        final data = packBytes.sublist(
          offset,
          (offset + chunkSize).clamp(0, packBytes.length),
        );
        chunks.add(
          ZarvanRemotePackChunk(
            offset: offset,
            length: data.length,
            sha256: sha256.convert(data).toString(),
          ),
        );
      }
      final remoteManifest = ZarvanRemoteAssetManifest(
        packs: {
          'shared': ZarvanRemotePackDescriptor(
            url: 'https://cdn.example/game/shared.zarvanasset',
            size: packBytes.length,
            sha256: sha256.convert(packBytes).toString(),
            chunks: chunks,
          ),
          'scene:room': ZarvanRemotePackDescriptor(
            url: 'https://cdn.example/game/room.zarvanasset',
            size: packBytes.length,
            sha256: sha256.convert(packBytes).toString(),
            chunks: chunks,
          ),
          'scene:next': ZarvanRemotePackDescriptor(
            url: 'https://cdn.example/game/next.zarvanasset',
            size: packBytes.length,
            sha256: sha256.convert(packBytes).toString(),
            chunks: chunks,
          ),
        },
        assets: {'assets/remote.json': 'scene:room'},
      );
      var rangeRequests = 0;
      final httpClient = MockClient((request) async {
        if (request.url.path.endsWith('/manifest.json')) {
          return Response(remoteManifest.toJson(), 200);
        }
        rangeRequests++;
        final match = RegExp(
          r'^bytes=(\d+)-(\d+)$',
        ).firstMatch(request.headers['range']!);
        final start = int.parse(match![1]!);
        final end = int.parse(match[2]!);
        return Response.bytes(
          packBytes.sublist(start, end + 1),
          206,
          headers: {'content-range': 'bytes $start-$end/${packBytes.length}'},
        );
      });
      final remote = await ZarvanRemoteAssetBundle.fromUri(
        manifestUri: Uri.parse('https://cdn.example/game/manifest.json'),
        baseBundle: _Bundle({
          'assets/loose.json': [9],
        }),
        cache: MemoryZarvanAssetPackCache(),
        client: httpClient,
      );
      addTearDown(remote.close);

      final network = GameNetwork();
      final context = GameLoadingContext(
        scene: _RemoteTestScene(),
        world: World(width: 20, height: 20),
        gameState: GameState(),
        assetBundle: rootBundle,
        network: network,
        cancellation: GameLoadingCancellation(),
      );
      var progress = 0.0;
      await remote
          .preloadStep(id: 'prefetch-next', packIds: ['scene:next'])
          .run(context, GameLoadingStepProgress((value) => progress = value));
      expect(progress, 1);
      final requestsAfterPreload = rangeRequests;
      expect(requestsAfterPreload, greaterThan(0));

      await remote.forScene('next');
      expect(rangeRequests, requestsAfterPreload);

      final optionalPrefetch = remote.preloadStep(
        id: 'optional-prefetch-missing',
        packIds: const ['scene:missing'],
      );
      expect(
        optionalPrefetch.failurePolicy,
        GameLoadFailurePolicy.continuePipeline,
      );
      network.dispose();

      final sceneBundle = await remote.forScene('room');
      expect(
        utf8.decode(
          (await sceneBundle.load('assets/remote.json')).buffer.asUint8List(),
        ),
        '{"value":7}',
      );
      expect((await sceneBundle.load('assets/loose.json')).getUint8(0), 9);
    },
  );
}
