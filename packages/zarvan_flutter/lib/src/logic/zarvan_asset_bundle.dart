import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:zarvan_core/assets_runtime.dart';

import 'asset_worker.dart';
import 'loading_controller.dart';
import 'loading_pipeline.dart';

/// Reads assets from indexed ZARVAN packs and falls back to the app bundle.
/// A project without the catalog keeps its legacy loose-asset behavior.
class ZarvanPackAssetBundle extends CachingAssetBundle {
  ZarvanPackAssetBundle._(
    this.baseBundle,
    this._packs,
    this._assetPackIds,
    this._cache,
    this._scenePackId,
    this._worker,
    this._loadingController,
  );

  static const String defaultCatalogPath = 'assets/packs/catalog.json';
  static const int maxCachedLazyPacks = 4;
  final AssetBundle baseBundle;
  final Map<String, String> _packs;
  final Map<String, String> _assetPackIds;
  final _LocalPackCache _cache;
  Map<String, Future<ZarvanAssetArchive>> get _archives => _cache.archives;
  final String? _scenePackId;
  final ZarvanAssetWorker _worker;
  final LoadingController? _loadingController;
  bool _sceneReleased = false;

  /// Returns null only when the catalog is absent, preserving old projects.
  static Future<ZarvanPackAssetBundle?> tryLoad(
    AssetBundle baseBundle, {
    String catalogPath = defaultCatalogPath,
    ZarvanAssetWorker? worker,
    LoadingController? loadingController,
  }) async {
    final Uint8List bytes;
    try {
      bytes = _bytesOf(await baseBundle.load(catalogPath));
    } on Object {
      return null;
    }
    final catalog = jsonDecode(utf8.decode(bytes));
    if (catalog is! Map ||
        catalog['version'] != 1 ||
        catalog['packs'] is! Map ||
        catalog['assets'] is! Map) {
      throw const FormatException('Invalid ZARVAN asset catalog.');
    }
    final packs = <String, String>{};
    for (final entry in (catalog['packs'] as Map).entries) {
      if (entry.key is! String || entry.value is! String)
        throw const FormatException('Invalid pack catalog entry.');
      packs[entry.key as String] = entry.value as String;
    }
    final assets = <String, String>{};
    for (final entry in (catalog['assets'] as Map).entries) {
      if (entry.key is! String ||
          entry.value is! String ||
          !packs.containsKey(entry.value)) {
        throw const FormatException('Invalid asset location in catalog.');
      }
      assets[entry.key as String] = entry.value as String;
    }
    return ZarvanPackAssetBundle._(
      baseBundle,
      Map.unmodifiable(packs),
      Map.unmodifiable(assets),
      _LocalPackCache(),
      null,
      worker ?? createPlatformZarvanAssetWorker(),
      loadingController,
    );
  }

  /// Creates a scene-scoped bundle while sharing already opened packs.
  /// Cancellation is cooperative between pack reads; a shared in-flight read
  /// may finish for other consumers. The caller owns the returned scene view
  /// and should call [releaseScene] once it is no longer needed.
  Future<ZarvanPackAssetBundle> forScene(
    String? sceneId, {
    void Function(String label)? onProgress,
    GameLoadingCancellation? cancellation,
  }) async {
    cancellation?.throwIfCancelled();
    final packId = sceneId == null ? null : 'scene:$sceneId';
    if (packId != null && !_packs.containsKey(packId)) {
      throw StateError(
        'No ZARVAN asset pack is configured for scene "$sceneId".',
      );
    }
    void report(String label) {
      if (cancellation?.isCancelled != true) onProgress?.call(label);
    }

    if (packId != null) _cache.acquireScene(packId);
    try {
      report('Opening shared asset pack');
      cancellation?.throwIfCancelled();
      await _loadPack('shared', onProgress: report);
      cancellation?.throwIfCancelled();
      if (packId != null) {
        report('Opening scene asset pack');
        cancellation?.throwIfCancelled();
        await _loadPack(packId, onProgress: report);
        cancellation?.throwIfCancelled();
      }
      return ZarvanPackAssetBundle._(
        baseBundle,
        _packs,
        _assetPackIds,
        _cache,
        packId,
        _worker,
        _loadingController,
      );
    } on Object {
      if (packId != null) _cache.releaseScene(packId);
      rethrow;
    }
  }

  /// Opens every pack in the catalog and keeps its compressed archive bytes
  /// resident across views sharing this cache, unless explicitly released.
  /// Entry payloads remain
  /// compressed until [load] requests them. Returns the packed byte count so
  /// games can report the memory commitment during startup.
  Future<({int packCount, int byteLength})> preloadAll({
    void Function(int completed, int total, String packId)? onProgress,
    GameLoadingCancellation? cancellation,
  }) async {
    cancellation?.throwIfCancelled();
    _cache.activePreloads++;
    try {
      final ids = _packs.keys.toList()..sort();
      var byteLength = 0;
      for (var index = 0; index < ids.length; index++) {
        cancellation?.throwIfCancelled();
        final id = ids[index];
        final archive = await _loadPack(id);
        cancellation?.throwIfCancelled();
        byteLength += archive.byteLength;
        onProgress?.call(index + 1, ids.length, id);
      }
      cancellation?.throwIfCancelled();
      _cache.retainAllPacks = true;
      return (packCount: ids.length, byteLength: byteLength);
    } finally {
      _cache.activePreloads--;
      _cache.flushReleasedScenes();
      _trimLazyPacks();
    }
  }

  /// Drops a retained compressed archive from the shared cache. Existing
  /// consumers remain valid, and a later read reopens the pack. This does not
  /// evict decoded textures or strings, or abort an in-flight read.
  void releasePack(String packId) => _archives.remove(packId);

  /// Ends this view's scene-pack ownership. The last owner releases the
  /// archive unless preload-all is retaining it. Shared and lazy group packs
  /// keep their normal cache policy. Repeated calls are harmless; subsequent
  /// raw reads of this view's scene pack fail instead of reopening it.
  void releaseScene() {
    final id = _scenePackId;
    if (id == null || _sceneReleased) return;
    _sceneReleased = true;
    _cache.releaseScene(id);
  }

  @override
  Future<ByteData> load(String key) async {
    final packId = _assetPackIds[key];
    if (_sceneReleased && packId == _scenePackId) {
      throw StateError('Scene asset pack has been released.');
    }
    if (packId == null ||
        (packId != 'shared' &&
            packId != _scenePackId &&
            !packId.startsWith('group:'))) {
      return baseBundle.load(key);
    }
    final loadAsset = () async {
      final archive = await _loadPack(packId);
      final metadata = archive.entries[key]!;
      final data = await _worker.runBytes(
        archive.storedBytes(key),
        metadata,
        _decodePackedAssetEntry,
      );
      return ByteData.sublistView(data);
    };
    final tracker = _loadingController;
    return tracker == null
        ? loadAsset()
        : tracker.track('Loading asset', loadAsset);
  }

  Future<ZarvanAssetArchive> _loadPack(
    String id, {
    void Function(String label)? onProgress,
  }) async {
    final cached = _archives.remove(id);
    if (cached != null) {
      _archives[id] = cached;
      return cached;
    }
    final future = () async {
      final path = _packs[id];
      if (path == null) throw StateError('Missing ZARVAN asset pack "$id".');
      onProgress?.call('Fetching $id asset pack');
      final bytes = _bytesOf(await baseBundle.load(path));
      onProgress?.call('Validating $id asset pack');
      // Opening reads only the small index; image payload decompression and
      // integrity checks still go through the asset worker on demand.
      final archive = ZarvanAssetArchive.open(bytes);
      onProgress?.call('Loaded $id asset pack');
      return archive;
    }();
    _archives[id] = future;
    _trimLazyPacks();
    try {
      return await future;
    } on Object {
      if (identical(_archives[id], future)) {
        _archives.remove(id);
      }
      rethrow;
    }
  }

  void _trimLazyPacks() {
    if (_cache.retainAllPacks || _cache.activePreloads > 0) return;
    final lazyIds = _archives.keys
        .where((id) => id.startsWith('group:'))
        .toList();
    while (lazyIds.length > maxCachedLazyPacks) {
      _archives.remove(lazyIds.removeAt(0));
    }
  }
}

class _LocalPackCache {
  final archives = <String, Future<ZarvanAssetArchive>>{};
  bool retainAllPacks = false;
  int activePreloads = 0;
  final _sceneOwners = <String, int>{};
  final _releasedScenes = <String>{};

  void acquireScene(String id) {
    _releasedScenes.remove(id);
    _sceneOwners[id] = (_sceneOwners[id] ?? 0) + 1;
  }

  void releaseScene(String id) {
    final count = _sceneOwners[id]!;
    if (count > 1) {
      _sceneOwners[id] = count - 1;
      return;
    }
    _sceneOwners.remove(id);
    _releasedScenes.add(id);
    flushReleasedScenes();
  }

  void flushReleasedScenes() {
    if (activePreloads > 0) return;
    if (!retainAllPacks) {
      for (final id in _releasedScenes) {
        archives.remove(id);
      }
    }
    _releasedScenes.clear();
  }
}

Uint8List _bytesOf(ByteData data) =>
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

Uint8List _decodePackedAssetEntry(
  Uint8List stored,
  ZarvanAssetEntry metadata,
) => ZarvanAssetArchive.decodeEntry(metadata, stored);
