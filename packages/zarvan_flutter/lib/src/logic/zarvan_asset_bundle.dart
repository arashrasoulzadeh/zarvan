import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:zarvan_assets/zarvan_assets_runtime.dart';

import 'asset_worker.dart';
import 'loading_controller.dart';

/// Reads assets from indexed ZARVAN packs and falls back to the app bundle.
/// A project without the catalog keeps its legacy loose-asset behavior.
class ZarvanPackAssetBundle extends CachingAssetBundle {
  ZarvanPackAssetBundle._(
    this.baseBundle,
    this._packs,
    this._assetPackIds,
    this._archives,
    this._scenePackId,
    this._worker,
    this._loadingController,
  );

  static const String defaultCatalogPath = 'assets/packs/catalog.json';
  static const int maxCachedLazyPacks = 4;
  final AssetBundle baseBundle;
  final Map<String, String> _packs;
  final Map<String, String> _assetPackIds;
  final Map<String, Future<ZarvanAssetArchive>> _archives;
  final String? _scenePackId;
  final ZarvanAssetWorker _worker;
  final LoadingController? _loadingController;
  bool _retainAllPacks = false;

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
      {},
      null,
      worker ?? createPlatformZarvanAssetWorker(),
      loadingController,
    );
  }

  /// Creates a scene-scoped bundle while sharing already opened packs.
  Future<ZarvanPackAssetBundle> forScene(
    String? sceneId, {
    void Function(String label)? onProgress,
  }) async {
    final packId = sceneId == null ? null : 'scene:$sceneId';
    if (packId != null && !_packs.containsKey(packId)) {
      throw StateError(
        'No ZARVAN asset pack is configured for scene "$sceneId".',
      );
    }
    onProgress?.call('Opening shared asset pack');
    await _loadPack('shared', onProgress: onProgress);
    if (packId != null) {
      onProgress?.call('Opening scene asset pack');
      await _loadPack(packId, onProgress: onProgress);
    }
    return ZarvanPackAssetBundle._(
      baseBundle,
      _packs,
      _assetPackIds,
      _archives,
      packId,
      _worker,
      _loadingController,
    );
  }

  /// Opens every pack in the catalog and keeps its compressed archive bytes
  /// resident for the lifetime of this bundle. Entry payloads remain
  /// compressed until [load] requests them. Returns the packed byte count so
  /// games can report the memory commitment during startup.
  Future<({int packCount, int byteLength})> preloadAll({
    void Function(int completed, int total, String packId)? onProgress,
  }) async {
    _retainAllPacks = true;
    final ids = _packs.keys.toList()..sort();
    var byteLength = 0;
    for (var index = 0; index < ids.length; index++) {
      final id = ids[index];
      final archive = await _loadPack(id);
      byteLength += archive.byteLength;
      onProgress?.call(index + 1, ids.length, id);
    }
    return (packCount: ids.length, byteLength: byteLength);
  }

  @override
  Future<ByteData> load(String key) async {
    final packId = _assetPackIds[key];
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
  }) {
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
    return future;
  }

  void _trimLazyPacks() {
    if (_retainAllPacks) return;
    final lazyIds = _archives.keys
        .where((id) => id.startsWith('group:'))
        .toList();
    while (lazyIds.length > maxCachedLazyPacks) {
      _archives.remove(lazyIds.removeAt(0));
    }
  }
}

Uint8List _bytesOf(ByteData data) =>
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

Uint8List _decodePackedAssetEntry(
  Uint8List stored,
  ZarvanAssetEntry metadata,
) => ZarvanAssetArchive.decodeEntry(metadata, stored);
