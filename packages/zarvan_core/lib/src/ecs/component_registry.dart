import 'dart:typed_data';

import 'package:zarvan_core/schemas.dart';

import 'dev_warnings.dart';
import 'engine_error.dart';
import 'component_store.dart';
import 'entity.dart';
import 'archetype.dart';

/// Thrown by [ComponentRegistry.applyToEntity] when a named component's
/// JSON is malformed — not shaped like a JSON object, or rejected by
/// that component's own `fromJson` (a wrong field type, a failed
/// constructor invariant like `TileMap`'s tiles-length check, etc.).
/// Carries [componentName]/[entity] so an agent/human debugging a bad
/// level file or `World.applyPatch` call gets "component 'health' on
/// entity 3 is broken", not a bare, contextless `TypeError` from deep
/// inside some component's `fromJson`.
class ComponentApplyException implements EngineError {
  final String componentName;
  final EntityId entity;
  final Object cause;
  ComponentApplyException(this.componentName, this.entity, this.cause);

  @override
  String get code => 'component_invalid';

  @override
  String get message => '$cause';

  @override
  Map<String, Object?> toJson() => {
    'code': code,
    'message': message,
    'entity': entity,
    'component': componentName,
  };

  @override
  String toString() =>
      'ComponentApplyException: component "$componentName" on entity '
      '$entity: $cause';
}

/// Bundles a `ComponentStore<T>` with its (de)serializers so World.toJson()
/// can dump arbitrary component types without hardcoding them — this is
/// what lets an agent read/write world state as plain JSON regardless of
/// which components a given game defines.
class ComponentRegistration<T> {
  final String name;
  final ComponentStore<T> _store = ComponentStore<T>();
  final Map<String, dynamic> Function(T) toJson;
  final T Function(Map<String, dynamic>) fromJson;
  ArchetypeManager? _archetypeManager;

  /// The component type this registration handles.
  Type get type => T;

  /// The component store (package-private for archetype access).
  ComponentStore<T> get store => _store;

  /// The field list the studio uses to edit this component; null when the
  /// component has no schema registered (see [ComponentRegistry.register]).
  final ComponentSchema? schema;

  ComponentRegistration(this.name, this.toJson, this.fromJson, [this.schema]);

  void _setArchetypeManager(ArchetypeManager manager) {
    _archetypeManager = manager;
  }

  /// Type-erased entry points so ComponentRegistry can call these through
  /// a raw (unparameterized) reference without Dart rejecting the
  /// contravariant Function-typed field access.
  dynamic serialize(EntityId entity) {
    final value = _store.get(entity);
    return value == null ? null : toJson(value);
  }

  void applyJson(EntityId entity, Map<String, dynamic> json) {
    final isNew = !_store.has(entity);
    _store.set(entity, fromJson(json));
    if (isNew) {
      _archetypeManager?.onComponentAdded(entity, T);
    }
  }

  /// A one-line, author-facing reason [json] was rejected, for [cause] thrown
  /// by [fromJson]. A raw cast failure ("type 'Null' is not a subtype of type
  /// 'num'") says nothing about which field, so for those it shows the data
  /// received and, when a schema is registered, the fields expected.
  String explainFailure(Map<String, dynamic> json, Object cause) {
    if (cause is! TypeError && cause is! NoSuchMethodError) return '$cause';
    final fields = schema?.fields;
    final expected = fields == null
        ? ''
        : '; expected fields: ${fields.map((f) => '${f.name} (${f.type.name}'
              '${f.required ? ', required' : ''})').join(', ')}';
    return 'a field is missing or has the wrong type. Got $json$expected';
  }

  /// Removes and returns [entity]'s component, keeping the instance alive
  /// (type-erased, for `EntityPool`); null when it has none.
  Object? detach(EntityId entity) {
    final value = _store.get(entity);
    if (value == null) return null;
    _archetypeManager?.onComponentRemoved(entity, T);
    _store.remove(entity);
    return value;
  }

  /// Puts a component instance back on [entity], the inverse of [detach].
  void attach(EntityId entity, Object component) {
    final isNew = !_store.has(entity);
    _store.set(entity, component as T);
    if (isNew) _archetypeManager?.onComponentAdded(entity, T);
  }

  void removeEntity(EntityId entity) {
    if (_store.length == 0) return;
    final mgr = _archetypeManager;
    if (mgr != null && _store.has(entity)) {
      mgr.onComponentRemoved(entity, T);
    }
    _store.remove(entity);
  }
}

/// Stores registered component types, their sparse-set stores, and JSON codecs for a [World].
class ComponentRegistry {
  /// Where re-registration warnings go; set by `World`, null for a bare registry.
  DevWarnings? warnings;

  final Map<Type, ComponentRegistration> _byType = {};
  final Map<String, ComponentRegistration> _byName = {};
  final List<ComponentRegistration> _allList = [];
  int _registrationVersion = 0;
  final Set<EntityId> _pendingArchetypeEntities = {};
  ArchetypeManager? _archetypeManager;

  // Web-safe per-entity presence bitmasks for the first 64 registered
  // component types (0..31 in _maskLo, 32..63 in _maskHi). Stores at index
  // >= 64 fall back to scanning only that tail.
  Uint32List _maskLo = Uint32List(0);
  Uint32List _maskHi = Uint32List(0);
  bool _hasOverflowStores = false;

  void _growMasks(int minLength) {
    final oldLen = _maskLo.length;
    if (oldLen >= minLength) return;
    var newLen = oldLen == 0 ? 64 : oldLen * 2;
    while (newLen < minLength) {
      newLen *= 2;
    }
    final nextLo = Uint32List(newLen);
    final nextHi = Uint32List(newLen);
    if (oldLen > 0) {
      nextLo.setRange(0, oldLen, _maskLo);
      nextHi.setRange(0, oldLen, _maskHi);
    }
    _maskLo = nextLo;
    _maskHi = nextHi;
  }

  void _wireMaskHooks(ComponentRegistration reg, int index) {
    if (index < 32) {
      final bit = 1 << index;
      final clearBit = ~bit;
      reg.store.onAdded = (entity) {
        if (entity >= _maskLo.length) _growMasks(entity + 1);
        _maskLo[entity] |= bit;
      };
      reg.store.onRemoved = (entity) {
        if (entity < _maskLo.length) _maskLo[entity] &= clearBit;
      };
    } else if (index < 64) {
      final bit = 1 << (index - 32);
      final clearBit = ~bit;
      reg.store.onAdded = (entity) {
        if (entity >= _maskHi.length) _growMasks(entity + 1);
        _maskHi[entity] |= bit;
      };
      reg.store.onRemoved = (entity) {
        if (entity < _maskHi.length) _maskHi[entity] &= clearBit;
      };
    } else {
      reg.store.onAdded = null;
      reg.store.onRemoved = null;
      _hasOverflowStores = true;
    }
  }

  void _rebuildAllMasks() {
    _maskLo.fillRange(0, _maskLo.length, 0);
    _maskHi.fillRange(0, _maskHi.length, 0);
    _hasOverflowStores = _allList.length > 64;
    for (var i = 0; i < _allList.length; i++) {
      final reg = _allList[i];
      _wireMaskHooks(reg, i);
      final store = reg.store;
      final len = store.length;
      if (i < 32) {
        final bit = 1 << i;
        for (var d = 0; d < len; d++) {
          final entity = store.entityAt(d);
          if (entity >= _maskLo.length) _growMasks(entity + 1);
          _maskLo[entity] |= bit;
        }
      } else if (i < 64) {
        final bit = 1 << (i - 32);
        for (var d = 0; d < len; d++) {
          final entity = store.entityAt(d);
          if (entity >= _maskHi.length) _growMasks(entity + 1);
          _maskHi[entity] |= bit;
        }
      }
    }
  }

  /// Incremented whenever a component type is registered or replaced so
  /// callers can cache store references without per-call map lookups.
  int get registrationVersion => _registrationVersion;

  /// [schema] is optional so existing registrations keep working, but the
  /// studio's inspector and validator can only see components that declare
  /// one — register the schema in the same call wherever it exists.
  void register<T>(
    String name,
    Map<String, dynamic> Function(T) toJson,
    T Function(Map<String, dynamic>) fromJson, {
    ComponentSchema? schema,
  }) {
    var replaced = false;
    if (_byName.containsKey(name) || _byType.containsKey(T)) {
      warnings?.warn(
        'Component "$name" ($T) was registered again and replaced the earlier '
        'registration; entities already holding the old one keep data in the '
        'old store.',
      );
      _allList.removeWhere((r) => r.type == T || r.name == name);
      replaced = true;
    }
    final reg = ComponentRegistration<T>(name, toJson, fromJson, schema);
    final mgr = _archetypeManager;
    if (mgr != null) {
      reg._setArchetypeManager(mgr);
    }
    _byType[T] = reg;
    _byName[name] = reg;
    final index = _allList.length;
    _allList.add(reg);
    if (replaced) {
      _rebuildAllMasks();
    } else {
      _wireMaskHooks(reg, index);
    }
    _registrationVersion++;
  }

  /// The schema registered under [name], or null if that component has
  /// none (or isn't registered at all).
  ComponentRegistration? registrationByName(String name) => _byName[name];

  ComponentSchema? schemaFor(String name) => _byName[name]?.schema;

  /// Whether a component is registered under [name].
  bool isRegistered(String name) => _byName.containsKey(name);

  /// Every registered component name, in registration order. Lets a
  /// coverage test check that each one has a schema, not just the ones a
  /// test happens to name.
  Iterable<String> get registeredNames => _byName.keys;

  /// Every registered schema, in registration order.
  Iterable<ComponentSchema> get schemas =>
      _byName.values.map((reg) => reg.schema).whereType<ComponentSchema>();

  ComponentStore<T> storeOf<T>() {
    final reg = _byType[T];
    if (reg == null) {
      throw StateError(
        'Component type $T is not registered. Call registry.register<$T>() first.',
      );
    }
    return reg.store as ComponentStore<T>;
  }

  ComponentRegistration? getRegistration(Type type) => _byType[type];

  ArchetypeManager get archetypeManager {
    var mgr = _archetypeManager;
    if (mgr == null) {
      mgr = ArchetypeManager(this);
      _archetypeManager = mgr;
      for (var i = 0; i < _allList.length; i++) {
        _allList[i]._setArchetypeManager(mgr);
      }
      if (_pendingArchetypeEntities.isNotEmpty) {
        for (final id in _pendingArchetypeEntities) {
          mgr.refreshEntity(id);
        }
        _pendingArchetypeEntities.clear();
      }
    }
    return mgr;
  }

  /// Removes [entity] from every component store holding it (via per-entity
  /// presence bitmasks for the first 64 registered types, plus any overflow
  /// tail) and notifies [ArchetypeManager] only if it has been instantiated.
  void removeEntityFromAll(EntityId entity) {
    if (entity < _maskLo.length) {
      var lo = _maskLo[entity];
      var i = 0;
      while (lo != 0) {
        if ((lo & 0xff) == 0) {
          lo >>>= 8;
          i += 8;
          continue;
        }
        if ((lo & 1) != 0) {
          _allList[i].removeEntity(entity);
        }
        lo >>>= 1;
        i++;
      }
      var hi = _maskHi[entity];
      var j = 32;
      while (hi != 0) {
        if ((hi & 0xff) == 0) {
          hi >>>= 8;
          j += 8;
          continue;
        }
        if ((hi & 1) != 0) {
          _allList[j].removeEntity(entity);
        }
        hi >>>= 1;
        j++;
      }
    }
    if (_hasOverflowStores) {
      for (var i = 64; i < _allList.length; i++) {
        final reg = _allList[i];
        if (reg.store.length == 0) continue;
        reg.removeEntity(entity);
      }
    }
    if (_pendingArchetypeEntities.isNotEmpty) {
      _pendingArchetypeEntities.remove(entity);
    }
    _archetypeManager?.onEntityDestroyed(entity);
  }

  /// Dumps every registered component attached to [entity] as {name: json}.
  Map<String, dynamic> serializeEntity(EntityId entity) {
    final out = <String, dynamic>{};
    for (var i = 0; i < _allList.length; i++) {
      final reg = _allList[i];
      if (reg.store.length == 0) continue;
      final json = reg.serialize(entity);
      if (json != null) {
        out[reg.name] = json;
      }
    }
    return out;
  }

  /// Non-empty component registrations, for bulk serialization loops that
  /// should skip checking empty stores on every entity.
  List<ComponentRegistration> activeRegistrations() => [
    for (var i = 0; i < _allList.length; i++)
      if (_allList[i].store.length > 0) _allList[i],
  ];

  /// Dumps components from pre-filtered [active] registrations attached to
  /// [entity] as `{name: json}`.
  Map<String, dynamic> serializeEntityWith(
    EntityId entity,
    List<ComponentRegistration> active,
  ) {
    final out = <String, dynamic>{};
    for (var i = 0; i < active.length; i++) {
      final reg = active[i];
      final json = reg.serialize(entity);
      if (json != null) {
        out[reg.name] = json;
      }
    }
    return out;
  }

  /// Whether [value] could be applied as component [name], without applying
  /// it: null when it is fine, otherwise a one-line reason (unknown name, not
  /// an object, or the component's own `fromJson` rejecting it).
  String? checkComponent(String name, Object? value) {
    final reg = _byName[name];
    if (reg == null) {
      return 'unknown component "$name"${didYouMean(name, _byName.keys)} '
          '(registered: ${(_byName.keys.toList()..sort()).join(', ')})';
    }
    if (value is! Map) return 'expected an object, got ${value.runtimeType}';
    final data = value is Map<String, dynamic>
        ? value
        : value.cast<String, dynamic>();
    try {
      reg.fromJson(data);
    } catch (cause) {
      return reg.explainFailure(data, cause);
    }
    return null;
  }

  /// Applies {name: json} component data onto [entity], creating or
  /// overwriting each named component. Unknown names are skipped rather
  /// than throwing, so partial/forward-compatible patches from an agent
  /// don't hard-fail the whole apply.
  void applyToEntity(EntityId entity, Map<String, dynamic> components) {
    final trackPending = _archetypeManager == null;
    var addedPending = false;
    for (final entry in components.entries) {
      final reg = _byName[entry.key];
      if (reg == null) continue;
      final rawValue = entry.value;
      if (rawValue is! Map) {
        throw ComponentApplyException(
          entry.key,
          entity,
          'expected an object, got ${rawValue.runtimeType}',
        );
      }
      final data = rawValue is Map<String, dynamic>
          ? rawValue
          : rawValue.cast<String, dynamic>();
      try {
        reg.applyJson(entity, data);
        if (trackPending && !addedPending) {
          _pendingArchetypeEntities.add(entity);
          addedPending = true;
        }
      } on ComponentApplyException {
        rethrow;
      } catch (cause) {
        throw ComponentApplyException(
          entry.key,
          entity,
          reg.explainFailure(data, cause),
        );
      }
    }
  }

  Iterable<ComponentRegistration> get all => _allList;
}
