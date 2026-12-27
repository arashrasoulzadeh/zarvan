import 'dart:math';

import 'package:zarvan_core/zarvan_core.dart';

/// Procedural level generation utilities.
/// Provides seeded, deterministic generation of tile-based levels.

/// Configuration for BSP (Binary Space Partitioning) room generation.
class BSPConfig {
  final int minRoomWidth;
  final int minRoomHeight;
  final int maxRoomWidth;
  final int maxRoomHeight;
  final int maxDepth;
  final double roomPadding; // Fraction of room size to leave as padding

  const BSPConfig({
    this.minRoomWidth = 4,
    this.minRoomHeight = 4,
    this.maxRoomWidth = 12,
    this.maxRoomHeight = 10,
    this.maxDepth = 8,
    this.roomPadding = 0.1,
  });
}

/// A rectangle in grid coordinates.
class GridRect {
  final int x;
  final int y;
  final int w;
  final int h;

  GridRect(this.x, this.y, this.w, this.h);

  int get left => x;
  int get right => x + w - 1;
  int get top => y;
  int get bottom => y + h - 1;
  int get centerX => x + w ~/ 2;
  int get centerY => y + h ~/ 2;

  bool contains(int px, int py) =>
      px >= left && px <= right && py >= top && py <= bottom;

  bool overlaps(GridRect other) =>
      left <= other.right &&
      right >= other.left &&
      top <= other.bottom &&
      bottom >= other.top;
}

/// A node in the BSP tree.
class BSPNode {
  final GridRect rect;
  BSPNode? left;
  BSPNode? right;
  GridRect? room;

  BSPNode(this.rect);

  bool get isLeaf => left == null && right == null;
}

/// Generates a dungeon using Binary Space Partitioning.
class BSPGenerator {
  final Random _rng;
  final BSPConfig _config;

  BSPGenerator({required int seed, BSPConfig? config})
    : _rng = Random(seed),
      _config = config ?? const BSPConfig();

  /// Generates a dungeon layout within the given bounds.
  /// Returns a map of tile positions to tile types (0 = empty, 1 = floor, 2 = wall).
  Map<int, int> generate(int width, int height, {Set<int>? wallIds}) {
    final wallId = wallIds?.first ?? 2;
    final tiles = <int, int>{};

    // Initialize all as walls
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        tiles[y * width + x] = wallId;
      }
    }

    // Build BSP tree
    final root = BSPNode(GridRect(0, 0, width, height));
    _splitNode(root, 0);

    // Carve rooms
    _carveRooms(root, tiles, width, height);

    // Connect rooms with corridors
    _connectRooms(root, tiles, width);

    return tiles;
  }

  void _splitNode(BSPNode node, int depth) {
    if (depth >= _config.maxDepth) return;

    final rect = node.rect;
    final canSplitH = rect.h >= _config.minRoomHeight * 2;
    final canSplitV = rect.w >= _config.minRoomWidth * 2;

    if (!canSplitH && !canSplitV) return;

    final splitHorizontal = canSplitH && (!canSplitV || _rng.nextBool());

    if (splitHorizontal) {
      // Split horizontally (top/bottom)
      final minH = _config.minRoomHeight;
      final maxH = rect.h - minH;
      if (maxH <= minH) return;
      final splitY = _rng.nextInt(maxH - minH + 1) + minH;
      node.left = BSPNode(GridRect(rect.x, rect.y, rect.w, splitY));
      node.right = BSPNode(
        GridRect(rect.x, rect.y + splitY, rect.w, rect.h - splitY),
      );
    } else {
      // Split vertically (left/right)
      final minW = _config.minRoomWidth;
      final maxW = rect.w - minW;
      if (maxW <= minW) return;
      final splitX = _rng.nextInt(maxW - minW + 1) + minW;
      node.left = BSPNode(GridRect(rect.x, rect.y, splitX, rect.h));
      node.right = BSPNode(
        GridRect(rect.x + splitX, rect.y, rect.w - splitX, rect.h),
      );
    }

    _splitNode(node.left!, depth + 1);
    _splitNode(node.right!, depth + 1);
  }

  void _carveRooms(BSPNode node, Map<int, int> tiles, int width, int height) {
    if (node.isLeaf) {
      final rect = node.rect;
      final paddingW = (rect.w * _config.roomPadding).round().clamp(
        1,
        rect.w ~/ 2,
      );
      final paddingH = (rect.h * _config.roomPadding).round().clamp(
        1,
        rect.h ~/ 2,
      );

      final roomW = rect.w - paddingW * 2;
      final roomH = rect.h - paddingH * 2;

      if (roomW < _config.minRoomWidth || roomH < _config.minRoomHeight) {
        // Fallback: use whole rect
        node.room = rect;
      } else {
        final roomX =
            rect.x + paddingW + _rng.nextInt(rect.w - paddingW * 2 - roomW + 1);
        final roomY =
            rect.y + paddingH + _rng.nextInt(rect.h - paddingH * 2 - roomH + 1);
        node.room = GridRect(roomX, roomY, roomW, roomH);
      }

      // Carve floor
      final room = node.room!;
      for (int y = room.top; y <= room.bottom; y++) {
        for (int x = room.left; x <= room.right; x++) {
          if (x >= 0 && x < width && y >= 0 && y < height) {
            tiles[y * width + x] = 1; // Floor
          }
        }
      }
    } else {
      _carveRooms(node.left!, tiles, width, height);
      _carveRooms(node.right!, tiles, width, height);
    }
  }

  void _connectRooms(BSPNode node, Map<int, int> tiles, int width) {
    if (node.isLeaf) return;

    _connectRooms(node.left!, tiles, width);
    _connectRooms(node.right!, tiles, width);

    final leftRoom = _findRoom(node.left!);
    final rightRoom = _findRoom(node.right!);

    if (leftRoom != null && rightRoom != null) {
      _carveCorridor(leftRoom, rightRoom, tiles, width);
    }
  }

  GridRect? _findRoom(BSPNode node) {
    if (node.room != null) return node.room;
    if (node.left != null) return _findRoom(node.left!);
    if (node.right != null) return _findRoom(node.right!);
    return null;
  }

  void _carveCorridor(GridRect a, GridRect b, Map<int, int> tiles, int width) {
    int x1 = a.centerX;
    int y1 = a.centerY;
    int x2 = b.centerX;
    int y2 = b.centerY;

    // L-shaped corridor: horizontal then vertical
    if (_rng.nextBool()) {
      _carveLine(x1, y1, x2, y1, tiles, width);
      _carveLine(x2, y1, x2, y2, tiles, width);
    } else {
      _carveLine(x1, y1, x1, y2, tiles, width);
      _carveLine(x1, y2, x2, y2, tiles, width);
    }
  }

  void _carveLine(
    int x1,
    int y1,
    int x2,
    int y2,
    Map<int, int> tiles,
    int width,
  ) {
    final dx = (x2 - x1).sign;
    final dy = (y2 - y1).sign;
    int x = x1;
    int y = y1;

    while (x != x2 || y != y2) {
      if (x >= 0 && x < width && y >= 0 && y < (tiles.length ~/ width)) {
        tiles[y * width + x] = 1; // Floor
      }
      if (x != x2) x += dx;
      if (y != y2) y += dy;
    }
  }
}

/// Configuration for Cellular Automata cave generation.
class CellularAutomataConfig {
  final double initialWallChance; // 0.0 to 1.0
  final int iterations;
  final int birthLimit; // Min neighbors to become wall
  final int deathLimit; // Max neighbors to stay wall

  const CellularAutomataConfig({
    this.initialWallChance = 0.45,
    this.iterations = 4,
    this.birthLimit = 5,
    this.deathLimit = 3,
  });
}

/// Generates cave-like levels using Cellular Automata.
class CellularAutomataGenerator {
  final Random _rng;
  final CellularAutomataConfig _config;

  CellularAutomataGenerator({required int seed, CellularAutomataConfig? config})
    : _rng = Random(seed),
      _config = config ?? const CellularAutomataConfig();

  /// Generates a cave layout.
  /// Returns tiles where 0 = empty, 1 = floor, 2 = wall.
  List<int> generate(int width, int height) {
    var grid = _initializeGrid(width, height);

    for (int i = 0; i < _config.iterations; i++) {
      grid = _step(grid, width, height);
    }

    // Ensure borders are walls
    for (int x = 0; x < width; x++) {
      grid[x] = 2;
      grid[(height - 1) * width + x] = 2;
    }
    for (int y = 0; y < height; y++) {
      grid[y * width] = 2;
      grid[y * width + (width - 1)] = 2;
    }

    return grid;
  }

  List<int> _initializeGrid(int width, int height) {
    final grid = List<int>.filled(width * height, 1); // Start as floor
    for (int i = 0; i < width * height; i++) {
      if (_rng.nextDouble() < _config.initialWallChance) {
        grid[i] = 2; // Wall
      }
    }
    return grid;
  }

  List<int> _step(List<int> grid, int width, int height) {
    final newGrid = List<int>.from(grid);

    for (int y = 1; y < height - 1; y++) {
      for (int x = 1; x < width - 1; x++) {
        final idx = y * width + x;
        final wallNeighbors = _countWallNeighbors(grid, width, x, y);

        if (grid[idx] == 2) {
          // Currently wall
          if (wallNeighbors < _config.deathLimit) {
            newGrid[idx] = 1; // Becomes floor
          }
        } else {
          // Currently floor
          if (wallNeighbors > _config.birthLimit) {
            newGrid[idx] = 2; // Becomes wall
          }
        }
      }
    }

    return newGrid;
  }

  int _countWallNeighbors(List<int> grid, int width, int x, int y) {
    int count = 0;
    for (int dy = -1; dy <= 1; dy++) {
      for (int dx = -1; dx <= 1; dx++) {
        if (dx == 0 && dy == 0) continue;
        final nx = x + dx;
        final ny = y + dy;
        if (nx >= 0 && nx < width && ny >= 0 && ny < (grid.length ~/ width)) {
          if (grid[ny * width + nx] == 2) count++;
        }
      }
    }
    return count;
  }
}

/// Configuration for Wave Function Collapse generation.
class WFCConfig {
  /// How many whole attempts to make before giving up (each restarts from scratch).
  final int maxIterations;

  const WFCConfig({this.maxIterations = 1000});
}

/// A tile pattern for Wave Function Collapse.
class TilePattern {
  final List<int> pattern; // 3x3 grid flattened
  final int centerTile; // The tile this pattern represents

  TilePattern(this.pattern, this.centerTile);

  bool matches(List<int> grid, int width, int x, int y) {
    for (int dy = -1; dy <= 1; dy++) {
      for (int dx = -1; dx <= 1; dx++) {
        final px = x + dx;
        final py = y + dy;
        if (px < 0 || py < 0 || px >= width || py >= (grid.length ~/ width)) {
          // Out of bounds - treat as matching any pattern
          continue;
        }
        final patternIdx = (dy + 1) * 3 + (dx + 1);
        if (pattern[patternIdx] != grid[py * width + px]) {
          return false;
        }
      }
    }
    return true;
  }
}

/// Which tiles may sit next to which: [right] holds `(a, b)` when `b` may be immediately to the
/// right of `a`, [down] when `b` may be immediately below `a`. Left and up are the reverses, so a
/// rule is stated once.
class WFCRules {
  WFCRules({Set<(int, int)>? right, Set<(int, int)>? down})
    : right = right ?? {},
      down = down ?? {};

  final Set<(int, int)> right;
  final Set<(int, int)> down;

  /// Learns the rules from an example: every horizontal and vertical neighbour pair that occurs
  /// in [sample] (row-major, [width] cells wide) is allowed, and nothing else. Generated levels
  /// then only ever contain adjacencies the example showed.
  factory WFCRules.fromSample(List<int> sample, int width) {
    final rules = WFCRules();
    final height = sample.length ~/ width;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final t = sample[y * width + x];
        if (x + 1 < width) rules.right.add((t, sample[y * width + x + 1]));
        if (y + 1 < height) rules.down.add((t, sample[(y + 1) * width + x]));
      }
    }
    return rules;
  }

  /// Whether [b] may be at offset ([dx], [dy]) (one of the four unit steps) from [a].
  bool allows(int a, int b, int dx, int dy) {
    if (dx == 1) return right.contains((a, b));
    if (dx == -1) return right.contains((b, a));
    if (dy == 1) return down.contains((a, b));
    return down.contains((b, a));
  }
}

/// Generates levels with Wave Function Collapse: every cell starts able to be any tile; the
/// cell with the fewest options is fixed at random, and the consequences are propagated to its
/// neighbours under [rules], repeating until every cell is decided. If the rules paint it into a
/// corner (a cell left with no option) the attempt is thrown away and retried, up to
/// [WFCConfig.maxIterations] times; if none succeeds, [generate] throws a [StateError] rather
/// than returning a level that breaks the rules.
///
/// Without [rules] every pairing is allowed, which makes the output seeded random noise.
/// Deterministic for a given seed, rules and size.
class WFCGenerator {
  final Random _rng;
  final WFCConfig _config;
  final List<int> _tileIds;
  final WFCRules? _rules;

  WFCGenerator({
    required int seed,
    required List<int> tileIds,
    WFCRules? rules,
    WFCConfig? config,
  }) : _rng = Random(seed),
       _config = config ?? const WFCConfig(),
       _tileIds = tileIds,
       _rules = rules;

  /// Generates a [width] x [height] level as row-major tile ids.
  List<int> generate(int width, int height) {
    for (var attempt = 0; attempt < _config.maxIterations; attempt++) {
      final result = _attempt(width, height);
      if (result != null) return result;
    }
    throw StateError(
      'WFC could not satisfy the rules for a ${width}x$height level in ${_config.maxIterations} attempts',
    );
  }

  List<int>? _attempt(int width, int height) {
    final cells = List<Set<int>>.generate(width * height, (_) => {..._tileIds});
    // Settle the rules once up front: with a single tile id every cell is already decided, so
    // the loop below would never propagate and a rule set that forbids it would go unnoticed.
    if (!_propagate(cells, width, height, [
      for (var i = 0; i < cells.length; i++) i,
    ]))
      return null;
    while (true) {
      // The undecided cell with the fewest options (ties: lowest index, for determinism).
      var pick = -1;
      for (var i = 0; i < cells.length; i++) {
        if (cells[i].length > 1 &&
            (pick == -1 || cells[i].length < cells[pick].length))
          pick = i;
      }
      if (pick == -1) break;
      final options = cells[pick].toList()..sort();
      cells[pick] = {options[_rng.nextInt(options.length)]};
      if (!_propagate(cells, width, height, [pick])) return null;
    }
    return [for (final c in cells) c.single];
  }

  /// Removes options that no longer have a supporting neighbour, outward from [starts]. False
  /// when a cell is left with none.
  bool _propagate(
    List<Set<int>> cells,
    int width,
    int height,
    List<int> starts,
  ) {
    final rules = _rules;
    if (rules == null) return true;
    final queue = [...starts];
    while (queue.isNotEmpty) {
      final idx = queue.removeLast();
      final x = idx % width, y = idx ~/ width;
      for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
        final nx = x + dx, ny = y + dy;
        if (nx < 0 || nx >= width || ny < 0 || ny >= height) continue;
        final n = ny * width + nx;
        final keep = {
          for (final t in cells[n])
            if (cells[idx].any((s) => rules.allows(s, t, dx, dy))) t,
        };
        if (keep.isEmpty) return false;
        if (keep.length < cells[n].length) {
          cells[n] = keep;
          queue.add(n);
        }
      }
    }
    return true;
  }
}

/// High-level procedural level generator that combines multiple algorithms.
class ProceduralLevelGenerator {
  final BSPGenerator _bsp;
  final CellularAutomataGenerator _cellular;
  final WFCGenerator? _wfc;

  ProceduralLevelGenerator({
    required int seed,
    BSPConfig? bspConfig,
    CellularAutomataConfig? cellularConfig,
    WFCConfig? wfcConfig,
    List<int>? wfcTileIds,
    WFCRules? wfcRules,
  }) : _bsp = BSPGenerator(seed: seed, config: bspConfig),
       _cellular = CellularAutomataGenerator(
         seed: seed + 1,
         config: cellularConfig,
       ),
       _wfc = wfcTileIds != null
           ? WFCGenerator(
               seed: seed + 2,
               tileIds: wfcTileIds,
               rules: wfcRules,
               config: wfcConfig,
             )
           : null;

  /// Generates a dungeon using BSP.
  Map<int, int> generateDungeon(int width, int height) {
    return _bsp.generate(width, height);
  }

  /// Generates a cave using Cellular Automata.
  List<int> generateCave(int width, int height) {
    return _cellular.generate(width, height);
  }

  /// Generates a level using WFC (if configured).
  List<int>? generateWFC(int width, int height) {
    return _wfc?.generate(width, height);
  }

  /// Generates a hybrid dungeon-cave level.
  Map<int, int> generateHybrid(int width, int height) {
    // Generate BSP dungeon
    final dungeon = _bsp.generate(width, height);

    // Generate cellular automata for cave-like areas
    final cave = _cellular.generate(width, height);

    // Blend: use dungeon rooms, cellular caves for corridors
    final blended = <int, int>{};
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final idx = y * width + x;
        final d = dungeon[idx] ?? 0;
        final c = cave[idx];

        if (d == 1) {
          blended[idx] = 1; // Dungeon room floor
        } else if (c == 1) {
          blended[idx] = 1; // Cave floor
        } else {
          blended[idx] = 2; // Wall
        }
      }
    }

    return blended;
  }

  /// Converts generated tiles to a TileMap.
  TileMap toTileMap(
    int width,
    int height,
    double tileWidth,
    double tileHeight,
    Map<int, int> tiles, {
    String? atlasId,
    Map<int, String>? regionByTileId,
  }) {
    final tileList = List<int>.filled(width * height, 0);
    tiles.forEach((k, v) {
      if (k >= 0 && k < width * height) tileList[k] = v;
    });

    return TileMap(
      cols: width,
      rows: height,
      tileWidth: tileWidth,
      tileHeight: tileHeight,
      tiles: tileList,
      solidTileIds: {2}, // Wall tiles are solid
      atlasId: atlasId,
      regionByTileId: regionByTileId ?? {1: 'floor', 2: 'wall'},
    );
  }
}

/// Deterministic seeded 2D value noise generator with smoothstep interpolation
/// and fractal Brownian motion ([fbm]). Returns values in `[0, 1]`.
class ValueNoise2D {
  final int seed;

  const ValueNoise2D({required this.seed});

  double _hash(int x, int y) {
    var h = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0x7fffffff;
    h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
    h = h ^ (h >> 16);
    return (h & 0x00ffffff) / 0x00ffffff;
  }

  double _smooth(double t) => t * t * (3.0 - 2.0 * t);

  /// Samples single-octave value noise at ([x], [y]), returning `[0, 1]`.
  double sample(double x, double y) {
    final x0 = x.floor();
    final y0 = y.floor();
    final fx = _smooth(x - x0);
    final fy = _smooth(y - y0);

    final v00 = _hash(x0, y0);
    final v10 = _hash(x0 + 1, y0);
    final v01 = _hash(x0, y0 + 1);
    final v11 = _hash(x0 + 1, y0 + 1);

    final nx0 = v00 + (v10 - v00) * fx;
    final nx1 = v01 + (v11 - v01) * fx;
    return nx0 + (nx1 - nx0) * fy;
  }

  /// Samples multi-octave fractal Brownian motion noise in `[0, 1]`.
  double fbm(
    double x,
    double y, {
    int octaves = 4,
    double persistence = 0.5,
    double lacunarity = 2.0,
  }) {
    var total = 0.0;
    var amplitude = 1.0;
    var frequency = 1.0;
    var maxValue = 0.0;
    for (var i = 0; i < octaves; i++) {
      total += sample(x * frequency, y * frequency) * amplitude;
      maxValue += amplitude;
      amplitude *= persistence;
      frequency *= lacunarity;
    }
    return maxValue > 0 ? total / maxValue : 0.0;
  }
}

/// Deterministic recursive-backtracker maze generator.
/// Produces a grid map (`index = y * width + x`) where `1` = corridor/floor
/// and `2` = wall.
class MazeGenerator {
  final Random _rng;

  MazeGenerator({required int seed}) : _rng = Random(seed);

  /// Generates a maze of size [width] x [height]. Works best with odd
  /// dimensions `>= 5` so outer borders remain walls.
  Map<int, int> generate(int width, int height) {
    final tiles = <int, int>{};
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        tiles[y * width + x] = 2;
      }
    }
    if (width < 3 || height < 3) return tiles;

    int idx(int x, int y) => y * width + x;
    final stack = <(int, int)>[(1, 1)];
    tiles[idx(1, 1)] = 1;
    const dirs = <(int, int)>[(0, -2), (2, 0), (0, 2), (-2, 0)];

    while (stack.isNotEmpty) {
      final (cx, cy) = stack.last;
      final candidates = <(int, int, int, int)>[];
      for (final (dx, dy) in dirs) {
        final nx = cx + dx;
        final ny = cy + dy;
        if (nx > 0 &&
            nx < width - 1 &&
            ny > 0 &&
            ny < height - 1 &&
            tiles[idx(nx, ny)] == 2) {
          candidates.add((nx, ny, cx + dx ~/ 2, cy + dy ~/ 2));
        }
      }
      if (candidates.isEmpty) {
        stack.removeLast();
        continue;
      }
      final pick = candidates[_rng.nextInt(candidates.length)];
      tiles[idx(pick.$3, pick.$4)] = 1;
      tiles[idx(pick.$1, pick.$2)] = 1;
      stack.add((pick.$1, pick.$2));
    }
    return tiles;
  }
}

/// Deterministic seeded 2D gradient (Perlin) noise returning values in `[0, 1]`
/// with smooth quintic fade curves and [fbm].
class PerlinNoise2D {
  PerlinNoise2D({required int seed}) : _perm = _buildPerm(seed);

  final List<int> _perm;

  static List<int> _buildPerm(int seed) {
    final rng = Random(seed);
    final p = List<int>.generate(256, (i) => i);
    for (var i = p.length - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final tmp = p[i];
      p[i] = p[j];
      p[j] = tmp;
    }
    return List<int>.generate(512, (i) => p[i & 255]);
  }

  static double _fade(double t) => t * t * t * (t * (t * 6 - 15) + 10);
  static double _lerp(double a, double b, double t) => a + t * (b - a);

  static double _grad(int hash, double x, double y) {
    return switch (hash & 7) {
      0 => x + y,
      1 => -x + y,
      2 => x - y,
      3 => -x - y,
      4 => x,
      5 => -x,
      6 => y,
      _ => -y,
    };
  }

  /// Samples Perlin noise at ([x], [y]), normalized to `[0, 1]`.
  double sample(double x, double y) {
    final xi = x.floor() & 255;
    final yi = y.floor() & 255;
    final xf = x - x.floor();
    final yf = y - y.floor();
    final u = _fade(xf);
    final v = _fade(yf);

    final aa = _perm[_perm[xi] + yi];
    final ab = _perm[_perm[xi] + yi + 1];
    final ba = _perm[_perm[xi + 1] + yi];
    final bb = _perm[_perm[xi + 1] + yi + 1];

    final x1 = _lerp(_grad(aa, xf, yf), _grad(ba, xf - 1, yf), u);
    final x2 = _lerp(_grad(ab, xf, yf - 1), _grad(bb, xf - 1, yf - 1), u);
    final raw = _lerp(x1, x2, v);
    return (raw * 0.5 + 0.5).clamp(0.0, 1.0);
  }

  /// Multi-octave fractal Brownian motion noise in `[0, 1]`.
  double fbm(
    double x,
    double y, {
    int octaves = 4,
    double persistence = 0.5,
    double lacunarity = 2.0,
  }) {
    var total = 0.0;
    var amplitude = 1.0;
    var frequency = 1.0;
    var maxValue = 0.0;
    for (var i = 0; i < octaves; i++) {
      total += sample(x * frequency, y * frequency) * amplitude;
      maxValue += amplitude;
      amplitude *= persistence;
      frequency *= lacunarity;
    }
    return maxValue > 0 ? total / maxValue : 0.0;
  }
}

/// Deterministic Bridson Poisson-disc point sampler producing evenly spaced
/// points within `[0, width] x [0, height]` separated by at least [minDistance].
class PoissonDiscSampler {
  PoissonDiscSampler({required int seed}) : _rng = Random(seed);

  final Random _rng;

  List<(double, double)> sample({
    required double width,
    required double height,
    required double minDistance,
    int maxAttempts = 24,
  }) {
    if (width <= 0 || height <= 0 || minDistance <= 0) return const [];
    final cellSize = minDistance / sqrt(2);
    final gridW = (width / cellSize).ceil();
    final gridH = (height / cellSize).ceil();
    final grid = List<int>.filled(gridW * gridH, -1);
    final points = <(double, double)>[];
    final active = <int>[];
    final minDistSq = minDistance * minDistance;

    bool fits(double px, double py) {
      if (px < 0 || py < 0 || px >= width || py >= height) return false;
      final gx = (px / cellSize).floor();
      final gy = (py / cellSize).floor();
      for (var oy = -2; oy <= 2; oy++) {
        for (var ox = -2; ox <= 2; ox++) {
          final nx = gx + ox;
          final ny = gy + oy;
          if (nx < 0 || ny < 0 || nx >= gridW || ny >= gridH) continue;
          final idx = grid[ny * gridW + nx];
          if (idx == -1) continue;
          final other = points[idx];
          final dx = px - other.$1;
          final dy = py - other.$2;
          if (dx * dx + dy * dy < minDistSq) return false;
        }
      }
      return true;
    }

    void addPoint(double px, double py) {
      final idx = points.length;
      points.add((px, py));
      active.add(idx);
      grid[(py / cellSize).floor() * gridW + (px / cellSize).floor()] = idx;
    }

    addPoint(_rng.nextDouble() * width, _rng.nextDouble() * height);
    while (active.isNotEmpty) {
      final pickIdx = _rng.nextInt(active.length);
      final base = points[active[pickIdx]];
      var found = false;
      for (var i = 0; i < maxAttempts; i++) {
        final angle = _rng.nextDouble() * pi * 2;
        final radius = minDistance * (1.0 + _rng.nextDouble());
        final px = base.$1 + cos(angle) * radius;
        final py = base.$2 + sin(angle) * radius;
        if (fits(px, py)) {
          addPoint(px, py);
          found = true;
          break;
        }
      }
      if (!found) {
        active.removeAt(pickIdx);
      }
    }
    return points;
  }
}

/// Deterministic random-walk cave/room carver ("drunkard's walk").
/// Produces a grid map (`index = y * width + x`) where `1` = floor and `2` = wall.
class DrunkardWalkGenerator {
  DrunkardWalkGenerator({required int seed}) : _rng = Random(seed);

  final Random _rng;

  Map<int, int> generate(
    int width,
    int height, {
    double fillFraction = 0.42,
    int maxSteps = 2000,
  }) {
    final tiles = <int, int>{
      for (var y = 0; y < height; y++)
        for (var x = 0; x < width; x++) y * width + x: 2,
    };
    if (width < 3 || height < 3) return tiles;

    var x = width ~/ 2;
    var y = height ~/ 2;
    var carved = 0;
    final target = ((width - 2) * (height - 2) * fillFraction.clamp(0.05, 0.9)).round();
    const dirs = <(int, int)>[(1, 0), (-1, 0), (0, 1), (0, -1)];

    for (var step = 0; step < maxSteps && carved < target; step++) {
      final idx = y * width + x;
      if (tiles[idx] == 2) {
        tiles[idx] = 1;
        carved++;
      }
      final d = dirs[_rng.nextInt(4)];
      x = (x + d.$1).clamp(1, width - 2);
      y = (y + d.$2).clamp(1, height - 2);
    }
    return tiles;
  }
}

/// Deterministic grid Voronoi region partitioner: assigns every cell `(x, y)`
/// the index of its nearest seed point (`0..seedCount - 1`).
class VoronoiCells2D {
  VoronoiCells2D({required int seed}) : _rng = Random(seed);

  final Random _rng;

  List<int> generate(int width, int height, {int seedCount = 12}) {
    if (width <= 0 || height <= 0 || seedCount <= 0) return const [];
    final seeds = <(double, double)>[
      for (var i = 0; i < seedCount; i++)
        (_rng.nextDouble() * width, _rng.nextDouble() * height),
    ];
    final out = List<int>.filled(width * height, 0);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        var best = 0;
        var bestDistSq = double.infinity;
        for (var i = 0; i < seeds.length; i++) {
          final dx = x - seeds[i].$1;
          final dy = y - seeds[i].$2;
          final dSq = dx * dx + dy * dy;
          if (dSq < bestDistSq) {
            bestDistSq = dSq;
            best = i;
          }
        }
        out[y * width + x] = best;
      }
    }
    return out;
  }
}
