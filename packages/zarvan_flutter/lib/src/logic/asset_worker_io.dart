import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:zarvan_assets/zarvan_assets_runtime.dart';

/// Native worker backed by a short-lived Dart isolate per work item.
class IsolateZarvanAssetWorker implements ZarvanAssetWorker {
  const IsolateZarvanAssetWorker();

  @override
  Future<T> run<M, T>(M message, FutureOr<T> Function(M message) work) =>
      Isolate.run<T>(() => work(message));

  @override
  Future<T> runBytes<M, T>(
    Uint8List bytes,
    M message,
    T Function(Uint8List bytes, M message) work,
  ) {
    final transferable = TransferableTypedData.fromList([bytes]);
    return Isolate.run<T>(
      () => work(transferable.materialize().asUint8List(), message),
    );
  }
}

ZarvanAssetWorker createPlatformZarvanAssetWorker() =>
    const IsolateZarvanAssetWorker();
