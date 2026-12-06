import 'dart:io';

import 'archive.dart';

/// File helpers kept separate from the platform-neutral archive reader.
class ZarvanAssetArchiveFile {
  const ZarvanAssetArchiveFile._();

  static Future<ZarvanAssetArchive> open(String path) async =>
      ZarvanAssetArchive.open(await File(path).readAsBytes());

  static Future<void> write(String path, Map<String, List<int>> files) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(ZarvanAssetArchive.encode(files), flush: true);
  }
}
