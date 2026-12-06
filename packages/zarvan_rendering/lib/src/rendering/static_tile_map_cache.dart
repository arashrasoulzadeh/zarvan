import 'package:zarvan_core/zarvan_core.dart' show TileMap;

/// Opts a static [TileMap] into renderer-side chunk raster caching.
///
/// Place this component on the same entity as a [TileMap]. The renderer keeps
/// bounded, device-local images for visible chunks and draws those images on
/// later frames. Increment [revision] with [invalidate] after changing tile
/// contents, render layers, collision-kind colors, or atlas region mappings.
/// Maps with tile animations and the auto-tile debug overlay always use the
/// regular renderer.
///
/// This is render-only state: it does not change collision, tile IDs, or level
/// behavior. A small [chunkSizeCells] limits rebuild and memory costs when a
/// map changes.
class StaticTileMapCache {
  StaticTileMapCache({this.chunkSizeCells = 8, this.revision = 0}) {
    if (chunkSizeCells < 1 || chunkSizeCells > 64) {
      throw RangeError.range(chunkSizeCells, 1, 64, 'chunkSizeCells');
    }
  }

  /// Width and height of a cached chunk in map cells.
  final int chunkSizeCells;

  /// Changes whenever cached pixels need rebuilding.
  int revision;

  /// Invalidates this map's cached chunks after an in-place content edit.
  void invalidate() => revision++;

  Map<String, Object> toJson() => {
    'chunkSizeCells': chunkSizeCells,
    'revision': revision,
  };

  factory StaticTileMapCache.fromJson(Map<String, dynamic> json) =>
      StaticTileMapCache(
        chunkSizeCells: (json['chunkSizeCells'] as num?)?.toInt() ?? 8,
        revision: (json['revision'] as num?)?.toInt() ?? 0,
      );
}
