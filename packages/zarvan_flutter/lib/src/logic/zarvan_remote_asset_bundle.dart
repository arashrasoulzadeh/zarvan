import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:zarvan_assets/zarvan_assets_runtime.dart';

/// Downloads indexed packs over HTTP range requests and falls back to a base
/// Flutter bundle for unmapped assets. Inject a persistent cache for offline
/// reuse; [MemoryZarvanAssetPackCache] is the web-safe default.
class ZarvanRemoteAssetBundle extends CachingAssetBundle {
  ZarvanRemoteAssetBundle._({
    required this.baseBundle,
    required this.manifestUri,
    required this.manifest,
    required this.client,
    required this.cache,
    required ZarvanRemotePackClient packClient,
    required String? scenePackId,
    required _HttpClientOwner clientOwner,
  }) : _packClient = packClient,
       _scenePackId = scenePackId,
       _clientOwner = clientOwner;

  final AssetBundle baseBundle;
  final Uri manifestUri;
  final ZarvanRemoteAssetManifest manifest;
  final http.Client client;
  final ZarvanAssetPackCache cache;
  final ZarvanRemotePackClient _packClient;
  final String? _scenePackId;
  final _HttpClientOwner _clientOwner;

  /// Fetches the newest remote manifest. On failure, [fallbackManifestJson]
  /// may supply a last-known-good manifest; chunk bytes remain in [cache].
  static Future<ZarvanRemoteAssetBundle> fromUri({
    required Uri manifestUri,
    required AssetBundle baseBundle,
    ZarvanAssetPackCache? cache,
    http.Client? client,
    int maxParallelChunks = 4,
    String? fallbackManifestJson,
    void Function(String packId, int complete, int total)? onChunkProgress,
  }) async {
    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    final clientOwner = _HttpClientOwner(httpClient, ownsClient);
    late String manifestJson;
    try {
      final response = await httpClient.get(manifestUri);
      if (response.statusCode != 200) {
        throw StateError('Manifest request returned ${response.statusCode}.');
      }
      manifestJson = response.body;
    } on Object {
      if (fallbackManifestJson == null) {
        if (ownsClient) httpClient.close();
        rethrow;
      }
      manifestJson = fallbackManifestJson;
    }
    final parsed = ZarvanRemoteAssetManifest.fromJson(manifestJson);
    final actualCache = cache ?? MemoryZarvanAssetPackCache();
    final fullResponses = <String, Uint8List>{};
    final packClient = ZarvanRemotePackClient(
      manifest: parsed,
      manifestUri: manifestUri,
      cache: actualCache,
      maxParallelChunks: maxParallelChunks,
      onChunkProgress: onChunkProgress,
      fetchRange: (uri, offset, length, totalSize) async {
        final full = fullResponses[uri.toString()];
        if (full != null) return full.sublist(offset, offset + length);
        final lastByte = offset + length - 1;
        final response = await httpClient.get(
          uri,
          headers: {'Range': 'bytes=$offset-$lastByte'},
        );
        if (response.statusCode == 206) {
          final contentRange = response.headers['content-range'];
          if (contentRange != null &&
              !RegExp(
                '^bytes $offset-$lastByte/(?:$totalSize|\\*)\$',
              ).hasMatch(contentRange)) {
            throw FormatException('Unexpected Content-Range: $contentRange');
          }
          return response.bodyBytes;
        }
        if (response.statusCode == 200 &&
            response.bodyBytes.length == totalSize) {
          fullResponses[uri.toString()] = response.bodyBytes;
          return response.bodyBytes.sublist(offset, offset + length);
        }
        throw StateError('Pack range request returned ${response.statusCode}.');
      },
    );
    return ZarvanRemoteAssetBundle._(
      baseBundle: baseBundle,
      manifestUri: manifestUri,
      manifest: parsed,
      client: httpClient,
      cache: actualCache,
      packClient: packClient,
      scenePackId: null,
      clientOwner: clientOwner,
    );
  }

  /// Creates a scene-scoped view, sharing the HTTP client and verified chunks.
  Future<ZarvanRemoteAssetBundle> forScene(String? sceneId) async {
    final packId = sceneId == null ? null : 'scene:$sceneId';
    if (packId != null && !manifest.packs.containsKey(packId)) {
      throw StateError(
        'No remote asset pack is configured for scene "$sceneId".',
      );
    }
    await _packClient.loadPack('shared');
    if (packId != null) await _packClient.loadPack(packId);
    return ZarvanRemoteAssetBundle._(
      baseBundle: baseBundle,
      manifestUri: manifestUri,
      manifest: manifest,
      client: client,
      cache: cache,
      packClient: _packClient,
      scenePackId: packId,
      clientOwner: _clientOwner,
    );
  }

  @override
  Future<ByteData> load(String key) async {
    final packId = manifest.assets[key];
    if (packId == null || (packId != 'shared' && packId != _scenePackId)) {
      return baseBundle.load(key);
    }
    final archive = await _packClient.loadPack(packId);
    return ByteData.sublistView(archive.read(key));
  }

  /// Closes the HTTP client created by [fromUri]. Injected clients remain owned
  /// by their caller. Call this after the game and its scoped views are done.
  void close() {
    _clientOwner.close();
  }
}

class _HttpClientOwner {
  _HttpClientOwner(this.client, this.ownsClient);
  final http.Client client;
  final bool ownsClient;
  bool _closed = false;

  void close() {
    if (!_closed && ownsClient) client.close();
    _closed = true;
  }
}
