import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'remote_pack_client.dart';

/// Persistent content-addressed chunk cache for native and server targets.
class DirectoryZarvanAssetPackCache implements ZarvanAssetPackCache {
  DirectoryZarvanAssetPackCache(String directory)
    : _directory = Directory(p.absolute(directory));

  final Directory _directory;

  File _file(String hash) {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) {
      throw FormatException('Invalid cache key "$hash".');
    }
    return File(p.join(_directory.path, '$hash.chunk'));
  }

  @override
  Future<Uint8List?> read(String contentSha256) async {
    final file = _file(contentSha256);
    if (!file.existsSync()) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> write(String contentSha256, List<int> bytes) async {
    await _directory.create(recursive: true);
    final target = _file(contentSha256);
    final temporary = File('${target.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(target.path);
  }

  @override
  Future<void> remove(String contentSha256) async {
    final file = _file(contentSha256);
    if (file.existsSync()) await file.delete();
  }
}
