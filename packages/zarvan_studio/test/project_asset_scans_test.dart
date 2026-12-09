import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/assets/asset_index.dart';
import 'package:zarvan_studio/src/assets/project_asset_scans.dart';

void main() {
  test('overlapping scans share work; later and explicit scans are fresh', () async {
    final dir = Directory.systemTemp.createTempSync('asset_scans');
    addTearDown(() => dir.deleteSync(recursive: true));
    final result = AssetIndex.scan(dir.path);
    final calls = <Completer<AssetIndex>>[];
    final scans = ProjectAssetScans(scanner: (_) {
      final pending = Completer<AssetIndex>();
      calls.add(pending);
      return pending.future;
    });

    final first = scans.scan(dir.path);
    expect(scans.scan(dir.path), same(first));
    expect(calls, hasLength(1));

    final fresh = scans.scan(dir.path, fresh: true);
    expect(calls, hasLength(2));
    calls[0].complete(result);
    await first;
    expect(scans.scan(dir.path), same(fresh));
    calls[1].complete(result);
    await fresh;

    final later = scans.scan(dir.path);
    expect(calls, hasLength(3));
    calls[2].complete(result);
    expect(await later, same(result));
  });

  test('a failed scan is removed so it can be retried', () async {
    final dir = Directory.systemTemp.createTempSync('asset_scan_retry');
    addTearDown(() => dir.deleteSync(recursive: true));
    var calls = 0;
    final scans = ProjectAssetScans(scanner: (root) async {
      if (++calls == 1) throw StateError('failed scan');
      return AssetIndex.scan(root);
    });

    await expectLater(scans.scan(dir.path), throwsStateError);
    await scans.scan(dir.path);
    expect(calls, 2);
  });
}
