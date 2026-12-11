import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zarvan_core/assets_runtime.dart';

class _OperationWorker implements ZarvanAssetWorker, ZarvanAssetOperationWorker {
  final calls = <String>[];

  @override
  Future<bool> verifyAssetBytes(Uint8List bytes, int size, String hash) async {
    calls.add('verify');
    return bytes.length == size && sha256.convert(bytes).toString() == hash;
  }

  @override
  Future<Uint8List> decodeAssetEntry(Uint8List stored, ZarvanAssetEntry entry) async {
    calls.add('decode');
    return ZarvanAssetArchive.decodeEntry(entry, stored);
  }

  @override
  Future<T> run<M, T>(M message, FutureOr<T> Function(M) work) async =>
      throw StateError('Operation must not use a callback.');

  @override
  Future<T> runBytes<M, T>(
    Uint8List bytes, M message, T Function(Uint8List, M) work,
  ) async => throw StateError('Operation must not use a callback.');
}

void main() {
  test('explicit operations preserve inline fallback and worker dispatch', () async {
    final specialized = _OperationWorker();
    final bytes = Uint8List.fromList(List<int>.filled(4096, 42));
    final hash = sha256.convert(bytes).toString();
    final archive = ZarvanAssetArchive.open(
      ZarvanAssetArchive.encode({'asset': bytes}),
    );
    final entry = archive.entries['asset']!;
    final stored = archive.storedBytes('asset');
    expect(entry.compression, 'zlib');
    for (final worker in <ZarvanAssetWorker>[
      const InlineZarvanAssetWorker(),
      specialized,
    ]) {
      expect(await worker.verifyBytes(bytes, bytes.length, hash), isTrue);
      expect(await worker.verifyBytes(bytes, bytes.length + 1, hash), isFalse);
      expect(await worker.verifyBytes(bytes, bytes.length, '0' * 64), isFalse);
      expect(await worker.decodeEntry(stored, entry), bytes);
      await expectLater(worker.decodeEntry(Uint8List(0), entry), throwsFormatException);
    }
    expect(specialized.calls, ['verify', 'verify', 'verify', 'decode', 'decode']);
  });
}
