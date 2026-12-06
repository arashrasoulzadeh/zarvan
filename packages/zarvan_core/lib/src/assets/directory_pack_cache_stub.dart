import 'dart:typed_data';

import 'remote_pack_client.dart';

/// Native filesystem cache is unavailable on this platform; provide another
/// [ZarvanAssetPackCache], such as an application-specific IndexedDB adapter.
class DirectoryZarvanAssetPackCache implements ZarvanAssetPackCache {
  DirectoryZarvanAssetPackCache(String directory) {
    throw UnsupportedError(
      'DirectoryZarvanAssetPackCache is not supported on this platform: $directory',
    );
  }

  @override
  Future<Uint8List?> read(String contentSha256) =>
      throw UnsupportedError('Filesystem cache unavailable.');

  @override
  Future<void> write(String contentSha256, List<int> bytes) =>
      throw UnsupportedError('Filesystem cache unavailable.');

  @override
  Future<void> remove(String contentSha256) =>
      throw UnsupportedError('Filesystem cache unavailable.');
}
