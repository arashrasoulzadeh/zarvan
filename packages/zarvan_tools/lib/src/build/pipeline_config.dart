import 'package:yaml/yaml.dart';

/// Controls what the scheduler does after a step fails.
enum FailurePolicy {
  /// Stops scheduling new work and blocks pending steps.
  stop,

  /// Keeps independent work running and blocks only dependent steps.
  continueOnError,
}

/// Scheduling policy used by expanded lifecycle hooks.
enum PipelineRunOn {
  /// Run after successful dependencies.
  success,

  /// Run after dependencies settle if any step failed.
  failure,

  /// Run after dependencies settle, including after cancellation.
  always,
}

/// One configured node in the pipeline dependency graph.
class PipelineStepConfig {
  /// Creates a step with an optional dependency list and handler options.
  PipelineStepConfig({
    required this.id,
    required this.uses,
    List<String> needs = const [],
    List<String> inputs = const [],
    List<String> outputs = const [],
    List<String> resources = const [],
    Map<String, int> resourceCosts = const {},
    List<String> cacheEnv = const [],
    List<String> cacheTools = const [],
    Map<String, Object?> options = const {},
    this.onFailure,
    this.timeout,
    this.maxAttempts = 1,
    this.retryDelay = Duration.zero,
    this.when,
    this.runOn = PipelineRunOn.success,
  }) : needs = List.unmodifiable(needs),
       inputs = List.unmodifiable(inputs),
       outputs = List.unmodifiable(outputs),
       resources = List.unmodifiable(resources),
       resourceCosts = Map.unmodifiable(resourceCosts),
       cacheEnv = List.unmodifiable(cacheEnv),
       cacheTools = List.unmodifiable(cacheTools),
       options = Map.unmodifiable(options);

  /// Stable identifier used by dependencies, events, and run reports.
  final String id;

  /// Registered handler type, such as `command`.
  final String uses;

  /// Step IDs that must succeed before this step can start.
  final List<String> needs;

  /// Project-relative source paths consumed by this step.
  final List<String> inputs;

  /// Project-relative paths this step creates.
  final List<String> outputs;

  /// Named exclusive resources held for the whole step, including cache
  /// restore/store and artifact publication. Locks are scoped to one run.
  final List<String> resources;

  /// Units of each capacity-limited resource required while this step runs.
  final Map<String, int> resourceCosts;

  /// Environment variable names included in the cache key.
  final List<String> cacheEnv;

  /// Trusted executables queried with --version when computing cache keys.
  final List<String> cacheTools;

  /// Handler-specific options from the YAML `with` mapping.
  final Map<String, Object?> options;

  /// Failure behavior override; null inherits the pipeline policy.
  final FailurePolicy? onFailure;

  /// Optional cooperative deadline for handler execution, excluding cache
  /// operations and time spent waiting for dependencies or resources.
  final Duration? timeout;

  /// Total handler attempts, including the first; one disables retries.
  /// Only opt in for handlers safe to run again after partial failure.
  final int maxAttempts;

  /// Fixed delay between failed attempts, while retaining step resources.
  final Duration retryDelay;

  /// Optional structured condition evaluated after dependencies settle.
  final Object? when;

  /// Lifecycle policy assigned during hook expansion.
  final PipelineRunOn runOn;

  /// Copies this step with a new dependency list.
  PipelineStepConfig withNeeds(
    Iterable<String> dependencies, {
    PipelineRunOn? runOn,
  }) => PipelineStepConfig(
    id: id,
    uses: uses,
    needs: dependencies.toSet().toList(),
    inputs: inputs,
    outputs: outputs,
    resources: resources,
    resourceCosts: resourceCosts,
    cacheEnv: cacheEnv,
    cacheTools: cacheTools,
    options: options,
    onFailure: onFailure,
    timeout: timeout,
    maxAttempts: maxAttempts,
    retryDelay: retryDelay,
    when: when,
    runOn: runOn ?? this.runOn,
  );

  /// Parses one named step from a decoded pipeline mapping.
  factory PipelineStepConfig.fromMap(String id, Map<String, Object?> map) {
    final uses = map['uses'];
    if (uses is! String || uses.trim().isEmpty) {
      throw FormatException('Step "$id" needs a non-empty "uses" value.');
    }
    final rawNeeds = map['needs'] ?? const <Object?>[];
    if (rawNeeds is! List || rawNeeds.any((value) => value is! String)) {
      throw FormatException('Step "$id" "needs" must be a list of IDs.');
    }
    final inputs = _stringList(map['inputs'], 'step "$id" inputs');
    final outputs = _stringList(map['outputs'], 'step "$id" outputs');
    final resources = _stringList(map['resources'], 'step "$id" resources');
    final resourceCosts = _positiveIntMap(
      map['resourceCosts'],
      'step "$id" resourceCosts',
    );
    final timeoutSeconds = map['timeoutSeconds'];
    if (timeoutSeconds != null &&
        (timeoutSeconds is! int || timeoutSeconds < 1)) {
      throw FormatException(
        'Step "$id" timeoutSeconds must be a positive integer.',
      );
    }
    final maxAttempts = map['maxAttempts'] ?? 1;
    if (maxAttempts is! int || maxAttempts < 1) {
      throw FormatException(
        'Step "$id" maxAttempts must be a positive integer.',
      );
    }
    final retryDelaySeconds = map['retryDelaySeconds'] ?? 0;
    if (retryDelaySeconds is! int || retryDelaySeconds < 0) {
      throw FormatException(
        'Step "$id" retryDelaySeconds must be a non-negative integer.',
      );
    }
    final rawOptions = map['with'] ?? const <String, Object?>{};
    if (rawOptions is! Map<String, Object?>) {
      throw FormatException('Step "$id" "with" must be a mapping.');
    }
    return PipelineStepConfig(
      id: id,
      uses: uses,
      needs: List.unmodifiable(rawNeeds.cast<String>()),
      inputs: inputs,
      outputs: outputs,
      resources: resources,
      resourceCosts: resourceCosts,
      cacheEnv: _stringList(map['cacheEnv'], 'step "$id" cacheEnv'),
      cacheTools: _stringList(map['cacheTools'], 'step "$id" cacheTools'),
      options: Map.unmodifiable(rawOptions),
      onFailure: _failurePolicy(map['onFailure'], 'step "$id"'),
      timeout: timeoutSeconds == null
          ? null
          : Duration(seconds: timeoutSeconds as int),
      maxAttempts: maxAttempts,
      retryDelay: Duration(seconds: retryDelaySeconds),
      when: map['when'],
    );
  }
}

/// Versioned, immutable description of a pipeline run.
class PipelineConfig {
  /// Creates a pipeline definition.
  PipelineConfig({
    required List<PipelineStepConfig> steps,
    this.version = 1,
    this.maxParallel = 4,
    this.onFailure = FailurePolicy.stop,
    Map<String, int> resourceLimits = const {},
    Map<String, List<String>> hooks = const {},
    Map<String, String> secrets = const {},
    this.profile,
    this.platform,
  }) : steps = List.unmodifiable(steps),
       resourceLimits = Map.unmodifiable(resourceLimits),
       hooks = Map.unmodifiable({
         for (final e in hooks.entries)
           e.key: List<String>.unmodifiable(e.value),
       }),
       secrets = Map.unmodifiable(secrets);

  /// Schema version for the configuration document.
  final int version;

  /// Maximum number of ready steps to run at once.
  final int maxParallel;

  /// Default failure policy for steps without an override.
  final FailurePolicy onFailure;

  /// Optional capacity limits shared by steps within one run.
  final Map<String, int> resourceLimits;

  /// Steps in stable configuration order.
  final List<PipelineStepConfig> steps;

  /// Lifecycle hook phases and their ordered step IDs.
  final Map<String, List<String>> hooks;

  /// Secret aliases mapped to environment variable names, never values.
  final Map<String, String> secrets;

  /// Selected build profile and platform for conditions.
  final String? profile;
  final String? platform;

  /// Copies the configuration while composing platform build steps.
  PipelineConfig withSteps(
    List<PipelineStepConfig> steps, {
    String? platform,
  }) => PipelineConfig(
    steps: steps,
    version: version,
    maxParallel: maxParallel,
    onFailure: onFailure,
    resourceLimits: resourceLimits,
    hooks: hooks,
    secrets: secrets,
    profile: profile,
    platform: platform ?? this.platform,
  );

  /// Adds lifecycle dependencies to the graph. Hook steps must have no `needs`.
  PipelineConfig expandHooks() {
    if (hooks.isEmpty) return this;
    const phases = ['before', 'after', 'onFailure', 'finally'];
    final byId = {for (final step in steps) step.id: step};
    final hookIds = <String>{};
    for (final entry in hooks.entries) {
      if (!phases.contains(entry.key))
        throw FormatException('Unknown hook phase "${entry.key}".');
      for (final id in entry.value) {
        if (!hookIds.add(id) ||
            !byId.containsKey(id) ||
            byId[id]!.needs.isNotEmpty) {
          throw FormatException(
            'Hook "$id" must be a unique step without needs.',
          );
        }
      }
    }
    final result = <PipelineStepConfig>[];
    final prior = <String>[];
    void addPhase(String phase, PipelineRunOn policy) {
      for (final id in hooks[phase] ?? const <String>[]) {
        result.add(byId[id]!.withNeeds(prior, runOn: policy));
        prior.add(id);
      }
    }

    addPhase('before', PipelineRunOn.success);
    final before = List<String>.of(prior);
    for (final step in steps.where((s) => !hookIds.contains(s.id))) {
      result.add(step.needs.isEmpty ? step.withNeeds(before) : step);
      prior.add(step.id);
    }
    addPhase('after', PipelineRunOn.success);
    addPhase('onFailure', PipelineRunOn.failure);
    addPhase('finally', PipelineRunOn.always);
    return PipelineConfig(
      steps: result,
      version: version,
      maxParallel: maxParallel,
      onFailure: onFailure,
      resourceLimits: resourceLimits,
      secrets: secrets,
      profile: profile,
      platform: platform,
    );
  }

  /// Parses a pipeline document using the version 1 YAML schema.
  factory PipelineConfig.fromYaml(
    String source, {
    String? profile,
    String? platform,
  }) {
    final decoded = loadYaml(source);
    final root = _stringMap(decoded, 'pipeline document');
    final version = root['version'] ?? 1;
    if (version != 1) {
      throw FormatException('Unsupported pipeline config version: $version.');
    }
    var pipeline = _stringMap(root['pipeline'], 'pipeline');
    final selectedProfile = profile ?? pipeline['profile'] as String?;
    if (selectedProfile != null) {
      final profiles = _stringMap(root['profiles'], 'profiles');
      if (!profiles.containsKey(selectedProfile)) {
        throw FormatException('Unknown build profile "$selectedProfile".');
      }
      pipeline = _mergeMaps(
        pipeline,
        _stringMap(profiles[selectedProfile], 'profiles.$selectedProfile'),
      );
    }
    final plugins = pipeline['plugins'] == null
        ? <String, Object?>{}
        : _stringMap(pipeline['plugins'], 'pipeline.plugins');
    final maxParallel = pipeline['maxParallel'] ?? 4;
    if (maxParallel is! int || maxParallel < 1) {
      throw const FormatException(
        'pipeline.maxParallel must be a positive integer.',
      );
    }
    final rawSteps = pipeline['steps'];
    final stepsMap = _expandMatrix(_stringMap(rawSteps, 'pipeline.steps'));
    final steps = <PipelineStepConfig>[];
    for (final entry in stepsMap.entries) {
      var definition = _stringMap(entry.value, 'pipeline.steps.${entry.key}');
      final visited = <String>{};
      while (plugins.containsKey(definition['uses'])) {
        final name = definition['uses'] as String;
        if (!RegExp(r'^[a-zA-Z0-9_.-]+@[1-9][0-9]*$').hasMatch(name) ||
            !visited.add(name)) {
          throw FormatException('Invalid or cyclic plugin "$name".');
        }
        final plugin = _stringMap(plugins[name], 'plugin $name');
        final overrides = definition['with'];
        definition = _mergeMaps(plugin, definition)..['uses'] = plugin['uses'];
        if (overrides != null)
          definition['with'] = _mergeMaps(
            plugin['with'] == null
                ? {}
                : _stringMap(plugin['with'], 'plugin $name with'),
            _stringMap(overrides, 'step ${entry.key} with'),
          );
      }
      steps.add(PipelineStepConfig.fromMap(entry.key, definition));
    }
    return PipelineConfig(
      version: version as int,
      maxParallel: maxParallel,
      resourceLimits: _positiveIntMap(
        pipeline['resourceLimits'],
        'pipeline.resourceLimits',
      ),
      onFailure:
          _failurePolicy(pipeline['onFailure'], 'pipeline') ??
          FailurePolicy.stop,
      steps: List.unmodifiable(steps),
      hooks: {
        if (pipeline['hooks'] != null)
          for (final e in _stringMap(
            pipeline['hooks'],
            'pipeline.hooks',
          ).entries)
            e.key: _stringList(e.value, 'pipeline.hooks.${e.key}'),
      },
      secrets: _stringValues(pipeline['secrets'], 'pipeline.secrets'),
      profile: selectedProfile,
      platform: platform,
    );
  }
}

Map<String, Object?> _mergeMaps(
  Map<String, Object?> base,
  Map<String, Object?> overrides,
) => {
  ...base,
  for (final e in overrides.entries)
    e.key:
        base[e.key] is Map<String, Object?> && e.value is Map<String, Object?>
        ? _mergeMaps(
            base[e.key] as Map<String, Object?>,
            e.value as Map<String, Object?>,
          )
        : e.value,
};

Map<String, String> _stringValues(Object? value, String label) {
  if (value == null) return const {};
  final map = _stringMap(value, label);
  if (map.values.any((v) => v is! String || v.isEmpty)) {
    throw FormatException('$label must map names to nonempty strings.');
  }
  return map.cast<String, String>();
}

Map<String, Object?> _expandMatrix(Map<String, Object?> definitions) {
  final expanded = <String, Object?>{};
  final names = <String, List<String>>{};
  Object? substitute(Object? value, Map<String, String> axes) {
    if (value is String) {
      var result = value;
      for (final axis in axes.entries) {
        result = result.replaceAll(r'${matrix.' + axis.key + '}', axis.value);
      }
      return result;
    }
    if (value is List)
      return [for (final item in value) substitute(item, axes)];
    if (value is Map<String, Object?>)
      return {for (final e in value.entries) e.key: substitute(e.value, axes)};
    return value;
  }

  for (final entry in definitions.entries) {
    final step = _stringMap(entry.value, 'step ${entry.key}');
    final raw = step.remove('matrix');
    var combinations = <Map<String, String>>[{}];
    if (raw != null) {
      for (final axis in _stringMap(raw, 'step ${entry.key} matrix').entries) {
        final values = _stringList(axis.value, 'matrix ${axis.key}');
        if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(axis.key) ||
            values.isEmpty ||
            values.any((v) => !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(v))) {
          throw FormatException('Invalid matrix axis ${axis.key}.');
        }
        combinations = [
          for (final c in combinations)
            for (final v in values) {...c, axis.key: v},
        ];
        if (combinations.length > 64)
          throw const FormatException('Matrix exceeds 64 combinations.');
      }
    }
    names[entry.key] = [];
    for (final axes in combinations) {
      final id = axes.isEmpty
          ? entry.key
          : '${entry.key}__${axes.entries.map((e) => '${e.key}_${e.value}').join('__')}';
      if (expanded.containsKey(id))
        throw FormatException('Duplicate expanded step "$id".');
      names[entry.key]!.add(id);
      expanded[id] = substitute(step, axes);
    }
  }
  for (final entry in expanded.entries.toList()) {
    final step = entry.value as Map<String, Object?>;
    if (step['needs'] != null) {
      final needs = _stringList(step['needs'], 'step ${entry.key} needs');
      step['needs'] = [
        for (final id in needs) ...(names[id] ?? [id]),
      ];
    }
  }
  return expanded;
}

Map<String, int> _positiveIntMap(Object? value, String label) {
  if (value == null) return const {};
  if (value is! Map) throw FormatException('$label must be a mapping.');
  final result = <String, int>{};
  for (final entry in value.entries) {
    final key = entry.key;
    final cost = entry.value;
    if (key is! String ||
        key.isEmpty ||
        key.trim() != key ||
        cost is! int ||
        cost < 1) {
      throw FormatException('$label must map names to positive integers.');
    }
    result[key] = cost;
  }
  return result;
}

List<String> _stringList(Object? value, String label) {
  if (value == null) return const [];
  if (value is! List || value.any((item) => item is! String)) {
    throw FormatException('$label must be a list of strings.');
  }
  return List.unmodifiable(value.cast<String>());
}

Map<String, Object?> _stringMap(Object? value, String label) {
  if (value is! Map) throw FormatException('$label must be a mapping.');
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    if (entry.key is! String) {
      throw FormatException('$label keys must be strings.');
    }
    result[entry.key as String] = _plainValue(entry.value);
  }
  return result;
}

Object? _plainValue(Object? value) {
  if (value is YamlMap || value is Map) {
    return _stringMap(value, 'mapping');
  }
  if (value is YamlList) {
    return [for (final item in value) _plainValue(item)];
  }
  if (value is List) {
    return [for (final item in value) _plainValue(item)];
  }
  return value;
}

FailurePolicy? _failurePolicy(Object? value, String label) {
  if (value == null) return null;
  return switch (value) {
    'stop' => FailurePolicy.stop,
    'continue' => FailurePolicy.continueOnError,
    _ => throw FormatException(
      '$label onFailure must be "stop" or "continue".',
    ),
  };
}
