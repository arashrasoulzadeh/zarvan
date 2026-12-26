import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'pipeline_event.dart';
import 'process_tree.dart';
import 'pipeline_runner.dart';

/// Runs a project-defined process command and streams its output as events.
class CommandStepHandler implements PipelineStepHandler {
  /// Creates the built-in `command` handler.
  const CommandStepHandler();

  /// The `uses` identifier for this handler.
  @override
  String get type => 'command';

  /// Runs the configured executable without invoking a shell.
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    context.cancellation.throwIfCancelled();
    final options = context.step.options;
    final executable = options['command'];
    final rawArguments = options['args'] ?? const <Object?>[];
    if (executable is! String || executable.isEmpty) {
      throw const FormatException('command step needs a "command" string.');
    }
    final executableName = p.basename(executable).toLowerCase();
    if (const {
      'flutter',
      'flutter.bat',
      'flutter.exe',
      'flutter.cmd',
    }.contains(executableName)) {
      throw const FormatException(
        'Use the zarvan.flutter step for Flutter commands so builds share pipeline logging.',
      );
    }
    if (rawArguments is! List || rawArguments.any((item) => item is! String)) {
      throw const FormatException(
        'command step "args" must be a list of strings.',
      );
    }
    final cwd = options['cwd'];
    if (cwd != null && cwd is! String) {
      throw const FormatException('command step "cwd" must be a string.');
    }
    final rawEnvironment = options['env'] ?? const <String, Object?>{};
    if (rawEnvironment is! Map<String, Object?> ||
        rawEnvironment.values.any((value) => value is! String)) {
      throw const FormatException(
        'command step "env" must map strings to strings.',
      );
    }
    final secretEnv = options['secretEnv'] ?? const <String, Object?>{};
    if (secretEnv is! Map<String, Object?> ||
        secretEnv.values.any((v) => v is! String)) {
      throw const FormatException(
        'command step secretEnv must map environment names to secret aliases.',
      );
    }
    final environment = <String, String>{
      ...rawEnvironment.cast<String, String>(),
      for (final entry in secretEnv.entries)
        entry.key: context.secret(entry.value as String),
    };

    final process = await Process.start(
      executable,
      rawArguments.cast<String>(),
      workingDirectory: cwd == null
          ? context.projectDirectory
          : _resolvePath(context.projectDirectory, cwd as String),
      environment: environment,
      includeParentEnvironment: true,
      runInShell: false,
    );
    final stdoutDone = _forward(
      process.stdout,
      context,
      PipelineLogStream.stdout,
    );
    final stderrDone = _forward(
      process.stderr,
      context,
      PipelineLogStream.stderr,
    );
    final exit = process.exitCode;
    final completed = await Future.any<int?>([
      exit,
      context.cancellation.whenCancelled.then<int?>((_) => null),
    ]);
    if (completed == null) {
      // Do not release the scheduler's resources until the direct child exits.
      await terminateBuildProcess(process);
    }
    final exitCode = completed ?? await exit;
    await Future.wait([stdoutDone, stderrDone]);
    context.cancellation.throwIfCancelled();
    if (exitCode != 0) {
      throw ProcessException(
        executable,
        rawArguments.cast<String>(),
        'Command step "${context.step.id}" exited with code $exitCode.',
        exitCode,
      );
    }
    return const StepResult();
  }

  Future<void> _forward(
    Stream<List<int>> stream,
    PipelineStepContext context,
    PipelineLogStream source,
  ) async {
    await for (final line
        in stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())) {
      context.emit(
        PipelineEvent(
          kind: PipelineEventKind.stepLog,
          stepId: context.step.id,
          timestamp: DateTime.now().toUtc(),
          message: line,
          stream: source,
        ),
      );
    }
  }

  String _resolvePath(String root, String path) =>
      p.isAbsolute(path) ? path : p.join(root, path);
}
