import 'dart:async';
import 'dart:io';

/// Result from invoking the engine CLI's project generator.
class CreateProjectResult {
  final int exitCode;
  final String output;

  const CreateProjectResult(this.exitCode, this.output);

  bool get succeeded => exitCode == 0;
}

/// Calls the same `zarvan create` command used by terminal workflows, keeping
/// project templates and dependency setup owned by the CLI.
Future<CreateProjectResult> runCreateProject({
  required String name,
  required String template,
  required String outputDirectory,
  String executable = 'zarvan',
  Duration timeout = const Duration(minutes: 15),
}) async {
  final Process process;
  final args = [
    'create',
    name,
    '--template',
    template,
    '--output-dir',
    outputDirectory,
  ];
  try {
    process = await Process.start(
      executable,
      args,
      workingDirectory: outputDirectory,
    );
  } on Object catch (error) {
    return CreateProjectResult(
      -1,
      'Could not start "$executable": $error. Install or expose the ZARVAN CLI on PATH, then retry.',
    );
  }

  final output = StringBuffer();
  final streams = [
    process.stdout.listen((data) => output.write(String.fromCharCodes(data))),
    process.stderr.listen((data) => output.write(String.fromCharCodes(data))),
  ];
  try {
    final code = await process.exitCode.timeout(timeout);
    await Future.wait([
      for (final stream in streams) stream.asFuture<void>().catchError((_) {}),
    ]);
    return CreateProjectResult(code, output.toString());
  } on TimeoutException {
    process.kill();
    return CreateProjectResult(
      -1,
      '$output\nProject creation timed out after ${timeout.inMinutes} minutes.',
    );
  }
}
