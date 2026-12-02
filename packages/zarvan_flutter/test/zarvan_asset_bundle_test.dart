import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
        },
        assets: {'assets/remote.json': 'scene:room'},
      );
      final httpClient = MockClient((request) async {
        if (request.url.path.endsWith('/manifest.json')) {
          return Response(remoteManifest.toJson(), 200);
        }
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
