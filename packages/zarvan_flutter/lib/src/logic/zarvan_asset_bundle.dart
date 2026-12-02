import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:zarvan_assets/zarvan_assets_runtime.dart';

/// Reads assets from indexed ZARVAN packs and falls back to the app bundle.
/// A project without the catalog keeps its legacy loose-asset behavior.
class ZarvanPackAssetBundle extends CachingAssetBundle {
  ZarvanPackAssetBundle._(
    this.baseBundle,
    this._packs,
    this._assetPackIds,
    this._archives,
    this._scenePackId,
  );

  static const String defaultCatalogPath = 'assets/packs/catalog.json';
  final AssetBundle baseBundle;
  final Map<String, String> _packs;
  final Map<String, String> _assetPackIds;
  final Map<String, Future<ZarvanAssetArchive>> _archives;
  final String? _scenePackId;

  /// Returns null only when the catalog is absent, preserving old projects.
  static Future<ZarvanPackAssetBundle?> tryLoad(
    AssetBundle baseBundle, {
    String catalogPath = defaultCatalogPath,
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
    );
  }

  /// Creates a scene-scoped bundle while sharing already opened packs.
  Future<ZarvanPackAssetBundle> forScene(String? sceneId) async {
    final packId = sceneId == null ? null : 'scene:$sceneId';
    if (packId != null && !_packs.containsKey(packId)) {
      throw StateError(
        'No ZARVAN asset pack is configured for scene "$sceneId".',
      );
    }
    await _loadPack('shared');
    if (packId != null) await _loadPack(packId);
    return ZarvanPackAssetBundle._(
      baseBundle,
      _packs,
      _assetPackIds,
      _archives,
      packId,
    );
  }

  @override
  Future<ByteData> load(String key) async {
    final packId = _assetPackIds[key];
    if (packId == null || (packId != 'shared' && packId != _scenePackId)) {
      return baseBundle.load(key);
    }
    final archive = await _loadPack(packId);
    final data = archive.read(key);
    return ByteData.sublistView(data);
  }

  Future<ZarvanAssetArchive> _loadPack(String id) =>
      _archives.putIfAbsent(id, () async {
        final path = _packs[id];
        if (path == null) throw StateError('Missing ZARVAN pack "$id".');
        final bytes = _bytesOf(await baseBundle.load(path));
        return ZarvanAssetArchive.open(bytes);
      });
}

Uint8List _bytesOf(ByteData data) =>
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
