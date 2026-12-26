import 'dart:collection';

/// Determines which lifetime owns a variable's value.
enum VariableScope { game, scene, entity }

/// Primitive types supported in authored definitions and saves.
enum VariableType { boolean, integer, decimal, string }

/// An error that can be displayed by authoring tools or returned to an agent.
class VariableError implements Exception {
  const VariableError(this.code, this.message, {this.id});

  /// Machine readable error category.
  final String code;

  /// Explanation suitable for a creator or agent.
  final String message;

  /// Definition involved, when known.
  final String? id;

  /// Returns the error in the same form used by tools.
  Map<String, Object?> toJson() => {
    'code': code,
    'message': message,
    if (id != null) 'id': id,
  };

  @override
  String toString() => 'VariableError($code, $id): $message';
}

/// A project definition. IDs remain stable when the display name changes.
class VariableDefinition {
  VariableDefinition({
    required this.id,
    required this.name,
    required this.scope,
    required this.type,
    required Object defaultValue,
    this.entityTemplate,
    this.min,
    this.max,
    this.maxLength,
    Set<String>? writers,
  }) : writers = writers == null ? null : Set.unmodifiable(writers),
       defaultValue = defaultValue {
    if (id.isEmpty ||
        name.isEmpty ||
        (scope == VariableScope.entity) != (entityTemplate != null) ||
        entityTemplate == '' ||
        (min != null && !min!.isFinite) ||
        (max != null && !max!.isFinite) ||
        (min != null && max != null && min! > max!) ||
        (maxLength != null && maxLength! < 0) ||
        ((min != null || max != null) &&
            type != VariableType.integer &&
            type != VariableType.decimal) ||
        (maxLength != null && type != VariableType.string)) {
      throw VariableError('definition', 'Invalid variable definition.', id: id);
    }
    validate(defaultValue);
  }

  /// Persistent reference used in saves and authored actions.
  final String id;

  /// Display name within the owning scope or template.
  final String name;

  /// Lifetime of values created from this definition.
  final VariableScope scope;

  /// Type checked on every write.
  final VariableType type;

  /// Initial value for each new owner.
  final Object defaultValue;

  /// Required for entity scope and identifies the owning template.
  final String? entityTemplate;

  /// Optional inclusive numeric lower bound.
  final num? min;

  /// Optional inclusive numeric upper bound.
  final num? max;

  /// Optional limit in Dart string code units.
  final int? maxLength;

  /// Null permits all writers. An empty set permits none.
  final Set<String>? writers;

  /// Returns a normalized value or throws without changing storage.
  Object validate(Object? value) {
    final normalized = type == VariableType.decimal && value is int
        ? value.toDouble()
        : value;
    final valid = switch (type) {
      VariableType.boolean => normalized is bool,
      VariableType.integer => normalized is int,
      VariableType.decimal => normalized is double && normalized.isFinite,
      VariableType.string => normalized is String,
    };
    if (!valid ||
        (normalized is num &&
            ((min != null && normalized < min!) ||
                (max != null && normalized > max!))) ||
        (normalized is String &&
            maxLength != null &&
            normalized.length > maxLength!)) {
      throw VariableError(
        'value',
        'Value violates type or constraints.',
        id: id,
      );
    }
    return normalized!;
  }

  /// Encodes the definition without runtime values.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'scope': scope.name,
    'type': type.name,
    'defaultValue': defaultValue,
    if (entityTemplate != null) 'entityTemplate': entityTemplate,
    if (min != null) 'min': min,
    if (max != null) 'max': max,
    if (maxLength != null) 'maxLength': maxLength,
    if (writers != null) 'writers': writers!.toList()..sort(),
  };

  /// Reads and validates a project definition.
  factory VariableDefinition.fromJson(Map<String, dynamic> json) =>
      VariableDefinition(
        id: json['id'] as String,
        name: json['name'] as String,
        scope: VariableScope.values.byName(json['scope'] as String),
        type: VariableType.values.byName(json['type'] as String),
        defaultValue: json['defaultValue'] as Object,
        entityTemplate: json['entityTemplate'] as String?,
        min: json['min'] as num?,
        max: json['max'] as num?,
        maxLength: json['maxLength'] as int?,
        writers: (json['writers'] as List?)?.cast<String>().toSet(),
      );
}

/// Identifies a definition and, for entity scope, its current owner.
class VariableAddress {
  const VariableAddress(this.id, {this.entity});

  /// Stable definition ID.
  final String id;

  /// Current entity ID, required for entity variables.
  final int? entity;

  @override
  bool operator ==(Object other) =>
      other is VariableAddress && id == other.id && entity == other.entity;

  @override
  int get hashCode => Object.hash(id, entity);

  /// Encodes an address for snapshots.
  Map<String, Object?> toJson() => {
    'id': id,
    if (entity != null) 'entity': entity,
  };
}

/// A committed change or a proposed change passed to a before hook.
class VariableChange {
  const VariableChange(
    this.address,
    this.oldValue,
    this.newValue,
    this.source, {
    this.correlationId,
    this.causeId,
  });

  /// Owner and definition being changed.
  final VariableAddress address;

  /// Value before this write.
  final Object oldValue;

  /// Proposed or committed value, depending on the callback.
  final Object newValue;

  /// Host supplied writer identity.
  final String source;

  /// Sequence number within this store, when the change was committed.
  final int? correlationId;

  /// The change that caused a queued write, when known.
  final int? causeId;
}

/// A write in a batch. All values are checked before any are committed.
class VariableWrite {
  const VariableWrite(this.address, this.value, {this.source = 'game'});

  /// Target of this write.
  final VariableAddress address;

  /// Proposed value before hooks and validation.
  final Object value;

  /// Trusted host identity checked against the definition.
  final String source;
}

/// Cancels a listener or trigger. Cancellation is safe to repeat.
class VariableSubscription {
  VariableSubscription(this._cancel);

  void Function()? _cancel;

  /// Stops future notifications for this subscription.
  void cancel() {
    final cancel = _cancel;
    _cancel = null;
    cancel?.call();
  }
}

/// Transforms a proposed value or throws to reject the write.
typedef VariableBeforeHook = Object Function(VariableChange change);

/// Observes a committed change.
typedef VariableListener = void Function(VariableChange change);

/// Owns scoped values and dispatches changes in insertion order.
///
/// The host binds and releases entity values with entity lifecycle events and
/// calls [clearScene] on scene unload. Writers are trusted host identities.
class VariableStore {
  VariableStore(
    Iterable<VariableDefinition> definitions, {
    this.maxChainedBatches = 256,
    Map<String, dynamic>? gameValues,
  }) : _gameValues = gameValues ?? <String, dynamic>{} {
    if (maxChainedBatches < 1) {
      throw ArgumentError.value(maxChainedBatches, 'maxChainedBatches');
    }
    defineAll(definitions);
  }

  /// Adds definitions from a loaded level. Repeated identical definitions are
  /// accepted so several scenes can share a game definition.
  void defineAll(Iterable<VariableDefinition> definitions) {
    final names = {
      for (final d in _definitions.values) (d.scope, d.entityTemplate, d.name),
    };
    final additions = <VariableDefinition>[];
    for (final definition in definitions) {
      final existing = _definitions[definition.id];
      if (existing != null && _sameDefinition(existing, definition)) continue;
      if (existing != null ||
          additions.any((d) => d.id == definition.id) ||
          !names.add((
            definition.scope,
            definition.entityTemplate,
            definition.name,
          ))) {
        throw VariableError(
          'duplicate',
          'Duplicate ID or name.',
          id: definition.id,
        );
      }
      if (definition.scope == VariableScope.game &&
          _gameValues.containsKey(definition.id)) {
        definition.validate(_gameValues[definition.id]);
      }
      additions.add(definition);
    }
    for (final definition in additions) {
      _definitions[definition.id] = definition;
      if (definition.scope == VariableScope.entity) {
        (_templates[definition.entityTemplate!] ??= []).add(definition);
      }
      if (definition.scope != VariableScope.entity) {
        if (definition.scope == VariableScope.game) {
          _gameValues.putIfAbsent(
            definition.id,
            () => definition.validate(definition.defaultValue),
          );
        }
        _values[VariableAddress(definition.id)] = definition.validate(
          definition.defaultValue,
        );
      }
    }
  }

  static bool _sameDefinition(VariableDefinition a, VariableDefinition b) =>
      a.id == b.id &&
      a.name == b.name &&
      a.scope == b.scope &&
      a.type == b.type &&
      a.defaultValue == b.defaultValue &&
      a.entityTemplate == b.entityTemplate &&
      a.min == b.min &&
      a.max == b.max &&
      a.maxLength == b.maxLength &&
      (a.writers == null
          ? b.writers == null
          : b.writers != null &&
                a.writers!.length == b.writers!.length &&
                a.writers!.containsAll(b.writers!));

  /// Maximum batches processed in one notification chain.
  final int maxChainedBatches;
  final Map<String, dynamic> _gameValues;
  final _definitions = <String, VariableDefinition>{};
  final _templates = <String, List<VariableDefinition>>{};
  final _values = <VariableAddress, Object>{};
  final _entities = <int, String>{};
  final _before = <String, List<VariableBeforeHook>>{};
  final _after = <String, List<VariableListener>>{};
  final _listeners = <VariableAddress, List<VariableListener>>{};
  final _triggers = <VariableAddress, List<_VariableTrigger>>{};
  final _pending = Queue<(List<VariableWrite> Function(), int?)>();
  int _sequence = 0;
  int? _activeCause;
  final _diagnostics = <String>[];
  bool _dispatching = false;
  bool _validating = false;

  /// Definitions in project order.
  Iterable<VariableDefinition> get definitions => _definitions.values;

  /// Recent callback errors. The bounded buffer keeps faulty listeners from
  /// growing memory indefinitely.
  List<String> get diagnostics => List.unmodifiable(_diagnostics);

  /// Finds a definition or reports a missing ID.
  VariableDefinition definition(String id) =>
      _definitions[id] ??
      (throw VariableError('missing', 'Unknown definition.', id: id));

  /// Whether this target currently owns the value.
  bool has(VariableAddress address) => _values.containsKey(address);

  /// Whether an entity has a bound template.
  bool isEntityBound(int entity) => _entities.containsKey(entity);

  /// Template bound to an entity, or null when it has no variables.
  String? entityTemplate(int entity) => _entities[entity];

  /// Entity template bindings needed to restore values after ID remapping.
  Map<String, String> entityBindings() => {
    for (final entry in _entities.entries) entry.key.toString(): entry.value,
  };

  /// Reads a bound value, throwing if the target is missing.
  Object read(VariableAddress address) =>
      ((address.entity == null &&
              _definitions[address.id]?.scope == VariableScope.game
          ? _gameValues[address.id] as Object?
          : _values[address])) ??
      (throw VariableError('missing', 'No value for target.', id: address.id));

  void _put(VariableAddress address, Object value) {
    _values[address] = value;
    if (definition(address.id).scope == VariableScope.game)
      _gameValues[address.id] = value;
  }

  /// Checks access without running custom hooks or changing values. A hook
  /// may transform the proposed value, so its final value is unknown here.
  Map<String, Object?> preview(
    VariableAddress address,
    Object value, {
    String source = 'game',
  }) {
    final d = definition(address.id);
    final old = read(address);
    if (d.writers != null && !d.writers!.contains(source)) {
      throw VariableError('forbidden', 'Writer is not permitted.', id: d.id);
    }
    final requiresHooks = _before[d.id]?.isNotEmpty ?? false;
    return {
      'oldValue': old,
      'requiresHooks': requiresHooks,
      if (!requiresHooks) 'value': d.validate(value),
    };
  }

  /// Binds an entity incarnation to a template and initializes its values.
  void bindEntity(
    int entity,
    String template, {
    Map<String, Object> overrides = const {},
  }) {
    _checkLifecycle();
    if (_entities.containsKey(entity)) {
      throw VariableError('duplicate', 'Entity is already bound.');
    }
    final values = <VariableAddress, Object>{};
    for (final d in _templates[template] ?? const <VariableDefinition>[]) {
      values[VariableAddress(d.id, entity: entity)] = d.validate(
        overrides[d.id] ?? d.defaultValue,
      );
    }
    if (values.isEmpty ||
        overrides.keys.any(
          (id) => !values.containsKey(VariableAddress(id, entity: entity)),
        )) {
      throw VariableError('template', 'Unknown template or override.');
    }
    _entities[entity] = template;
    _values.addAll(values);
  }

  /// Releases values and subscriptions before an entity ID can be reused.
  void releaseEntity(int entity) {
    _checkLifecycle();
    final template = _entities.remove(entity);
    for (final d in _templates[template] ?? const <VariableDefinition>[]) {
      final address = VariableAddress(d.id, entity: entity);
      _values.remove(address);
      _listeners.remove(address);
      for (final trigger
          in _triggers[address]?.toList() ?? const <_VariableTrigger>[]) {
        _removeTrigger(trigger);
      }
    }
  }

  /// Releases scene and entity values and subscriptions, then resets scene
  /// values to their defaults for the next scene.
  void clearScene() {
    _checkLifecycle();
    _entities.clear();
    _removeAddresses((a) => definition(a.id).scope != VariableScope.game);
    for (final d in definitions.where((d) => d.scope == VariableScope.scene)) {
      _values[VariableAddress(d.id)] = d.validate(d.defaultValue);
    }
    for (final list in _triggers.values) {
      for (final trigger in list.toList()) {
        if (trigger.dependencies.any(
          (a) => definition(a.id).scope != VariableScope.game,
        )) {
          _removeTrigger(trigger);
        }
      }
    }
  }

  /// Releases callbacks and scene-owned values when the owning world exits.
  /// Game values remain in the shared map for subsequent scenes.
  void dispose() {
    clearScene();
    _listeners.clear();
    _triggers.clear();
    _before.clear();
    _after.clear();
  }

  void _removeAddresses(bool Function(VariableAddress) matches) {
    _values.removeWhere((a, _) => matches(a));
    _listeners.removeWhere((a, _) => matches(a));
    for (final list in _triggers.values.toList()) {
      for (final trigger in list.toList()) {
        if (trigger.dependencies.any(matches)) _removeTrigger(trigger);
      }
    }
  }

  void _checkLifecycle() {
    if (_dispatching || _validating) {
      throw const VariableError(
        'busy',
        'Cannot change ownership during a write.',
      );
    }
  }

  /// Returns indexed runtime dependencies. Arbitrary Dart code cannot be indexed.
  Map<String, Object?> inspect(String id) {
    final d = definition(id);
    return {
      'definition': d.toJson(),
      'beforeHooks': _before[id]?.length ?? 0,
      'afterHooks': _after[id]?.length ?? 0,
      'listeners': _listeners.entries
          .where((entry) => entry.key.id == id)
          .fold<int>(0, (n, entry) => n + entry.value.length),
      'triggers': {
        for (final entry in _triggers.entries)
          if (entry.key.id == id) ...entry.value,
      }.length,
      'customCodeReferences': 'unknown',
    };
  }

  /// Registers a transform for every instance of the definition.
  void addBeforeHook(String id, VariableBeforeHook hook) {
    definition(id);
    (_before[id] ??= []).add(hook);
  }

  /// Registers a callback after a successful commit.
  void addAfterHook(String id, VariableListener hook) {
    definition(id);
    (_after[id] ??= []).add(hook);
  }

  /// Observes changes until cancelled or the target is released.
  VariableSubscription listen(
    VariableAddress address,
    VariableListener listener,
  ) {
    read(address);
    final list = _listeners.putIfAbsent(address, () => []);
    list.add(listener);
    return VariableSubscription(() => list.remove(listener));
  }

  /// Fires on a false to true transition. Registration records the current
  /// condition without firing the action.
  VariableSubscription trigger(
    Set<VariableAddress> dependencies,
    bool Function() condition,
    void Function() action,
  ) {
    if (dependencies.isEmpty) throw ArgumentError('Dependencies are required.');
    for (final address in dependencies) {
      read(address);
    }
    final trigger = _VariableTrigger(
      Set.unmodifiable(dependencies),
      condition,
      action,
    );
    trigger.wasTrue = condition();
    for (final address in dependencies) {
      (_triggers[address] ??= []).add(trigger);
    }
    return VariableSubscription(() => _removeTrigger(trigger));
  }

  void _removeTrigger(_VariableTrigger trigger) {
    for (final address in trigger.dependencies) {
      _triggers[address]?.remove(trigger);
      if (_triggers[address]?.isEmpty ?? false) _triggers.remove(address);
    }
  }

  /// Writes through the same validation path as a batch.
  void write(VariableAddress address, Object value, {String source = 'game'}) =>
      writeBatch([VariableWrite(address, value, source: source)]);

  /// Adds to the current numeric value when the write is processed.
  void increment(
    VariableAddress address,
    num amount, {
    String source = 'game',
  }) {
    _enqueue(() {
      final current = read(address);
      if (current is! num) {
        throw VariableError(
          'type',
          'Increment requires a number.',
          id: address.id,
        );
      }
      return [VariableWrite(address, current + amount, source: source)];
    });
  }

  /// Flips a boolean when the write is processed.
  void toggle(VariableAddress address, {String source = 'game'}) {
    _enqueue(() {
      final current = read(address);
      if (current is! bool) {
        throw VariableError(
          'type',
          'Toggle requires a boolean.',
          id: address.id,
        );
      }
      return [VariableWrite(address, !current, source: source)];
    });
  }

  /// Commits a batch atomically. Writes from notifications are queued and
  /// processed in order after the current batch. Before hooks must be pure.
  void writeBatch(Iterable<VariableWrite> writes) {
    final batch = List.of(writes);
    _enqueue(() => batch);
  }

  void _enqueue(List<VariableWrite> Function() prepare) {
    if (_validating) {
      throw const VariableError('busy', 'Before hooks cannot write variables.');
    }
    _pending.add((prepare, _activeCause));
    if (_dispatching) return;
    _dispatching = true;
    try {
      var count = 0;
      while (_pending.isNotEmpty) {
        if (++count > maxChainedBatches) {
          throw const VariableError('cycle', 'Chained write limit exceeded.');
        }
        final (prepareBatch, cause) = _pending.removeFirst();
        final batch = prepareBatch();
        final changes = <VariableChange>[];
        final seen = <VariableAddress>{};
        _validating = true;
        try {
          for (final w in batch) {
            final d = definition(w.address.id);
            final old = read(w.address);
            if (!seen.add(w.address)) {
              throw VariableError(
                'duplicate',
                'Duplicate batch target.',
                id: d.id,
              );
            }
            if (d.writers != null && !d.writers!.contains(w.source)) {
              throw VariableError(
                'forbidden',
                'Writer is not permitted.',
                id: d.id,
              );
            }
            Object value = w.value;
            for (final hook in _before[d.id] ?? const <VariableBeforeHook>[]) {
              value = hook(VariableChange(w.address, old, value, w.source));
            }
            value = d.validate(value);
            if (value != old)
              changes.add(
                VariableChange(
                  w.address,
                  old,
                  value,
                  w.source,
                  correlationId: ++_sequence,
                  causeId: cause,
                ),
              );
          }
        } finally {
          _validating = false;
        }
        for (final change in changes) {
          _put(change.address, change.newValue);
        }
        _publish(changes);
      }
    } finally {
      _pending.clear();
      _dispatching = false;
    }
  }

  /// Publishes game values changed by another scene while this store was paused.
  void refreshGameValues() {
    _checkLifecycle();
    final changes = <VariableChange>[];
    for (final d in definitions.where((d) => d.scope == VariableScope.game)) {
      final address = VariableAddress(d.id);
      final current = read(address);
      final previous = _values[address]!;
      if (current != previous) {
        _values[address] = current;
        changes.add(
          VariableChange(
            address,
            previous,
            current,
            'scene',
            correlationId: ++_sequence,
          ),
        );
      }
    }
    if (changes.isEmpty) return;
    _dispatching = true;
    try {
      _publish(changes);
    } finally {
      _dispatching = false;
    }
    _enqueue(() => const []);
  }

  void _publish(List<VariableChange> changes) {
    for (final change in changes) {
      for (final callback in [
        ...?_after[change.address.id],
        ...?_listeners[change.address],
      ]) {
        _withCause(change.correlationId, () => _notify(() => callback(change)));
      }
    }
    final triggers = <_VariableTrigger>{
      for (final change in changes) ...?_triggers[change.address],
    };
    for (final trigger in triggers) {
      final cause = changes
          .where((c) => trigger.dependencies.contains(c.address))
          .firstOrNull;
      _withCause(
        cause?.correlationId,
        () => _notify(() {
          final now = trigger.condition();
          final fire = now && !trigger.wasTrue;
          trigger.wasTrue = now;
          if (fire) trigger.action();
        }),
      );
    }
  }

  void _withCause(int? cause, void Function() action) {
    final previous = _activeCause;
    _activeCause = cause;
    try {
      action();
    } finally {
      _activeCause = previous;
    }
  }

  void _notify(void Function() callback) {
    try {
      callback();
    } on Object catch (error) {
      if (_diagnostics.length == 100) _diagnostics.removeAt(0);
      _diagnostics.add(error.toString());
    }
  }

  /// Serializes values of the requested scopes. Entity IDs belong to the
  /// host snapshot and must be remapped by the host when restoring.
  List<Map<String, Object?>> snapshot(Set<VariableScope> scopes) => [
    for (final entry in _values.entries)
      if (scopes.contains(definition(entry.key.id).scope))
        {...entry.key.toJson(), 'value': read(entry.key)},
  ];

  /// Restores values for already bound owners without firing hooks or
  /// triggers. Missing values retain their initialized defaults.
  void restore(
    Iterable<Map<String, dynamic>> values, {
    int Function(int entity)? remapEntity,
  }) {
    _checkLifecycle();
    final restored = <VariableAddress, Object>{};
    for (final row in values) {
      final entity = row['entity'] as int?;
      final address = VariableAddress(
        row['id'] as String,
        entity: entity == null ? null : (remapEntity?.call(entity) ?? entity),
      );
      read(address);
      if (restored.containsKey(address)) {
        throw VariableError(
          'duplicate',
          'Duplicate saved value.',
          id: address.id,
        );
      }
      restored[address] = definition(address.id).validate(row['value']);
    }
    for (final entry in restored.entries) {
      _put(entry.key, entry.value);
    }
    for (final list in _triggers.values) {
      for (final trigger in list) {
        trigger.wasTrue = trigger.condition();
      }
    }
  }
}

class _VariableTrigger {
  _VariableTrigger(this.dependencies, this.condition, this.action);

  final Set<VariableAddress> dependencies;
  final bool Function() condition;
  final void Function() action;
  bool wasTrue = false;
}
