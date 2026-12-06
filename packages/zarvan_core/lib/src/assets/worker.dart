import 'dart:async';
import 'dart:typed_data';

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
