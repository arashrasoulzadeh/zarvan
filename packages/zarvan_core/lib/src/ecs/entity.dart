import 'dart:typed_data';

/// An entity is just an integer id — all behavior/data lives in components.
typedef EntityId = int;

/// Allocates and recycles entity ids so long-running worlds with heavy
/// spawn/despawn churn (bullets, particles) don't grow ids unboundedly.
class EntityManager {
  int _next = 0;
  final List<EntityId> _free = [];
  final Set<EntityId> _alive = {};
  Uint8List _aliveFlags = Uint8List(64);
  final List<int> _generation = [];
  final List<int> _insertionOrder = [];
  int _nextInsertionOrder = 0;
  int _revision = 0;

  /// Changes whenever the set of live entities changes, including ID reuse.
  /// This runtime-only counter is not part of serialized world state.
  int get revision => _revision;

  /// How many times [id] has been destroyed (0 for an id never used).
  ///
  /// Ids are recycled, so an id alone cannot tell "the enemy I stored last
  /// frame" from "a bullet that reused its slot". A holder that remembers
  /// `(id, generationOf(id))` can later ask [isCurrent]. Runtime-only: not
  /// serialized, so JSON and snapshots still carry plain ids.
  int generationOf(EntityId id) =>
      id < _generation.length ? _generation[id] : 0;

  /// Whether [id] is alive *and* still the same incarnation as when
  /// [generation] was read from [generationOf].
  bool isCurrent(EntityId id, int generation) =>
      isAlive(id) && generationOf(id) == generation;

  EntityId create() {
    final id = _free.isNotEmpty ? _free.removeLast() : _next++;
    _alive.add(id);
    _growGenerations(id);
    _aliveFlags[id] = 1;
    _revision++;
    _insertionOrder[id] = _nextInsertionOrder++;
    return id;
  }

  /// Makes [id] alive, whatever it was: used to rebuild a world from a network
  /// snapshot, where ids are dictated by the sender rather than handed out.
  /// Ids skipped over to reach [id] stay available to `create()`.
  void ensureAlive(EntityId id) {
    if (isAlive(id)) return;
    if (id < _next) {
      _free.remove(id);
    } else {
      while (_next < id) {
        _free.add(_next++);
      }
      _next = id + 1;
    }
    _alive.add(id);
    _growGenerations(id);
    _aliveFlags[id] = 1;
    _revision++;
    _insertionOrder[id] = _nextInsertionOrder++;
  }

  void _growGenerations(EntityId id) {
    while (_generation.length <= id) {
      _generation.add(0);
      _insertionOrder.add(0);
    }
    if (id >= _aliveFlags.length) {
      var cap = _aliveFlags.length * 2;
      while (cap <= id) {
        cap *= 2;
      }
      final next = Uint8List(cap);
      next.setRange(0, _aliveFlags.length, _aliveFlags);
      _aliveFlags = next;
    }
  }

  void destroy(EntityId id) {
    if (isAlive(id)) {
      _alive.remove(id);
      _aliveFlags[id] = 0;
      _free.add(id);
      _generation[id]++;
      _revision++;
    }
  }

  bool isAlive(EntityId id) =>
      id >= 0 && id < _aliveFlags.length && _aliveFlags[id] != 0;

  Iterable<EntityId> get all => _alive;

  /// Selects live IDs in the same insertion order as [all]. Duplicate and
  /// inactive IDs are ignored without scanning every live entity.
  List<EntityId> selectAlive(Iterable<EntityId> ids) {
    final selected = ids.where(isAlive).toSet().toList();
    selected.sort((a, b) => _insertionOrder[a].compareTo(_insertionOrder[b]));
    return selected;
  }

  int get count => _alive.length;
}
