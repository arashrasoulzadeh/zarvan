import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'archive.dart';
import 'remote_manifest.dart';
import 'worker.dart';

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
    this.worker = const InlineZarvanAssetWorker(),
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
  final ZarvanAssetWorker worker;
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
      if (identical(_archives[packId], pending)) {
        _archives.remove(packId);
      }
      rethrow;
    }
  }

  /// Drops the retained archive for [packId], without deleting verified chunks
  /// from the configured cache. Existing archive references remain usable.
  /// An in-flight load is not aborted; later requests may open a new archive.
  void releasePack(String packId) => _archives.remove(packId);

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
    await worker.runBytes(
      bytes,
      (size: descriptor.size, hash: descriptor.sha256, id: packId),
      _verifyPackBytes,
    );
    return ZarvanAssetArchive.open(bytes);
  }

  Future<Uint8List> _loadChunk(
    Uri uri,
    int totalSize,
    ZarvanRemotePackChunk chunk,
    String packId,
  ) async {
    var data = await cache.read(chunk.sha256);
    if (data != null && await _isValidChunk(data, chunk)) return data;
    if (data != null) await cache.remove(chunk.sha256);
    final downloaded = await fetchRange(
      uri,
      chunk.offset,
      chunk.length,
      totalSize,
    );
    if (!await _isValidChunk(downloaded, chunk)) {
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
    } finally {
      // Coalesce only active reads. The configured cache owns completed chunks;
      // retaining their futures here would also retain their byte buffers.
      if (identical(_chunksByHash[chunk.sha256], pending)) {
        _chunksByHash.remove(chunk.sha256);
      }
    }
  }

  Future<bool> _isValidChunk(List<int> bytes, ZarvanRemotePackChunk chunk) =>
      worker.runBytes(
        Uint8List.fromList(bytes),
        chunk,
        _verifyChunkBytes,
      );
}

bool _validChunk(List<int> bytes, ZarvanRemotePackChunk chunk) =>
    bytes.length == chunk.length &&
    sha256.convert(bytes).toString() == chunk.sha256;

bool _verifyChunkBytes(Uint8List bytes, ZarvanRemotePackChunk chunk) =>
    _validChunk(bytes, chunk);

typedef _PackValidationMessage = ({int size, String hash, String id});

bool _verifyPackBytes(Uint8List bytes, _PackValidationMessage message) {
  if (bytes.length != message.size ||
      sha256.convert(bytes).toString() != message.hash) {
    throw FormatException(
      'Remote pack integrity check failed for "${message.id}".',
    );
  }
  return true;
}
