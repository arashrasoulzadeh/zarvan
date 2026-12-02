import 'package:zarvan_assets/zarvan_assets_runtime.dart';

import 'asset_worker_stub.dart'
    if (dart.library.io) 'asset_worker_io.dart'
    as platform;

/// Creates the worker implementation for the current Flutter platform.
///
/// Native targets use a Dart isolate. Web currently uses the inline fallback;
/// its dedicated Web Worker implementation is a separate follow-up.
ZarvanAssetWorker createPlatformZarvanAssetWorker() =>
    platform.createPlatformZarvanAssetWorker();
