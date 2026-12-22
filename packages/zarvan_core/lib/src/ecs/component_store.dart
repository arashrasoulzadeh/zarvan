import 'dart:typed_data';

import 'entity.dart';

/// Sparse-set storage for one component type: O(1) get/set/remove, and
/// dense iteration for systems that need to scan every instance of a
/// component. Simpler to get correct than an archetype table, and fast
/// enough for the entity counts this engine targets (thousands, not
/// millions) — revisit only if profiling says otherwise.
///
/// The sparse side is an `Int32List` indexed directly by entity id
/// (`-1` = absent), not a `Map<EntityId, int>` or boxed `List<int>` —
/// `EntityId` is a small, densely-recycled int (see `EntityManager`), so
/// every `get`/`set`/`has`/`remove` (the hottest path in the engine: every
/// component touch, every tick) skips hashing and GC pointer scanning.
/// Grows geometrically in bulk as ids increase and never shrinks, the
/// standard sparse-set tradeoff at the entity counts this engine targets.
class ComponentStore<T> {
  final List<T> _dense = [];
  Int32List _denseToEntity = Int32List(0);
  Int32List _sparse = Int32List(0);

  /// Optional presence-tracking hooks wired by `ComponentRegistry` so
  /// `World.destroy` can skip stores that do not hold the entity.
  void Function(EntityId entity)? onAdded;
  void Function(EntityId entity)? onRemoved;

  void _growSparse(int minLength) {
    final oldLength = _sparse.length;
    if (oldLength >= minLength) return;
    var newLength = oldLength == 0 ? 16 : oldLength * 2;
    while (newLength < minLength) {
      newLength *= 2;
    }
    final next = Int32List(newLength);
    if (oldLength > 0) {
      next.setRange(0, oldLength, _sparse);
    }
    next.fillRange(oldLength, newLength, -1);
    _sparse = next;
  }

  void _growDenseToEntity(int minLength) {
    final oldLength = _denseToEntity.length;
    if (oldLength >= minLength) return;
    var newLength = oldLength == 0 ? 16 : oldLength * 2;
    while (newLength < minLength) {
      newLength *= 2;
    }
    final next = Int32List(newLength);
    if (oldLength > 0) {
      next.setRange(0, oldLength, _denseToEntity);
    }
    _denseToEntity = next;
  }

  void set(EntityId entity, T value) {
    if (entity >= _sparse.length) _growSparse(entity + 1);
    final existing = _sparse[entity];
    if (existing != -1) {
      _dense[existing] = value;
      return;
    }
    final idx = _dense.length;
    if (idx >= _denseToEntity.length) _growDenseToEntity(idx + 1);
    _sparse[entity] = idx;
    _dense.add(value);
    _denseToEntity[idx] = entity;
    onAdded?.call(entity);
  }

  T? get(EntityId entity) {
    if (entity >= _sparse.length) return null;
    final idx = _sparse[entity];
    return idx == -1 ? null : _dense[idx];
  }

  bool has(EntityId entity) => entity < _sparse.length && _sparse[entity] != -1;

  void remove(EntityId entity) {
    if (entity >= _sparse.length) return;
    final idx = _sparse[entity];
    if (idx == -1) return;
    _sparse[entity] = -1;

    final lastIdx = _dense.length - 1;
    // Removing anything but the last dense slot needs the swap-in from
    // the end; removing the last slot directly (the common single-
    // element case) must NOT re-run it -- `lastEntity` would equal the
    // entity just removed, and re-inserting its sparse entry here would
    // leave a dangling index once `removeLast()` below shrank past it,
    // corrupting the very next `set()` on a recycled id with that
    // entity number (this exact bug existed in the Map-based version —
    // caught by a benchmark exercising spawn/destroy churn, RangeError
    // inside `set`'s `_dense[existing] = value`).
    if (idx != lastIdx) {
      final lastEntity = _denseToEntity[lastIdx];
      _dense[idx] = _dense[lastIdx];
      _denseToEntity[idx] = lastEntity;
      _sparse[lastEntity] = idx;
    }
    _dense.removeLast();
    onRemoved?.call(entity);
  }

  /// Dense iteration — cache-friendly, no gaps, safe to call in hot loops.
  int get length => _dense.length;
  T denseAt(int i) => _dense[i];
  EntityId entityAt(int i) => _denseToEntity[i];
}
