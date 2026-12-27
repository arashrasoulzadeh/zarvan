import 'entity.dart';
import 'world.dart';

/// Opt-in incremental JSON exporter for agent loops and remote inspectors.
///
/// Unlike [World.toJson], which serializes every alive entity on every call,
/// [WorldDeltaExporter] remembers the last exported state and emits only
/// entities that were spawned, modified, or destroyed since the previous
/// [export] call.
///
/// The returned payload uses the same `entities` shape as [World.toJson], so
/// it can be fed directly into [World.applyPatch] for updated entities while
/// `removed` lists entity IDs that were destroyed since the last export.
///
/// Reused IDs appear in both `removed` and `entities`. Remove the old entity
/// before applying the new entity with that ID.
///
/// Serialization is performed only when this exporter is called. A runtime
/// entity membership revision lets stable worlds skip the live-entity scan.
class WorldDeltaExporter {
  final Map<EntityId, Map<String, dynamic>> _lastSerialized = {};
  final Map<EntityId, int> _knownAlive = {};
  int? _lastTick;
  EntityManager? _lastEntities;
  int? _lastEntityRevision;

  /// The [World.tick] of the most recent [export], or `null` before the first
  /// export (or after [reset]).
  int? get lastTick => _lastTick;

  /// Whether a baseline snapshot has been captured.
  bool get hasBaseline => _lastTick != null;

  /// Number of alive entities currently tracked in the baseline.
  int get trackedEntityCount => _knownAlive.length;

  /// Clears the cached baseline so the next [export] emits a full snapshot.
  void reset() {
    _lastSerialized.clear();
    _knownAlive.clear();
    _lastTick = null;
    _lastEntities = null;
    _lastEntityRevision = null;
  }

  /// Exports a delta JSON payload for [world].
  ///
  /// - On the first call (or after [reset]), emits all alive entities with
  ///   `'full': true` and `'baseTick': null`.
  /// - On subsequent calls:
  ///   - If [dirtyEntities] is provided, only those entities (plus any newly
  ///     spawned entities not yet in the baseline) are serialized, avoiding
  ///     serialization of static entities altogether (`O(dirty + alive)`).
  ///   - Otherwise, all alive entities are checked against the previous
  ///     serialized snapshot and only changed or newly spawned entities are
  ///     included in `'entities'`.
  ///   - Destroyed entity IDs are always reported in `'removed'` in ascending
  ///     order for determinism.
  ///
  /// Pass [compareValues] as `false` when supplying a trusted [dirtyEntities]
  /// set and you want to skip deep equality checks on those dirty entities.
  Map<String, dynamic> export(
    World world, {
    Iterable<EntityId>? dirtyEntities,
    bool compareValues = true,
  }) {
    final isFull =
        _lastTick == null || !identical(_lastEntities, world.entities);
    final baseTick = isFull ? null : _lastTick;
    final alive = world.entities.all;
    final changedEntities = <Map<String, dynamic>>[];
    final removed = <EntityId>[];
    final active = world.components.activeRegistrations();

    if (isFull) {
      _knownAlive.clear();
      _lastSerialized.clear();
      for (final id in alive) {
        _knownAlive[id] = world.entities.generationOf(id);
        final serialized = world.components.serializeEntityWith(id, active);
        if (compareValues) {
          _lastSerialized[id] = serialized;
        }
        changedEntities.add({'id': id, 'components': serialized});
      }
      _lastTick = world.tick;
      _lastEntities = world.entities;
      _lastEntityRevision = world.entities.revision;
      return {
        'tick': world.tick,
        'baseTick': baseTick,
        'full': true,
        'width': world.width,
        'height': world.height,
        'entities': changedEntities,
        'removed': removed,
      };
    }

    // Detect removed entities in deterministic order.
    final membershipChanged =
        !identical(_lastEntities, world.entities) ||
        _lastEntityRevision != world.entities.revision;
    if (membershipChanged && _knownAlive.isNotEmpty) {
      for (final entry in _knownAlive.entries) {
        if (!world.entities.isCurrent(entry.key, entry.value)) {
          removed.add(entry.key);
        }
      }
      if (removed.isNotEmpty) {
        removed.sort();
        for (final id in removed) {
          _knownAlive.remove(id);
          _lastSerialized.remove(id);
        }
      }
    }

    if (dirtyEntities != null) {
      // Fast path: serialize only explicitly dirty entities plus newly spawned
      // entities that weren't in _knownAlive yet.
      final toVisit = <EntityId>{};
      for (final id in dirtyEntities) {
        if (world.entities.isAlive(id)) {
          toVisit.add(id);
        }
      }
      if (membershipChanged && alive.length > _knownAlive.length) {
        for (final id in alive) {
          if (!_knownAlive.containsKey(id)) {
            toVisit.add(id);
          }
        }
      }
      final ordered = toVisit.toList()..sort();
      for (final id in ordered) {
        final isNew = !_knownAlive.containsKey(id);
        if (isNew) _knownAlive[id] = world.entities.generationOf(id);
        final serialized = world.components.serializeEntityWith(id, active);
        if (!isNew && compareValues) {
          final prev = _lastSerialized[id];
          if (prev != null && _jsonEquals(prev, serialized)) {
            continue;
          }
        }
        if (compareValues) {
          _lastSerialized[id] = serialized;
        }
        changedEntities.add({'id': id, 'components': serialized});
      }
    } else {
      // Automatic diff path: check all alive entities against cached JSON.
      for (final id in alive) {
        final isNew = !_knownAlive.containsKey(id);
        if (isNew) _knownAlive[id] = world.entities.generationOf(id);
        final serialized = world.components.serializeEntityWith(id, active);
        final prev = _lastSerialized[id];
        if (!isNew && prev != null && _jsonEquals(prev, serialized)) {
          continue;
        }
        _lastSerialized[id] = serialized;
        changedEntities.add({'id': id, 'components': serialized});
      }
    }

    _lastTick = world.tick;
    _lastEntities = world.entities;
    _lastEntityRevision = world.entities.revision;
    return {
      'tick': world.tick,
      'baseTick': baseTick,
      'full': false,
      'entities': changedEntities,
      'removed': removed,
    };
  }
}

bool _jsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!_jsonEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
