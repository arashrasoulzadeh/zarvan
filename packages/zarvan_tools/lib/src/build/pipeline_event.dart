import 'pipeline_diagnostic.dart';

/// Scheduler state for one configured step.
enum PipelineStepState {
  /// Not started yet.
  pending,

  /// Handler is currently running.
  running,

  /// Handler completed successfully.
  succeeded,

  /// Handler failed.
  failed,

  /// Scheduler did not start the step because of a dependency or stop policy.
  blocked,
}

/// A lifecycle or output event emitted while a pipeline runs.
enum PipelineEventKind {
  /// Pipeline execution began.
  pipelineStarted,

  /// Pipeline execution finished successfully.
  pipelineSucceeded,

  /// Pipeline execution finished with a failed or blocked step.
  pipelineFailed,

  /// Handler began running.
  stepStarted,

  /// Handler reported fractional progress.
  stepProgress,

  /// Handler emitted a log line.
  stepLog,

  /// Handler completed successfully.
  stepSucceeded,

  /// A step was restored from the configured cache.
  stepCacheHit,

  /// A declared output is available as a build artifact.
  artifactPublished,

  /// Handler failed.
  stepFailed,

  /// Scheduler prevented the step from starting.
  stepBlocked,
}

/// Origin stream for a command step's log line.
enum PipelineLogStream {
  /// Process standard output.
  stdout,

  /// Process standard error.
  stderr,
}

/// Type of a declared build artifact.
enum PipelineArtifactKind {
  /// One regular file.
  file,

  /// A directory tree described by its file digests.
  directory,
}

/// Outcome of cache evaluation for a single step execution.
enum PipelineCacheStatus {
  /// Restored from cache without running the handler.
  hit,

  /// No valid cache entry matched the computed key.
  miss,

  /// Cache lookup was skipped because of `--rerun-step` or downstream invalidation.
  bypass,

  /// Step does not declare both `inputs` and `outputs`, or could not be keyed.
  uncached,

  /// Cache was disabled for this run (`--no-cache`).
  disabled,
}

/// Metadata identifying an artifact published by a particular run and step.
/// This is not a download URL or permission to access the host filesystem.
/// A consumer must resolve the reference through a trusted artifact service.
class PipelineArtifactReference {
  /// Creates a reference to a published artifact.
  const PipelineArtifactReference({
    required this.runId,
    required this.stepId,
    required this.path,
    required this.size,
    required this.sha256,
    this.kind,
  });

  /// ID of the publishing pipeline run.
  final String runId;

  /// ID of the publishing step.
  final String stepId;

  /// Declared project-relative output path.
  final String path;

  /// File size or total size of files in the tree.
  final int size;

  /// SHA-256 digest of the file or directory digest manifest.
  final String sha256;

  /// Artifact type; absent in historical events.
  final PipelineArtifactKind? kind;

  /// Machine-readable metadata for an external consumer.
  Map<String, Object?> toJson() => {
    'runId': runId,
    'stepId': stepId,
    'path': path,
    'size': size,
    'sha256': sha256,
    if (kind != null) 'kind': kind!.name,
  };
}

/// Structured event suitable for a CLI renderer or remote build panel.
class PipelineEvent {
  /// Creates an event with a UTC timestamp.
  const PipelineEvent({
    required this.kind,
    this.runId,
    this.stepId,
    required this.timestamp,
    this.message,
    this.progress,
    this.exitCode,
    this.stream,
    this.artifactPath,
    this.artifactSize,
    this.artifactSha256,
    this.cacheKey,
    this.overallProgress,
    this.sequence,
    this.artifactKind,
    this.durationMs,
    this.cacheStatus,
    this.cacheReason,
    this.diagnostic,
    this.estimatedRemainingMs,
  });

  /// Current wire protocol version; unversioned historical events are accepted.
  static const int protocolVersion = 1;

  /// ID assigned by the host for correlating events from one run.
  final String? runId;

  /// Event category.
  final PipelineEventKind kind;

  /// ID of the pipeline step that emitted this event, or null for run events.
  final String? stepId;

  /// Event timestamp in UTC.
  final DateTime timestamp;

  /// Human-readable detail, when the event carries a message.
  final String? message;

  /// Fraction from zero to one for progress events.
  final double? progress;

  /// Process exit code for command failures.
  final int? exitCode;

  /// stdout or stderr for command log events.
  final PipelineLogStream? stream;

  /// Project-relative output path for artifact events.
  final String? artifactPath;

  /// Size in bytes for file artifacts.
  final int? artifactSize;

  /// SHA-256 digest for an artifact file or directory tree.
  final String? artifactSha256;

  /// Content key associated with cache events.
  final String? cacheKey;

  /// Fraction of all pipeline steps completed, including partial active steps.
  final double? overallProgress;

  /// One-based sequence within a run; absent on legacy or uncorrelated events.
  final int? sequence;

  /// File or directory type, when known for an artifact event.
  final PipelineArtifactKind? artifactKind;

  /// Elapsed duration in milliseconds for terminal step or pipeline events.
  final int? durationMs;

  /// Structured cache evaluation outcome for step events.
  final PipelineCacheStatus? cacheStatus;

  /// Short machine-readable reason explaining [cacheStatus].
  final String? cacheReason;

  /// Structured failure information, when available.
  final PipelineDiagnostic? diagnostic;

  /// Historical duration estimate for the remaining pipeline, when known.
  final int? estimatedRemainingMs;

  /// Correlated artifact metadata, if the event supplies all required fields.
  PipelineArtifactReference? get artifactReference {
    if (kind != PipelineEventKind.artifactPublished ||
        runId == null ||
        stepId == null ||
        artifactPath == null ||
        artifactSize == null ||
        artifactSha256 == null) {
      return null;
    }
    return PipelineArtifactReference(
      runId: runId!,
      stepId: stepId!,
      path: artifactPath!,
      size: artifactSize!,
      sha256: artifactSha256!,
      kind: artifactKind,
    );
  }

  /// Reads a version-1 event or a historical unversioned event.
  /// Unknown additional fields are ignored; unsupported versions and malformed
  /// known fields are rejected with [FormatException].
  factory PipelineEvent.fromJson(Map<String, Object?> json) {
    final version = json['version'] ?? 1;
    if (version is! int || version != protocolVersion) {
      throw FormatException('Unsupported pipeline event version: $version.');
    }
    T? optional<T>(String field) {
      final value = json[field];
      if (value == null) return null;
      if (value is! T) throw FormatException('Invalid event field "$field".');
      return value as T;
    }

    E? enumValue<E extends Enum>(String field, List<E> values) {
      final name = optional<String>(field);
      if (name == null) return null;
      for (final value in values) {
        if (value.name == name) return value;
      }
      throw FormatException('Unknown event field "$field": $name.');
    }

    double? fraction(String field) {
      final value = optional<num>(field)?.toDouble();
      if (value != null && (!value.isFinite || value < 0 || value > 1)) {
        throw FormatException('Invalid event fraction "$field".');
      }
      return value;
    }

    final kind = enumValue('kind', PipelineEventKind.values);
    final rawTimestamp = optional<String>('timestamp');
    final timestamp = rawTimestamp == null
        ? null
        : DateTime.tryParse(rawTimestamp);
    final sequence = optional<int>('sequence');
    final size = optional<int>('artifactSize');
    final durationMs = optional<int>('durationMs');
    final estimatedRemainingMs = optional<int>('estimatedRemainingMs');
    final diagnostic = optional<Map<String, Object?>>('diagnostic');
    if (kind == null ||
        timestamp == null ||
        (sequence != null && sequence < 1) ||
        (size != null && size < 0) ||
        (durationMs != null && durationMs < 0) ||
        (estimatedRemainingMs != null && estimatedRemainingMs < 0)) {
      throw const FormatException('Invalid pipeline event metadata.');
    }
    return PipelineEvent(
      kind: kind,
      timestamp: timestamp.toUtc(),
      runId: optional<String>('runId'),
      stepId: optional<String>('stepId'),
      message: optional<String>('message'),
      progress: fraction('progress'),
      exitCode: optional<int>('exitCode'),
      stream: enumValue('stream', PipelineLogStream.values),
      artifactPath: optional<String>('artifactPath'),
      artifactSize: size,
      artifactSha256: optional<String>('artifactSha256'),
      artifactKind: enumValue('artifactKind', PipelineArtifactKind.values),
      cacheKey: optional<String>('cacheKey'),
      overallProgress: fraction('overallProgress'),
      sequence: sequence,
      durationMs: durationMs,
      cacheStatus: enumValue('cacheStatus', PipelineCacheStatus.values),
      cacheReason: optional<String>('cacheReason'),
      diagnostic: diagnostic == null
          ? null
          : PipelineDiagnostic.fromJson(diagnostic),
      estimatedRemainingMs: estimatedRemainingMs,
    );
  }

  /// JSON representation for persisted event logs and external consumers.
  Map<String, Object?> toJson() => {
    'version': protocolVersion,
    if (sequence != null) 'sequence': sequence,
    'runId': runId,
    'kind': kind.name,
    'stepId': stepId,
    'timestamp': timestamp.toIso8601String(),
    if (message != null) 'message': message,
    if (progress != null) 'progress': progress,
    if (exitCode != null) 'exitCode': exitCode,
    if (stream != null) 'stream': stream!.name,
    if (artifactPath != null) 'artifactPath': artifactPath,
    if (artifactSize != null) 'artifactSize': artifactSize,
    if (artifactSha256 != null) 'artifactSha256': artifactSha256,
    if (artifactKind != null) 'artifactKind': artifactKind!.name,
    if (cacheKey != null) 'cacheKey': cacheKey,
    if (overallProgress != null) 'overallProgress': overallProgress,
    if (durationMs != null) 'durationMs': durationMs,
    if (cacheStatus != null) 'cacheStatus': cacheStatus!.name,
    if (cacheReason != null) 'cacheReason': cacheReason,
    if (diagnostic != null) 'diagnostic': diagnostic!.toJson(),
    if (estimatedRemainingMs != null)
      'estimatedRemainingMs': estimatedRemainingMs,
  };

  /// Copies this event with a host-assigned run ID.
  PipelineEvent withRunId(String runId) => _copy(runId: runId);

  /// Copies this event with a pipeline-wide progress value.
  PipelineEvent withOverallProgress(
    double progress, {
    int? estimatedRemainingMs,
  }) => _copy(
    overallProgress: progress,
    estimatedRemainingMs: estimatedRemainingMs,
  );

  /// Copies this event with a one-based sequence within the run.
  PipelineEvent withSequence(int sequence) => _copy(sequence: sequence);

  /// Copies an event with a sanitized message and diagnostic.
  PipelineEvent sanitized(String? message, PipelineDiagnostic? diagnostic) =>
      _copy(message: message, diagnostic: diagnostic, replaceContent: true);

  PipelineEvent _copy({
    String? runId,
    double? overallProgress,
    int? sequence,
    int? estimatedRemainingMs,
    String? message,
    PipelineDiagnostic? diagnostic,
    bool replaceContent = false,
  }) => PipelineEvent(
    runId: runId ?? this.runId,
    kind: kind,
    stepId: stepId,
    timestamp: timestamp,
    message: replaceContent ? message : this.message,
    progress: progress,
    exitCode: exitCode,
    stream: stream,
    artifactPath: artifactPath,
    artifactSize: artifactSize,
    artifactSha256: artifactSha256,
    artifactKind: artifactKind,
    cacheKey: cacheKey,
    overallProgress: overallProgress ?? this.overallProgress,
    sequence: sequence ?? this.sequence,
    durationMs: durationMs,
    cacheStatus: cacheStatus,
    cacheReason: cacheReason,
    diagnostic: replaceContent ? diagnostic : this.diagnostic,
    estimatedRemainingMs: estimatedRemainingMs ?? this.estimatedRemainingMs,
  );
}

/// Values a step makes available to its direct dependents.
class StepResult {
  /// Creates a result with optional named outputs.
  const StepResult({this.outputs = const {}});

  /// Values published by the step for downstream handlers.
  final Map<String, Object?> outputs;
}

/// Final status and outputs for one step.
class PipelineStepResult {
  /// Creates one step's summary.
  const PipelineStepResult({
    required this.stepId,
    required this.state,
    this.outputs = const {},
    this.error,
    this.exitCode,
  });

  /// Stable step ID from the pipeline configuration.
  final String stepId;

  /// State reached by the scheduler.
  final PipelineStepState state;

  /// Values published by a successful step.
  final Map<String, Object?> outputs;

  /// Error captured from a failed handler.
  final Object? error;

  /// Process exit code, when failure came from a command step.
  final int? exitCode;
}

/// Complete result of one pipeline execution.
class PipelineResult {
  /// Creates a result indexed by step ID.
  const PipelineResult({
    required this.steps,
    required this.runId,
    this.cancelled = false,
  });

  /// Host-assigned ID for this execution.
  final String runId;

  /// Final result for every configured step.
  final Map<String, PipelineStepResult> steps;

  /// Whether the caller requested cancellation before the run finished.
  final bool cancelled;

  /// Whether every configured step completed successfully without cancellation.
  bool get succeeded =>
      !cancelled &&
      steps.values.every((step) => step.state == PipelineStepState.succeeded);
}
