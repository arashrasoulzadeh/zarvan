import 'dart:math' as math;

import 'pipeline_cache.dart';
import 'pipeline_config.dart';
import 'pipeline_diagnostic.dart';
import 'pipeline_event.dart';
import 'pipeline_history.dart';
import 'pipeline_runner.dart';

/// Read-only reports for build agents and interactive tools.
class PipelineBuildAssistance {
  const PipelineBuildAssistance();

  /// Inspects the graph and probes only keys that require no tool execution.
  /// Downstream cache results depend on outputs not yet available.
  Future<Map<String, Object?>> plan({
    required PipelineRunner runner,
    required PipelineConfig config,
    required FilePipelineCache cache,
    Set<String> targets = const {},
    Map<String, int> durationHints = const {},
  }) async {
    final inspection = runner.inspect(config, targets: targets);
    final steps = <Map<String, Object?>>[];
    final selected = {
      for (final step in inspection.config.steps) step.id: step,
    };
    for (final step in inspection.config.steps) {
      final probe = step.needs.isEmpty
          ? await cache.probe(step, const {})
          : const CacheProbeResult(hit: false, reason: 'dependencies-pending');
      steps.add({
        'id': step.id,
        'uses': step.uses,
        'needs': step.needs,
        'resources': step.resources,
        'resourceCosts': step.resourceCosts,
        'cache': probe.toJson(),
        'expectedAction': probe.hit
            ? 'restore'
            : (probe.reason == 'dependencies-pending' ||
                  probe.reason == 'toolchain-unresolved')
            ? 'evaluate-at-runtime'
            : 'execute',
        if (durationHints[step.id] != null)
          'durationHintMs': durationHints[step.id],
      });
    }
    final memo = <String, int>{};
    int? criticalPath(String id) {
      if (memo.containsKey(id)) return memo[id];
      final duration = durationHints[id];
      if (duration == null || duration < 0) return null;
      var longest = 0;
      for (final dep in selected[id]!.needs) {
        final value = criticalPath(dep);
        if (value == null) return null;
        longest = math.max(longest, value);
      }
      return memo[id] = duration + longest;
    }

    int? estimate = 0;
    for (final id in selected.keys) {
      final path = criticalPath(id);
      if (path == null) {
        estimate = null;
        break;
      }
      estimate = math.max(estimate!, path);
    }
    return {
      'version': 1,
      'steps': steps,
      'batches': inspection.batches,
      'maxParallel': config.maxParallel,
      'resourceLimits': config.resourceLimits,
      'criticalPathEstimateMs': estimate,
      'estimateBasis': 'historical-step-durations',
    };
  }

  /// Compares recorded durations, cache outcomes and artifact digests.
  Map<String, Object?> compare(
    PipelineHistoryRun before,
    PipelineHistoryRun after,
  ) {
    Map<String, Map<String, Object?>> summarize(PipelineHistoryRun run) {
      final result = <String, Map<String, Object?>>{};
      for (final event in run.events) {
        final id = event.stepId;
        if (id == null) continue;
        final row = result.putIfAbsent(
          id,
          () => {'artifacts': <String, String>{}},
        );
        if (event.kind == PipelineEventKind.stepSucceeded ||
            event.kind == PipelineEventKind.stepFailed) {
          row['state'] = event.kind.name;
          if (event.durationMs != null) row['durationMs'] = event.durationMs;
          if (event.cacheStatus != null)
            row['cacheStatus'] = event.cacheStatus!.name;
        }
        if (event.kind == PipelineEventKind.artifactPublished &&
            event.artifactPath != null &&
            event.artifactSha256 != null) {
          (row['artifacts'] as Map<String, String>)[event.artifactPath!] =
              event.artifactSha256!;
        }
      }
      return result;
    }

    final a = summarize(before);
    final b = summarize(after);
    final ids = {...a.keys, ...b.keys}.toList()..sort();
    bool artifactsDiffer(String id) {
      final left = a[id]?['artifacts'] as Map<String, String>? ?? const {};
      final right = b[id]?['artifacts'] as Map<String, String>? ?? const {};
      return left.length != right.length ||
          left.entries.any((entry) => right[entry.key] != entry.value);
    }

    return {
      'version': 1,
      'before': before.runId,
      'after': after.runId,
      if (before.durationMs != null && after.durationMs != null)
        'durationDeltaMs': after.durationMs! - before.durationMs!,
      'steps': [
        for (final id in ids)
          {
            'id': id,
            if (a[id] != null) 'before': a[id],
            if (b[id] != null) 'after': b[id],
            if (a[id]?['durationMs'] is int && b[id]?['durationMs'] is int)
              'durationDeltaMs':
                  (b[id]!['durationMs'] as int) - (a[id]!['durationMs'] as int),
            'artifactsChanged': artifactsDiffer(id),
          },
      ],
    };
  }

  /// Reports recorded failures, including a fallback for older event logs.
  Map<String, Object?> diagnose(PipelineHistoryRun run) => {
    'version': 1,
    'runId': run.runId,
    'status': run.status.name,
    'failures': [
      for (final event in run.events)
        if (event.kind == PipelineEventKind.stepFailed)
          {
            'stepId': event.stepId,
            'diagnostic':
                (event.diagnostic ??
                        const PipelineDiagnostic(
                          code: 'STEP_FAILED',
                          message:
                              'Inspect the historical step log for details.',
                          suggestedActions: ['Inspect the step log.'],
                        ))
                    .toJson(),
          },
    ],
  };
}
