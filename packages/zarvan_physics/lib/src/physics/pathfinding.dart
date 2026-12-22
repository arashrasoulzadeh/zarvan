
import 'dart:typed_data';

import 'package:zarvan_core/zarvan_core.dart';
/// One waypoint of a path from `findPath` -- a tile cell's world-space
/// center.
class PathPoint {
  final double x;
  final double y;

  /// True if reaching this point requires a jump from the previous point.
  final bool jumpRequired;

  /// True if reaching this point requires climbing (ladder).
  final bool climbRequired;

  PathPoint(
    this.x,
    this.y, {
    this.jumpRequired = false,
    this.climbRequired = false,
  });

  PathPoint copyWith({
    double? x,
    double? y,
    bool? jumpRequired,
    bool? climbRequired,
  }) {
    return PathPoint(
      x ?? this.x,
      y ?? this.y,
      jumpRequired: jumpRequired ?? this.jumpRequired,
      climbRequired: climbRequired ?? this.climbRequired,
    );
  }
}

/// A* pathfinding over [map]'s grid, 4-directional (no diagonal
/// movement -- simplest to reason about for a platformer's mostly-flat
/// tile grids, and avoids "can I actually fit through this diagonal
/// gap" corner-cutting questions). Only `solidTileIds` block -- one-way
/// and slope tiles don't (they're walkable surfaces, not walls, same
/// reasoning `raycastTileMap` uses).
///
/// Returns waypoints from the step *after* the start cell through the
/// goal cell (inclusive), as world-space cell centers -- empty if
/// [toX]/[toY] is already in the same cell as [fromX]/[fromY], if the
/// goal cell is blocked, or if no path exists at all.
///
/// Uses a binary min-heap (`_MinHeap`, private to this file -- a small
/// enough data structure that a `package:collection` dependency wasn't
/// worth adding just for this) as its open set: O(log n) insert/
/// extract-min instead of the O(n log n) sort-then-take-first a plain
/// list previously did every iteration. Doesn't implement decrease-key
/// (a node can be pushed more than once if a cheaper path to it is
/// found later) -- the existing `closed` set already discards a stale
/// duplicate the moment it's popped a second time, so this stays
/// correct without the extra bookkeeping a full decrease-key would
/// need.
List<PathPoint> findPath(
  TileMap map,
  Position origin,
  double fromX,
  double fromY,
  double toX,
  double toY,
) {
  int colOf(double x) => ((x - origin.x) / map.tileWidth).floor();
  int rowOf(double y) => ((y - origin.y) / map.tileHeight).floor();
  bool blocked(int col, int row) {
    if (col < 0 || col >= map.cols || row < 0 || row >= map.rows) return true;
    return map.solidTileIds.contains(map.tileAt(col, row));
  }

  final startCol = colOf(fromX);
  final startRow = rowOf(fromY);
  final goalCol = colOf(toX);
  final goalRow = rowOf(toY);
  if ((startCol == goalCol && startRow == goalRow) ||
      blocked(goalCol, goalRow)) {
    return [];
  }

  final cols = map.cols;
  final rows = map.rows;
  final total = cols * rows;
  final startKey = startRow * cols + startCol;
  final goalKey = goalRow * cols + goalCol;

  final scratch = _findPathScratch..prepare(total);
  final gScore = scratch.gScore;
  final cameFrom = scratch.cameFrom;
  final seenStamp = scratch.seenStamp;
  final closedStamp = scratch.closedStamp;
  final gen = scratch.generation;

  gScore[startKey] = 0;
  seenStamp[startKey] = gen;
  scratch.heapPush(
    startKey,
    (startCol - goalCol).abs() + (startRow - goalRow).abs(),
  );

  void visit(int nCol, int nRow, int currentKey, int tentativeG) {
    if (blocked(nCol, nRow)) return;
    final nKey = nRow * cols + nCol;
    if (closedStamp[nKey] == gen) return;
    if (seenStamp[nKey] != gen || tentativeG < gScore[nKey]) {
      seenStamp[nKey] = gen;
      gScore[nKey] = tentativeG;
      cameFrom[nKey] = currentKey;
      scratch.heapPush(
        nKey,
        tentativeG + (nCol - goalCol).abs() + (nRow - goalRow).abs(),
      );
    }
  }

  while (scratch.heapLen > 0) {
    final currentKey = scratch.heapPop();
    if (currentKey == goalKey) {
      return _reconstructPathTyped(cameFrom, startKey, currentKey, map, origin);
    }
    if (closedStamp[currentKey] == gen) continue;
    closedStamp[currentKey] = gen;

    final col = currentKey % cols;
    final row = currentKey ~/ cols;
    final tentativeG = gScore[currentKey] + 1;
    visit(col - 1, row, currentKey, tentativeG);
    visit(col + 1, row, currentKey, tentativeG);
    visit(col, row - 1, currentKey, tentativeG);
    visit(col, row + 1, currentKey, tentativeG);
  }
  return []; // goal unreachable
}

List<PathPoint> _reconstructPathTyped(
  Int32List cameFrom,
  int startKey,
  int goalKey,
  TileMap map,
  Position origin,
) {
  final cols = map.cols;
  final tw = map.tileWidth;
  final th = map.tileHeight;
  final halfW = tw * 0.5;
  final halfH = th * 0.5;
  final path = <PathPoint>[];
  var k = goalKey;
  while (k != startKey) {
    final col = k % cols;
    final row = k ~/ cols;
    path.add(
      PathPoint(origin.x + col * tw + halfW, origin.y + row * th + halfH),
    );
    k = cameFrom[k];
  }
  return path.reversed.toList();
}

/// Per-isolate reusable generation-stamped scratch buffers for [findPath].
class _FindPathScratch {
  Int32List gScore = Int32List(0);
  Int32List cameFrom = Int32List(0);
  Uint32List seenStamp = Uint32List(0);
  Uint32List closedStamp = Uint32List(0);
  int generation = 0;

  Int32List heapKeys = Int32List(256);
  Int32List heapF = Int32List(256);
  int heapLen = 0;

  void prepare(int total) {
    if (gScore.length < total) {
      gScore = Int32List(total);
      cameFrom = Int32List(total);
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
      heapKeys = Int32List(nextLen)..setRange(0, i, heapKeys);
      heapF = Int32List(nextLen)..setRange(0, i, heapF);
    }
    heapLen = i + 1;
    while (i > 0) {
      final p = (i - 1) >> 1;
      if (f >= heapF[p]) break;
      heapKeys[i] = heapKeys[p];
      heapF[i] = heapF[p];
      i = p;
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
        if (right < len && heapF[right] < heapF[left]) best = right;
        if (heapF[best] >= lastF) break;
        heapKeys[i] = heapKeys[best];
        heapF[i] = heapF[best];
        i = best;
      }
      heapKeys[i] = lastKey;
      heapF[i] = lastF;
    }
    return top;
  }
}

final _FindPathScratch _findPathScratch = _FindPathScratch();
