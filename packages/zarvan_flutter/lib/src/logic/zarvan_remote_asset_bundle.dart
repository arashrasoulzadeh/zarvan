import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:zarvan_assets/zarvan_assets_runtime.dart';

import 'asset_worker.dart';
import 'loading_controller.dart';
import 'loading_pipeline.dart';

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
    required this.worker,
    required this.loadingController,
    required this.remoteLoadingState,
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
  final ZarvanAssetWorker worker;
  final LoadingController? loadingController;
  final _RemoteLoadingState remoteLoadingState;
  final ZarvanRemotePackClient _packClient;
  final String? _scenePackId;
  final _HttpClientOwner _clientOwner;

  /// Fetches the newest remote manifest. On failure, [fallbackManifestJson]
  /// may supply a last-known-good manifest; chunk bytes remain in [cache].
  /// Pass a scene's [LoadingController] to show slow asset work in the shared
  /// delayed loading overlay.
  static Future<ZarvanRemoteAssetBundle> fromUri({
    required Uri manifestUri,
    required AssetBundle baseBundle,
    ZarvanAssetPackCache? cache,
    ZarvanAssetWorker? worker,
    LoadingController? loadingController,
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
    final actualWorker = worker ?? createPlatformZarvanAssetWorker();
    final fullResponses = <String, Uint8List>{};
    final remoteLoadingState = _RemoteLoadingState();
    final packClient = ZarvanRemotePackClient(
      manifest: parsed,
      manifestUri: manifestUri,
      cache: actualCache,
      worker: actualWorker,
      maxParallelChunks: maxParallelChunks,
      onChunkProgress: (packId, complete, total) {
        onChunkProgress?.call(packId, complete, total);
        remoteLoadingState.report(packId, complete, total);
      },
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
      worker: actualWorker,
      loadingController: loadingController,
      remoteLoadingState: remoteLoadingState,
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
    final loadPacks = () async {
      await _packClient.loadPack('shared');
      if (packId != null) await _packClient.loadPack(packId);
    };
    final tracker = loadingController;
    if (tracker == null) {
      await loadPacks();
    } else {
      final task = tracker.begin('Loading scene assets');
      remoteLoadingState.begin(task, ['shared', if (packId != null) packId]);
      try {
        await loadPacks();
      } finally {
        remoteLoadingState.end();
        task.finish();
      }
    }
    return ZarvanRemoteAssetBundle._(
      baseBundle: baseBundle,
      manifestUri: manifestUri,
      manifest: manifest,
      client: client,
      cache: cache,
      worker: worker,
      loadingController: loadingController,
      remoteLoadingState: remoteLoadingState,
      packClient: _packClient,
      scenePackId: packId,
      clientOwner: _clientOwner,
    );
  }

  /// Creates a loading-pipeline step that downloads and verifies remote packs
  /// ahead of a later scene switch. The step shares the same pack client and
  /// chunk cache as this bundle, so a subsequent [forScene] can reuse the
  /// prepared archives without requesting their bytes again.
  GameLoadStep preloadStep({
    required String id,
    required Iterable<String> packIds,
    String label = 'Preloading remote asset packs',
    List<String> dependsOn = const [],
    double weight = 1,
  }) {
    final ids = List<String>.unmodifiable(packIds.toSet());
    return GameLoadStep(
      id: id,
      label: label,
      dependsOn: dependsOn,
      weight: weight,
      failurePolicy: GameLoadFailurePolicy.continuePipeline,
      run: (context, progress) async {
        context.cancellation.throwIfCancelled();
        if (ids.isEmpty) {
          progress.report(1);
          return;
        }
        for (var index = 0; index < ids.length; index++) {
          context.cancellation.throwIfCancelled();
          await _packClient.loadPack(ids[index]);
          progress.report((index + 1) / ids.length);
        }
        context.cancellation.throwIfCancelled();
      },
    );
  }

  @override
  Future<ByteData> load(String key) async {
    final packId = manifest.assets[key];
    if (packId == null || (packId != 'shared' && packId != _scenePackId)) {
      return baseBundle.load(key);
    }
    final tracker = loadingController;
    final load = () async {
      final archive = await _packClient.loadPack(packId);
      final metadata = archive.entries[key]!;
      final bytes = await worker.runBytes(
        archive.storedBytes(key),
        metadata,
        _decodeRemoteAssetEntry,
      );
      return ByteData.sublistView(bytes);
    };
    return tracker == null ? load() : tracker.track('Loading asset', load);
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

class _RemoteLoadingState {
  LoadingTask? activeTask;
  Set<String> _expectedPacks = {};
  final Map<String, double> _progress = {};

  void begin(LoadingTask task, List<String> packIds) {
    activeTask = task;
    _expectedPacks = packIds.toSet();
    _progress.clear();
  }

  void report(String packId, int complete, int total) {
    if (total <= 0 || !_expectedPacks.contains(packId)) return;
    _progress[packId] = (complete / total).clamp(0, 1).toDouble();
    final progress =
        _expectedPacks.fold<double>(
          0,
          (sum, id) => sum + (_progress[id] ?? 0),
        ) /
        _expectedPacks.length;
    activeTask?.report(label: 'Downloading assets', progress: progress);
  }

  void end() {
    activeTask = null;
    _expectedPacks = {};
    _progress.clear();
  }
}

Uint8List _decodeRemoteAssetEntry(
  Uint8List stored,
  ZarvanAssetEntry metadata,
) => ZarvanAssetArchive.decodeEntry(metadata, stored);
