import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'image_card_artwork.dart';

/// One loaded sprite sheet plus named regions within it. Kept out of
/// zarvan_core because `dart:ui.Image` only exists in the Flutter
/// runtime — this is the boundary where the engine touches Flutter.
class SpriteAtlas {
  final ui.Image image;
  final Map<String, ui.Rect> regions;

  SpriteAtlas(this.image, this.regions);

  ui.Rect regionFor(String name) {
    final r = regions[name];
    if (r == null) {
      throw ArgumentError('SpriteAtlas has no region named "$name"');
    }
    return r;
  }

  /// Builds regions from a manifest shaped
  /// `{"regions": {"name": {"x":, "y":, "w":, "h":}}}` against an
  /// already-decoded [image]. Split out from [loadFromAssets] so the
  /// parsing logic is testable without real asset I/O.
  factory SpriteAtlas.fromManifest(
    ui.Image image,
    Map<String, dynamic> manifest,
  ) {
    final declaredWidth = manifest['width'] as num?;
    final declaredHeight = manifest['height'] as num?;
    final scaleX = declaredWidth == null ? 1.0 : image.width / declaredWidth;
    final scaleY = declaredHeight == null ? 1.0 : image.height / declaredHeight;
    final regionsJson =
        (manifest['regions'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final regions = <String, ui.Rect>{};
    regionsJson.forEach((name, value) {
      final r = (value as Map).cast<String, dynamic>();
      regions[name] = ui.Rect.fromLTWH(
        (r['x'] as num).toDouble() * scaleX,
        (r['y'] as num).toDouble() * scaleY,
        (r['w'] as num).toDouble() * scaleX,
        (r['h'] as num).toDouble() * scaleY,
      );
    });
    return SpriteAtlas(image, regions);
  }

  /// Loads a real sprite sheet: decodes [imageAssetPath] (any format
  /// `dart:ui` supports — PNG, JPEG, etc.) and reads named regions from
  /// [manifestAssetPath], a JSON asset in the manifest shape
  /// [fromManifest] expects. Both must be declared under `flutter.assets`
  /// in the game's `pubspec.yaml`.
  static Future<SpriteAtlas> loadFromAssets({
    required String imageAssetPath,
    required String manifestAssetPath,
    ui.Size? targetPixelSize,
    AssetBundle? bundle,
  }) async {
    final assetBundle = bundle ?? rootBundle;
    final manifestString = await assetBundle.loadString(manifestAssetPath);
    final manifest = jsonDecode(manifestString) as Map<String, dynamic>;

    final bytes = await assetBundle.load(imageAssetPath);
    final width = manifest['width'] as num?;
    final height = manifest['height'] as num?;
    final decodeSize = _constrainedDecodeSize(
      targetPixelSize,
      width?.toDouble(),
      height?.toDouble(),
    );
    final codec = await ui.instantiateImageCodec(
      bytes.buffer.asUint8List(),
      targetWidth: decodeSize?.width.round(),
      targetHeight: decodeSize?.height.round(),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();

    return SpriteAtlas.fromManifest(frame.image, manifest);
  }

  /// Builds equal-sized regions along one horizontal strip of [image]:
  /// `0`‥`frames-1` at `x = gap + i * (cell + gap)`, `y = 0`.
  ///
  /// The common layout for a Mobarez-style (or any single-row) sheet
  /// authored with a sidecar `{ "cell", "gap", "frames" }` — avoids
  /// hand-writing a regions manifest for that case.
  factory SpriteAtlas.fromStrip(
    ui.Image image, {
    required int cell,
    required int frames,
    int gap = 0,
  }) {
    assert(cell > 0, 'cell must be positive');
    assert(frames > 0, 'frames must be positive');
    assert(gap >= 0, 'gap must be non-negative');
    final regions = <String, ui.Rect>{};
    for (var i = 0; i < frames; i++) {
      final x = gap + i * (cell + gap);
      regions['$i'] = ui.Rect.fromLTWH(
        x.toDouble(),
        0,
        cell.toDouble(),
        cell.toDouble(),
      );
    }
    return SpriteAtlas(image, regions);
  }

  /// One region named [region] covering the whole [image] — backgrounds
  /// and other non-sheet art that still want an atlas id for
  /// `ParallaxLayer` / `Sprite`.
  factory SpriteAtlas.fromFullImage(ui.Image image, {String region = 'full'}) {
    return SpriteAtlas(image, {
      region: ui.Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.height.toDouble(),
      ),
    });
  }

  /// Decodes [imageAssetPath] and builds a [fromStrip] atlas.
  static Future<SpriteAtlas> loadStripFromAssets({
    required String imageAssetPath,
    required int cell,
    required int frames,
    int gap = 0,
    AssetBundle? bundle,
  }) async {
    final bytes = await (bundle ?? rootBundle).load(imageAssetPath);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    try {
      final frame = await codec.getNextFrame();
      return SpriteAtlas.fromStrip(
        frame.image,
        cell: cell,
        frames: frames,
        gap: gap,
      );
    } finally {
      codec.dispose();
    }
  }

  /// Decodes [imageAssetPath] into a single-region [fromFullImage] atlas.
  static Future<SpriteAtlas> loadFullImageFromAssets(
    String imageAssetPath, {
    String region = 'full',
    ui.Size? targetPixelSize,
    AssetBundle? bundle,
  }) async {
    final bytes = await (bundle ?? rootBundle).load(imageAssetPath);
    final codec = await ui.instantiateImageCodec(
      bytes.buffer.asUint8List(),
      targetWidth: targetPixelSize?.width.round(),
      targetHeight: targetPixelSize?.height.round(),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return SpriteAtlas.fromFullImage(frame.image, region: region);
  }

  static ui.Size? _constrainedDecodeSize(
    ui.Size? target,
    double? sourceWidth,
    double? sourceHeight,
  ) {
    if (target == null) return null;
    if (target.width <= 0 || target.height <= 0) {
      throw ArgumentError.value(target, 'targetPixelSize', 'must be positive');
    }
    if (sourceWidth == null || sourceHeight == null) {
      throw ArgumentError(
        'targetPixelSize requires width and height in the atlas manifest.',
      );
    }
    final factor = (target.width / sourceWidth)
        .clamp(0.0, target.height / sourceHeight)
        .clamp(0.0, 1.0);
    return ui.Size(
      (sourceWidth * factor).round().clamp(1, sourceWidth.round()).toDouble(),
      (sourceHeight * factor).round().clamp(1, sourceHeight.round()).toDouble(),
    );
  }
}

/// Sprite/animation components store an atlas *id*, not a `SpriteAtlas`
/// instance, so they stay JSON-serializable (agent-editable) without
/// embedding a decoded image. This registry resolves ids to the actual
/// loaded atlas at render/apply time.
class AtlasRegistry {
  final Map<String, SpriteAtlas> _atlases = {};
  final Map<String, Future<SpriteAtlas>> _assetLoads = {};

  void register(String id, SpriteAtlas atlas) => _atlases[id] = atlas;

  /// The atlas under [id], or null if none -- for callers (hot reload) that need
  /// to know whether there is something to replace without a try/catch.
  SpriteAtlas? tryResolve(String id) => _atlases[id];

  SpriteAtlas resolve(String id) {
    final atlas = _atlases[id];
    if (atlas == null) {
      throw ArgumentError(
        'No SpriteAtlas registered for id "$id". Call registry.register() first.',
      );
    }
    return atlas;
  }

  bool has(String id) => _atlases.containsKey(id);

  /// Loads a manifest atlas once for [id], including concurrent callers.
  /// [targetPixelSize] downsamples the decoded sheet and scales its regions.
  Future<SpriteAtlas> loadFromAssets(
    String id, {
    required String imageAssetPath,
    required String manifestAssetPath,
    ui.Size? targetPixelSize,
    AssetBundle? bundle,
  }) => _loadOnce(
    id,
    () => SpriteAtlas.loadFromAssets(
      imageAssetPath: imageAssetPath,
      manifestAssetPath: manifestAssetPath,
      targetPixelSize: targetPixelSize,
      bundle: bundle,
    ),
  );

  /// Loads and caches a single-image atlas under [id]. Repeated loads with
  /// that id reuse the decoded, size-limited image until [unregister].
  Future<SpriteAtlas> loadFullImageFromAssets(
    String id,
    String imageAssetPath, {
    String region = 'full',
    ui.Size? targetPixelSize,
  }) => _loadOnce(
    id,
    () => SpriteAtlas.loadFullImageFromAssets(
      imageAssetPath,
      region: region,
      targetPixelSize: targetPixelSize,
    ),
  );

  /// Composes a fixed-size, optionally blurred image card and registers it
  /// under [id]. The completed raster is cached in this registry, including
  /// across concurrent calls, so blur and masking are performed once rather
  /// than during frame rendering. Release it with [unregister] when it is no
  /// longer needed.
  Future<SpriteAtlas> loadImageCardArtwork(
    String id, {
    required ui.Image source,
    required ui.Size size,
    ui.Rect? sourceRect,
    ui.ColorFilter? colorFilter,
    ImageCardArtworkStyle style = const ImageCardArtworkStyle(),
  }) => _loadOnce(
    id,
    () async => SpriteAtlas.fromFullImage(
      await composeImageCardArtwork(
        source: source,
        size: size,
        sourceRect: sourceRect,
        colorFilter: colorFilter,
        style: style,
      ),
    ),
  );

  Future<SpriteAtlas> _loadOnce(
    String id,
    Future<SpriteAtlas> Function() loader,
  ) async {
    final existing = _atlases[id];
    if (existing != null) return existing;
    final pending = _assetLoads[id];
    if (pending != null) return pending;
    final future = loader();
    _assetLoads[id] = future;
    try {
      final atlas = await future;
      final raced = _atlases[id];
      if (raced != null) {
        atlas.image.dispose();
        return raced;
      }
      register(id, atlas);
      return atlas;
    } finally {
      if (identical(_assetLoads[id], future)) _assetLoads.remove(id);
    }
  }

  /// Releases the atlas registered under [id] and disposes its decoded
  /// `ui.Image` — a game with many rooms, each with its own atlas,
  /// otherwise keeps every atlas it has ever loaded resident in GPU
  /// texture memory for the whole run, even for a room the player left
  /// long ago and won't revisit. Does nothing (`false`) if nothing was
  /// registered under [id]. Only call this once the atlas is genuinely
  /// no longer in use anywhere in the current scene(s) — every `Sprite`
  /// still referencing this atlas id will throw the next time
  /// `EngineView` tries to render it (via [resolve]), and the disposed
  /// `ui.Image` can't be un-disposed, so re-registering the same id
  /// requires decoding a fresh `SpriteAtlas` from scratch, not reusing
  /// this one. If the same `SpriteAtlas` instance (the same decoded
  /// image) was deliberately registered under more than one id,
  /// disposing it via one id's [unregister] invalidates it for the
  /// others too — this doesn't reference-count.
  bool unregister(String id) {
    _assetLoads.remove(id);
    final atlas = _atlases.remove(id);
    if (atlas == null) return false;
    atlas.image.dispose();
    return true;
  }
}

/// A generated catalog of atlas pages that can be loaded on demand.
class SpriteAtlasCatalog {
  SpriteAtlasCatalog._(this._registry, this._groups, this._bundle);

  final AtlasRegistry _registry;
  final Map<String, Map<String, dynamic>> _groups;
  final AssetBundle _bundle;
  final Set<String> _loadedGroups = {};
  final Map<String, int> _groupUseCounts = {};

  /// Loads the small catalog JSON without decoding any atlas textures.
  static Future<SpriteAtlasCatalog> loadFromAssets({
    required String catalogAssetPath,
    required AtlasRegistry registry,
    AssetBundle? bundle,
  }) async {
    final assetBundle = bundle ?? rootBundle;
    final decoded = jsonDecode(await assetBundle.loadString(catalogAssetPath));
    final catalog = (decoded as Map).cast<String, dynamic>();
    if ((catalog['version'] != 1 && catalog['version'] != 2) ||
        catalog['groups'] is! Map) {
      throw FormatException(
        'Unsupported sprite atlas catalog: $catalogAssetPath',
      );
    }
    final groups = (catalog['groups'] as Map).map(
      (key, value) =>
          MapEntry(key.toString(), (value as Map).cast<String, dynamic>()),
    );
    return SpriteAtlasCatalog._(registry, groups, assetBundle);
  }

  /// The group ids recorded in the catalog.
  Iterable<String> get groups => _groups.keys;

  /// Loads one group, choosing the highest packed scale at or below [scale].
  /// [targetPixelSize] optionally reduces the decoded sheet further.
  Future<SpriteAtlas> loadGroup(
    String groupId, {
    double scale = 1,
    ui.Size? targetPixelSize,
  }) async {
    final group = _groups[groupId];
    if (group == null) throw ArgumentError('No atlas group "$groupId".');
    final tiers = (group['tiers'] as Map).cast<String, dynamic>();
    final tierKey = _selectTier(tiers.keys, scale);
    final tier = (tiers[tierKey] as Map).cast<String, dynamic>();
    _loadedGroups.add(groupId);
    final atlas = await _registry.loadFromAssets(
      _registryId(groupId),
      imageAssetPath: tier['image'] as String,
      manifestAssetPath: tier['manifest'] as String,
      targetPixelSize: targetPixelSize,
      bundle: _bundle,
    );
    _groupUseCounts.update(groupId, (count) => count + 1, ifAbsent: () => 1);
    return atlas;
  }

  /// Finds the most specific group directory containing [assetPath].
  String? groupForAsset(String assetPath) {
    final normalized = assetPath.replaceAll('\\', '/');
    String? match;
    var matchLength = -1;
    for (final entry in _groups.entries) {
      final source = (entry.value['source'] as String).replaceAll('\\', '/');
      if (!normalized.startsWith('$source/')) continue;
      final members = entry.value['members'];
      if (members is List) {
        final relative = normalized.substring(source.length + 1);
        final dot = relative.lastIndexOf('.');
        final region = dot < 0 ? relative : relative.substring(0, dot);
        if (members.contains(region) && source.length > matchLength) {
          match = entry.key;
          matchLength = source.length;
        }
      } else if (source.length > matchLength) {
        match = entry.key;
        matchLength = source.length;
      }
    }
    return match;
  }

  /// Resolves an asset path to the loaded atlas region rectangle.
  /// [loadGroup] for [groupId] before calling this method.
  ui.Rect regionForAsset(String groupId, String assetPath) => _registry
      .resolve(_registryId(groupId))
      .regionFor(regionNameForAsset(groupId, assetPath));

  /// Resolves an asset path to the input-relative region name used by the packer.
  String regionNameForAsset(String groupId, String assetPath) {
    final group = _groups[groupId];
    if (group == null) throw ArgumentError('No atlas group "$groupId".');
    final source = (group['source'] as String).replaceAll('\\', '/');
    final normalized = assetPath.replaceAll('\\', '/');
    final prefix = '$source/';
    if (!normalized.startsWith(prefix)) {
      throw ArgumentError('"$assetPath" is outside atlas group "$groupId".');
    }
    final relative = normalized.substring(prefix.length);
    final dot = relative.lastIndexOf('.');
    return dot < 0 ? relative : relative.substring(0, dot);
  }

  /// Releases one load of a group and disposes its image after the last user.
  bool unloadGroup(String groupId) {
    if (!_groups.containsKey(groupId)) return false;
    final count = _groupUseCounts[groupId] ?? 0;
    if (count > 1) {
      _groupUseCounts[groupId] = count - 1;
      return true;
    }
    _groupUseCounts.remove(groupId);
    _loadedGroups.remove(groupId);
    return _registry.unregister(_registryId(groupId));
  }

  /// Releases every atlas loaded through this catalog.
  void unloadAll() {
    for (final groupId in _loadedGroups.toList()) {
      _groupUseCounts.remove(groupId);
      _registry.unregister(_registryId(groupId));
      _loadedGroups.remove(groupId);
    }
  }

  String _registryId(String groupId) => 'packed-group:$groupId';

  String _selectTier(Iterable<String> keys, double requestedScale) {
    if (requestedScale <= 0) {
      throw ArgumentError.value(requestedScale, 'scale', 'must be positive');
    }
    final tiers = [for (final key in keys) MapEntry(key, double.parse(key))]
      ..sort((left, right) => left.value.compareTo(right.value));
    if (tiers.isEmpty) throw const FormatException('Atlas group has no tiers.');
    final available = tiers
        .where((tier) => tier.value <= requestedScale)
        .toList();
    return (available.isEmpty ? tiers.first : available.last).key;
  }
}
