import 'package:zarvan_core/zarvan_core.dart';
import 'spatial_hash.dart';

/// Cell size to fall back on when there's nothing to size from yet (no
/// `Collider`s in the world this tick) -- matches this system's
/// original fixed default, so an empty/near-empty world behaves the
/// same as before this became auto-sizing.
const _defaultCellSize = 24.0;

class CollisionEvent {
  final EntityId a, b;
  CollisionEvent(this.a, this.b);
}

/// Broad-phase via spatial hash, narrow-phase via circle distance check.
/// On overlap: swaps velocities (cheap elastic-ish response — skipped
/// if either side's `Collider.pushable` is `false`, see its own doc
/// comment for why a body might opt out) and emits a CollisionEvent so
/// other systems (damage, sfx) can react without this system knowing
/// about them. `CollisionEvent` itself always fires regardless of
/// `pushable` — only the velocity swap is gated by it.
class CollisionSystem implements System {
  /// Fixed cell size, if given. Leave `null` (the default) to auto-size
  /// it every tick instead, from `2 * ` the largest `Collider.radius`
  /// currently in the world — the minimum cell size for which the
  /// broad-phase's "check same + adjacent cells only" search can never
  /// miss a colliding pair (two circles can only overlap if the
  /// distance between centers is `<= radiusA + radiusB`, which is
  /// `<= 2 * maxRadius` whenever both radii are at most `maxRadius`).
  ///
  /// A single fixed cell size (this system's original design) is a
  /// correctness *and* performance trap for anything other than
  /// roughly-uniform, roughly-24-radius colliders: too small for a
  /// bigger collider risks silently missing real collisions; too big
  /// for a swarm of small ones (e.g. bullets/coins) packs far more
  /// entities per cell than necessary, and `forEachNearbyPair`'s
  /// per-cell cost is quadratic in that count — confirmed by
  /// `collision_system_benchmark.dart`, which found ~193x slower for a
  /// 5x entity increase at high density with the old fixed default.
  /// Pass an explicit value only if you've profiled a specific scene
  /// and know better than the auto-sizing.
  final double? cellSize;
  CollisionSystem({this.cellSize});

  /// Reused across ticks instead of building a fresh `SpatialHash`
  /// (and re-allocating every occupied cell's bucket `List`) every
  /// single tick — [update] only replaces it when [_resolveCellSize]
  /// or `world.width` actually changes (auto-sizing means the cell
  /// grid's own shape can legitimately change tick to tick, e.g. a
  /// much bigger collider just spawned), since a `SpatialHash`'s
  /// cell-hashing math is fixed to whatever `cellSize`/`worldWidth` it
  /// was built with. Confirmed measurably faster at realistic entity
  /// counts via `collision_system_benchmark.dart` for the common case
  /// (a stable collider population, so this branch reuses the same
  /// instance and just calls `clear()` between ticks).
  SpatialHash? _hash;
  double? _hashCellSize;
  double? _hashWorldWidth;
  final List<EntityId> _smallEntities = [];
  final List<EntityId> _largeEntities = [];

  @override
  String get name => 'collision';

  @override
  void update(World world, double dt) {
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    final colliders = world.componentsOf<Collider>();
    final count = colliders.length;
    if (count < 2) return;

    final resolvedCellSize = _resolveCellSize(colliders);
    final hashCellSize = _selectHashCellSize(resolvedCellSize);
    if (_hash == null ||
        _hashCellSize != hashCellSize ||
        _hashWorldWidth != world.width) {
      _hash = SpatialHash(
        cellSize: hashCellSize,
        worldWidth: world.width,
        expectedCapacity: count,
      );
      _hashCellSize = hashCellSize;
      _hashWorldWidth = world.width;
    } else {
      _hash!.clear();
    }
    final hash = _hash!;
    final maxSmallRadius = resolvedCellSize * 0.5;
    _smallEntities.clear();
    _largeEntities.clear();

    for (var i = 0; i < count; i++) {
      final entity = colliders.entityAt(i);
      final pos = positions.get(entity);
      if (pos == null) continue;
      final col = colliders.denseAt(i);
      if (cellSize == null && col.radius > maxSmallRadius) {
        _largeEntities.add(entity);
      } else {
        hash.insert(entity, pos.x, pos.y);
        if (_largeEntities.isNotEmpty || _hasLargeHint) {
          _smallEntities.add(entity);
        }
      }
    }

    // If a large collider appeared mid-loop after some small colliders were
    // already inserted, populate _smallEntities cleanly for large-vs-small tests.
    if (_largeEntities.isNotEmpty) {
      _hasLargeHint = true;
      if (_smallEntities.length + _largeEntities.length < count) {
        _smallEntities.clear();
        for (var i = 0; i < count; i++) {
          final entity = colliders.entityAt(i);
          if (positions.get(entity) == null) continue;
          if (colliders.denseAt(i).radius <= maxSmallRadius) {
            _smallEntities.add(entity);
          }
        }
      }
    } else {
      _hasLargeHint = false;
    }

    final emitEvents = world.events.hasListeners<CollisionEvent>();

    void resolveResolvedPair(
      EntityId a,
      EntityId b,
      Position posA,
      Collider colA,
      Velocity? velA, {
      required bool hasVelA,
    }) {
      final posB = positions.get(b);
      final colB = colliders.get(b);
      if (posB == null || colB == null) return;

      if ((colA.collisionGroup & colB.collisionMask) == 0 ||
          (colB.collisionGroup & colA.collisionMask) == 0) {
        return;
      }

      final dx = posB.x - posA.x;
      final dy = posB.y - posA.y;
      final minDist = colA.radius + colB.radius;
      final distSq = dx * dx + dy * dy;
      if (distSq >= minDist * minDist || distSq < 0.0001) return;

      if (colA.pushable && colB.pushable) {
        final resolvedVelA = hasVelA ? velA : velocities.get(a);
        if (resolvedVelA != null) {
          final velB = velocities.get(b);
          if (velB != null) {
            final tmpX = resolvedVelA.x, tmpY = resolvedVelA.y;
            resolvedVelA.x = velB.x;
            resolvedVelA.y = velB.y;
            velB.x = tmpX;
            velB.y = tmpY;
          }
        }
      }

      if (emitEvents) {
        world.events.emit(CollisionEvent(a, b));
      }
    }

    void resolvePair(EntityId a, EntityId b) {
      final posA = positions.get(a);
      final colA = colliders.get(a);
      if (posA == null || colA == null) return;
      resolveResolvedPair(a, b, posA, colA, null, hasVelA: false);
    }

    hash.forEachNearbyPair(resolvePair);

    // Check large-vs-small and large-vs-large pairs directly so a handful of
    // oversized colliders never force a giant cell size onto small colliders.
    final largeCount = _largeEntities.length;
    if (largeCount > 0) {
      final smallCount = _smallEntities.length;
      for (var i = 0; i < largeCount; i++) {
        final large = _largeEntities[i];
        final posA = positions.get(large);
        final colA = colliders.get(large);
        if (posA == null || colA == null) continue;
        final velA = colA.pushable ? velocities.get(large) : null;
        for (var j = 0; j < smallCount; j++) {
          resolveResolvedPair(
            large,
            _smallEntities[j],
            posA,
            colA,
            velA,
            hasVelA: colA.pushable,
          );
        }
        for (var j = i + 1; j < largeCount; j++) {
          resolveResolvedPair(
            large,
            _largeEntities[j],
            posA,
            colA,
            velA,
            hasVelA: colA.pushable,
          );
        }
      }
    }
  }

  /// Reuses the existing `_hash` cell width when auto-sized [resolved] stays
  /// within a tight band (prevents full table rebuilds from minor `avgRadius`
  /// drift in mixed-radius scenes without inflating cell area like power-of-2
  /// rounding does).
  double _selectHashCellSize(double resolved) {
    final fixed = cellSize;
    if (fixed != null) return fixed;
    final current = _hashCellSize;
    if (current != null && resolved <= current && resolved >= current * 0.85) {
      return current;
    }
    return resolved;
  }

  bool _hasLargeHint = false;

  double _resolveCellSize(ComponentStore<Collider> colliders) {
    final fixed = cellSize;
    if (fixed != null) return fixed;

    var maxRadius = 0.0;
    var sumRadius = 0.0;
    final n = colliders.length;
    for (var i = 0; i < n; i++) {
      final radius = colliders.denseAt(i).radius;
      sumRadius += radius;
      if (radius > maxRadius) maxRadius = radius;
    }
    if (maxRadius <= 0) return _defaultCellSize;
    // When a few outlier colliders are much larger than the scene average, cap
    // the spatial hash cell size to 4x the mean diameter so small colliders
    // stay well-partitioned; outliers are handled in the large-collider tier.
    final avgRadius = sumRadius / n;
    final cappedRadius = (n >= 8 && maxRadius > avgRadius * 4.0)
        ? avgRadius * 4.0
        : maxRadius;
    return cappedRadius * 2.0;
  }
}
