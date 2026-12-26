import 'dart:async';
import 'dart:io';

/// A version-independent, machine-readable explanation of a build problem.
class PipelineDiagnostic {
  /// Creates a diagnostic with suggested human or agent actions.
  const PipelineDiagnostic({
    required this.code,
    required this.message,
    this.retryable = false,
    this.suggestedActions = const [],
    this.path,
  });

  /// Stable identifier suitable for programmatic handling.
  final String code;

  /// Human-readable description.
  final String message;

  /// Whether retrying unchanged work may be useful.
  final bool retryable;

  /// Suggested actions, which require the caller's own authorization.
  final List<String> suggestedActions;

  /// Related filesystem path, when available.
  final String? path;

  /// Classifies an execution failure without exposing process arguments.
  factory PipelineDiagnostic.fromError(Object error) {
    if (error is PipelineCacheRequiredException) {
      return const PipelineDiagnostic(
        code: 'RESUME_CACHE_UNAVAILABLE',
        message: 'A previously completed step has no verified cache entry.',
        suggestedActions: [
          'Restore the cache or start a new build after reviewing the step.',
        ],
      );
    }
    if (error is TimeoutException) {
      return const PipelineDiagnostic(
        code: 'STEP_TIMEOUT',
        message: 'The step exceeded its time limit.',
        retryable: true,
        suggestedActions: [
          'Inspect step logs and increase the timeout if appropriate.',
        ],
      );
    }
    if (error is FileSystemException) {
      return PipelineDiagnostic(
        code: 'FILESYSTEM_ERROR',
        message: 'A required file operation failed.',
        path: error.path,
        suggestedActions: const ['Check the path and filesystem permissions.'],
      );
    }
    if (error is ProcessException) {
      final exited =
          error.message.startsWith('Command step ') ||
          error.message == 'Flutter command failed.';
      return PipelineDiagnostic(
        code: exited ? 'COMMAND_FAILED' : 'PROCESS_START_FAILED',
        message: exited
            ? 'The command exited unsuccessfully.'
            : 'The process could not start.',
        suggestedActions: exited
            ? const ['Inspect the step stderr log and fix the reported error.']
            : const ['Check the executable and its availability on PATH.'],
      );
    }
    if (error is FormatException || error is TypeError) {
      return const PipelineDiagnostic(
        code: 'INVALID_STEP_CONFIG',
        message: 'The step configuration or input is invalid.',
        suggestedActions: ['Check the step options and declared inputs.'],
      );
    }
    return const PipelineDiagnostic(
      code: 'STEP_FAILED',
      message: 'The step failed.',
      suggestedActions: ['Inspect the step log for details.'],
    );
  }

  /// Classifies common tool failures from a bounded log tail without returning
  /// log contents, which may contain credentials.
  static PipelineDiagnostic fromOutput(Object error, Iterable<String> lines) {
    final text = lines.join('\n').toLowerCase();
    if (error is ProcessException &&
        (text.contains('authorization failed') ||
            text.contains('insufficient permissions') ||
            text.contains('unauthorized'))) {
      return const PipelineDiagnostic(
        code: 'PACKAGE_AUTH_FAILED',
        message: 'A package repository rejected the credentials.',
        suggestedActions: [
          'Check package repository credentials and access before retrying.',
        ],
      );
    }
    if (error is ProcessException &&
        (text.contains('no space left on device') ||
            text.contains('disk full'))) {
      return const PipelineDiagnostic(
        code: 'DISK_FULL',
        message: 'The build host has insufficient disk space.',
        suggestedActions: ['Free disk space and retry the build.'],
      );
    }
    return PipelineDiagnostic.fromError(error);
  }

  /// Reads a diagnostic from an event.
  factory PipelineDiagnostic.fromJson(Map<String, Object?> json) {
    final code = json['code'];
    final message = json['message'];
    final actions = json['suggestedActions'] ?? const [];
    final retryable = json['retryable'] ?? false;
    final path = json['path'];
    if (code is! String ||
        message is! String ||
        actions is! List ||
        actions.any((action) => action is! String) ||
        retryable is! bool ||
        (path != null && path is! String)) {
      throw const FormatException('Invalid pipeline diagnostic.');
    }
    return PipelineDiagnostic(
      code: code,
      message: message,
      retryable: retryable,
      suggestedActions: actions.cast<String>(),
      path: path as String?,
    );
  }

  /// JSON representation for CLI and agent consumers.
  Map<String, Object?> toJson() => {
    'code': code,
    'message': message,
    'retryable': retryable,
    'suggestedActions': suggestedActions,
    if (path != null) 'path': path,
  };
}

/// A resume was prevented because a required cached result was unavailable.
class PipelineCacheRequiredException implements Exception {
  /// Creates an error for the specified step.
  const PipelineCacheRequiredException(this.stepId);

  /// Step that could not be restored.
  final String stepId;

  @override
  String toString() =>
      'Verified cache entry required to resume step "$stepId".';
}
