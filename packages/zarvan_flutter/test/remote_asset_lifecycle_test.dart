import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  test('remote scene cancellation and independent progress tracking', () async {
    final archives = {
      for (final id in ['shared', 'room', 'other'])
        id: ZarvanAssetArchive.encode({
          'assets/$id.txt': id.codeUnits,
        }),
    };
    final manifest = ZarvanRemoteAssetManifest(
      packs: {
        for (final entry in archives.entries)
          if (entry.key == 'shared')
            'shared': _descriptor(entry.key, entry.value)
          else
            'scene:${entry.key}': _descriptor(entry.key, entry.value),
      },
      assets: {
        'assets/shared.txt': 'shared',
        'assets/room.txt': 'scene:room',
        'assets/other.txt': 'scene:other',
      },
    );
    final roomStarted = Completer<void>();
    final allowRoom = Completer<void>();
    final requests = <String>[];
    final http = MockClient((request) async {
      final file = request.url.pathSegments.last;
      if (file == 'manifest.json') return Response(manifest.toJson(), 200);
      final id = file.split('.').first;
      requests.add(id);
      if (id == 'room' && !roomStarted.isCompleted) {
        roomStarted.complete();
        await allowRoom.future;
      }
      return Response.bytes(archives[id]!, 206);
    });
    addTearDown(http.close);
    final tracker = LoadingController(enabled: false);
    addTearDown(tracker.dispose);
    final root = await ZarvanRemoteAssetBundle.fromUri(
      manifestUri: Uri.parse('https://cdn.example/manifest.json'),
      baseBundle: rootBundle,
      loadingController: tracker,
      client: http,
    );

    final cancellation = GameLoadingCancellation();
    await expectLater(
      root.forScene(
        'room',
        cancellation: cancellation,
        onProgress: (completed, total, id) => cancellation.cancel(),
      ),
      throwsA(isA<GameLoadingCancelledException>()),
    );
    expect(requests, ['shared']);
    expect(tracker.activeCount, 0);

    final roomProgress = <double>[];
    void collect() {
      if (tracker.tasks.isNotEmpty) {
        final progress = tracker.tasks.first.progress;
        if (progress != null) roomProgress.add(progress);
      }
    }

    tracker.addListener(collect);
    final roomFuture = root.forScene('room');
    await roomStarted.future;
    expect(tracker.tasks.single.progress, 0.5);
    final otherProgress = <int>[];
    await root.forScene(
      'other',
      onProgress: (completed, total, id) => otherProgress.add(completed),
    );
    expect(otherProgress, [1, 2]);
    expect(tracker.activeCount, 1);
    expect(tracker.tasks.single.progress, 0.5);
    allowRoom.complete();
    final room = await roomFuture;
    expect(roomProgress, contains(1.0));
    expect(tracker.activeCount, 0);
    tracker.removeListener(collect);

    root.releasePack('scene:room');
    expect((await room.load('assets/room.txt')).getUint8(0), 'r'.codeUnitAt(0));
    expect(requests.where((id) => id == 'room').length, 1);
  });
  test('remote scene archives release after the last owner and cancelled load', () async {
    final shared = ZarvanAssetArchive.encode({});
    final room = ZarvanAssetArchive.encode({'assets/room.txt': [7]});
    final descriptor = _descriptor('room', room);
    final manifest = ZarvanRemoteAssetManifest(
      packs: {'shared': _descriptor('shared', shared), 'scene:room': descriptor},
      assets: {'assets/room.txt': 'scene:room'},
    );
    final cache = MemoryZarvanAssetPackCache();
    var roomRequests = 0;
    final http = MockClient((request) async {
      final file = request.url.pathSegments.last;
      if (file == 'manifest.json') return Response(manifest.toJson(), 200);
      if (file == 'room.zarvanasset') {
        roomRequests++;
        return Response.bytes(room, 206);
      }
      return Response.bytes(shared, 206);
    });
    addTearDown(http.close);
    final root = await ZarvanRemoteAssetBundle.fromUri(
      manifestUri: Uri.parse('https://cdn.example/manifest.json'),
      baseBundle: rootBundle,
      cache: cache,
      worker: const InlineZarvanAssetWorker(),
      client: http,
    );

    final first = await root.forScene('room');
    final second = await root.forScene('room');
    expect(first.releaseOnSceneExit, isFalse);
    first.releaseScene();
    first.releaseScene();
    await expectLater(first.load('assets/room.txt'), throwsStateError);
    await cache.remove(descriptor.chunks.single.sha256);
    expect((await second.load('assets/room.txt')).getUint8(0), 7);
    expect(roomRequests, 1);
    second.releaseScene();

    final cancellation = GameLoadingCancellation();
    await expectLater(
      root.forScene(
        'room',
        cancellation: cancellation,
        onProgress: (completed, total, id) {
          if (id == 'scene:room') cancellation.cancel();
        },
      ),
      throwsA(isA<GameLoadingCancelledException>()),
    );
    expect(roomRequests, 2);
    await cache.remove(descriptor.chunks.single.sha256);
    final third = await root.forScene('room', releaseOnSceneExit: true);
    expect(third.releaseOnSceneExit, isTrue);
    expect((await third.load('assets/room.txt')).getUint8(0), 7);
    expect(roomRequests, 3);
    third.releaseScene();
  });

  test('full HTTP responses are reused only during active pack reads', () async {
    final bytes = ZarvanAssetArchive.encode({
      'assets/shared.txt': List<int>.generate(120, (i) => i),
    });
    final chunks = <ZarvanRemotePackChunk>[];
    const chunkSize = 32;
    for (var offset = 0; offset < bytes.length; offset += chunkSize) {
      final end = (offset + chunkSize).clamp(0, bytes.length);
      chunks.add(
        ZarvanRemotePackChunk(
          offset: offset,
          length: end - offset,
          sha256: sha256.convert(bytes.sublist(offset, end)).toString(),
        ),
      );
    }
    final manifest = ZarvanRemoteAssetManifest(
      packs: {
        'shared': ZarvanRemotePackDescriptor(
          url: 'https://cdn.example/shared.zarvanasset',
          size: bytes.length,
          sha256: sha256.convert(bytes).toString(),
          chunks: chunks,
        ),
      },
      assets: {'assets/shared.txt': 'shared'},
    );
    final cache = MemoryZarvanAssetPackCache();
    var corrupt = true;
    var requests = 0;
    final http = MockClient((request) async {
      if (request.url.path.endsWith('/manifest.json')) {
        return Response(manifest.toJson(), 200);
      }
      requests++;
      return Response.bytes(
        corrupt ? List<int>.filled(bytes.length, 0) : bytes,
        200,
      );
    });
    addTearDown(http.close);
    final root = await ZarvanRemoteAssetBundle.fromUri(
      manifestUri: Uri.parse('https://cdn.example/manifest.json'),
      baseBundle: rootBundle,
      cache: cache,
      client: http,
      maxParallelChunks: 1,
    );
    await expectLater(root.forScene(null), throwsFormatException);
    expect(requests, 1);

    corrupt = false;
    final first = await root.forScene(null);
    expect(requests, 2, reason: 'failed full response must not poison retry');
    expect(
      (await first.load('assets/shared.txt')).getUint8(119),
      119,
    );
    expect(requests, 2, reason: 'one response serves every chunk');

    root.releasePack('shared');
    for (final chunk in chunks) {
      await cache.remove(chunk.sha256);
    }
    await root.forScene(null);
    expect(requests, 3, reason: 'released responses must not bypass cache');
  });
}

ZarvanRemotePackDescriptor _descriptor(String id, List<int> bytes) {
  final hash = sha256.convert(bytes).toString();
  return ZarvanRemotePackDescriptor(
    url: 'https://cdn.example/$id.zarvanasset',
    size: bytes.length,
    sha256: hash,
    chunks: [
      ZarvanRemotePackChunk(offset: 0, length: bytes.length, sha256: hash),
    ],
  );
}
