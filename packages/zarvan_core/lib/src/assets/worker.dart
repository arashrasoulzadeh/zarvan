import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'archive.dart';

/// Runs CPU-heavy asset work away from the caller's event loop.
///
/// Platform integrations can provide a native isolate, a Web Worker, or an
/// inline implementation. Work callbacks must be self-contained and use only
/// values supported by the selected platform's worker transport.
abstract interface class ZarvanAssetWorker {
  Future<T> run<M, T>(M message, FutureOr<T> Function(M message) work);

  /// Runs work on bytes without sending unrelated bundle or scene state.
  Future<T> runBytes<M, T>(
    Uint8List bytes,
    M message,
    T Function(Uint8List bytes, M message) work,
  );
}

/// Optional operation-based worker contract for transports such as browser
/// workers, which cannot transfer arbitrary Dart closures.
abstract interface class ZarvanAssetOperationWorker {
  /// Verifies the complete byte length and SHA-256 digest.
  Future<bool> verifyAssetBytes(Uint8List bytes, int size, String hash);

  /// Decodes one payload with the same size, compression and integrity checks
  /// as [ZarvanAssetArchive.decodeEntry].
  Future<Uint8List> decodeAssetEntry(Uint8List stored, ZarvanAssetEntry entry);
}

/// Dispatches explicit operations to a capable worker. Existing callback-based
/// workers continue to receive self-contained operations through runBytes.
extension ZarvanAssetWorkerOperations on ZarvanAssetWorker {
  /// Checks the length and digest of a downloaded chunk or assembled pack.
  Future<bool> verifyBytes(Uint8List bytes, int size, String hash) {
    final worker = this;
    if (worker is ZarvanAssetOperationWorker) {
      return (worker as ZarvanAssetOperationWorker).verifyAssetBytes(
        bytes, size, hash,
      );
    }
    return runBytes(bytes, (size: size, hash: hash), _verifyBytes);
  }

  /// Decompresses and verifies one stored archive entry.
  Future<Uint8List> decodeEntry(Uint8List stored, ZarvanAssetEntry entry) {
    final worker = this;
    if (worker is ZarvanAssetOperationWorker) {
      return (worker as ZarvanAssetOperationWorker).decodeAssetEntry(stored, entry);
    }
    return runBytes(stored, entry, _decodeEntry);
  }
}

bool _verifyBytes(Uint8List bytes, ({int size, String hash}) metadata) =>
    bytes.length == metadata.size &&
    sha256.convert(bytes).toString() == metadata.hash;

Uint8List _decodeEntry(Uint8List stored, ZarvanAssetEntry entry) =>
    ZarvanAssetArchive.decodeEntry(entry, stored);

/// Inline fallback for hosts without a background worker implementation.
class InlineZarvanAssetWorker implements ZarvanAssetWorker {
  const InlineZarvanAssetWorker();

  @override
  Future<T> run<M, T>(M message, FutureOr<T> Function(M message) work) =>
      Future<T>.sync(() => work(message));

  @override
  Future<T> runBytes<M, T>(
    Uint8List bytes,
    M message,
    T Function(Uint8List bytes, M message) work,
  ) =>
      Future<T>.sync(() => work(bytes, message));
}
