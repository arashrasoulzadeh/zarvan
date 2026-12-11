import 'package:zarvan_core/assets_runtime.dart';

ZarvanAssetWorker createPlatformZarvanAssetWorker({
  bool allowInlineFallback = true,
}) =>
    const InlineZarvanAssetWorker();
