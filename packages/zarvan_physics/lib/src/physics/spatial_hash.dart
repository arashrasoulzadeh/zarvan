
import 'dart:typed_data';

import 'package:zarvan_core/zarvan_core.dart';

/// Uniform grid spatial hash for broad-phase collision — O(n) average
/// instead of O(n^2) pairwise checks. Validated at 10k entities in the
/// stress-test prototype before this engine was built.
///
/// Backed by a flat power-of-two open-addressing table with generation stamps
/// so [clear] is O(active cells) without `Map.remove` churn or linked-list
/// overhead.
class SpatialHash {
  final double cellSize;
  final double _invCellSize;

  /// Cell coordinate clamp bounds so biased coords fit inside 21 bits and
  /// remain exact on both native VM and web.
  static const _bias = 1 << 20;

  /// Interleaved open-addressing hash table (stride 4):
  /// `[cx, cy, bucketIdx, stamp]` so each probe touches a single cache line.
  Int32List _table = Int32List(64 * 4);
  int _tableSlots = 64;
  int _tableMask = 63;
  int _generation = 1;

  /// Active cells touched since the last [clear], stored in parallel dense
  /// arrays so [forEachNearbyPair] and [clear] iterate linearly.
  Int32List _activeCx = Int32List(32);
  Int32List _activeCy = Int32List(32);
  final List<List<EntityId>> _buckets = [];
  int _activeCount = 0;

  /// [worldWidth] is kept for source compatibility and no longer matters:
  /// cells are keyed by their own (column, row), so positions outside
  /// `[0, worldWidth)` (a level wider than the world, an entity knocked past
  /// the edge) are hashed like any other instead of aliasing into a
  /// neighbouring row, which used to pile unrelated entities into one bucket
  /// and make the broad-phase quadratic.
  SpatialHash({
    required this.cellSize,
    required double worldWidth,
    int expectedCapacity = 0,
  }) : _invCellSize = 1.0 / cellSize {
    if (expectedCapacity > 32) {
      var cap = 64;
      while (cap < expectedCapacity * 2) {
        cap *= 2;
      }
      _tableSlots = cap;
      _table = Int32List(cap * 4);
      _tableMask = cap - 1;
      final activeCap = expectedCapacity > 32 ? expectedCapacity : 32;
      _activeCx = Int32List(activeCap);
      _activeCy = Int32List(activeCap);
    }
  }

  static int _clamp(int cell) => cell < 2 - _bias
      ? 2 - _bias
      : cell > _bias - 2
      ? _bias - 2
      : cell;

  static int _hashCell(int cx, int cy) => (cx * 73856093) ^ (cy * 19349663);

  void _growTable() {
    final newCap = _tableSlots * 2;
    final newMask = newCap - 1;
    final newTable = Int32List(newCap * 4);
    final gen = _generation;

    for (var i = 0; i < _activeCount; i++) {
      final cx = _activeCx[i];
      final cy = _activeCy[i];
      var slot = _hashCell(cx, cy) & newMask;
      while (newTable[slot * 4 + 3] == gen) {
        slot = (slot + 1) & newMask;
      }
      final base = slot * 4;
      newTable[base] = cx;
      newTable[base + 1] = cy;
      newTable[base + 2] = i;
      newTable[base + 3] = gen;
    }

    _table = newTable;
    _tableSlots = newCap;
    _tableMask = newMask;
  }

  /// Resets this hash to empty, ready for the next `insert`/
  /// `forEachNearbyPair` cycle — empties active bucket lists in place and
  /// advances the table generation without `Map.remove` churn.
  void clear() {
    for (var i = 0; i < _activeCount; i++) {
      _buckets[i].clear();
    }
    _activeCount = 0;
    _generation++;
    if (_generation == 0x7FFFFFFF) {
      _table.fillRange(0, _table.length, 0);
      _generation = 1;
    }
  }

  void insert(EntityId id, double x, double y) {
    final cx = _clamp((x * _invCellSize).floor());
    final cy = _clamp((y * _invCellSize).floor());

    var gen = _generation;
    var mask = _tableMask;
    var table = _table;
    var slot = _hashCell(cx, cy) & mask;
    var base = slot * 4;
    while (table[base + 3] == gen) {
      if (table[base] == cx && table[base + 1] == cy) {
        _buckets[table[base + 2]].add(id);
        return;
      }
      slot = (slot + 1) & mask;
      base = slot * 4;
    }

    if ((_activeCount + 1) * 2 > _tableSlots) {
      _growTable();
      gen = _generation;
      mask = _tableMask;
      table = _table;
      slot = _hashCell(cx, cy) & mask;
      base = slot * 4;
      while (table[base + 3] == gen) {
        slot = (slot + 1) & mask;
        base = slot * 4;
      }
    }

    final bucketIdx = _activeCount++;
    if (bucketIdx == _buckets.length) {
      _buckets.add(<EntityId>[]);
    }
    if (bucketIdx == _activeCx.length) {
      final nextCap = _activeCx.length * 2;
      _activeCx = Int32List(nextCap)..setRange(0, bucketIdx, _activeCx);
      _activeCy = Int32List(nextCap)..setRange(0, bucketIdx, _activeCy);
    }
    _activeCx[bucketIdx] = cx;
    _activeCy[bucketIdx] = cy;

    table[base] = cx;
    table[base + 1] = cy;
    table[base + 2] = bucketIdx;
    table[base + 3] = gen;

    _buckets[bucketIdx].add(id);
  }

  /// Returns the entities currently stored in cell `(cx, cy)`, or `null` if
  /// that cell is empty. Does not allocate.
  List<EntityId>? bucketAtCell(int cx, int cy) {
    final gen = _generation;
    final mask = _tableMask;
    final table = _table;
    var slot = _hashCell(cx, cy) & mask;
    var base = slot * 4;
    while (table[base + 3] == gen) {
      if (table[base] == cx && table[base + 1] == cy) {
        return _buckets[table[base + 2]];
      }
      slot = (slot + 1) & mask;
      base = slot * 4;
    }
    return null;
  }

  /// Runs [onPair] for every entity pair that might collide (same or
  /// neighboring cell). Caller does the actual distance check.
  void forEachNearbyPair(void Function(EntityId a, EntityId b) onPair) {
    final cellCount = _activeCount;
    final gen = _generation;
    final mask = _tableMask;
    final table = _table;
    final activeCx = _activeCx;
    final activeCy = _activeCy;
    final buckets = _buckets;

    for (var c = 0; c < cellCount; c++) {
      final cx = activeCx[c];
      final cy = activeCy[c];
      final bucket = buckets[c];
      final len = bucket.length;

      // Same-cell pairs (no hash lookup needed).
      for (var i = 0; i < len; i++) {
        final a = bucket[i];
        for (var j = i + 1; j < len; j++) {
          onPair(a, bucket[j]);
        }
      }

      // Forward-half neighbor cells: (0, +1), (+1, -1), (+1, 0), (+1, +1).
      final cxHash = cx * 73856093;
      final cx1 = cx + 1;
      final cx1Hash = cx1 * 73856093;

      var slot = (cxHash ^ ((cy + 1) * 19349663)) & mask;
      var base = slot * 4;
      while (table[base + 3] == gen) {
        if (table[base] == cx && table[base + 1] == cy + 1) {
          _visitNeighbor(bucket, len, buckets[table[base + 2]], onPair);
          break;
        }
        slot = (slot + 1) & mask;
        base = slot * 4;
      }

      slot = (cx1Hash ^ ((cy - 1) * 19349663)) & mask;
      base = slot * 4;
      while (table[base + 3] == gen) {
        if (table[base] == cx1 && table[base + 1] == cy - 1) {
          _visitNeighbor(bucket, len, buckets[table[base + 2]], onPair);
          break;
        }
        slot = (slot + 1) & mask;
        base = slot * 4;
      }

      slot = (cx1Hash ^ (cy * 19349663)) & mask;
      base = slot * 4;
      while (table[base + 3] == gen) {
        if (table[base] == cx1 && table[base + 1] == cy) {
          _visitNeighbor(bucket, len, buckets[table[base + 2]], onPair);
          break;
        }
        slot = (slot + 1) & mask;
        base = slot * 4;
      }

      slot = (cx1Hash ^ ((cy + 1) * 19349663)) & mask;
      base = slot * 4;
      while (table[base + 3] == gen) {
        if (table[base] == cx1 && table[base + 1] == cy + 1) {
          _visitNeighbor(bucket, len, buckets[table[base + 2]], onPair);
          break;
        }
        slot = (slot + 1) & mask;
        base = slot * 4;
      }
    }
  }

  static void _visitNeighbor(
    List<EntityId> bucket,
    int len,
    List<EntityId>? neighbors,
    void Function(EntityId a, EntityId b) onPair,
  ) {
    if (neighbors == null) return;
    final nLen = neighbors.length;
    for (var i = 0; i < len; i++) {
      final a = bucket[i];
      for (var j = 0; j < nLen; j++) {
        onPair(a, neighbors[j]);
      }
    }
  }
}
