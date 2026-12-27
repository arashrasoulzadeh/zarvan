import 'dart:typed_data';

import 'tile_map.dart';

/// Computes the 4-bit orthogonal-neighbor bitmask (0-15) for the cell at
/// [col]/[row] in [map]: bit `1` (north) set when the tile directly above
/// is in [wallTileIds], bit `2` (east), bit `4` (south), bit `8` (west) —
/// the standard 4-direction autotile bitmask, so an edge/corner variant
/// can be picked purely from which orthogonal neighbors are also "wall."
/// A neighbor off the grid edge counts as "not a wall" ([TileMap.tileAt]
/// already returns `0` out of bounds, and `0` is never a meaningful wall
/// id) — deliberately not a wraparound or an assumed-solid edge, since
/// either would silently change a level author's intent for boundary
/// tiles without them asking for it.
int autotileBitmask(TileMap map, int col, int row, Set<int> wallTileIds) {
  var mask = 0;
  if (wallTileIds.contains(map.tileAt(col, row - 1))) mask |= 1;
  if (wallTileIds.contains(map.tileAt(col + 1, row))) mask |= 2;
  if (wallTileIds.contains(map.tileAt(col, row + 1))) mask |= 4;
  if (wallTileIds.contains(map.tileAt(col - 1, row))) mask |= 8;
  return mask;
}

/// The region-name convention every autotile-resolved variant uses:
/// [baseName] followed by its [bitmask], e.g.
/// `autotileRegionName('wall', 13) == 'wall_13'` — a level's atlas
/// manifest is expected to define one region per bitmask value (0-15)
/// under this naming scheme for each autotiled base tile.
String autotileRegionName(String baseName, int bitmask) =>
    '${baseName}_$bitmask';

/// The synthetic tile id `withAutotile` substitutes for [baseTileId] at
/// a cell whose neighbor [bitmask] was computed by [autotileBitmask].
/// Reserves ids at `1000000 + baseTileId*16 + bitmask` and up — comfortably
/// above any id a hand-authored or generated level in this engine
/// actually uses — so every one of a base tile's 16 possible variants
/// gets its own distinct, deterministic id without colliding with real
/// content ids or with another base tile's own variants.
int autotileSyntheticId(int baseTileId, int bitmask) =>
    1000000 + baseTileId * 16 + bitmask;

/// Computes the canonical 8-direction neighbor bitmask (0..255) with diagonal
/// gating (a diagonal corner bit is set only when both adjacent cardinal
/// neighbors are also in [wallTileIds], collapsing to the 47 standard blob
/// configurations).
///
/// Bit layout: N=1, NE=2, E=4, SE=8, S=16, SW=32, W=64, NW=128.
int autotileBitmask8(TileMap map, int col, int row, Set<int> wallTileIds) {
  final n = wallTileIds.contains(map.tileAt(col, row - 1));
  final e = wallTileIds.contains(map.tileAt(col + 1, row));
  final s = wallTileIds.contains(map.tileAt(col, row + 1));
  final w = wallTileIds.contains(map.tileAt(col - 1, row));
  var mask = 0;
  if (n) mask |= 1;
  if (e) mask |= 4;
  if (s) mask |= 16;
  if (w) mask |= 64;
  if (n && e && wallTileIds.contains(map.tileAt(col + 1, row - 1))) mask |= 2;
  if (e && s && wallTileIds.contains(map.tileAt(col + 1, row + 1))) mask |= 8;
  if (s && w && wallTileIds.contains(map.tileAt(col - 1, row + 1))) mask |= 32;
  if (w && n && wallTileIds.contains(map.tileAt(col - 1, row - 1))) mask |= 128;
  return mask;
}

const List<int> _blob47Masks = [
  0, 1, 4, 5, 7, 16, 17, 20, 21, 23, 28, 29, 31, 64, 65, 68,
  69, 71, 80, 81, 84, 85, 87, 92, 93, 95, 112, 113, 116, 117, 119, 124,
  125, 127, 193, 197, 199, 209, 213, 215, 221, 223, 241, 245, 247, 253, 255,
];

final Int8List _blob47Lut = _buildBlob47Lut();

Int8List _buildBlob47Lut() {
  final lut = Int8List(256);
  for (var i = 0; i < _blob47Masks.length; i++) {
    lut[_blob47Masks[i]] = i;
  }
  return lut;
}

/// Maps a canonically gated 8-bit mask (from [autotileBitmask8]) to its
/// compact `0..46` blob autotile index in O(1) via a precomputed lookup table.
int autotileBlob47Index(int mask8) => _blob47Lut[mask8 & 0xFF];

/// Bit flags for alternative tile orientations stored in high bits of tile IDs.
const int kTileFlipH = 0x80000000;
const int kTileFlipV = 0x40000000;
const int kTileRotate90 = 0x20000000;
const int kTileIdMask = 0x1FFFFFFF;

/// Encodes a tile id together with flip/rotate orientation flags.
int encodeTileAlternative(
  int baseTileId, {
  bool flipH = false,
  bool flipV = false,
  bool rotate90 = false,
}) {
  var id = baseTileId & kTileIdMask;
  if (flipH) id |= kTileFlipH;
  if (flipV) id |= kTileFlipV;
  if (rotate90) id |= kTileRotate90;
  return id;
}

/// Decodes a tile id and orientation flags produced by [encodeTileAlternative].
({int tileId, bool flipH, bool flipV, bool rotate90}) decodeTileAlternative(
  int encodedId,
) => (
  tileId: encodedId & kTileIdMask,
  flipH: (encodedId & kTileFlipH) != 0,
  flipV: (encodedId & kTileFlipV) != 0,
  rotate90: (encodedId & kTileRotate90) != 0,
);

/// Supported [TileMap] coordinate layouts.
enum TileMapLayout {
  orthogonal,
  isometric,
  staggeredIsometric,
  hexagonal,
}

/// Converts grid coordinates `(col, row)` into local world-space center
/// coordinates for the given [layout].
(double x, double y) tileToWorldCoords(
  int col,
  int row, {
  required double tileWidth,
  required double tileHeight,
  TileMapLayout layout = TileMapLayout.orthogonal,
}) {
  switch (layout) {
    case TileMapLayout.orthogonal:
      return ((col + 0.5) * tileWidth, (row + 0.5) * tileHeight);
    case TileMapLayout.isometric:
      return (
        (col - row) * tileWidth * 0.5,
        (col + row) * tileHeight * 0.5,
      );
    case TileMapLayout.staggeredIsometric:
      final xOffset = row.isOdd ? tileWidth * 0.5 : 0.0;
      return (col * tileWidth + xOffset, row * tileHeight * 0.5);
    case TileMapLayout.hexagonal:
      final yOffset = col.isOdd ? tileHeight * 0.5 : 0.0;
      return (col * tileWidth * 0.75, row * tileHeight + yOffset);
  }
}

/// Converts local world-space coordinates `(x, y)` back to approximate grid
/// `(col, row)` indices for the given [layout].
(int col, int row) worldToTileCoords(
  double x,
  double y, {
  required double tileWidth,
  required double tileHeight,
  TileMapLayout layout = TileMapLayout.orthogonal,
}) {
  switch (layout) {
    case TileMapLayout.orthogonal:
      return ((x / tileWidth).floor(), (y / tileHeight).floor());
    case TileMapLayout.isometric:
      final halfW = tileWidth * 0.5;
      final halfH = tileHeight * 0.5;
      final col = ((x / halfW + y / halfH) * 0.5).floor();
      final row = ((y / halfH - x / halfW) * 0.5).floor();
      return (col, row);
    case TileMapLayout.staggeredIsometric:
      final row = (y / (tileHeight * 0.5)).round();
      final xOffset = row.isOdd ? tileWidth * 0.5 : 0.0;
      final col = ((x - xOffset) / tileWidth).round();
      return (col, row);
    case TileMapLayout.hexagonal:
      final col = (x / (tileWidth * 0.75)).round();
      final yOffset = col.isOdd ? tileHeight * 0.5 : 0.0;
      final row = ((y - yOffset) / tileHeight).round();
      return (col, row);
  }
}
