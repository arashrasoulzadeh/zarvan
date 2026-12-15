import 'dart:isolate';
import 'dart:typed_data';

import 'package:zarvan_core/zarvan_core.dart';

import 'spatial_hash.dart';

/// A job that processes a chunk of collision pairs for the broadphase.
class CollisionBroadphaseJob
    implements Job<CollisionBroadphaseInput, CollisionBroadphaseOutput> {
  @override
  CollisionBroadphaseOutput run(CollisionBroadphaseInput input) {
    final pairs = <CollisionPair>[];
    final hash = SpatialHash(
      cellSize: input.cellSize,
      worldWidth: input.worldWidth,
    );

    // Insert entities into spatial hash
    for (final entity in input.entities) {
      hash.insert(entity.id, entity.x, entity.y);
    }

    // Find nearby pairs
    hash.forEachNearbyPair((a, b) {
      final entityA = input.entityMap[a]!;
      final entityB = input.entityMap[b]!;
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
    final hash = SpatialHash(
      cellSize: input.cellSize,
      worldWidth: input.worldWidth,
    );

    for (var i = 0; i < n; i++) {
      hash.insert(ids[i], positions[i * 2], positions[i * 2 + 1]);
    }

    var capacity = n * 2;
    if (capacity < 64) capacity = 64;
    var pairBuf = Int32List(capacity);
    var writeIdx = 0;

    hash.forEachNearbyPair((a, b) {
      if (writeIdx + 2 > capacity) {
        capacity *= 2;
        final next = Int32List(capacity);
        next.setRange(0, writeIdx, pairBuf);
        pairBuf = next;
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

/// A job for pathfinding: A* over a tile grid, four-way, each step costing one.
///
/// Returns the centres of the tiles from the one holding the start to the one holding the goal
/// (both included), or an empty path when either lies outside the grid or inside a solid tile,
/// or no route exists. It knows nothing about gravity: [PathPoint.jumpRequired] and
/// [PathPoint.climbRequired] are always false, so this is for top-down or flying movement. For
/// platformer-aware paths use the platformer pathfinding on the main isolate.
class PathfindingJob implements Job<PathfindingInput, PathfindingOutput> {
  @override
  PathfindingOutput run(PathfindingInput input) {
    final grid = input.grid;
    final rows = grid.length;
    final cols = rows == 0 ? 0 : grid.first.length;
    final tw = input.tileWidth, th = input.tileHeight;
    final sc = (input.startX / tw).floor(), sr = (input.startY / th).floor();
    final gc = (input.goalX / tw).floor(), gr = (input.goalY / th).floor();

    bool open(int c, int r) =>
        c >= 0 && r >= 0 && c < cols && r < rows && grid[r][c] == 0;
    if (!open(sc, sr) || !open(gc, gr)) return PathfindingOutput(const []);

    final total = rows * cols;
    const inf = 0x3FFFFFFF;
    final cost = Int32List(total)..fillRange(0, total, inf);
    final from = Int32List(total)..fillRange(0, total, -1);
    final closed = Uint8List(total);

    final startKey = sr * cols + sc;
    final goalKey = gr * cols + gc;
    cost[startKey] = 0;

    // Binary min-heap ordered by (f, tileKey) so tie-breaking stays strictly
    // deterministic while reducing frontier extraction from O(V) to O(log V).
    final heapKeys = <int>[startKey];
    final heapF = <int>[(sc - gc).abs() + (sr - gr).abs()];

    void heapPush(int k, int f) {
      var i = heapKeys.length;
      heapKeys.add(k);
      heapF.add(f);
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
      final lastKey = heapKeys.removeLast();
      final lastF = heapF.removeLast();
      final len = heapKeys.length;
      if (len > 0) {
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

    while (heapKeys.isNotEmpty) {
      final cur = heapPop();
      if (closed[cur] != 0) continue;
      closed[cur] = 1;
      if (cur == goalKey) {
        final tiles = <int>[cur];
        var prev = from[cur];
        while (prev != -1) {
          tiles.add(prev);
          prev = from[prev];
        }
        return PathfindingOutput([
          for (var i = tiles.length - 1; i >= 0; i--)
            PathfindingJobPoint(
              x: (tiles[i] % cols + 0.5) * tw,
              y: (tiles[i] ~/ cols + 0.5) * th,
            ),
        ]);
      }
      final c = cur % cols;
      final r = cur ~/ cols;
      final ng = cost[cur] + 1;
      for (final (dc, dr) in const [(0, -1), (1, 0), (0, 1), (-1, 0)]) {
        final nc = c + dc;
        final nr = r + dr;
        if (!open(nc, nr)) continue;
        final nk = nr * cols + nc;
        if (closed[nk] != 0) continue;
        if (ng < cost[nk]) {
          cost[nk] = ng;
          from[nk] = cur;
          heapPush(nk, ng + (nc - gc).abs() + (nr - gr).abs());
        }
      }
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
