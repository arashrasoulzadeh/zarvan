import 'package:yaml/yaml.dart';

/// Controls what the scheduler does after a step fails.
enum FailurePolicy {
  /// Stops scheduling new work and blocks pending steps.
  stop,

  /// Keeps independent work running and blocks only dependent steps.
  continueOnError,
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

  /// Copies this step with a new dependency list.
  PipelineStepConfig withNeeds(Iterable<String> dependencies) =>
      PipelineStepConfig(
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
  }) : steps = List.unmodifiable(steps),
       resourceLimits = Map.unmodifiable(resourceLimits);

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

  /// Parses a pipeline document using the version 1 YAML schema.
  factory PipelineConfig.fromYaml(String source) {
    final decoded = loadYaml(source);
    final root = _stringMap(decoded, 'pipeline document');
    final version = root['version'] ?? 1;
    if (version != 1) {
      throw FormatException('Unsupported pipeline config version: $version.');
    }
    final pipeline = _stringMap(root['pipeline'], 'pipeline');
    final maxParallel = pipeline['maxParallel'] ?? 4;
    if (maxParallel is! int || maxParallel < 1) {
      throw const FormatException(
        'pipeline.maxParallel must be a positive integer.',
      );
    }
    final rawSteps = pipeline['steps'];
    final stepsMap = _stringMap(rawSteps, 'pipeline.steps');
    final steps = <PipelineStepConfig>[];
    for (final entry in stepsMap.entries) {
      steps.add(
        PipelineStepConfig.fromMap(
          entry.key,
          _stringMap(entry.value, 'pipeline.steps.${entry.key}'),
        ),
      );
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
    );
  }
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
