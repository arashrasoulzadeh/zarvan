
import 'package:zarvan_core/zarvan_core.dart';
/// Uniform grid spatial hash for broad-phase collision — O(n) average
/// instead of O(n^2) pairwise checks. Validated at 10k entities in the
/// stress-test prototype before this engine was built.
class SpatialHash {
  final double cellSize;
  final double _invCellSize;
  final Map<int, List<EntityId>> _cells = {};

  /// Offset added to a cell coordinate so negative cells pack into a
  /// non-negative key, and the stride one row of cells is spread over. Keys
  /// stay below 2^42, inside the 53 bits an `int` keeps exactly on the web.
  static const _bias = 1 << 20;
  static const _stride = 1 << 21;

  /// Keys and buckets actually touched since the last [clear] — stored in
  /// parallel lists so [forEachNearbyPair] and [clear] iterate directly
  /// without allocating `_cells.entries` wrappers.
  final List<int> _activeKeys = [];
  final List<List<EntityId>> _activeBuckets = [];

  /// Emptied buckets [clear] recycles here instead of discarding, so
  /// [insert] can hand a cell that's newly active *this* cycle an
  /// already-allocated `List` instead of allocating a fresh one —
  /// bounded by the largest number of simultaneously-active cells this
  /// instance has ever seen in one cycle, not by total cells ever
  /// touched across its lifetime.
  final List<List<EntityId>> _bucketPool = [];

  /// [worldWidth] is kept for source compatibility and no longer matters:
  /// cells are keyed by their own (column, row), so positions outside
  /// `[0, worldWidth)` (a level wider than the world, an entity knocked past
  /// the edge) are hashed like any other instead of aliasing into a
  /// neighbouring row, which used to pile unrelated entities into one bucket
  /// and make the broad-phase quadratic.
  SpatialHash({required this.cellSize, required double worldWidth})
    : _invCellSize = 1.0 / cellSize;

  static int _clamp(int cell) => cell < 2 - _bias
      ? 2 - _bias
      : cell > _bias - 2
      ? _bias - 2
      : cell;

  static int _pack(int cx, int cy) => (cy + _bias) * _stride + (cx + _bias);

  int _keyFor(double x, double y) => _pack(
    _clamp((x * _invCellSize).floor()),
    _clamp((y * _invCellSize).floor()),
  );

  /// Resets this hash to empty, ready for the next `insert`/
  /// `forEachNearbyPair` cycle — recycles each active cell's bucket
  /// `List` into [_bucketPool].
  void clear() {
    for (var i = 0; i < _activeKeys.length; i++) {
      _cells.remove(_activeKeys[i]);
      final bucket = _activeBuckets[i];
      bucket.clear();
      _bucketPool.add(bucket);
    }
    _activeKeys.clear();
    _activeBuckets.clear();
  }

  void insert(EntityId id, double x, double y) {
    final key = _keyFor(x, y);
    var bucket = _cells[key];
    if (bucket == null) {
      bucket = _bucketPool.isNotEmpty ? _bucketPool.removeLast() : <EntityId>[];
      _cells[key] = bucket;
      _activeKeys.add(key);
      _activeBuckets.add(bucket);
    }
    bucket.add(id);
  }

  /// Returns the entities currently stored in cell `(cx, cy)`, or `null` if
  /// that cell is empty. Does not allocate.
  List<EntityId>? bucketAtCell(int cx, int cy) =>
      _cells[_pack(_clamp(cx), _clamp(cy))];

  /// Runs [onPair] for every entity pair that might collide (same or
  /// neighboring cell). Caller does the actual distance check.
  void forEachNearbyPair(void Function(EntityId a, EntityId b) onPair) {
    final cellCount = _activeKeys.length;
    for (var c = 0; c < cellCount; c++) {
      final key = _activeKeys[c];
      final bucket = _activeBuckets[c];
      final len = bucket.length;

      // Same-cell pairs (no hash lookup needed).
      for (var i = 0; i < len; i++) {
        final a = bucket[i];
        for (var j = i + 1; j < len; j++) {
          onPair(a, bucket[j]);
        }
      }

      // Forward-half neighbor cells: (0, +1), (+1, -1), (+1, 0), (+1, +1).
      // Because _clamp keeps coordinates 2 cells away from +/- _bias, constant
      // key offsets never wrap across rows.
      _visitNeighbor(bucket, len, _cells[key + _stride], onPair);
      _visitNeighbor(bucket, len, _cells[key + 1 - _stride], onPair);
      _visitNeighbor(bucket, len, _cells[key + 1], onPair);
      _visitNeighbor(bucket, len, _cells[key + 1 + _stride], onPair);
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
