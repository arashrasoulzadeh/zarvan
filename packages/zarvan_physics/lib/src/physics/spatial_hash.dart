import 'dart:typed_data';

import 'package:zarvan_core/zarvan_core.dart';

/// Uniform grid spatial hash for broad-phase collision — O(n) average
/// instead of O(n^2) pairwise checks. Validated at 10k entities in the
/// stress-test prototype before this engine was built.
///
/// Backed by a flat power-of-two open-addressing table with generation stamps
/// and flat `Int32List` intrusive linked-list buckets so [clear] is O(1) (no
/// per-cell `List` clears or `Map.remove` churn) and [insert] /
/// [forEachNearbyPair] incur zero per-cell heap allocations.
class SpatialHash {
  final double cellSize;
  final double _invCellSize;

  /// Cell coordinate clamp bounds so biased coords fit inside 21 bits and
  /// remain exact on both native VM and web.
  static const _bias = 1 << 20;

  /// Interleaved open-addressing hash table (stride 4):
  /// `[cx, cy, cellIdx, stamp]` so each probe touches a single cache line.
  Int32List _table = Int32List(64 * 4);
  int _tableSlots = 64;
  int _tableMask = 63;
  int _generation = 1;

  /// Active cells touched since the last [clear], stored in parallel dense
  /// arrays so [forEachNearbyPair] iterates linearly.
  Int32List _activeCx = Int32List(32);
  Int32List _activeCy = Int32List(32);
  Int32List _cellHead = Int32List(32);
  int _activeCount = 0;

  /// Flat intrusive linked-list nodes storing all inserted entities without
  /// allocating one `List<EntityId>` per occupied cell.
  Int32List _entityIds = Int32List(64);
  Int32List _entityNext = Int32List(64);
  int _entityCount = 0;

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
      final activeCap = expectedCapacity;
      _activeCx = Int32List(activeCap);
      _activeCy = Int32List(activeCap);
      _cellHead = Int32List(activeCap);
      _entityIds = Int32List(activeCap);
      _entityNext = Int32List(activeCap);
    }
  }

  @pragma('vm:prefer-inline')
  static int _clamp(int cell) => cell < 2 - _bias
      ? 2 - _bias
      : cell > _bias - 2
      ? _bias - 2
      : cell;

  @pragma('vm:prefer-inline')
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

  /// Resets this hash to empty in O(1), ready for the next `insert`/
  /// `forEachNearbyPair` cycle — advances the table generation without
  /// clearing per-cell lists or `Map.remove` churn.
  void clear() {
    _activeCount = 0;
    _entityCount = 0;
    _generation++;
    if (_generation == 0x7FFFFFFF) {
      _table.fillRange(0, _table.length, 0);
      _generation = 1;
    }
  }

  void insert(EntityId id, double x, double y) {
    final cx = _clamp((x * _invCellSize).floor());
    final cy = _clamp((y * _invCellSize).floor());

    // Allocate node slot first (amortized O(1)).
    final node = _entityCount++;
    if (node == _entityIds.length) {
      final nextCap = _entityIds.length * 2;
      _entityIds = Int32List(nextCap)..setRange(0, node, _entityIds);
      _entityNext = Int32List(nextCap)..setRange(0, node, _entityNext);
    }
    _entityIds[node] = id;

    var gen = _generation;
    var mask = _tableMask;
    var table = _table;
    var slot = _hashCell(cx, cy) & mask;
    var base = slot * 4;
    while (table[base + 3] == gen) {
      if (table[base] == cx && table[base + 1] == cy) {
        final cellIdx = table[base + 2];
        _entityNext[node] = _cellHead[cellIdx];
        _cellHead[cellIdx] = node;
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

    final cellIdx = _activeCount++;
    if (cellIdx == _activeCx.length) {
      final nextCap = _activeCx.length * 2;
      _activeCx = Int32List(nextCap)..setRange(0, cellIdx, _activeCx);
      _activeCy = Int32List(nextCap)..setRange(0, cellIdx, _activeCy);
      _cellHead = Int32List(nextCap)..setRange(0, cellIdx, _cellHead);
    }
    _activeCx[cellIdx] = cx;
    _activeCy[cellIdx] = cy;
    _cellHead[cellIdx] = node;
    _entityNext[node] = -1;

    table[base] = cx;
    table[base + 1] = cy;
    table[base + 2] = cellIdx;
    table[base + 3] = gen;
  }

  /// Returns the entities currently stored in cell `(cx, cy)`, or `null` if
  /// that cell is empty.
  List<EntityId>? bucketAtCell(int cx, int cy) {
    final head = _headAtCell(cx, cy);
    if (head < 0) return null;
    final out = <EntityId>[];
    var node = head;
    final ids = _entityIds;
    final next = _entityNext;
    while (node >= 0) {
      out.add(ids[node]);
      node = next[node];
    }
    return out;
  }

  @pragma('vm:prefer-inline')
  int _headAtCell(int cx, int cy) {
    final gen = _generation;
    final mask = _tableMask;
    final table = _table;
    var slot = _hashCell(cx, cy) & mask;
    var base = slot * 4;
    while (table[base + 3] == gen) {
      if (table[base] == cx && table[base + 1] == cy) {
        return _cellHead[table[base + 2]];
      }
      slot = (slot + 1) & mask;
      base = slot * 4;
    }
    return -1;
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
    final cellHead = _cellHead;
    final ids = _entityIds;
    final next = _entityNext;

    for (var c = 0; c < cellCount; c++) {
      final cx = activeCx[c];
      final cy = activeCy[c];
      final head = cellHead[c];

      // Same-cell pairs (no hash lookup needed).
      for (var i = head; i >= 0; i = next[i]) {
        final a = ids[i];
        for (var j = next[i]; j >= 0; j = next[j]) {
          onPair(a, ids[j]);
        }
      }

      // Forward-half neighbor cells: (0, +1), (+1, -1), (+1, 0), (+1, +1).
      final cxHash = cx * 73856093;
      final cx1 = cx + 1;
      final cx1Hash = cx1 * 73856093;

      _probeAndVisit(
        table, mask, gen, cellHead, ids, next, head,
        cx, cy + 1, (cxHash ^ ((cy + 1) * 19349663)) & mask, onPair,
      );
      _probeAndVisit(
        table, mask, gen, cellHead, ids, next, head,
        cx1, cy - 1, (cx1Hash ^ ((cy - 1) * 19349663)) & mask, onPair,
      );
      _probeAndVisit(
        table, mask, gen, cellHead, ids, next, head,
        cx1, cy, (cx1Hash ^ (cy * 19349663)) & mask, onPair,
      );
      _probeAndVisit(
        table, mask, gen, cellHead, ids, next, head,
        cx1, cy + 1, (cx1Hash ^ ((cy + 1) * 19349663)) & mask, onPair,
      );
    }
  }

  @pragma('vm:prefer-inline')
  static void _probeAndVisit(
    Int32List table,
    int mask,
    int gen,
    Int32List cellHead,
    Int32List ids,
    Int32List next,
    int headA,
    int targetCx,
    int targetCy,
    int startSlot,
    void Function(EntityId a, EntityId b) onPair,
  ) {
    var slot = startSlot;
    var base = slot * 4;
    while (table[base + 3] == gen) {
      if (table[base] == targetCx && table[base + 1] == targetCy) {
        final headB = cellHead[table[base + 2]];
        for (var i = headA; i >= 0; i = next[i]) {
          final a = ids[i];
          for (var j = headB; j >= 0; j = next[j]) {
            onPair(a, ids[j]);
          }
        }
        return;
      }
      slot = (slot + 1) & mask;
      base = slot * 4;
    }
  }
}
