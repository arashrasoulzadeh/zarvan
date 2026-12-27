import 'dart:typed_data';

import '../ecs/entity.dart';
import '../ecs/world.dart';
import 'binary_codec.dart';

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

  /// Encodes this snapshot into a compact little-endian binary payload with an
  /// interned string table for component/field keys (much smaller and faster
  /// than JSON for large worlds and rollback/network sync).
  Uint8List toBytes() {
    final table = <String, int>{};
    final strings = <String>[];
    final body = BinaryWriter(256 + entities.length * 32);

    body.writeInt32(tick);
    body.writeBool(randomState != null);
    if (randomState != null) {
      // Store full 64-bit random state as two 32-bit halves.
      body.writeInt32(randomState! & 0xFFFFFFFF);
      body.writeInt32((randomState! >> 32) & 0xFFFFFFFF);
    }
    body.writeInt32(entities.length);
    for (final entry in entities.entries) {
      body.writeInt32(entry.key);
      _writeBinaryMap(body, entry.value, table, strings);
    }
    body.writeInt32(extensions.length);
    for (final entry in extensions.entries) {
      _writeInternedString(body, entry.key, table, strings);
      _writeBinaryMap(body, entry.value, table, strings);
    }

    final header = BinaryWriter(16 + strings.length * 16);
    header.writeUint8(0x5A); // 'Z'
    header.writeUint8(0x53); // 'S'
    header.writeUint8(1); // format version 1
    header.writeInt32(strings.length);
    for (var i = 0; i < strings.length; i++) {
      header.writeString(strings[i]);
    }
    final headerBytes = header.toBytesView();
    final bodyBytes = body.toBytesView();
    final out = Uint8List(headerBytes.length + bodyBytes.length);
    out.setRange(0, headerBytes.length, headerBytes);
    out.setRange(headerBytes.length, out.length, bodyBytes);
    return out;
  }

  /// Decodes a snapshot produced by [toBytes].
  factory WorldSnapshot.fromBytes(Uint8List bytes) {
    final reader = BinaryReader(bytes);
    if (reader.remaining < 7 ||
        reader.readUint8() != 0x5A ||
        reader.readUint8() != 0x53) {
      throw const FormatException('Invalid WorldSnapshot binary header');
    }
    final version = reader.readUint8();
    if (version != 1) {
      throw FormatException('Unsupported WorldSnapshot binary version: $version');
    }
    final stringCount = reader.readInt32();
    final strings = List<String>.generate(
      stringCount,
      (_) => reader.readString(),
      growable: false,
    );
    final tick = reader.readInt32();
    int? randomState;
    if (reader.readBool()) {
      final lo = reader.readInt32() & 0xFFFFFFFF;
      final hi = reader.readInt32() & 0xFFFFFFFF;
      randomState = (hi << 32) | lo;
    }
    final entityCount = reader.readInt32();
    final entities = <EntityId, Map<String, dynamic>>{};
    for (var i = 0; i < entityCount; i++) {
      final id = reader.readInt32();
      entities[id] = _readBinaryMap(reader, strings);
    }
    final extCount = reader.readInt32();
    final extensions = <String, Map<String, dynamic>>{};
    for (var i = 0; i < extCount; i++) {
      final key = strings[reader.readInt32()];
      extensions[key] = _readBinaryMap(reader, strings);
    }
    return WorldSnapshot(
      tick,
      entities,
      randomState: randomState,
      extensions: extensions,
    );
  }

  static const int _tagNull = 0;
  static const int _tagBoolFalse = 1;
  static const int _tagBoolTrue = 2;
  static const int _tagInt32 = 3;
  static const int _tagInt64 = 4;
  static const int _tagFloat64 = 5;
  static const int _tagString = 6;
  static const int _tagList = 7;
  static const int _tagMap = 8;

  static int _intern(String s, Map<String, int> table, List<String> strings) {
    final existing = table[s];
    if (existing != null) return existing;
    final idx = strings.length;
    table[s] = idx;
    strings.add(s);
    return idx;
  }

  static void _writeInternedString(
    BinaryWriter w,
    String s,
    Map<String, int> table,
    List<String> strings,
  ) {
    w.writeInt32(_intern(s, table, strings));
  }

  static void _writeBinaryMap(
    BinaryWriter w,
    Map<String, dynamic> map,
    Map<String, int> table,
    List<String> strings,
  ) {
    w.writeInt32(map.length);
    for (final entry in map.entries) {
      _writeInternedString(w, entry.key, table, strings);
      _writeBinaryValue(w, entry.value, table, strings);
    }
  }

  static void _writeBinaryValue(
    BinaryWriter w,
    Object? v,
    Map<String, int> table,
    List<String> strings,
  ) {
    if (v == null) {
      w.writeUint8(_tagNull);
    } else if (v is bool) {
      w.writeUint8(v ? _tagBoolTrue : _tagBoolFalse);
    } else if (v is int) {
      if (v >= -2147483648 && v <= 2147483647) {
        w.writeUint8(_tagInt32);
        w.writeInt32(v);
      } else {
        w.writeUint8(_tagInt64);
        w.writeInt32(v & 0xFFFFFFFF);
        w.writeInt32((v >> 32) & 0xFFFFFFFF);
      }
    } else if (v is double) {
      w.writeUint8(_tagFloat64);
      w.writeFloat64(v);
    } else if (v is String) {
      w.writeUint8(_tagString);
      w.writeString(v);
    } else if (v is List) {
      w.writeUint8(_tagList);
      w.writeInt32(v.length);
      for (var i = 0; i < v.length; i++) {
        _writeBinaryValue(w, v[i], table, strings);
      }
    } else if (v is Map) {
      w.writeUint8(_tagMap);
      w.writeInt32(v.length);
      for (final entry in v.entries) {
        _writeInternedString(w, '${entry.key}', table, strings);
        _writeBinaryValue(w, entry.value, table, strings);
      }
    } else {
      w.writeUint8(_tagString);
      w.writeString('$v');
    }
  }

  static Map<String, dynamic> _readBinaryMap(
    BinaryReader r,
    List<String> strings,
  ) {
    final len = r.readInt32();
    final out = <String, dynamic>{};
    for (var i = 0; i < len; i++) {
      final key = strings[r.readInt32()];
      out[key] = _readBinaryValue(r, strings);
    }
    return out;
  }

  static Object? _readBinaryValue(BinaryReader r, List<String> strings) {
    final tag = r.readUint8();
    switch (tag) {
      case _tagNull:
        return null;
      case _tagBoolFalse:
        return false;
      case _tagBoolTrue:
        return true;
      case _tagInt32:
        return r.readInt32();
      case _tagInt64:
        final lo = r.readInt32() & 0xFFFFFFFF;
        final hi = r.readInt32() & 0xFFFFFFFF;
        return (hi << 32) | lo;
      case _tagFloat64:
        return r.readFloat64();
      case _tagString:
        return r.readString();
      case _tagList:
        final len = r.readInt32();
        return List<dynamic>.generate(
          len,
          (_) => _readBinaryValue(r, strings),
        );
      case _tagMap:
        return _readBinaryMap(r, strings);
      default:
        throw FormatException('Unknown binary value tag: $tag');
    }
  }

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

  /// Encodes this delta into a compact little-endian binary payload with an
  /// interned string table.
  Uint8List toBytes() {
    final table = <String, int>{};
    final strings = <String>[];
    final body = BinaryWriter(64 + changed.length * 32 + removed.length * 4);
    body.writeInt32(baseTick);
    body.writeInt32(tick);
    body.writeInt32(changed.length);
    for (final entry in changed.entries) {
      body.writeInt32(entry.key);
      WorldSnapshot._writeBinaryMap(body, entry.value, table, strings);
    }
    body.writeInt32(removed.length);
    for (var i = 0; i < removed.length; i++) {
      body.writeInt32(removed[i]);
    }
    final header = BinaryWriter(16 + strings.length * 16);
    header.writeUint8(0x5A); // 'Z'
    header.writeUint8(0x44); // 'D'
    header.writeUint8(1); // format version 1
    header.writeInt32(strings.length);
    for (var i = 0; i < strings.length; i++) {
      header.writeString(strings[i]);
    }
    final headerBytes = header.toBytesView();
    final bodyBytes = body.toBytesView();
    final out = Uint8List(headerBytes.length + bodyBytes.length);
    out.setRange(0, headerBytes.length, headerBytes);
    out.setRange(headerBytes.length, out.length, bodyBytes);
    return out;
  }

  /// Decodes a delta produced by [toBytes].
  factory WorldDelta.fromBytes(Uint8List bytes) {
    final reader = BinaryReader(bytes);
    if (reader.remaining < 7 ||
        reader.readUint8() != 0x5A ||
        reader.readUint8() != 0x44) {
      throw const FormatException('Invalid WorldDelta binary header');
    }
    final version = reader.readUint8();
    if (version != 1) {
      throw FormatException('Unsupported WorldDelta binary version: $version');
    }
    final stringCount = reader.readInt32();
    final strings = List<String>.generate(
      stringCount,
      (_) => reader.readString(),
      growable: false,
    );
    final baseTick = reader.readInt32();
    final tick = reader.readInt32();
    final changedCount = reader.readInt32();
    final changed = <EntityId, Map<String, dynamic>>{};
    for (var i = 0; i < changedCount; i++) {
      final id = reader.readInt32();
      changed[id] = WorldSnapshot._readBinaryMap(reader, strings);
    }
    final removedCount = reader.readInt32();
    final removed = List<EntityId>.generate(
      removedCount,
      (_) => reader.readInt32(),
    );
    return WorldDelta(
      baseTick: baseTick,
      tick: tick,
      changed: changed,
      removed: removed,
    );
  }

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
  Map<String, dynamic> save() {
    final active = components.activeRegistrations();
    final entitiesJson = <String, Map<String, dynamic>>{};
    for (final id in entities.all) {
      entitiesJson['$id'] = components.serializeEntityWith(id, active);
    }
    return {
      'version': 1,
      'seed': seed,
      'tick': tick,
      'entities': entitiesJson,
      'random': random.state,
    };
  }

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
    // Load directly without constructing an intermediate deep-copied
    // WorldSnapshot, parsing each entity ID key only once and avoiding
    // full-entity re-serialization when removing dropped components.
    final entitiesRaw = data['entities'] as Map;
    final count = entitiesRaw.length;
    final ids = List<EntityId>.filled(count, 0);
    final targets = List<Map<String, dynamic>?>.filled(count, null);
    final keep = entities.count > 0 ? <EntityId>{} : null;
    var idx = 0;
    for (final entry in entitiesRaw.entries) {
      final id = int.parse(entry.key as String);
      final rawVal = entry.value;
      final target = rawVal is Map<String, dynamic>
          ? rawVal
          : (rawVal as Map).cast<String, dynamic>();
      ids[idx] = id;
      targets[idx] = target;
      idx++;
      keep?.add(id);
    }
    if (keep != null) {
      List<EntityId>? toRemove;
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
    for (var p = 0; p < count; p++) {
      final id = ids[p];
      final target = targets[p]!;
      if (entities.isAlive(id)) {
        for (var i = 0; i < active.length; i++) {
          final reg = active[i];
          if (!target.containsKey(reg.name) && reg.store.has(id)) {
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

  /// Encodes this world into a compact binary save (using
  /// [WorldSnapshot.toBytes] with an interned string table).
  /// Typically **5–6× faster** than JSON [save] on large worlds.
  Uint8List saveBytes() => WorldSnapshot.capture(this).toBytes();

  /// Restores this world from a binary payload produced by [saveBytes].
  void loadBytes(Uint8List bytes) =>
      WorldSnapshot.fromBytes(bytes).restoreInto(this);
}
