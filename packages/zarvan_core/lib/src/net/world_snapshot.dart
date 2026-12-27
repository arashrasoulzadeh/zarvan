import '../ecs/entity.dart';
import '../ecs/world.dart';

/// Pluggable auxiliary state provider captured alongside [WorldSnapshot] and
/// restored during rollback/resync without coupling `zarvan_core` to external
/// simulation modules (e.g. `RigidBodyWorld2D` in `zarvan_physics`).
abstract interface class SnapshotExtension {
  /// Unique JSON key stored under `WorldSnapshot.extensions`.
  String get key;

  /// Returns a deep-copyable JSON map representing this extension's state.
  Map<String, dynamic> capture();

  /// Restores this extension's state from data previously returned by [capture].
  void restore(Map<String, dynamic> data);
}

/// A world frozen at one tick: every entity's components as plain JSON, keyed by
/// entity id. The unit of rollback and network sync.
///
/// Built on `World.toJson`'s component serialization, so it carries exactly
/// what `registerCoreComponents` & friends register -- an unregistered
/// component is not in a snapshot, which is the same rule as saving and
/// patching. Snapshots are value objects: [capture] deep-copies through JSON,
/// so later changes to the world never alter one.
class WorldSnapshot {
  final int tick;
  final Map<EntityId, Map<String, dynamic>> entities;

  /// The world's [WorldRandom.state] when captured, so restoring a snapshot
  /// (rollback, undo) repeats the same random draws. Null for snapshots built
  /// from network data, which never carry the server's stream.
  final int? randomState;

  /// Optional auxiliary state captured from registered [SnapshotExtension]s.
  final Map<String, Map<String, dynamic>> extensions;

  WorldSnapshot(
    this.tick,
    Map<EntityId, Map<String, dynamic>> entities, {
    this.randomState,
    Map<String, Map<String, dynamic>> extensions = const {},
  }) : entities = Map.unmodifiable(entities),
       extensions = Map.unmodifiable(extensions);

  factory WorldSnapshot.capture(
    World world, {
    Iterable<SnapshotExtension>? extensions,
  }) {
    final active = world.components.activeRegistrations();
    final extMap = <String, Map<String, dynamic>>{};
    if (extensions != null) {
      for (final ext in extensions) {
        extMap[ext.key] = _copy(ext.capture());
      }
    }
    final entities = <EntityId, Map<String, dynamic>>{};
    for (final id in world.entities.all) {
      final serialized = world.components.serializeEntityWith(id, active);
      _copyNestedValuesInPlace(serialized);
      entities[id] = serialized;
    }
    return WorldSnapshot(
      world.tick,
      entities,
      randomState: world.random.state,
      extensions: extMap,
    );
  }

  /// Rebuilds [world] to match this snapshot exactly: entities not in it are
  /// destroyed, missing ones are created *with their original ids*, and any
  /// entity whose components differ is updated from the snapshot. Entities
  /// already identical are left alone, so a rollback of a mostly-unchanged
  /// world touches only what moved.
  void restoreInto(World world, {Iterable<SnapshotExtension>? extensions}) {
    if (world.entities.count > 0) {
      List<EntityId>? toRemove;
      for (final id in world.entities.all) {
        if (!entities.containsKey(id)) (toRemove ??= []).add(id);
      }
      if (toRemove != null) {
        for (var i = 0; i < toRemove.length; i++) {
          world.destroy(toRemove[i]);
        }
      }
    }
    final active = world.components.activeRegistrations();
    for (final entry in entities.entries) {
      final id = entry.key;
      final target = entry.value;
      if (world.entities.isAlive(id)) {
        final current = world.components.serializeEntityWith(id, active);
        if (_same(current, target)) continue;
        // Patch in place instead of destroy + ensureAlive (avoids O(free) scan
        // and keeps live insertion order intact).
        for (var i = 0; i < active.length; i++) {
          final reg = active[i];
          if (!target.containsKey(reg.name) && current.containsKey(reg.name)) {
            reg.store.remove(id);
          }
        }
        world.components.applyToEntity(id, target);
        continue;
      }
      world.entities.ensureAlive(id);
      world.components.applyToEntity(id, target);
    }
    world.setTick(tick);
    final random = randomState;
    if (random != null) world.random.state = random;
    if (extensions != null) {
      for (final ext in extensions) {
        final data = this.extensions[ext.key];
        if (data != null) ext.restore(_copy(data));
      }
    }
  }

  Map<String, dynamic> toJson() => {
    'tick': tick,
    'entities': {for (final e in entities.entries) '${e.key}': e.value},
    if (randomState != null) 'random': randomState,
    if (extensions.isNotEmpty) 'extensions': extensions,
  };

  factory WorldSnapshot.fromJson(Map<String, dynamic> json) {
    final rawExt = json['extensions'] as Map?;
    final ext = rawExt == null
        ? const <String, Map<String, dynamic>>{}
        : {
            for (final e in rawExt.entries)
              '${e.key}': _copy((e.value as Map).cast<String, dynamic>()),
          };
    return WorldSnapshot(
      (json['tick'] as num).toInt(),
      {
        for (final e in (json['entities'] as Map).entries)
          int.parse(e.key as String): _copy(
            (e.value as Map).cast<String, dynamic>(),
          ),
      },
      randomState: (json['random'] as num?)?.toInt(),
      extensions: ext,
    );
  }

  static Map<String, dynamic> _copy(Map<String, dynamic> m) {
    final out = <String, dynamic>{};
    for (final entry in m.entries) {
      final v = entry.value;
      out[entry.key] = (v is Map || v is List) ? _copyValue(v) : v;
    }
    return out;
  }

  /// Mutates a freshly serialized entity map so any nested [Map] or [List]
  /// values are isolated copies without re-allocating the outer entity and
  /// component maps returned by `ComponentRegistry.serializeEntityWith`.
  static void _copyNestedValuesInPlace(Map<String, dynamic> entityMap) {
    if (entityMap.isEmpty) return;
    for (final key in entityMap.keys) {
      final comp = entityMap[key];
      if (comp is Map<String, dynamic>) {
        if (comp.isEmpty) continue;
        for (final ck in comp.keys) {
          final v = comp[ck];
          if (v is Map || v is List) {
            comp[ck] = _copyValue(v);
          }
        }
      } else if (comp is Map || comp is List) {
        entityMap[key] = _copyValue(comp);
      }
    }
  }

  static Object? _copyValue(Object? v) {
    if (v is Map) {
      final out = <String, dynamic>{};
      for (final entry in v.entries) {
        final cv = entry.value;
        out['${entry.key}'] = (cv is Map || cv is List) ? _copyValue(cv) : cv;
      }
      return out;
    }
    if (v is List) {
      final len = v.length;
      final out = List<dynamic>.filled(len, null);
      for (var i = 0; i < len; i++) {
        final cv = v[i];
        out[i] = (cv is Map || cv is List) ? _copyValue(cv) : cv;
      }
      return out;
    }
    return v;
  }

  static bool _same(Map<String, dynamic> a, Map<String, dynamic> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final key = entry.key;
      if (!b.containsKey(key)) return false;
      if (!_sameValue(entry.value, b[key])) return false;
    }
    return true;
  }

  static bool _sameValue(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final entry in a.entries) {
        final key = entry.key;
        if (!b.containsKey(key)) return false;
        if (!_sameValue(entry.value, b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_sameValue(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is num && b is num) {
      // Match JSON equality where int 0 and double 0.0 serialize identically
      // only when numerically equal (and keep NaN != NaN consistent).
      return a == b;
    }
    return a == b;
  }
}

/// The difference between two snapshots, at entity granularity: the full
/// component set of every entity that changed or appeared, plus the ids that
/// vanished. Whole-entity (not per-component) deltas keep the format and the
/// apply step trivial, and a changed entity is usually small.
class WorldDelta {
  /// The snapshot tick this delta is relative to. A receiver that does not hold
  /// that exact baseline must ask for a full snapshot instead.
  final int baseTick;
  final int tick;
  final Map<EntityId, Map<String, dynamic>> changed;
  final List<EntityId> removed;

  WorldDelta({
    required this.baseTick,
    required this.tick,
    required this.changed,
    required this.removed,
  });

  factory WorldDelta.between(WorldSnapshot from, WorldSnapshot to) {
    final changed = <EntityId, Map<String, dynamic>>{};
    for (final e in to.entities.entries) {
      final before = from.entities[e.key];
      if (before == null || !WorldSnapshot._same(before, e.value)) {
        changed[e.key] = e.value;
      }
    }
    return WorldDelta(
      baseTick: from.tick,
      tick: to.tick,
      changed: changed,
      removed: [
        for (final id in from.entities.keys)
          if (!to.entities.containsKey(id)) id,
      ]..sort(),
    );
  }

  bool get isEmpty => changed.isEmpty && removed.isEmpty;

  /// The snapshot this delta leads to from [base]. Throws if [base] is not the
  /// baseline the delta was made against.
  WorldSnapshot applyTo(WorldSnapshot base) {
    if (base.tick != baseTick) {
      throw StateError(
        'delta is relative to tick $baseTick, got a base at tick ${base.tick}',
      );
    }
    final next = {...base.entities, ...changed};
    for (final id in removed) {
      next.remove(id);
    }
    return WorldSnapshot(tick, next);
  }

  Map<String, dynamic> toJson() => {
    'baseTick': baseTick,
    'tick': tick,
    'changed': {for (final e in changed.entries) '${e.key}': e.value},
    'removed': removed,
  };

  factory WorldDelta.fromJson(Map<String, dynamic> json) => WorldDelta(
    baseTick: (json['baseTick'] as num).toInt(),
    tick: (json['tick'] as num).toInt(),
    changed: {
      for (final e in (json['changed'] as Map).entries)
        int.parse(e.key as String): WorldSnapshot._copy(
          (e.value as Map).cast<String, dynamic>(),
        ),
    },
    removed: [for (final id in (json['removed'] as List)) (id as num).toInt()],
  );
}

/// Whole-world save and load as plain JSON.
extension WorldSave on World {
  /// The world as a JSON-encodable map: seed, tick, random position and every
  /// entity's components. Unlike [toJson] it carries what a resume needs
  /// (the random stream), and unlike a patch, [load] can rebuild it.
  ///
  /// Not saved: closure timers from [after]/[every], the system list, event
  /// handlers and queued commands. Those are code, rebuilt by setup.
  Map<String, dynamic> save() => {
    'version': 1,
    'seed': seed,
    ...WorldSnapshot.capture(this).toJson(),
  };

  /// Replaces this world's entities and state with [data] from [save].
  ///
  /// Entities not in the save are destroyed; saved ones come back with their
  /// original ids. Throws [FormatException] for data that is not a version-1
  /// save, before touching the world.
  void load(Map<String, dynamic> data) {
    final version = data['version'];
    if (version != 1) {
      throw FormatException(
        'Not a world save this engine can read: expected "version": 1, got '
        '${version == null ? 'no version' : '"$version"'}.',
      );
    }
    // Load directly without constructing an intermediate deep-copied WorldSnapshot.
    final entitiesRaw = data['entities'] as Map;
    if (entities.count > 0) {
      List<EntityId>? toRemove;
      final keep = <EntityId>{
        for (final key in entitiesRaw.keys) int.parse(key as String),
      };
      for (final id in entities.all) {
        if (!keep.contains(id)) (toRemove ??= []).add(id);
      }
      if (toRemove != null) {
        for (var i = 0; i < toRemove.length; i++) {
          destroy(toRemove[i]);
        }
      }
    }
    final active = components.activeRegistrations();
    for (final entry in entitiesRaw.entries) {
      final id = int.parse(entry.key as String);
      final target = (entry.value as Map).cast<String, dynamic>();
      if (entities.isAlive(id)) {
        final current = components.serializeEntityWith(id, active);
        for (var i = 0; i < active.length; i++) {
          final reg = active[i];
          if (!target.containsKey(reg.name) && current.containsKey(reg.name)) {
            reg.store.remove(id);
          }
        }
        components.applyToEntity(id, target);
      } else {
        entities.ensureAlive(id);
        components.applyToEntity(id, target);
      }
    }
    setTick((data['tick'] as num).toInt());
    final rng = (data['random'] as num?)?.toInt();
    if (rng != null) random.state = rng;
  }
}
