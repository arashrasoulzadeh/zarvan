import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  test('autotileBitmask8 gates diagonals and maps to 47-tile blob index', () {
    final map = TileMap(
      cols: 3,
      rows: 3,
      tileWidth: 16,
      tileHeight: 16,
      tiles: const [
        1, 1, 1,
        1, 1, 1,
        1, 1, 1,
      ],
      solidTileIds: const {1},
    );
    expect(autotileBitmask8(map, 1, 1, const {1}), 255);
    expect(autotileBlob47Index(255), 46);
    expect(autotileBlob47Index(0), 0);

    final cornerMap = TileMap(
      cols: 3,
      rows: 3,
      tileWidth: 16,
      tileHeight: 16,
      tiles: const [
        1, 0, 0,
        0, 1, 0,
        0, 0, 0,
      ],
      solidTileIds: const {1},
    );
    // NW neighbor alone must be gated off when N and W are absent.
    expect(autotileBitmask8(cornerMap, 1, 1, const {1}), 0);
  });

  test('encodeTileAlternative and decodeTileAlternative round-trip flags', () {
    final encoded = encodeTileAlternative(
      42,
      flipH: true,
      flipV: false,
      rotate90: true,
    );
    final decoded = decodeTileAlternative(encoded);
    expect(decoded.tileId, 42);
    expect(decoded.flipH, isTrue);
    expect(decoded.flipV, isFalse);
    expect(decoded.rotate90, isTrue);
  });

  test('tileToWorldCoords and worldToTileCoords round-trip all layouts', () {
    for (final layout in TileMapLayout.values) {
      final (wx, wy) = tileToWorldCoords(
        3,
        4,
        tileWidth: 32,
        tileHeight: 16,
        layout: layout,
      );
      final (col, row) = worldToTileCoords(
        wx,
        wy,
        tileWidth: 32,
        tileHeight: 16,
        layout: layout,
      );
      expect((col, row), (3, 4), reason: 'layout=$layout');
    }
  });
}
