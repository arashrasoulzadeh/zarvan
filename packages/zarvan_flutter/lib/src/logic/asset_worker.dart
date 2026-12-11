import 'package:zarvan_core/assets_runtime.dart';

import 'asset_worker_stub.dart'
    if (dart.library.io) 'asset_worker_io.dart'
    if (dart.library.js_interop) 'asset_worker_web.dart'
    as platform;

/// Creates the worker implementation for the current Flutter platform.
///
/// Native targets use a Dart isolate. Web uses explicit worker operations,
/// with inline fallback for unavailable browser APIs or callback work.
ZarvanAssetWorker createPlatformZarvanAssetWorker() =>
    platform.createPlatformZarvanAssetWorker();
