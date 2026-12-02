import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'archive.dart';
import 'remote_manifest.dart';

/// Fetches a byte range from a remote pack URL. Returned bytes must match the
/// requested range length; HTTP adapters should validate status and range.
typedef ZarvanPackRangeFetcher =
    Future<List<int>> Function(Uri uri, int offset, int length, int totalSize);

/// Content-addressed chunk store. Implementations may persist on disk or in an
/// application-specific cache.
abstract interface class ZarvanAssetPackCache {
  Future<Uint8List?> read(String contentSha256);
  Future<void> write(String contentSha256, List<int> bytes);
  Future<void> remove(String contentSha256);
}

/// In-memory cache suitable for web sessions and tests.
class MemoryZarvanAssetPackCache implements ZarvanAssetPackCache {
  final Map<String, Uint8List> _items = {};

  @override
  Future<Uint8List?> read(String contentSha256) async {
    final bytes = _items[contentSha256];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  @override
  Future<void> write(String contentSha256, List<int> bytes) async {
    _items[contentSha256] = Uint8List.fromList(bytes);
  }

  @override
  Future<void> remove(String contentSha256) async =>
      _items.remove(contentSha256);
}

/// Downloads, caches, assembles, and validates indexed remote asset packs.
class ZarvanRemotePackClient {
  ZarvanRemotePackClient({
    required this.manifest,
    required this.manifestUri,
    required this.fetchRange,
    required this.cache,
    this.maxParallelChunks = 4,
    this.onChunkProgress,
  }) {
    if (maxParallelChunks < 1) {
      throw ArgumentError.value(maxParallelChunks, 'maxParallelChunks');
    }
  }

  final ZarvanRemoteAssetManifest manifest;
  final Uri manifestUri;
  final ZarvanPackRangeFetcher fetchRange;
  final ZarvanAssetPackCache cache;
  final int maxParallelChunks;
  final void Function(String packId, int complete, int total)? onChunkProgress;
  final Map<String, Future<ZarvanAssetArchive>> _archives = {};
  final Map<String, Future<Uint8List>> _chunksByHash = {};

  /// Loads one pack, reusing independently verified cached chunks.
  Future<ZarvanAssetArchive> loadPack(String packId) async {
    final pending = _archives.putIfAbsent(packId, () => _loadPack(packId));
    try {
      return await pending;
    } on Object {
      _archives.remove(packId);
      rethrow;
    }
  }

  Future<ZarvanAssetArchive> _loadPack(String packId) async {
    final descriptor = manifest.packs[packId];
    if (descriptor == null) throw StateError('Unknown remote pack "$packId".');
    final uri = manifestUri.resolve(descriptor.url);
    final chunks = List<Uint8List?>.filled(descriptor.chunks.length, null);
    var completed = 0;
    for (
      var start = 0;
      start < descriptor.chunks.length;
      start += maxParallelChunks
    ) {
      final end = (start + maxParallelChunks).clamp(
        0,
        descriptor.chunks.length,
      );
      await Future.wait([
        for (var index = start; index < end; index++)
          () async {
            final chunk = descriptor.chunks[index];
            final data = await _loadSharedChunk(
              uri,
              descriptor.size,
              chunk,
              packId,
            );
            if (!_validChunk(data, chunk)) {
              throw FormatException(
                'Cached chunk metadata conflicts for "$packId" at ${chunk.offset}.',
              );
            }
            chunks[index] = data;
            completed++;
            onChunkProgress?.call(packId, completed, descriptor.chunks.length);
          }(),
      ]);
    }
    final output = BytesBuilder(copy: false);
    for (final chunk in chunks) {
      output.add(chunk!);
    }
    final bytes = output.takeBytes();
    if (bytes.length != descriptor.size ||
        sha256.convert(bytes).toString() != descriptor.sha256) {
      throw FormatException(
        'Remote pack integrity check failed for "$packId".',
      );
    }
    return ZarvanAssetArchive.open(bytes);
  }

  Future<Uint8List> _loadChunk(
    Uri uri,
    int totalSize,
    ZarvanRemotePackChunk chunk,
    String packId,
  ) async {
    var data = await cache.read(chunk.sha256);
    if (data != null && _validChunk(data, chunk)) return data;
    if (data != null) await cache.remove(chunk.sha256);
    final downloaded = await fetchRange(
      uri,
      chunk.offset,
      chunk.length,
      totalSize,
    );
    if (!_validChunk(downloaded, chunk)) {
      throw FormatException(
        'Remote chunk integrity check failed for "$packId" at ${chunk.offset}.',
      );
    }
    data = Uint8List.fromList(downloaded);
    await cache.write(chunk.sha256, data);
    return data;
  }

  Future<Uint8List> _loadSharedChunk(
    Uri uri,
    int totalSize,
    ZarvanRemotePackChunk chunk,
    String packId,
  ) async {
    final pending = _chunksByHash.putIfAbsent(
      chunk.sha256,
      () => _loadChunk(uri, totalSize, chunk, packId),
    );
    try {
      return await pending;
    } on Object {
      _chunksByHash.remove(chunk.sha256);
      rethrow;
    }
  }
}

bool _validChunk(List<int> bytes, ZarvanRemotePackChunk chunk) =>
    bytes.length == chunk.length &&
    sha256.convert(bytes).toString() == chunk.sha256;
