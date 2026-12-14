import '../world/position.dart';
import 'component_store.dart';
import 'entity.dart';
import 'world.dart';

typedef LineOfSightCheck = bool Function(
  World world,
  double fromX,
  double fromY,
  double toX,
  double toY, {
  required bool blockOneWay,
});

/// Live observation interface for trusted runtime behaviors.
/// Queries can return mutable components and [world] exposes the underlying
/// world. Behaviors should express changes as actions, except documented
/// behavior memory; this is not a security sandbox for untrusted Dart.
class WorldView {
  final World _world;
  final LineOfSightCheck? lineOfSight;

  WorldView(this._world, {this.lineOfSight});

  /// Access to the underlying World (for systems that need to apply actions).
  World get world => _world;

  double get width => _world.width;
  double get height => _world.height;
  int get tick => _world.tick;

  T? component<T>(EntityId entity) => _world.componentsOf<T>().get(entity);

  bool hasComponent<T>(EntityId entity) => _world.componentsOf<T>().has(entity);

  /// All entities carrying component [T], in no particular order.
  Iterable<EntityId> entitiesWith<T>() =>
      _StoreEntityIterable<T>(_world.componentsOf<T>());

  /// All entities carrying both [A] and [B], in no particular order —
  /// "entities with both X and Y" otherwise means hand-nesting a loop
  /// plus `hasComponent` checks at every call site. Scans whichever of
  /// the two stores is currently smaller and checks the other via a
  /// direct `has` lookup, since neither component is privileged in a
  /// two-component query and the smaller-first scan is strictly
  /// cheaper. For three or more components, chain a `.where(...)`
  /// using `hasComponent<C>` on the result.
  Iterable<EntityId> entitiesWithAll<A, B>() {
    final storeA = _world.componentsOf<A>();
    final storeB = _world.componentsOf<B>();
    return storeA.length <= storeB.length
        ? _JoinEntityIterable(storeA, storeB)
        : _JoinEntityIterable(storeB, storeA);
  }

  /// The closest entity with a `Position` to ([x], [y]), or null if none
  /// qualify. Linear scan — fine at the entity counts a single AI
  /// query needs; reach for `SpatialHash` directly in a System if you
  /// need this at scale across many agents per tick.
  EntityId? nearestWithPosition(
    double x,
    double y, {
    EntityId? exclude,
    double? maxDistance,
  }) {
    final positions = _world.componentsOf<Position>();
    EntityId? best;
    var bestDistSq = double.infinity;
    final maxDistSq = maxDistance == null
        ? double.infinity
        : maxDistance * maxDistance;

    for (var i = 0; i < positions.length; i++) {
      final id = positions.entityAt(i);
      if (id == exclude) continue;
      final p = positions.denseAt(i);
      final dx = p.x - x;
      final dy = p.y - y;
      final distSq = dx * dx + dy * dy;
      if (distSq <= maxDistSq && distSq < bestDistSq) {
        bestDistSq = distSq;
        best = id;
      }
    }
    return best;
  }

  /// All entities with a `Position` within [radius] of ([x], [y]) — for
  /// "what's near this point" queries (AI perception, an explosion's
  /// area of effect). Linear scan, same approach and the same caveat
  /// as [nearestWithPosition]: fine at the entity counts a single
  /// query needs; reach for `SpatialHash` directly in a System if you
  /// need this at scale across many simultaneous queriers per tick.
  /// Scoped to radius (a circle) rather than also offering a rect
  /// variant — circle covers every AoE/perception use case this engine
  /// has actually needed so far; add a rect query if a real one shows
  /// up rather than building it speculatively now.
  Iterable<EntityId> entitiesWithinRadius(
    double x,
    double y,
    double radius, {
    EntityId? exclude,
  }) => _RadiusEntityIterable(
    _world.componentsOf<Position>(),
    x,
    y,
    radius * radius,
    exclude,
  );

  /// Whether the line between two world points is clear according to the
  /// optional visibility provider. With no provider, visibility is
  /// unobstructed. Physics-aware callers can supply tile raycasting from
  /// `zarvan_physics` without making this core view depend on physics.
  bool hasLineOfSight(
    double fromX,
    double fromY,
    double toX,
    double toY, {
    bool blockOneWay = false,
  }) => lineOfSight?.call(
    _world,
    fromX,
    fromY,
    toX,
    toY,
    blockOneWay: blockOneWay,
  ) ?? true;
}

final class _StoreEntityIterable<T> extends Iterable<EntityId> {
  final ComponentStore<T> _store;
  const _StoreEntityIterable(this._store);

  @override
  Iterator<EntityId> get iterator => _StoreEntityIterator<T>(_store);
}

final class _StoreEntityIterator<T> implements Iterator<EntityId> {
  final ComponentStore<T> _store;
  final int _length;
  int _index = 0;
  EntityId _current = 0;

  _StoreEntityIterator(this._store) : _length = _store.length;

  @override
  EntityId get current => _current;

  @override
  bool moveNext() {
    if (_index >= _length) return false;
    _current = _store.entityAt(_index++);
    return true;
  }
}

final class _JoinEntityIterable extends Iterable<EntityId> {
  final ComponentStore<Object?> _driver;
  final ComponentStore<Object?> _other;
  const _JoinEntityIterable(this._driver, this._other);

  @override
  Iterator<EntityId> get iterator => _JoinEntityIterator(_driver, _other);
}

final class _JoinEntityIterator implements Iterator<EntityId> {
  final ComponentStore<Object?> _driver;
  final ComponentStore<Object?> _other;
  final int _length;
  int _index = 0;
  EntityId _current = 0;

  _JoinEntityIterator(this._driver, this._other) : _length = _driver.length;

  @override
  EntityId get current => _current;

  @override
  bool moveNext() {
    while (_index < _length) {
      final id = _driver.entityAt(_index++);
      if (_other.has(id)) {
        _current = id;
        return true;
      }
    }
    return false;
  }
}

final class _RadiusEntityIterable extends Iterable<EntityId> {
  final ComponentStore<Position> _positions;
  final double _x;
  final double _y;
  final double _radiusSq;
  final EntityId? _exclude;

  const _RadiusEntityIterable(
    this._positions,
    this._x,
    this._y,
    this._radiusSq,
    this._exclude,
  );

  @override
  Iterator<EntityId> get iterator => _RadiusEntityIterator(
    _positions,
    _x,
    _y,
    _radiusSq,
    _exclude,
  );
}

final class _RadiusEntityIterator implements Iterator<EntityId> {
  final ComponentStore<Position> _positions;
  final double _x;
  final double _y;
  final double _radiusSq;
  final EntityId? _exclude;
  final int _length;
  int _index = 0;
  EntityId _current = 0;

  _RadiusEntityIterator(
    this._positions,
    this._x,
    this._y,
    this._radiusSq,
    this._exclude,
  ) : _length = _positions.length;

  @override
  EntityId get current => _current;

  @override
  bool moveNext() {
    while (_index < _length) {
      final i = _index++;
      final id = _positions.entityAt(i);
      if (id == _exclude) continue;
      final p = _positions.denseAt(i);
      final dx = p.x - _x;
      final dy = p.y - _y;
      if (dx * dx + dy * dy <= _radiusSq) {
        _current = id;
        return true;
      }
    }
    return false;
  }
}
