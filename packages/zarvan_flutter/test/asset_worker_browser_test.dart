import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/assets_runtime.dart';
import 'package:zarvan_flutter/src/logic/asset_worker.dart';
import 'package:zarvan_flutter/src/logic/asset_worker_stub.dart'
    if (dart.library.js_interop) 'package:zarvan_flutter/src/logic/asset_worker_web.dart'
    as browser;

void main() {
  test('browser transport verifies and decodes without inline fallback', () async {
    final worker = browser.createPlatformZarvanAssetWorker(
      allowInlineFallback: false,
    );
    expect(createPlatformZarvanAssetWorker(), isA<ZarvanAssetOperationWorker>());
    final bytes = Uint8List.fromList(List<int>.filled(4096, 42));
    final hash = sha256.convert(bytes).toString();
    final stored = Uint8List.fromList([
      120, 156, 237, 193, 1, 13, 0, 0, 0, 194, 160, 62, 239, 31,
      208, 30, 14, 40, 0, 0, 0, 224, 221, 0, 155, 30, 160, 31,
    ]);
    final compressed = ZarvanAssetEntry(
      'compressed', 0, stored.length, bytes.length, 'zlib', hash,
    );
    final plain = ZarvanAssetEntry(
      'plain', 0, bytes.length, bytes.length, 'none', hash,
    );
    final results = await Future.wait([
      worker.verifyBytes(bytes, bytes.length, hash),
      worker.verifyBytes(bytes, bytes.length, '0' * 64),
      worker.decodeEntry(stored, compressed),
      worker.decodeEntry(bytes, plain),
    ]);
    expect(results, [true, false, bytes, bytes]);
    expect(bytes.length, 4096);
    await expectLater(
      worker.decodeEntry(stored, ZarvanAssetEntry(
        'too-large', 0, stored.length, 64, 'zlib', hash,
      )),
      throwsFormatException,
    );
    await expectLater(
      worker.decodeEntry(bytes, ZarvanAssetEntry(
        'corrupt', 0, bytes.length, bytes.length, 'none', '0' * 64,
      )),
      throwsFormatException,
    );
  }, skip: !kIsWeb);
}
