import 'dart:isolate';
import 'dart:typed_data';

import 'package:zarvan_core/zarvan_core.dart';

import 'spatial_hash.dart';

/// A job that processes a chunk of collision pairs for the broadphase.
///
/// For off-thread isolate execution with large entity counts, prefer
/// [PackedBroadphaseJob], which uses `TransferableTypedData` instead of
/// copying `List<CollisionEntity>` and `Map<int, CollisionEntity>` across
/// isolate boundaries (~8x faster at n=5,000).
class CollisionBroadphaseJob
    implements Job<CollisionBroadphaseInput, CollisionBroadphaseOutput> {
  @override
  CollisionBroadphaseOutput run(CollisionBroadphaseInput input) {
    final pairs = <CollisionPair>[];
    final hash = SpatialHash(
      cellSize: input.cellSize,
      worldWidth: input.worldWidth,
    );
    final entities = input.entities;
    final entityMap = input.entityMap;

    // Insert entities into spatial hash
    for (var i = 0; i < entities.length; i++) {
      final entity = entities[i];
      hash.insert(entity.id, entity.x, entity.y);
    }

    // Find nearby pairs
    hash.forEachNearbyPair((a, b) {
      final entityA = entityMap[a]!;
      final entityB = entityMap[b]!;
      pairs.add(CollisionPair(entityA, entityB));
    });

    return CollisionBroadphaseOutput(pairs);
  }
}

/// Input for collision broadphase job.
class CollisionBroadphaseInput {
  final double cellSize;
  final double worldWidth;
  final List<CollisionEntity> entities;
  final Map<int, CollisionEntity> entityMap;

  CollisionBroadphaseInput({
    required this.cellSize,
    required this.worldWidth,
    required this.entities,
    required this.entityMap,
  });
}

/// Entity data for collision broadphase (serializable).
class CollisionEntity {
  final int id;
  final double x;
  final double y;
  final double radius;
  final int collisionGroup;
  final int collisionMask;
  final bool pushable;

  CollisionEntity({
    required this.id,
    required this.x,
    required this.y,
    required this.radius,
    required this.collisionGroup,
    required this.collisionMask,
    required this.pushable,
  });
}

/// A collision pair found by broadphase.
class CollisionPair {
  final CollisionEntity a;
  final CollisionEntity b;

  CollisionPair(this.a, this.b);
}

/// Output of collision broadphase job.
class CollisionBroadphaseOutput {
  final List<CollisionPair> pairs;

  CollisionBroadphaseOutput(this.pairs);
}

/// Zero-copy [TransferableTypedData]-backed input for [PackedBroadphaseJob].
///
/// Unlike [CollisionBroadphaseInput], which copies a `List<CollisionEntity>`
/// and `Map<int, CollisionEntity>` across isolate boundaries, this packs
/// entity IDs into an `Int32List` and interleaved `(x, y)` coordinates into a
/// `Float64List` so isolate hand-off stays O(1) regardless of entity count.
class PackedBroadphaseInput {
  final double cellSize;
  final double worldWidth;
  final int entityCount;
  final TransferableTypedData ids;
  final TransferableTypedData positions;

  PackedBroadphaseInput({
    required this.cellSize,
    required this.worldWidth,
    required this.entityCount,
    required this.ids,
    required this.positions,
  });

  /// Packs parallel [ids] (`length == count`) and interleaved [positions]
  /// (`length == count * 2`, `[x0, y0, x1, y1, ...]`) into transferable
  /// buffers.
  factory PackedBroadphaseInput.pack({
    required double cellSize,
    required double worldWidth,
    required Int32List ids,
    required Float64List positions,
  }) {
    assert(positions.length >= ids.length * 2);
    return PackedBroadphaseInput(
      cellSize: cellSize,
      worldWidth: worldWidth,
      entityCount: ids.length,
      ids: TransferableTypedData.fromList([ids]),
      positions: TransferableTypedData.fromList([positions]),
    );
  }

  /// Convenience packer from a list of [CollisionEntity] records.
  factory PackedBroadphaseInput.fromEntities({
    required double cellSize,
    required double worldWidth,
    required List<CollisionEntity> entities,
  }) {
    final n = entities.length;
    final ids = Int32List(n);
    final positions = Float64List(n * 2);
    for (var i = 0; i < n; i++) {
      final e = entities[i];
      ids[i] = e.id;
      positions[i * 2] = e.x;
      positions[i * 2 + 1] = e.y;
    }
    return PackedBroadphaseInput.pack(
      cellSize: cellSize,
      worldWidth: worldWidth,
      ids: ids,
      positions: positions,
    );
  }
}

/// Zero-copy [TransferableTypedData]-backed output of [PackedBroadphaseJob].
///
/// Pairs are stored as a flat `Int32List` of length `pairCount * 2`:
/// `[a0, b0, a1, b1, ...]`.
class PackedBroadphaseOutput {
  final int pairCount;
  final TransferableTypedData pairs;

  PackedBroadphaseOutput({required this.pairCount, required this.pairs});

  /// Materializes the flat `[a0, b0, a1, b1, ...]` pair list.
  ///
  /// Like all [TransferableTypedData], materialize this at most once.
  Int32List materializePairs() =>
      pairs.materialize().asInt32List(0, pairCount * 2);
}

/// High-throughput broadphase job that transfers packed typed arrays via
/// [TransferableTypedData] instead of copying Dart object graphs.
///
/// Produces the exact same deterministic pair ordering as
/// [CollisionBroadphaseJob].
class PackedBroadphaseJob
    implements Job<PackedBroadphaseInput, PackedBroadphaseOutput> {
  const PackedBroadphaseJob();

  @override
  PackedBroadphaseOutput run(PackedBroadphaseInput input) {
    final n = input.entityCount;
    if (n <= 1) {
      return PackedBroadphaseOutput(
        pairCount: 0,
        pairs: TransferableTypedData.fromList([Int32List(0)]),
      );
    }

    final ids = input.ids.materialize().asInt32List(0, n);
    final positions = input.positions.materialize().asFloat64List(0, n * 2);
    final hash = _acquireBroadphaseHash(input.cellSize, input.worldWidth, n);

    for (var i = 0; i < n; i++) {
      hash.insert(ids[i], positions[i * 2], positions[i * 2 + 1]);
    }

    var pairBuf = _packedPairScratch;
    var capacity = pairBuf.length;
    final minCapacity = n * 2 > 64 ? n * 2 : 64;
    if (capacity < minCapacity) {
      capacity = minCapacity;
      pairBuf = Int32List(capacity);
      _packedPairScratch = pairBuf;
    }
    var writeIdx = 0;

    hash.forEachNearbyPair((a, b) {
      if (writeIdx + 2 > capacity) {
        capacity *= 2;
        final next = Int32List(capacity);
        next.setRange(0, writeIdx, pairBuf);
        pairBuf = next;
        _packedPairScratch = pairBuf;
      }
      pairBuf[writeIdx++] = a;
      pairBuf[writeIdx++] = b;
    });

    return PackedBroadphaseOutput(
      pairCount: writeIdx ~/ 2,
      pairs: TransferableTypedData.fromList([
        Int32List.sublistView(pairBuf, 0, writeIdx),
      ]),
    );
  }
}

SpatialHash? _packedHashScratch;
double? _packedHashCellSize;
Int32List _packedPairScratch = Int32List(64);

SpatialHash _acquireBroadphaseHash(
  double cellSize,
  double worldWidth,
  int expectedCapacity,
) {
  final existing = _packedHashScratch;
  if (existing != null && _packedHashCellSize == cellSize) {
    existing.clear();
    return existing;
  }
  final hash = SpatialHash(
    cellSize: cellSize,
    worldWidth: worldWidth,
    expectedCapacity: expectedCapacity,
  );
  _packedHashScratch = hash;
  _packedHashCellSize = cellSize;
  return hash;
}

/// A job for pathfinding: A* over a tile grid, four-way, each step costing one.
///
/// Returns the centres of the tiles from the one holding the start to the one holding the goal
/// (both included), or an empty path when either lies outside the grid or inside a solid tile,
/// or no route exists. It knows nothing about gravity: [PathPoint.jumpRequired] and
/// [PathPoint.climbRequired] are always false, so this is for top-down or flying movement. For
/// platformer-aware paths use the platformer pathfinding on the main isolate.
/// Per-isolate reusable scratch buffers for [PathfindingJob].
///
/// Generation-stamping (`_seenStamp` / `_closedStamp`) turns per-query array
/// allocation and `fillRange` clears into O(1) counter increments while keeping
/// [PathfindingJob] stateless and trivially sendable across isolates.
class _PathfindingScratch {
  Int32List cost = Int32List(0);
  Int32List from = Int32List(0);
  Uint32List seenStamp = Uint32List(0);
  Uint32List closedStamp = Uint32List(0);
  int generation = 0;

  Int32List heapKeys = Int32List(256);
  Int32List heapF = Int32List(256);
  int heapLen = 0;

  void prepare(int total) {
    if (cost.length < total) {
      cost = Int32List(total);
      from = Int32List(total);
      seenStamp = Uint32List(total);
      closedStamp = Uint32List(total);
      generation = 0;
    }
    generation++;
    if (generation == 0xFFFFFFFF) {
      seenStamp.fillRange(0, seenStamp.length, 0);
      closedStamp.fillRange(0, closedStamp.length, 0);
      generation = 1;
    }
    heapLen = 0;
  }

  void heapPush(int k, int f) {
    var i = heapLen;
    if (i == heapKeys.length) {
      final nextLen = heapKeys.length * 2;
      final nextKeys = Int32List(nextLen)..setRange(0, i, heapKeys);
      final nextF = Int32List(nextLen)..setRange(0, i, heapF);
      heapKeys = nextKeys;
      heapF = nextF;
    }
    heapLen = i + 1;
    while (i > 0) {
      final p = (i - 1) >> 1;
      final pf = heapF[p];
      if (f < pf || (f == pf && k < heapKeys[p])) {
        heapKeys[i] = heapKeys[p];
        heapF[i] = pf;
        i = p;
      } else {
        break;
      }
    }
    heapKeys[i] = k;
    heapF[i] = f;
  }

  int heapPop() {
    final top = heapKeys[0];
    final len = --heapLen;
    if (len > 0) {
      final lastKey = heapKeys[len];
      final lastF = heapF[len];
      var i = 0;
      while (true) {
        final left = (i << 1) + 1;
        if (left >= len) break;
        var best = left;
        final right = left + 1;
        if (right < len) {
          final lf = heapF[left];
          final rf = heapF[right];
          if (rf < lf || (rf == lf && heapKeys[right] < heapKeys[left])) {
            best = right;
          }
        }
        final bf = heapF[best];
        if (bf < lastF || (bf == lastF && heapKeys[best] < lastKey)) {
          heapKeys[i] = heapKeys[best];
          heapF[i] = bf;
          i = best;
        } else {
          break;
        }
      }
      heapKeys[i] = lastKey;
      heapF[i] = lastF;
    }
    return top;
  }
}

final _PathfindingScratch _pathfindingScratch = _PathfindingScratch();

/// Worker job that runs A* grid pathfinding off the main thread.
class PathfindingJob implements Job<PathfindingInput, PathfindingOutput> {
  @override
  PathfindingOutput run(PathfindingInput input) {
    final grid = input.grid;
    final rows = grid.length;
    final cols = rows == 0 ? 0 : grid.first.length;
    final tw = input.tileWidth, th = input.tileHeight;
    final sc = (input.startX / tw).floor(), sr = (input.startY / th).floor();
    final gc = (input.goalX / tw).floor(), gr = (input.goalY / th).floor();

    if (sc < 0 || sr < 0 || sc >= cols || sr >= rows || grid[sr][sc] != 0) {
      return PathfindingOutput(const []);
    }
    if (gc < 0 || gr < 0 || gc >= cols || gr >= rows || grid[gr][gc] != 0) {
      return PathfindingOutput(const []);
    }

    final total = rows * cols;
    final scratch = _pathfindingScratch..prepare(total);
    final cost = scratch.cost;
    final from = scratch.from;
    final seenStamp = scratch.seenStamp;
    final closedStamp = scratch.closedStamp;
    final gen = scratch.generation;

    final startKey = sr * cols + sc;
    final goalKey = gr * cols + gc;
    cost[startKey] = 0;
    from[startKey] = -1;
    seenStamp[startKey] = gen;

    // Binary min-heap ordered by (f, tileKey) so tie-breaking stays strictly
    // deterministic while reducing frontier extraction from O(V) to O(log V).
    scratch.heapPush(startKey, (sc - gc).abs() + (sr - gr).abs());

    void visit(int nc, int nr, int cur, int ng) {
      if (nc < 0 || nr < 0 || nc >= cols || nr >= rows) return;
      if (grid[nr][nc] != 0) return;
      final nk = nr * cols + nc;
      if (closedStamp[nk] == gen) return;
      if (seenStamp[nk] != gen || ng < cost[nk]) {
        seenStamp[nk] = gen;
        cost[nk] = ng;
        from[nk] = cur;
        scratch.heapPush(nk, ng + (nc - gc).abs() + (nr - gr).abs());
      }
    }

    while (scratch.heapLen > 0) {
      final cur = scratch.heapPop();
      if (closedStamp[cur] == gen) continue;
      closedStamp[cur] = gen;
      if (cur == goalKey) {
        final tiles = <int>[cur];
        var prev = from[cur];
        while (prev != -1) {
          tiles.add(prev);
          prev = from[prev];
        }
        final halfW = tw * 0.5;
        final halfH = th * 0.5;
        return PathfindingOutput([
          for (var i = tiles.length - 1; i >= 0; i--)
            PathfindingJobPoint(
              x: (tiles[i] % cols) * tw + halfW,
              y: (tiles[i] ~/ cols) * th + halfH,
            ),
        ]);
      }
      final c = cur % cols;
      final r = cur ~/ cols;
      final ng = cost[cur] + 1;
      visit(c, r - 1, cur, ng);
      visit(c + 1, r, cur, ng);
      visit(c, r + 1, cur, ng);
      visit(c - 1, r, cur, ng);
    }
    return PathfindingOutput(const []);
  }
}

/// Input for pathfinding job.
class PathfindingInput {
  final double startX;
  final double startY;
  final double goalX;
  final double goalY;
  final List<List<int>> grid; // 0 = empty, 1 = solid
  final int tileWidth;
  final int tileHeight;

  PathfindingInput({
    required this.startX,
    required this.startY,
    required this.goalX,
    required this.goalY,
    required this.grid,
    required this.tileWidth,
    required this.tileHeight,
  });
}

/// Output of pathfinding job.
class PathfindingOutput {
  final List<PathfindingJobPoint> path;

  PathfindingOutput(this.path);
}

/// A simple path point.
class PathfindingJobPoint {
  final double x;
  final double y;
  final bool jumpRequired;
  final bool climbRequired;

  PathfindingJobPoint({
    required this.x,
    required this.y,
    this.jumpRequired = false,
    this.climbRequired = false,
  });
}
