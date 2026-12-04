import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'studio_tool_paths.dart';

/// Command users can run to make the generator available to Studio.
const zarvanCliInstallCommand =
    'dart pub global activate --source git '
    'https://github.com/arashrasoulzadeh/zarvan.git '
    '--git-path packages/zarvan_cli';

/// Result from invoking the engine CLI's project generator.
class CreateProjectResult {
  final int exitCode;
  final String output;
  final bool cliNotFound;

  const CreateProjectResult(
    this.exitCode,
    this.output, {
    this.cliNotFound = false,
  });

  bool get succeeded => exitCode == 0;
}

/// Calls the same `zarvan create` command used by terminal workflows, keeping
/// project templates and dependency setup owned by the CLI.
Future<CreateProjectResult> runCreateProject({
  required String name,
  required String template,
  required String outputDirectory,
  String executable = 'zarvan',
  Map<String, String>? environment,
  Duration timeout = const Duration(minutes: 15),
}) async {
  final args = [
    'create',
    name,
    '--template',
    template,
    '--output-dir',
    outputDirectory,
  ];

  final candidates = executable == 'zarvan'
      ? _findZarvanCandidates(environment: environment)
      : [_invocationFor(executable)];
  final failures = <String>[];
  for (final candidate in candidates) {
    final Process process;
    try {
      process = await Process.start(
        candidate.executable,
        [...candidate.prefixArguments, ...args],
        workingDirectory: outputDirectory,
        environment: environment,
      );
    } on Object catch (error) {
      failures.add('${candidate.executable}: $error');
      continue;
    }

    final output = StringBuffer();
    final streams = [
      process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(output.write),
      process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(output.write),
    ];
    try {
      final code = await process.exitCode.timeout(timeout);
      await Future.wait([
        for (final stream in streams)
          stream.asFuture<void>().catchError((_) {}),
      ]);
      return CreateProjectResult(code, output.toString());
    } on TimeoutException {
      process.kill();
      try {
        await process.exitCode.timeout(const Duration(seconds: 2));
        await Future.wait([
          for (final stream in streams)
            stream.asFuture<void>().catchError((_) {}),
        ]);
      } on TimeoutException {
        for (final stream in streams) {
          await stream.cancel();
        }
      }
      return CreateProjectResult(
        -1,
        '$output\nProject creation timed out after ${timeout.inMinutes} minutes.',
      );
    }
  }

  final error = failures.isEmpty ? 'No executable was found.' : failures.last;
  if (executable != 'zarvan') {
    return CreateProjectResult(
      -1,
      'Could not start "$executable": $error. '
      'Install or expose the ZARVAN CLI on PATH, then retry.',
    );
  }
  return CreateProjectResult(
    -1,
    'Could not start the ZARVAN CLI ($error). Install the CLI with:\n'
    '$zarvanCliInstallCommand\n\n'
    'Then retry, or set its executable path in Settings > General if it is in a '
    'custom location. Configure the Flutter SDK folder there too if Flutter is '
    'not on PATH.',
    cliNotFound: executable == 'zarvan',
  );
}

List<_CliInvocation> _findZarvanCandidates({Map<String, String>? environment}) {
  final paths = <String>{};
  final configured = _environmentValue('ZARVAN_CLI_PATH', environment);
  if (configured != null && configured.trim().isNotEmpty) {
    paths.add(p.normalize(configured.trim()));
  }

  final names = Platform.isWindows
      ? const ['zarvan.exe', 'zarvan.bat', 'zarvan.cmd']
      : const ['zarvan'];
  final bundled = findBundledZarvanCli();
  if (bundled != null) paths.add(bundled);

  final pathVariable = _environmentValue('PATH', environment) ?? '';
  for (final directory in pathVariable.split(Platform.isWindows ? ';' : ':')) {
    if (directory.isEmpty) continue;
    for (final name in names) {
      paths.add(p.join(directory, name));
    }
  }

  final pubCache = _environmentValue('PUB_CACHE', environment);
  final home =
      _environmentValue('HOME', environment) ??
      _environmentValue('USERPROFILE', environment);
  final pubBins = <String>{
    if (pubCache != null && pubCache.isNotEmpty) p.join(pubCache, 'bin'),
    if (home != null && home.isNotEmpty) p.join(home, '.pub-cache', 'bin'),
    if (Platform.isWindows &&
        _environmentValue('LOCALAPPDATA', environment) != null)
      p.join(
        _environmentValue('LOCALAPPDATA', environment)!,
        'Pub',
        'Cache',
        'bin',
      ),
  };
  for (final directory in pubBins) {
    for (final name in names) {
      paths.add(p.join(directory, name));
    }
  }
  if (Platform.isMacOS) {
    for (final directory in ['/opt/homebrew/bin', '/usr/local/bin']) {
      paths.add(p.join(directory, 'zarvan'));
    }
  }

  return [
    for (final path in paths)
      if (File(path).existsSync()) _invocationFor(path),
    const _CliInvocation('zarvan', []),
  ];
}

String? _environmentValue(String name, [Map<String, String>? environment]) {
  for (final entry
      in environment?.entries ?? const <MapEntry<String, String>>[]) {
    if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
  }
  for (final entry in Platform.environment.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
  }
  return null;
}

_CliInvocation _invocationFor(String path) {
  if (Platform.isWindows &&
      (path.toLowerCase().endsWith('.bat') ||
          path.toLowerCase().endsWith('.cmd'))) {
    return _CliInvocation('cmd.exe', ['/c', path]);
  }
  return _CliInvocation(path, const []);
}

class _CliInvocation {
  final String executable;
  final List<String> prefixArguments;

  const _CliInvocation(this.executable, this.prefixArguments);
}
