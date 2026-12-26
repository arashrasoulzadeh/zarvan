import 'dart:convert';
import 'dart:io';

import '../build/pipeline_event.dart';

/// Renders build events for terminals and line-oriented consumers.
///
/// Plain output is one key/value record per event. JSON output is handled by
/// the caller so the wire format remains independent of presentation.
class BuildConsole {
  BuildConsole({
    this.mode = 'auto',
    this.noColor = false,
    this.ascii = false,
    Stdout? output,
    Stdout? errors,
    Map<String, String>? environment,
  }) : output = output ?? stdout,
       errors = errors ?? stderr,
       environment = environment ?? Platform.environment;

  final String mode;
  final bool noColor;
  final bool ascii;
  final Stdout output;
  final Stdout errors;
  final Map<String, String> environment;
  final _active = <String, String>{};
  final _tails = <String, List<String>>{};
  final _details = <String, PipelineEvent>{};
  bool _statusVisible = false;
  double _progress = 0;
  int? _durationMs;
  int? _etaMs;

  /// Cursor control is only used on an interactive, capable output stream.
  bool get interactive =>
      mode != 'plain' &&
      output.hasTerminal &&
      environment['TERM'] != 'dumb' &&
      (mode == 'pretty' || environment['CI'] == null);

  bool get _useColor =>
      interactive && !noColor && !environment.containsKey('NO_COLOR');

  bool get _useAscii => ascii || environment['TERM'] == 'dumb';

  String _paint(String code, String value, {Stdout? sink}) =>
      _useColor && (sink ?? output).hasTerminal
      ? '\x1B[${code}m$value\x1B[0m'
      : value;

  // Strip terminal control sequences from subprocess output in human modes.
  // JSON events and the persisted log retain the original message.
  static String _clean(String value) => value
      .replaceAll(RegExp(r'\x1B\][^\x07]*(?:\x07|\x1B\\)'), '')
      .replaceAll(RegExp(r'\x1B\[[0-?]*[ -/]*[@-~]'), '')
      .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ');

  void _clear() {
    if (!_statusVisible) return;
    output.write('\r\x1B[2K');
    _statusVisible = false;
  }

  void _status() {
    if (!interactive || _active.isEmpty) return;
    _clear();
    final percent = (_progress * 100).round();
    final width = 12;
    final filled = (percent * width / 100).round().clamp(0, width);
    final bar = _useAscii
        ? '${'#' * filled}${'-' * (width - filled)}'
        : '${'━' * filled}${'·' * (width - filled)}';
    final step = _active.keys.last;
    final detail = _active[step]!;
    final extra = _active.length > 1 ? ' (+${_active.length - 1} running)' : '';
    final eta = _etaMs == null ? '' : '  ~${formatDuration(_etaMs!)} left';
    var line =
        '[$bar] ${percent.toString().padLeft(3)}%  $step  $detail$extra$eta';
    int columns = 80;
    try {
      columns = output.terminalColumns;
    } on Object {
      // Some IDEs and test terminals do not report a width.
    }
    if (columns > 1 && line.length >= columns) {
      line = line.substring(0, columns - 1);
    }
    output.write('\r\x1B[2K${_paint('36', line)}');
    _statusVisible = true;
  }

  /// Writes one event without mixing status control sequences into pipes.
  void write(PipelineEvent event) {
    final id = event.stepId;
    final message = _clean(event.message ?? '');
    _progress = (event.overallProgress ?? _progress).clamp(0.0, 1.0);
    if (event.estimatedRemainingMs != null) _etaMs = event.estimatedRemainingMs;
    if (event.kind == PipelineEventKind.pipelineSucceeded ||
        event.kind == PipelineEventKind.pipelineFailed) {
      _durationMs = event.durationMs;
    }
    if (id != null) {
      if (event.kind == PipelineEventKind.stepSucceeded ||
          event.kind == PipelineEventKind.stepFailed ||
          event.kind == PipelineEventKind.stepBlocked ||
          event.kind == PipelineEventKind.stepCacheHit) {
        _details[id] = event;
      }
      if (event.kind == PipelineEventKind.stepStarted) _active[id] = 'running';
      if (event.kind == PipelineEventKind.stepProgress) {
        _active[id] = message.isEmpty ? 'running' : message;
      }
      if (event.kind == PipelineEventKind.stepSucceeded ||
          event.kind == PipelineEventKind.stepFailed ||
          event.kind == PipelineEventKind.stepBlocked ||
          event.kind == PipelineEventKind.stepCacheHit) {
        _active.remove(id);
      }
      if (event.kind == PipelineEventKind.stepLog &&
          event.stream == PipelineLogStream.stderr) {
        final tail = _tails.putIfAbsent(id, () => []);
        tail.add(message);
        if (tail.length > 10) tail.removeAt(0);
      }
    }
    if (!interactive) {
      final fields = <String, Object?>{
        'event': event.kind.name,
        if (event.runId != null) 'run': event.runId,
        if (event.sequence != null) 'seq': event.sequence,
        'time': event.timestamp.toUtc().toIso8601String(),
        if (id != null) 'step': id,
        'progress': '${(_progress * 100).round()}%',
        if (event.stream != null) 'stream': event.stream!.name,
        if (event.durationMs != null) 'durationMs': event.durationMs,
        if (event.exitCode != null) 'exitCode': event.exitCode,
        if (event.cacheStatus != null) 'cache': event.cacheStatus!.name,
        if (event.artifactPath != null) 'artifact': event.artifactPath,
        if (event.artifactSize != null) 'bytes': event.artifactSize,
        if (event.diagnostic != null) 'code': event.diagnostic!.code,
        if (event.diagnostic != null &&
            event.diagnostic!.suggestedActions.isNotEmpty)
          'actions': event.diagnostic!.suggestedActions,
        if (event.estimatedRemainingMs != null)
          'etaMs': event.estimatedRemainingMs,
        if (message.isNotEmpty) 'message': message,
      };
      final sink =
          event.kind == PipelineEventKind.pipelineFailed ||
              event.kind == PipelineEventKind.stepFailed ||
              event.kind == PipelineEventKind.stepBlocked ||
              event.stream == PipelineLogStream.stderr
          ? errors
          : output;
      sink.writeln(
        fields.entries.map((e) => '${e.key}=${jsonEncode(e.value)}').join(' '),
      );
      return;
    }

    _clear();
    final label = id == null ? '' : '${_clean(id)}  ';
    switch (event.kind) {
      case PipelineEventKind.pipelineStarted:
        output.writeln(_paint('1;36', 'ZARVAN build  ${event.runId ?? ''}'));
      case PipelineEventKind.pipelineSucceeded:
      case PipelineEventKind.pipelineFailed:
      case PipelineEventKind.stepProgress:
        break;
      case PipelineEventKind.stepStarted:
        output.writeln(_paint('36', '${_useAscii ? '>' : '›'} $label started'));
      case PipelineEventKind.stepLog:
        final sink = event.stream == PipelineLogStream.stderr ? errors : output;
        sink.writeln('  ${_useAscii ? '|' : '│'} $label$message');
      case PipelineEventKind.stepSucceeded:
        final time = event.durationMs == null
            ? ''
            : '  ${formatDuration(event.durationMs!)}';
        output.writeln(
          _paint('32', '${_useAscii ? '+' : '✓'} ${label}done$time'),
        );
      case PipelineEventKind.stepCacheHit:
        output.writeln(
          _paint('32', '${_useAscii ? '+' : '✓'} ${label}cache hit'),
        );
      case PipelineEventKind.artifactPublished:
        output.writeln(
          '  ${_useAscii ? '->' : '↳'} ${label}${event.artifactPath}  ${formatBytes(event.artifactSize ?? 0)}',
        );
      case PipelineEventKind.stepFailed:
        errors.writeln(
          _paint(
            '31',
            '${_useAscii ? '!' : '✗'} ${label}failed: $message',
            sink: errors,
          ),
        );
        if (event.diagnostic != null) {
          errors.writeln(
            '  ${event.diagnostic!.code}: ${event.diagnostic!.message}',
          );
          for (final action in event.diagnostic!.suggestedActions) {
            errors.writeln('  Try: $action');
          }
        }
      case PipelineEventKind.stepBlocked:
        errors.writeln(
          _paint('33', '! ${label}blocked: $message', sink: errors),
        );
    }
    _status();
  }

  /// Completes the display and prints a final result on stdout.
  void finish(PipelineResult result) {
    _clear();
    final succeeded = result.steps.values
        .where((s) => s.state == PipelineStepState.succeeded)
        .length;
    final failed = result.steps.values
        .where((s) => s.state == PipelineStepState.failed)
        .length;
    final blocked = result.steps.values
        .where((s) => s.state == PipelineStepState.blocked)
        .length;
    final status = result.cancelled
        ? 'cancelled'
        : result.succeeded
        ? 'succeeded'
        : 'failed';
    if (!interactive) {
      output.writeln(
        'event=summary run=${jsonEncode(result.runId)} status=$status succeeded=$succeeded failed=$failed blocked=$blocked${_durationMs == null ? '' : ' durationMs=$_durationMs'}',
      );
      return;
    }
    output.writeln();
    output.writeln(_paint(result.succeeded ? '32' : '31', 'Build $status'));
    output.writeln('  Run       ${result.runId}');
    if (_durationMs != null)
      output.writeln('  Duration  ${formatDuration(_durationMs!)}');
    output.writeln(
      '  Steps     $succeeded succeeded, $failed failed, $blocked blocked',
    );
    for (final entry in result.steps.entries) {
      final detail = _details[entry.key];
      final time = detail?.durationMs == null
          ? '-'
          : formatDuration(detail!.durationMs!);
      final cache = detail?.cacheStatus == null
          ? ''
          : '  ${detail!.cacheStatus!.name}';
      output.writeln(
        '    ${entry.key}  ${entry.value.state.name}  $time$cache',
      );
    }
    if (failed > 0) {
      for (final entry in result.steps.entries) {
        final tail = _tails[entry.key];
        if (entry.value.state != PipelineStepState.failed || tail == null)
          continue;
        errors.writeln(
          _paint('31', '  ${entry.key} stderr tail', sink: errors),
        );
        for (final line in tail) {
          errors.writeln('    $line');
        }
      }
    }
  }

  /// Clears the transient line before an error or early return.
  void close() => _clear();

  /// Reports a failure that occurred before a pipeline could start.
  void error(
    String message, {
    String code = 'BUILD_ERROR',
    String? hint,
    int exitCode = 1,
  }) {
    _clear();
    if (interactive) {
      errors.writeln(
        _paint('31', 'Error [$code]  ${_clean(message)}', sink: errors),
      );
      if (hint != null) errors.writeln('  Try: ${_clean(hint)}');
    } else {
      final fields = <String, Object?>{
        'event': 'error',
        'code': code,
        'message': _clean(message),
        if (hint != null) 'hint': _clean(hint),
        'exitCode': exitCode,
      };
      errors.writeln(
        fields.entries.map((e) => '${e.key}=${jsonEncode(e.value)}').join(' '),
      );
    }
  }

  static String formatDuration(int ms) {
    if (ms < 1000) return '${ms}ms';
    if (ms < 60000) return '${(ms / 1000).toStringAsFixed(1)}s';
    return '${ms ~/ 60000}m${((ms % 60000) / 1000).toStringAsFixed(0)}s';
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
