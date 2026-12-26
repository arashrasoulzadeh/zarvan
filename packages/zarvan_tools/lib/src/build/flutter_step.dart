import 'dart:convert';
import 'dart:io';

import 'pipeline_event.dart';
import 'process_tree.dart';
import 'pipeline_runner.dart';

/// Runs supported Flutter build commands as cancellable pipeline steps.
class FlutterStepHandler implements PipelineStepHandler {
  /// Creates a handler using the host's trusted Flutter executable.
  const FlutterStepHandler({this.executable = 'flutter'});

  /// Flutter executable selected by the host.
  final String executable;

  @override
  String get type => 'zarvan.flutter';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final raw = context.step.options['args'];
    if (raw is! List || raw.isEmpty || raw.any((arg) => arg is! String)) {
      throw const FormatException(
        'zarvan.flutter requires a string args list.',
      );
    }
    final args = raw.cast<String>();
    final supported =
        args.first == 'build' ||
        args.first == 'install' ||
        (args.length >= 2 && args[0] == 'pub' && args[1] == 'get');
    if (!supported) {
      throw const FormatException('Use flutter build, pub get or install.');
    }
    if (args.first == 'build' && !args.contains('--no-pub')) {
      throw const FormatException(
        'Use --no-pub for Flutter build steps and declare pub get as a prerequisite.',
      );
    }
    if (args.any(
      (arg) =>
          arg == '--pub' ||
          arg.startsWith('--pub=') ||
          arg.startsWith('--no-pub='),
    )) {
      throw const FormatException(
        'Use an explicit pub get step for dependency resolution.',
      );
    }
    return runFlutterProcess(context, executable, args);
  }
}

/// Streams a Flutter subprocess through the current step's event stream.
/// Arguments are never included in the command-start message.
Future<StepResult> runFlutterProcess(
  PipelineStepContext context,
  String executable,
  List<String> args,
) async {
  context.cancellation.throwIfCancelled();
  context.log('Starting Flutter ${args.isEmpty ? 'command' : args.first}.');
  final process = await Process.start(
    executable,
    args,
    workingDirectory: context.projectDirectory,
    runInShell: Platform.isWindows,
  );
  Future<void> forward(
    Stream<List<int>> stream,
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

  final streams = Future.wait([
    forward(process.stdout, PipelineLogStream.stdout),
    forward(process.stderr, PipelineLogStream.stderr),
  ]);
  final exit = process.exitCode;
  final completed = await Future.any<int?>([
    exit,
    context.cancellation.whenCancelled.then<int?>((_) => null),
  ]);
  if (completed == null) await terminateBuildProcess(process);
  final code = completed ?? await exit;
  await streams;
  context.cancellation.throwIfCancelled();
  if (code != 0) {
    throw ProcessException(
      executable,
      const [],
      'Flutter command failed.',
      code,
    );
  }
  return const StepResult();
}
