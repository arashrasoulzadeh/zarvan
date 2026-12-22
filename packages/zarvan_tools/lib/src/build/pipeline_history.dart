import 'dart:convert';
import 'dart:io';

import 'pipeline_event.dart';

/// Terminal status inferred from a persisted event stream.
enum PipelineHistoryStatus {
  /// No terminal event was recorded; this may be active or interrupted.
  incomplete,

  /// A pipelineSucceeded event was recorded.
  succeeded,

  /// A pipelineFailed event was recorded, including cancelled runs.
  failed,
}

/// One persisted run, reconstructed in event-log order.
class PipelineHistoryRun {
  PipelineHistoryRun._(this.runId, Iterable<PipelineEvent> events)
    : events = List.unmodifiable(events);

  /// Run identifier assigned by the executor.
  final String runId;

  /// Recorded events in file order, including logs and progress.
  final List<PipelineEvent> events;

  /// First recorded pipeline start, or null if the log is incomplete.
  DateTime? get startedAt {
    for (final event in events) {
      if (event.kind == PipelineEventKind.pipelineStarted) {
        return event.timestamp;
      }
    }
    return null;
  }

  PipelineEvent? get _terminal {
    for (final event in events.reversed) {
      if (event.kind == PipelineEventKind.pipelineSucceeded ||
          event.kind == PipelineEventKind.pipelineFailed) {
        return event;
      }
    }
    return null;
  }

  /// Last recorded terminal timestamp, if any.
  DateTime? get finishedAt => _terminal?.timestamp;

  /// Total recorded duration in milliseconds when both start and finish exist.
  int? get durationMs {
    final terminalDuration = _terminal?.durationMs;
    if (terminalDuration != null) return terminalDuration;
    final start = startedAt;
    final end = finishedAt;
    if (start == null || end == null) return null;
    final diff = end.difference(start).inMilliseconds;
    return diff < 0 ? 0 : diff;
  }

  /// Latest recorded duration in milliseconds for each step that emitted one.
  Map<String, int> get stepDurations {
    final result = <String, int>{};
    for (final event in events) {
      final id = event.stepId;
      final duration = event.durationMs;
      if (id == null || duration == null) continue;
      if (event.kind == PipelineEventKind.stepSucceeded ||
          event.kind == PipelineEventKind.stepFailed ||
          event.kind == PipelineEventKind.stepCacheHit) {
        result[id] = duration;
      }
    }
    return Map.unmodifiable(result);
  }

  /// Status inferred from recorded terminal events, not live process state.
  PipelineHistoryStatus get status => switch (_terminal?.kind) {
    PipelineEventKind.pipelineSucceeded => PipelineHistoryStatus.succeeded,
    PipelineEventKind.pipelineFailed => PipelineHistoryStatus.failed,
    _ => PipelineHistoryStatus.incomplete,
  };

  /// Latest recorded state for every step that emitted a lifecycle event.
  Map<String, PipelineStepState> get steps {
    final result = <String, PipelineStepState>{};
    for (final event in events) {
      final id = event.stepId;
      if (id == null) continue;
      final state = switch (event.kind) {
        PipelineEventKind.stepStarted => PipelineStepState.running,
        PipelineEventKind.stepSucceeded => PipelineStepState.succeeded,
        PipelineEventKind.stepFailed => PipelineStepState.failed,
        PipelineEventKind.stepBlocked => PipelineStepState.blocked,
        _ => null,
      };
      if (state != null) result[id] = state;
    }
    return Map.unmodifiable(result);
  }

  /// Publication-time artifact metadata, not retained or downloadable files.
  List<PipelineArtifactReference> get artifacts => List.unmodifiable(
    events.map((event) => event.artifactReference)
        .whereType<PipelineArtifactReference>(),
  );

  /// Summary suitable for a history list, without full log messages.
  Map<String, Object?> toJson({bool includeEvents = false}) => {
    'runId': runId,
    'status': status.name,
    'startedAt': startedAt?.toIso8601String(),
    'finishedAt': finishedAt?.toIso8601String(),
    'eventCount': events.length,
    'steps': steps.map((id, state) => MapEntry(id, state.name)),
    'artifacts': artifacts.map((artifact) => artifact.toJson()).toList(),
    if (includeEvents) 'events': events.map((event) => event.toJson()).toList(),
  };
}

/// A read-only snapshot of a persisted pipeline JSONL event log.
/// The reader streams the file line by line but retains parsed events in
/// memory; use it for bounded local logs, not unbounded remote history.
class PipelineHistory {
  PipelineHistory._(Iterable<PipelineHistoryRun> runs, Iterable<int> invalidLines)
    : runs = List.unmodifiable(runs),
      invalidLines = List.unmodifiable(invalidLines);

  /// Runs in reverse order of first appearance in the file.
  final List<PipelineHistoryRun> runs;

  /// One-based line numbers of malformed or uncorrelated events.
  /// Invalid lines are skipped, not repaired or silently treated as success.
  final List<int> invalidLines;

  /// Reads existing JSONL without creating files or running a pipeline.
  /// A missing file represents empty history. Legacy events are accepted.
  /// Run IDs must be unique for each execution; repeated IDs are grouped.
  static Future<PipelineHistory> read(File file) async {
    if (!await file.exists()) return PipelineHistory._([], []);
    final grouped = <String, List<PipelineEvent>>{};
    final invalid = <int>[];
    var lineNumber = 0;
    await for (final line in file.openRead()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())) {
      lineNumber++;
      if (line.trim().isEmpty) continue;
      try {
        final raw = jsonDecode(line);
        if (raw is! Map<String, dynamic>) {
          throw const FormatException('Expected an event object.');
        }
        final event = PipelineEvent.fromJson(raw);
        final id = event.runId;
        if (id == null || id.trim().isEmpty) {
          throw const FormatException('Missing run ID.');
        }
        grouped.putIfAbsent(id, () => []).add(event);
      } on FormatException {
        invalid.add(lineNumber);
      }
    }
    return PipelineHistory._(
      grouped.entries.toList().reversed.map(
        (entry) => PipelineHistoryRun._(entry.key, entry.value),
      ),
      invalid,
    );
  }

  /// Finds a run by its exact identifier, without interpreting it as a path.
  PipelineHistoryRun? find(String runId) {
    for (final run in runs) {
      if (run.runId == runId) return run;
    }
    return null;
  }

  /// Versioned history summary, optionally including one selected run's events.
  Map<String, Object?> toJson({PipelineHistoryRun? selected}) => {
    'version': 1,
    'invalidLines': invalidLines,
    'runs': selected == null
        ? runs.map((run) => run.toJson()).toList()
        : [selected.toJson(includeEvents: true)],
  };
}
