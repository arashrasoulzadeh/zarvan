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
  });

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

  /// JSON representation for persisted event logs and external consumers.
  Map<String, Object?> toJson() => {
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
    if (cacheKey != null) 'cacheKey': cacheKey,
    if (overallProgress != null) 'overallProgress': overallProgress,
  };

  /// Copies this event with a host-assigned [runId].
  PipelineEvent withRunId(String runId) => PipelineEvent(
    runId: runId,
    kind: kind,
    stepId: stepId,
    timestamp: timestamp,
    message: message,
    progress: this.progress,
    exitCode: exitCode,
    stream: stream,
    artifactPath: artifactPath,
    artifactSize: artifactSize,
    artifactSha256: artifactSha256,
    cacheKey: cacheKey,
    overallProgress: overallProgress,
  );

  /// Copies this event with a pipeline-wide progress value.
  PipelineEvent withOverallProgress(double progress) => PipelineEvent(
    runId: runId,
    kind: kind,
    stepId: stepId,
    timestamp: timestamp,
    message: message,
    progress: this.progress,
    exitCode: exitCode,
    stream: stream,
    artifactPath: artifactPath,
    artifactSize: artifactSize,
    artifactSha256: artifactSha256,
    cacheKey: cacheKey,
    overallProgress: progress,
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
