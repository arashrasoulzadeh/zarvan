import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:zarvan_core/assets_runtime.dart';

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
    required _RemotePackRequests requests,
    required _RemoteSceneOwners sceneOwners,
    required this.releaseOnSceneExit,
    required ZarvanRemotePackClient packClient,
    required String? scenePackId,
    required _HttpClientOwner clientOwner,
  }) : _requests = requests,
       _sceneOwners = sceneOwners,
       _packClient = packClient,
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
  final _RemotePackRequests _requests;
  final _RemoteSceneOwners _sceneOwners;
  bool _sceneReleased = false;

  /// Whether this fresh scoped view transfers its lifetime to GameRunner
  /// when returned by Scene.createAssetBundle. Shared application-owned views
  /// should leave this false and call [releaseScene] themselves.
  final bool releaseOnSceneExit;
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
    final requests = _RemotePackRequests();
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
        final key = (uri, totalSize);
        final full = requests.fullResponses[key];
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
          requests.fullResponses[key] = response.bodyBytes;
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
      requests: requests,
      sceneOwners: _RemoteSceneOwners(),
      releaseOnSceneExit: false,
      scenePackId: null,
      clientOwner: clientOwner,
    );
  }

  /// Creates a scene-scoped view, sharing the HTTP client and verified chunks.
  /// Cancellation stops this preparation between packs, not shared HTTP reads.
  /// Progress reports completed packs, including archives already in memory.
  /// Each returned view owns its scene archive until [releaseScene]. Set
  /// [releaseOnSceneExit] only when returning a fresh view to GameRunner;
  /// do not reuse that view for another scene load.
  Future<ZarvanRemoteAssetBundle> forScene(
    String? sceneId, {
    GameLoadingCancellation? cancellation,
    void Function(int completed, int total, String packId)? onProgress,
    bool releaseOnSceneExit = false,
  }) async {
    cancellation?.throwIfCancelled();
    final packId = sceneId == null ? null : 'scene:$sceneId';
    if (packId != null && !manifest.packs.containsKey(packId)) {
      throw StateError(
        'No remote asset pack is configured for scene "$sceneId".',
      );
    }
    final ids = ['shared', if (packId != null) packId];
    final task = loadingController?.begin('Loading scene assets');
    if (task != null) remoteLoadingState.begin(task, ids);
    var acquired = false;
    try {
      for (var index = 0; index < ids.length; index++) {
        cancellation?.throwIfCancelled();
        final id = ids[index];
        if (id == packId) {
          _sceneOwners.acquire(id);
          acquired = true;
        }
        await _loadPack(id);
        cancellation?.throwIfCancelled();
        if (task != null) remoteLoadingState.complete(task, id);
        onProgress?.call(index + 1, ids.length, id);
      }
      cancellation?.throwIfCancelled();
    } on Object {
      if (acquired) _releaseScenePack(packId!);
      rethrow;
    } finally {
      if (task != null) {
        remoteLoadingState.end(task);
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
      requests: _requests,
      sceneOwners: _sceneOwners,
      releaseOnSceneExit: releaseOnSceneExit,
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
          await _loadPack(ids[index]);
          context.cancellation.throwIfCancelled();
          progress.report((index + 1) / ids.length);
        }
        context.cancellation.throwIfCancelled();
      },
    );
  }

  @override
  Future<ByteData> load(String key) async {
    final packId = manifest.assets[key];
    if (_sceneReleased && packId == _scenePackId) {
      throw StateError('Scene asset pack has been released.');
    }
    if (packId == null || (packId != 'shared' && packId != _scenePackId)) {
      return baseBundle.load(key);
    }
    final tracker = loadingController;
    final load = () async {
      final archive = await _loadPack(packId);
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

  Future<ZarvanAssetArchive> _loadPack(String packId) async {
    final descriptor = manifest.packs[packId];
    if (descriptor == null) return _packClient.loadPack(packId);
    final key = (manifestUri.resolve(descriptor.url), descriptor.size);
    _requests.begin(key);
    try {
      return await _packClient.loadPack(packId);
    } finally {
      _requests.end(key);
    }
  }

  /// Drops the retained archive without deleting verified cached chunks.
  /// Existing views can reopen it on demand. Does not abort active requests
  /// or dispose decoded assets.
  void releasePack(String packId) => _packClient.releasePack(packId);

  /// Ends this view's scene archive ownership. The last owner releases the
  /// archive, but the verified chunk cache, shared pack and HTTP client remain
  /// available. Existing byte references remain valid. Repeated calls are
  /// harmless; subsequent raw reads of this view's scene pack fail.
  void releaseScene() {
    final id = _scenePackId;
    if (id == null || _sceneReleased) return;
    _sceneReleased = true;
    _releaseScenePack(id);
  }

  void _releaseScenePack(String id) {
    if (_sceneOwners.release(id)) _packClient.releasePack(id);
  }

  /// Closes the HTTP client created by [fromUri]. Injected clients remain owned
  /// by their caller. Call this after the game and its scoped views are done.
  void close() {
    _clientOwner.close();
  }
}

// A server that ignores Range may send a whole pack. Reuse that buffer
// while callers assemble the pack, but do not keep an extra archive forever.
class _RemotePackRequests {
  final fullResponses = <(Uri, int), Uint8List>{};
  final _active = <(Uri, int), int>{};

  void begin((Uri, int) key) {
    _active[key] = (_active[key] ?? 0) + 1;
  }

  void end((Uri, int) key) {
    final remaining = _active[key]! - 1;
    if (remaining > 0) {
      _active[key] = remaining;
    } else {
      _active.remove(key);
      fullResponses.remove(key);
    }
  }
}

class _RemoteSceneOwners {
  final _owners = <String, int>{};

  void acquire(String id) => _owners[id] = (_owners[id] ?? 0) + 1;

  bool release(String id) {
    final count = _owners[id]!;
    if (count > 1) {
      _owners[id] = count - 1;
      return false;
    }
    _owners.remove(id);
    return true;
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
  final _tasks = <LoadingTask, _RemotePackProgress>{};

  void begin(LoadingTask task, List<String> packIds) {
    _tasks[task] = _RemotePackProgress(packIds.toSet());
  }

  void report(String packId, int complete, int total) {
    if (total <= 0) return;
    final fraction = (complete / total).clamp(0, 1).toDouble();
    for (final entry in _tasks.entries.toList()) {
      if (_tasks.containsKey(entry.key)) {
        entry.value.report(entry.key, packId, fraction);
      }
    }
  }

  void complete(LoadingTask task, String packId) {
    _tasks[task]?.report(task, packId, 1);
  }

  void end(LoadingTask task) => _tasks.remove(task);
}

class _RemotePackProgress {
  _RemotePackProgress(this.expectedPacks);

  final Set<String> expectedPacks;
  final _progress = <String, double>{};

  void report(LoadingTask task, String packId, double fraction) {
    if (!expectedPacks.contains(packId)) return;
    if (fraction < (_progress[packId] ?? 0)) return;
    _progress[packId] = fraction;
    final progress =
        expectedPacks.fold<double>(0, (sum, id) => sum + (_progress[id] ?? 0)) /
        expectedPacks.length;
    task.report(label: 'Downloading assets', progress: progress);
  }
}

Uint8List _decodeRemoteAssetEntry(
  Uint8List stored,
  ZarvanAssetEntry metadata,
) => ZarvanAssetArchive.decodeEntry(metadata, stored);
