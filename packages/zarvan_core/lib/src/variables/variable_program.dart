import '../ecs/world.dart';
import '../ecs/name.dart';
import 'variable_store.dart';

/// Comparisons available to authored variable rules.
enum VariableComparison {
  equal,
  notEqual,
  less,
  lessOrEqual,
  greater,
  greaterOrEqual,
}

/// Operations available to authored actions.
enum VariableOperation { set, increment, decrement, toggle }

/// A named event that can activate authored variable rules.
class VariableSignal {
  const VariableSignal(this.name);
  final String name;
}

/// A serializable selection of a registered hook for a variable.
class VariableHookBinding {
  const VariableHookBinding(this.variableId, this.hook, this.parameters);
  final String variableId;
  final String hook;
  final Map<String, Object> parameters;

  Map<String, Object?> toJson() => {
    'variableId': variableId,
    'hook': hook,
    'parameters': parameters,
  };
  factory VariableHookBinding.fromJson(Map<String, dynamic> json) =>
      VariableHookBinding(
        json['variableId'] as String,
        json['hook'] as String,
        Map<String, Object>.from(json['parameters'] as Map? ?? {}),
      );
}

/// Describes a trusted hook factory and its required parameter types.
class VariableHookSchema {
  const VariableHookSchema(
    this.id, {
    required this.before,
    this.parameters = const {},
  });
  final String id;
  final bool before;
  final Map<String, VariableType> parameters;

  Map<String, Object?> toJson() => {
    'id': id,
    'phase': before ? 'before' : 'after',
    'parameters': {
      for (final entry in parameters.entries) entry.key: entry.value.name,
    },
  };
}

/// Registered factories are trusted Dart code. Only their IDs and parameters
/// are serialized in levels.
class VariableHookRegistry {
  VariableHookRegistry() {
    registerBefore(
      const VariableHookSchema(
        'clamp',
        before: true,
        parameters: {'min': VariableType.integer, 'max': VariableType.integer},
      ),
      (store, parameters) => (change) {
        final value = change.newValue;
        if (value is! num ||
            (parameters['min'] as int) > (parameters['max'] as int)) {
          throw const VariableError(
            'hook',
            'Clamp requires a number and ordered bounds.',
          );
        }
        return value.clamp(parameters['min'] as int, parameters['max'] as int);
      },
    );
  }

  final _schemas = <String, VariableHookSchema>{};
  final _before =
      <
        String,
        VariableBeforeHook Function(VariableStore, Map<String, Object>)
      >{};
  final _after =
      <String, VariableListener Function(VariableStore, Map<String, Object>)>{};

  Iterable<VariableHookSchema> get schemas => _schemas.values;

  void registerBefore(
    VariableHookSchema schema,
    VariableBeforeHook Function(VariableStore, Map<String, Object>) factory,
  ) {
    if (!schema.before || _schemas.containsKey(schema.id)) {
      throw const VariableError('hook', 'Invalid or duplicate hook schema.');
    }
    _schemas[schema.id] = schema;
    _before[schema.id] = factory;
  }

  void registerAfter(
    VariableHookSchema schema,
    VariableListener Function(VariableStore, Map<String, Object>) factory,
  ) {
    if (schema.before || _schemas.containsKey(schema.id)) {
      throw const VariableError('hook', 'Invalid or duplicate hook schema.');
    }
    _schemas[schema.id] = schema;
    _after[schema.id] = factory;
  }

  void install(VariableStore store, VariableHookBinding binding) {
    final schema = _schemas[binding.hook];
    if (schema == null ||
        schema.parameters.length != binding.parameters.length) {
      throw VariableError(
        'hook',
        'Unknown hook or invalid parameters.',
        id: binding.variableId,
      );
    }
    final definition = store.definition(binding.variableId);
    if (binding.hook == 'clamp' &&
        definition.type != VariableType.integer &&
        definition.type != VariableType.decimal) {
      throw VariableError(
        'hook',
        'Clamp requires a numeric variable.',
        id: definition.id,
      );
    }
    for (final entry in schema.parameters.entries) {
      VariableDefinition(
        id: entry.key,
        name: entry.key,
        scope: VariableScope.scene,
        type: entry.value,
        defaultValue: binding.parameters[entry.key] ?? const Object(),
      );
    }
    if (schema.before) {
      final hook = _before[schema.id]!(store, binding.parameters);
      store.addBeforeHook(binding.variableId, (change) {
        try {
          return hook(change);
        } on Object catch (error) {
          throw VariableError(
            'hook',
            '${schema.id}: $error',
            id: binding.variableId,
          );
        }
      });
    } else {
      final hook = _after[schema.id]!(store, binding.parameters);
      store.addAfterHook(binding.variableId, (change) {
        try {
          hook(change);
        } on Object catch (error) {
          throw VariableError(
            'hook',
            '${schema.id}: $error',
            id: binding.variableId,
          );
        }
      });
    }
  }
}

/// A persistent definition reference. Entity references use level names.
class VariableReference {
  const VariableReference(this.id, {this.entityName});

  final String id;
  final String? entityName;

  Map<String, Object?> toJson() => {
    'id': id,
    if (entityName != null) 'entityName': entityName,
  };

  factory VariableReference.fromJson(Map<String, dynamic> json) =>
      VariableReference(
        json['id'] as String,
        entityName: json['entityName'] as String?,
      );

  VariableAddress resolve(World world, Map<String, int> names) {
    final store = world.variables!;
    final d = store.definition(id);
    if (d.scope != VariableScope.entity) {
      if (entityName != null)
        throw VariableError('target', 'Unexpected entity name.', id: id);
      return VariableAddress(id);
    }
    final entity = entityName == null
        ? null
        : names[entityName] ??
              (world.components.isRegistered('name')
                  ? world.find(entityName!)
                  : null);
    if (entity == null || !world.entities.isAlive(entity)) {
      throw VariableError('target', 'Named entity not found.', id: id);
    }
    final address = VariableAddress(id, entity: entity);
    store.read(address);
    return address;
  }
}

/// A condition evaluated when a dependency changes.
class VariableCondition {
  const VariableCondition(this.reference, this.comparison, this.value);

  final VariableReference reference;
  final VariableComparison comparison;
  final Object value;

  bool matches(VariableStore store, VariableAddress address) {
    final current = store.read(address);
    return switch (comparison) {
      VariableComparison.equal => current == value,
      VariableComparison.notEqual => current != value,
      VariableComparison.less => _number(current) < _number(value),
      VariableComparison.lessOrEqual => _number(current) <= _number(value),
      VariableComparison.greater => _number(current) > _number(value),
      VariableComparison.greaterOrEqual => _number(current) >= _number(value),
    };
  }

  static num _number(Object value) => value is num
      ? value
      : (throw const VariableError('type', 'Comparison requires numbers.'));

  Map<String, Object?> toJson() => {
    'reference': reference.toJson(),
    'comparison': comparison.name,
    'value': value,
  };

  factory VariableCondition.fromJson(Map<String, dynamic> json) =>
      VariableCondition(
        VariableReference.fromJson(
          (json['reference'] as Map).cast<String, dynamic>(),
        ),
        VariableComparison.values.byName(json['comparison'] as String),
        json['value'] as Object,
      );
}

/// A serializable action. Actions use the store's normal write path.
class VariableAction {
  const VariableAction(this.reference, this.operation, {this.value});

  final VariableReference reference;
  final VariableOperation operation;
  final Object? value;

  void apply(
    VariableStore store,
    VariableAddress address, {
    String source = 'game',
  }) {
    switch (operation) {
      case VariableOperation.set:
        store.write(
          address,
          value ?? (throw const VariableError('value', 'Value is required.')),
          source: source,
        );
      case VariableOperation.increment:
      case VariableOperation.decrement:
        final amount = value;
        if (amount is! num)
          throw const VariableError('type', 'A numeric amount is required.');
        store.increment(
          address,
          operation == VariableOperation.increment ? amount : -amount,
          source: source,
        );
      case VariableOperation.toggle:
        store.toggle(address, source: source);
    }
  }

  Map<String, Object?> toJson() => {
    'reference': reference.toJson(),
    'operation': operation.name,
    if (value != null) 'value': value,
  };

  factory VariableAction.fromJson(Map<String, dynamic> json) => VariableAction(
    VariableReference.fromJson(
      (json['reference'] as Map).cast<String, dynamic>(),
    ),
    VariableOperation.values.byName(json['operation'] as String),
    value: json['value'],
  );
}

/// Fires on a named signal or when all conditions change from false to true.
class VariableRule {
  VariableRule({
    required this.id,
    required List<VariableCondition> conditions,
    required List<VariableAction> actions,
    this.signal,
  }) : conditions = List.unmodifiable(conditions),
       actions = List.unmodifiable(actions) {
    if (id.isEmpty ||
        (signal == null && conditions.isEmpty) ||
        (signal != null && signal!.trim().isEmpty) ||
        actions.isEmpty) {
      throw const VariableError(
        'rule',
        'A rule needs an ID, a signal or conditions, and actions.',
      );
    }
  }

  final String id;
  final String? signal;
  final List<VariableCondition> conditions;
  final List<VariableAction> actions;

  Map<String, Object?> toJson() => {
    'id': id,
    if (signal != null) 'signal': signal,
    'conditions': [for (final c in conditions) c.toJson()],
    'actions': [for (final a in actions) a.toJson()],
  };

  factory VariableRule.fromJson(Map<String, dynamic> json) => VariableRule(
    id: json['id'] as String,
    signal: json['signal'] as String?,
    conditions: [
      for (final c in json['conditions'] as List)
        VariableCondition.fromJson((c as Map).cast<String, dynamic>()),
    ],
    actions: [
      for (final a in json['actions'] as List)
        VariableAction.fromJson((a as Map).cast<String, dynamic>()),
    ],
  );
}

/// Definitions and rules stored with a level document.
class VariableProgram {
  VariableProgram({
    List<VariableDefinition> definitions = const [],
    List<VariableRule> rules = const [],
    List<VariableHookBinding> hooks = const [],
  }) : definitions = List.unmodifiable(definitions),
       rules = List.unmodifiable(rules),
       hooks = List.unmodifiable(hooks) {
    VariableStore(definitions);
    if (rules.map((r) => r.id).toSet().length != rules.length) {
      throw const VariableError('duplicate', 'Duplicate rule ID.');
    }
  }

  final List<VariableDefinition> definitions;
  final List<VariableRule> rules;
  final List<VariableHookBinding> hooks;
  bool get isEmpty => definitions.isEmpty && rules.isEmpty && hooks.isEmpty;

  /// Checks references in an authored level before it is saved.
  List<String> validateReferences(Map<String, String?> entityTemplates) {
    final problems = <String>[];
    final defs = {for (final d in definitions) d.id: d};
    for (final hook in hooks) {
      if (!defs.containsKey(hook.variableId)) {
        problems.add('${hook.hook}: missing variable ${hook.variableId}.');
      }
    }
    void check(VariableReference ref, String location) {
      final d = defs[ref.id];
      if (d == null) {
        problems.add('$location: missing variable ${ref.id}.');
      } else if (d.scope == VariableScope.entity) {
        if (ref.entityName == null ||
            entityTemplates[ref.entityName] != d.entityTemplate) {
          problems.add(
            '$location: select an entity using ${d.entityTemplate}.',
          );
        }
      } else if (ref.entityName != null) {
        problems.add('$location: this variable has no entity target.');
      }
    }

    for (final rule in rules) {
      for (final condition in rule.conditions) {
        check(condition.reference, rule.id);
        final d = defs[condition.reference.id];
        if (d == null) continue;
        final numeric =
            d.type == VariableType.integer || d.type == VariableType.decimal;
        final ordered =
            condition.comparison != VariableComparison.equal &&
            condition.comparison != VariableComparison.notEqual;
        if ((ordered && !numeric) ||
            (numeric && condition.value is! num) ||
            (d.type == VariableType.boolean && condition.value is! bool) ||
            (d.type == VariableType.string && condition.value is! String)) {
          problems.add('${rule.id}: invalid comparison for ${d.name}.');
        }
      }
      for (final action in rule.actions) {
        check(action.reference, rule.id);
        final d = defs[action.reference.id];
        if (d == null) continue;
        try {
          switch (action.operation) {
            case VariableOperation.set:
              d.validate(action.value);
            case VariableOperation.increment:
            case VariableOperation.decrement:
              if ((d.type != VariableType.integer &&
                      d.type != VariableType.decimal) ||
                  action.value is! num ||
                  (d.type == VariableType.integer && action.value is! int)) {
                throw const VariableError('type', 'Numeric amount required.');
              }
            case VariableOperation.toggle:
              if (d.type != VariableType.boolean) {
                throw const VariableError('type', 'Boolean required.');
              }
          }
        } on VariableError catch (e) {
          problems.add('${rule.id}: ${d.name}: ${e.message}');
        }
        if (d.writers != null && !d.writers!.contains(rule.id)) {
          problems.add(
            '${rule.id}: ${d.name} does not permit this rule to write.',
          );
        }
      }
    }
    return problems;
  }

  Map<String, Object?> toJson() => {
    'definitions': [for (final d in definitions) d.toJson()],
    'rules': [for (final r in rules) r.toJson()],
    if (hooks.isNotEmpty) 'hooks': [for (final h in hooks) h.toJson()],
  };

  factory VariableProgram.fromJson(Map<String, dynamic> json) =>
      VariableProgram(
        definitions: [
          for (final d in json['definitions'] as List? ?? const [])
            VariableDefinition.fromJson((d as Map).cast<String, dynamic>()),
        ],
        rules: [
          for (final r in json['rules'] as List? ?? const [])
            VariableRule.fromJson((r as Map).cast<String, dynamic>()),
        ],
        hooks: [
          for (final h in json['hooks'] as List? ?? const [])
            VariableHookBinding.fromJson((h as Map).cast<String, dynamic>()),
        ],
      );
}

/// Per-instance template selection and authored default overrides.
class VariableBinding {
  VariableBinding(this.template, {Map<String, Object> overrides = const {}})
    : overrides = Map.unmodifiable(overrides);

  final String template;
  final Map<String, Object> overrides;

  Map<String, Object?> toJson() => {
    'template': template,
    if (overrides.isNotEmpty) 'overrides': overrides,
  };

  factory VariableBinding.fromJson(Map<String, dynamic> json) =>
      VariableBinding(
        json['template'] as String,
        overrides: Map<String, Object>.from(json['overrides'] as Map? ?? {}),
      );
}

/// Installs rules after level entities and their variable bindings exist.
List<VariableSubscription> bindVariableRules(
  World world,
  Iterable<VariableRule> rules,
  Map<String, int> names,
) {
  final store = world.variables!;
  final templates = <String, String?>{};
  for (final rule in rules) {
    for (final ref in [
      for (final c in rule.conditions) c.reference,
      for (final a in rule.actions) a.reference,
    ]) {
      final name = ref.entityName;
      if (name == null) continue;
      final entity =
          names[name] ??
          (world.components.isRegistered('name') ? world.find(name) : null);
      if (entity != null) templates[name] = store.entityTemplate(entity);
    }
  }
  final problems = VariableProgram(
    definitions: store.definitions.toList(),
    rules: rules.toList(),
  ).validateReferences(templates);
  if (problems.isNotEmpty) throw VariableError('rule', problems.join('\n'));
  final subscriptions = <VariableSubscription>[];
  try {
    for (final rule in rules) {
      final addresses = [
        for (final c in rule.conditions) c.reference.resolve(world, names),
      ];
      final targets = [
        for (final a in rule.actions) a.reference.resolve(world, names),
      ];
      final generations = [
        for (final a in targets)
          if (a.entity != null) (a.entity!, world.generationOf(a.entity!)),
      ];
      bool matches() => [
        for (var i = 0; i < addresses.length; i++)
          rule.conditions[i].matches(store, addresses[i]),
      ].every((v) => v);
      void execute() {
        for (final (id, generation) in generations) {
          if (!world.entities.isCurrent(id, generation)) {
            throw const VariableError('target', 'Rule target was destroyed.');
          }
        }
        for (var i = 0; i < targets.length; i++) {
          rule.actions[i].apply(store, targets[i], source: rule.id);
        }
      }

      if (rule.signal case final signal?) {
        final sub = world.events.on<VariableSignal>((event) {
          if (event.name == signal && matches()) execute();
        });
        subscriptions.add(VariableSubscription(sub.cancel));
      } else {
        subscriptions.add(store.trigger(addresses.toSet(), matches, execute));
      }
    }
  } on Object {
    for (final sub in subscriptions) {
      sub.cancel();
    }
    rethrow;
  }
  return subscriptions;
}
