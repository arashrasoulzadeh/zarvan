import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:zarvan_core/zarvan_core.dart';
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
