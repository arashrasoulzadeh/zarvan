import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zarvan_core/assets.dart';

void main() {
  test('incremental packing rebuilds only changed or damaged packs', () async {
    final root = await Directory.systemTemp.createTemp('asset_incremental_');
    addTearDown(() => root.delete(recursive: true));
    final assets = Directory('${root.path}/assets')..createSync();
    File('${assets.path}/a.txt').writeAsStringSync('a');
    File('${assets.path}/b.txt').writeAsStringSync('b');
    File('${root.path}/zarvan.assets.yaml').writeAsStringSync('''
version: 1
shared: [assets/a.txt]
scenes:
  room: [assets/b.txt]
''');
    final reused = <String, bool>{};
    Future<void> build() async {
      reused.clear();
      await const ZarvanAssetPackBuilder().build(
        projectRoot: root.path,
        onPack: (path, hit) => reused[path] = hit,
      );
    }

    await build();
    expect(reused.values, everyElement(isFalse));
    await build();
    expect(reused.values, everyElement(isTrue));
    File('${assets.path}/b.txt').writeAsStringSync('changed');
    await build();
    expect(reused['assets/packs/shared.zarvanasset'], isTrue);
    expect(reused['assets/packs/scenes/room.zarvanasset'], isFalse);
    File(
      '${root.path}/assets/packs/shared.zarvanasset',
    ).writeAsStringSync('damaged');
    await build();
    expect(reused['assets/packs/shared.zarvanasset'], isFalse);
    expect(reused['assets/packs/scenes/room.zarvanasset'], isTrue);
  });

  test(
    'archive encoding is deterministic, aligned, and selectively readable',
    () {
      final files = <String, List<int>>{
        'assets/large.txt': List<int>.filled(4096, 65),
        'assets/raw.bin': [1, 2, 3, 4, 5],
      };
      final first = ZarvanAssetArchive.encode(files);
      final second = ZarvanAssetArchive.encode(files);
      expect(first, orderedEquals(second));

      final archive = ZarvanAssetArchive.open(first);
      expect(
        archive.entries.values.every((entry) => entry.offset % 16 == 0),
        isTrue,
      );
      expect(archive.entries['assets/large.txt']!.compression, 'zlib');
      expect(
        archive.read('assets/large.txt'),
        orderedEquals(files['assets/large.txt']!),
      );
      expect(
        archive.read('assets/raw.bin'),
        orderedEquals(files['assets/raw.bin']!),
      );
    },
  );

  test('archive rejects bad magic and verifies entry hashes', () {
    final bytes = ZarvanAssetArchive.encode({
      'a.bin': [1, 2, 3],
    });
    final corruptMagic = [...bytes]..[0] = 0;
    expect(() => ZarvanAssetArchive.open(corruptMagic), throwsFormatException);

    final archive = ZarvanAssetArchive.open(bytes);
    final entry = archive.entries['a.bin']!;
    final corruptedPayload = [...bytes]..[entry.offset] = 8;
    expect(
      () => ZarvanAssetArchive.open(corruptedPayload).read('a.bin'),
      throwsFormatException,
    );
  });

  test(
    'manifest rejects duplicate ownership and builder makes scene packs',
    () async {
      expect(
        () => ZarvanAssetManifest.fromYaml('''
version: 1
shared: [assets/a.bin]
scenes:
  room: [assets/a.bin]
'''),
        throwsFormatException,
      );

      final temp = await Directory.systemTemp.createTemp('zarvan-assets-');
      addTearDown(() => temp.delete(recursive: true));
      final source = File('${temp.path}/assets/room.json')
        ..createSync(recursive: true);
      await source.writeAsString('{"scene":"room"}');
      await File(
        '${temp.path}/assets/common.json',
      ).writeAsString('{"shared":true}');
      await File('${temp.path}/zarvan.assets.yaml').writeAsString('''
version: 1
shared: [assets/common.json]
scenes:
  room: [assets/room.json]
''');

      final outputs = await const ZarvanAssetPackBuilder().build(
        projectRoot: temp.path,
      );
      expect(outputs, contains('assets/packs/shared.zarvanasset'));
      expect(outputs, contains('assets/packs/scenes/room.zarvanasset'));
      final sceneArchive = await ZarvanAssetArchiveFile.open(
        '${temp.path}/assets/packs/scenes/room.zarvanasset',
      );
      expect(
        sceneArchive.read('assets/room.json'),
        orderedEquals('{"scene":"room"}'.codeUnits),
      );

      final before = await File(
        '${temp.path}/assets/packs/shared.zarvanasset',
      ).lastModified();
      await Future<void>.delayed(const Duration(milliseconds: 15));
      await const ZarvanAssetPackBuilder().build(projectRoot: temp.path);
      final after = await File(
        '${temp.path}/assets/packs/shared.zarvanasset',
      ).lastModified();
      expect(after, before);

      final remotePath = await const ZarvanRemoteAssetManifestBuilder().build(
        projectRoot: temp.path,
        baseUri: Uri.parse('https://cdn.example/game/packs/'),
        chunkSize: 64,
      );
      final remote = ZarvanRemoteAssetManifest.fromJson(
        await File('${temp.path}/$remotePath').readAsString(),
      );
      expect(remote.packs.keys, containsAll(['shared', 'scene:room']));
      expect(
        remote.packs['shared']!.url,
        startsWith('https://cdn.example/game/packs/'),
      );
      expect(
        remote.packs.values.every(
          (pack) =>
              pack.chunks.fold<int>(0, (sum, chunk) => sum + chunk.length) ==
              pack.size,
        ),
        isTrue,
      );
    },
  );

  test('builder creates independently loadable lazy asset groups', () async {
    final temp = await Directory.systemTemp.createTemp('zarvan-asset-groups-');
    addTearDown(() => temp.delete(recursive: true));
    final image = File('${temp.path}/assets/packed/atlas.webp')
      ..createSync(recursive: true);
    await image.writeAsBytes([1, 2, 3]);
    await File(
      '${temp.path}/assets/packed/atlas.json',
    ).writeAsString('{"regions":{"tile":{"x":0,"y":0,"width":1,"height":1}}}');
    await File('${temp.path}/zarvan.assets.yaml').writeAsString('''
version: 1
shared: []
scenes:
  room: []
groups:
  birds: [assets/packed/atlas.webp]
''');

    final outputs = await const ZarvanAssetPackBuilder().build(
      projectRoot: temp.path,
    );
    expect(outputs, contains('assets/packs/groups/birds.zarvanasset'));
    final catalog =
        jsonDecode(
              await File(
                '${temp.path}/assets/packs/catalog.json',
              ).readAsString(),
            )
            as Map<String, dynamic>;
    expect(
      catalog['packs']['group:birds'],
      'assets/packs/groups/birds.zarvanasset',
    );
    expect(catalog['assets']['assets/packed/atlas.webp'], 'group:birds');
    expect(catalog['assets']['assets/packed/atlas.json'], 'group:birds');
    final archive = ZarvanAssetArchive.open(
      await File(
        '${temp.path}/assets/packs/groups/birds.zarvanasset',
      ).readAsBytes(),
    );
    expect(archive.read('assets/packed/atlas.webp'), orderedEquals([1, 2, 3]));
    expect(
      utf8.decode(archive.read('assets/packed/atlas.json')),
      contains('"regions"'),
    );
  });

  test(
    'remote pack client verifies ranges and reuses cached chunks offline',
    () async {
      final archiveBytes = ZarvanAssetArchive.encode({
        'assets/remote.txt': List<int>.filled(500, 66),
      });
      const chunkSize = 64;
      final chunks = <ZarvanRemotePackChunk>[];
      for (var offset = 0; offset < archiveBytes.length; offset += chunkSize) {
        final bytes = archiveBytes.sublist(
          offset,
          (offset + chunkSize).clamp(0, archiveBytes.length),
        );
        chunks.add(
          ZarvanRemotePackChunk(
            offset: offset,
            length: bytes.length,
            sha256: sha256.convert(bytes).toString(),
          ),
        );
      }
      final descriptor = ZarvanRemotePackDescriptor(
        url: 'https://cdn.example/shared.zarvanasset',
        size: archiveBytes.length,
        sha256: sha256.convert(archiveBytes).toString(),
        chunks: chunks,
      );
      final manifest = ZarvanRemoteAssetManifest(
        packs: {'shared': descriptor},
        assets: {'assets/remote.txt': 'shared'},
      );
      final cache = MemoryZarvanAssetPackCache();
      var fetchCount = 0;
      final client = ZarvanRemotePackClient(
        manifest: manifest,
        manifestUri: Uri.parse('https://cdn.example/manifest.json'),
        cache: cache,
        maxParallelChunks: 3,
        fetchRange: (uri, offset, length, total) async {
          fetchCount++;
          expect(total, archiveBytes.length);
          return archiveBytes.sublist(offset, offset + length);
        },
      );
      final loaded = await client.loadPack('shared');
      expect(
        loaded.read('assets/remote.txt'),
        orderedEquals(List<int>.filled(500, 66)),
      );
      expect(fetchCount, chunks.length);
      expect(await client.loadPack('shared'), same(loaded));

      client.releasePack('shared');
      final reopened = await client.loadPack('shared');
      expect(reopened, isNot(same(loaded)));
      expect(
        reopened.read('assets/remote.txt'),
        loaded.read('assets/remote.txt'),
      );
      expect(fetchCount, chunks.length, reason: 'verified chunks stay cached');

      client.releasePack('shared');
      for (final chunk in chunks) {
        await cache.remove(chunk.sha256);
      }
      final previousFetches = fetchCount;
      await client.loadPack('shared');
      expect(
        fetchCount,
        greaterThan(previousFetches),
        reason: 'completed chunk futures must not bypass cache eviction',
      );

      final offlineClient = ZarvanRemotePackClient(
        manifest: manifest,
        manifestUri: Uri.parse('https://cdn.example/manifest.json'),
        cache: cache,
        fetchRange: (uri, offset, length, total) => throw StateError('offline'),
      );
      final cached = await offlineClient.loadPack('shared');
      expect(
        cached.read('assets/remote.txt'),
        orderedEquals(List<int>.filled(500, 66)),
      );

      final corruptClient = ZarvanRemotePackClient(
        manifest: manifest,
        manifestUri: Uri.parse('https://cdn.example/manifest.json'),
        cache: MemoryZarvanAssetPackCache(),
        fetchRange: (uri, offset, length, total) async =>
            List<int>.filled(length, 0),
      );
      expect(corruptClient.loadPack('shared'), throwsFormatException);
    },
  );
}
