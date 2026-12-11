import 'dart:async';
import 'dart:collection';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;
import 'package:zarvan_core/assets_runtime.dart';

/// Browser transport for explicit asset verification and decoding operations.
/// Dart closures cannot cross the worker boundary, so arbitrary callbacks use
/// the existing inline implementation. Each request owns a short-lived worker;
/// at most two workers per instance run concurrently.
class WebZarvanAssetWorker
    implements ZarvanAssetWorker, ZarvanAssetOperationWorker {
  /// Disable fallback in browser tests to verify that the transport really
  /// executed rather than silently using the calling thread.
  WebZarvanAssetWorker({this.allowInlineFallback = true});

  /// Whether unavailable browser features or worker startup failures may use
  /// inline execution. Integrity failures never trigger fallback.
  final bool allowInlineFallback;
  static const _inline = InlineZarvanAssetWorker();
  final _waiting = Queue<Completer<void>>();
  var _active = 0;
  var _unavailable = false;

  @override
  Future<T> run<M, T>(M message, FutureOr<T> Function(M) work) =>
      _inline.run(message, work);

  @override
  Future<T> runBytes<M, T>(
    Uint8List bytes,
    M message,
    T Function(Uint8List, M) work,
  ) => _inline.runBytes(bytes, message, work);

  @override
  Future<bool> verifyAssetBytes(Uint8List bytes, int size, String hash) =>
      _perform(
        () => ['verify'.toJS, bytes.toJS, size.toJS, hash.toJS],
        (value) => (value as JSBoolean).toDart,
        () => _inline.verifyBytes(bytes, size, hash),
      );

  @override
  Future<Uint8List> decodeAssetEntry(Uint8List stored, ZarvanAssetEntry entry) =>
      _perform(
        () => [
          'decode'.toJS,
          stored.toJS,
          entry.size.toJS,
          entry.sha256.toJS,
          entry.compression.toJS,
          entry.uncompressedSize.toJS,
        ],
        (value) => (value as JSUint8Array).toDart,
        () => _inline.decodeEntry(stored, entry),
      );

  Future<void> _acquire() {
    if (_active < 2) {
      _active++;
      return Future.value();
    }
    final ready = Completer<void>();
    _waiting.add(ready);
    return ready.future;
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeFirst().complete();
    } else {
      _active--;
    }
  }

  Future<T> _perform<T>(
    List<JSAny?> Function() message,
    T Function(JSAny?) decode,
    Future<T> Function() fallback,
  ) async {
    if (_unavailable) return fallback();
    await _acquire();
    try {
      if (_unavailable) return await fallback();
      try {
        return decode(await _request(message()));
      } on FormatException {
        rethrow;
      } on Object {
        if (!allowInlineFallback) rethrow;
        _unavailable = true;
        return await fallback();
      }
    } finally {
      _release();
    }
  }

  Future<JSAny?> _request(List<JSAny?> message) async {
    final blob = web.Blob(
      <web.BlobPart>[_workerSource.toJS].toJS,
      web.BlobPropertyBag(type: 'application/javascript'),
    );
    final url = web.URL.createObjectURL(blob);
    web.Worker? worker;
    try {
      final instance = web.Worker(url.toJS);
      worker = instance;
      final response = Completer<JSAny?>();
      instance.onmessage = ((web.MessageEvent event) {
        if (response.isCompleted) return;
        try {
          final reply = (event.data as JSArray<JSAny?>).toDart;
          final status = (reply[0] as JSString).toDart;
          if (status == 'ok') {
            response.complete(reply[1]);
          } else if (status == 'invalid') {
            response.completeError(
              FormatException((reply[1] as JSString).toDart),
            );
          } else {
            response.completeError(StateError('Asset worker is unavailable.'));
          }
        } on Object catch (error, stack) {
          if (!response.isCompleted) response.completeError(error, stack);
        }
      }).toJS;
      void handleError(web.Event _) {
        if (!response.isCompleted) {
          response.completeError(StateError('Asset worker transport failed.'));
        }
      }

      instance.onerror = handleError.toJS;
      instance.onmessageerror = handleError.toJS;
      // Structured clone keeps the caller's bytes intact for fallback and
      // archive assembly. The worker transfers the decoded result back.
      instance.postMessage(message.toJS);
      return await response.future.timeout(const Duration(seconds: 60));
    } finally {
      if (worker != null) {
        worker.onmessage = null;
        worker.onerror = null;
        worker.onmessageerror = null;
        worker.terminate();
      }
      web.URL.revokeObjectURL(url);
    }
  }
}

ZarvanAssetWorker createPlatformZarvanAssetWorker({
  bool allowInlineFallback = true,
}) => WebZarvanAssetWorker(allowInlineFallback: allowInlineFallback);

// The message contains only data, never caller-supplied executable code.
// Decompression uses a streaming output-size bound before collecting bytes.
const _workerSource = r'''
async function digest(bytes) {
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
  return Array.from(hash, b => b.toString(16).padStart(2, '0')).join('');
}
async function inflate(bytes, limit) {
  const reader = new Blob([bytes]).stream()
    .pipeThrough(new DecompressionStream('deflate')).getReader();
  const chunks = [];
  let length = 0;
  try {
    while (true) {
      const {done, value} = await reader.read();
      if (done) break;
      length += value.byteLength;
      if (length > limit) throw new Error('Decoded asset exceeds size limit.');
      chunks.push(value);
    }
  } catch (error) {
    await reader.cancel().catch(() => {});
    throw error;
  } finally {
    reader.releaseLock();
  }
  if (length !== limit) throw new Error('Decoded asset size mismatch.');
  const result = new Uint8Array(length);
  let offset = 0;
  for (const chunk of chunks) {
    result.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return result;
}
self.onmessage = async ({data}) => {
  const [op, bytes, size, hash, compression, rawSize] = data;
  if (!self.crypto || !self.crypto.subtle ||
      (op === 'decode' && compression === 'zlib' &&
       typeof DecompressionStream === 'undefined')) {
    self.postMessage(['unavailable', null]);
    return;
  }
  try {
    if (op === 'verify') {
      self.postMessage(['ok', bytes.byteLength === size &&
        await digest(bytes) === hash]);
      return;
    }
    if (op !== 'decode' || bytes.byteLength !== size) {
      throw new Error('Stored asset size mismatch.');
    }
    if (compression !== 'none' && compression !== 'zlib') {
      throw new Error('Unsupported asset compression.');
    }
    const result = compression === 'zlib' ? await inflate(bytes, rawSize) : bytes;
    if (result.byteLength !== rawSize || await digest(result) !== hash) {
      throw new Error('Asset integrity check failed.');
    }
    self.postMessage(['ok', result], [result.buffer]);
  } catch (error) {
    self.postMessage(['invalid', String(error.message || error)]);
  }
};
''';
