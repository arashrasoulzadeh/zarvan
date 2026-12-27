import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../prefs/strings.dart';
import 'studio_tool_paths.dart';
import 'process_tree.dart';

/// Command users can run to make the generator available to Studio.
const zarvanCliInstallCommand =
    'dart pub global activate --source git '
    'https://github.com/arashrasoulzadeh/zarvan.git '
    '--git-path packages/zarvan_tools';

/// Result from invoking the engine CLI's project generator.
class CreateProjectResult {
  final int exitCode;
  final String output;
  final bool cliNotFound;
  final bool flutterNotFound;
  final bool cancelled;

  const CreateProjectResult(
    this.exitCode,
    this.output, {
    this.cliNotFound = false,
    this.flutterNotFound = false,
    this.cancelled = false,
  });

  bool get succeeded => exitCode == 0;
}

/// Source where the ZARVAN CLI was discovered during preflight checks.
enum ZarvanCliSource { bundled, configured, detected, missing }

/// Snapshot of the CLI and Flutter SDK availability before running
/// `zarvan create`, used by the guided project-creation wizard.
class CreateProjectPreflight {
  final ZarvanCliSource cliSource;
  final String? cliPath;
  final String? flutterSdk;

  const CreateProjectPreflight({
    required this.cliSource,
    this.cliPath,
    this.flutterSdk,
  });

  bool get hasCli => cliSource != ZarvanCliSource.missing;
  bool get hasFlutter => flutterSdk != null && flutterSdk!.isNotEmpty;
  bool get ready => hasCli && hasFlutter;
}

/// Inspects configured, bundled, and environment-discovered ZARVAN CLI and
/// Flutter SDK locations without spawning any subprocesses.
CreateProjectPreflight inspectCreateProjectTools({
  required StudioToolPaths toolPaths,
  String? configuredCliPath,
  Map<String, String>? environment,
}) {
  final env = environment ?? toolPaths.processEnvironment;
  final trimmedConfigured = configuredCliPath?.trim();
  late final ZarvanCliSource source;
  String? resolvedCli;
  if (trimmedConfigured != null && trimmedConfigured.isNotEmpty) {
    final normalized =
        !p.isAbsolute(trimmedConfigured) &&
            !trimmedConfigured.contains(p.separator)
        ? trimmedConfigured
        : p.normalize(p.absolute(trimmedConfigured));
    if (File(normalized).existsSync()) {
      source = ZarvanCliSource.configured;
      resolvedCli = normalized;
    } else {
      source = ZarvanCliSource.missing;
    }
  } else {
    final bundled = findBundledZarvanCli();
    if (bundled != null) {
      source = ZarvanCliSource.bundled;
      resolvedCli = bundled;
    } else {
      final candidates = _findZarvanCandidates(environment: env);
      final concrete = candidates
          .where((c) => c.executable != 'zarvan')
          .firstOrNull;
      if (concrete != null) {
        source = ZarvanCliSource.detected;
        resolvedCli = concrete.executable;
      } else {
        source = ZarvanCliSource.missing;
      }
    }
  }
  return CreateProjectPreflight(
    cliSource: source,
    cliPath: resolvedCli,
    flutterSdk: toolPaths.flutterSdk,
  );
}

/// A cooperative stop signal for project-generation processes.
class CreateProjectCancellation {
  final Completer<void> _cancelled = Completer<void>();

  bool get isCancelled => _cancelled.isCompleted;

  Future<void> get whenCancelled => _cancelled.future;

  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }
}

/// Calls the same `zarvan create` command used by terminal workflows, keeping
/// project templates and dependency setup owned by the CLI. Decoded output is
/// retained in the result and can also be streamed through [onOutput].
Future<CreateProjectResult> runCreateProject({
  required String name,
  required String template,
  required String outputDirectory,
  String organization = 'com.example',
  String executable = 'zarvan',
  CreateProjectCancellation? cancellation,
  Map<String, String>? environment,
  void Function(String chunk)? onOutput,
  Duration timeout = const Duration(minutes: 15),
}) async {
  final args = [
    'create',
    name,
    '--template',
    template,
    '--output-dir',
    outputDirectory,
    '--org',
    organization,
  ];

  final candidates = executable == 'zarvan'
      ? _findZarvanCandidates(environment: environment)
      : [_invocationFor(executable)];
  final failures = <String>[];
  for (final candidate in candidates) {
    if (cancellation?.isCancelled ?? false) {
      return CreateProjectResult(-1, '', cancelled: true);
    }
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
    void appendOutput(String chunk) {
      output.write(chunk);
      onOutput?.call(chunk);
    }

    final streams = [
      process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(appendOutput),
      process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(appendOutput),
    ];
    Future<void> drainStreams() async {
      try {
        await Future.wait([
          for (final stream in streams)
            stream.asFuture<void>().catchError((_) {}),
        ]).timeout(const Duration(seconds: 2));
      } on TimeoutException {
        for (final stream in streams) {
          await stream.cancel();
        }
      }
    }

    try {
      final exitCode = process.exitCode;
      final code = cancellation == null
          ? await exitCode.timeout(timeout)
          : await Future.any<int?>([
              exitCode.timeout(timeout).then<int?>((code) => code),
              cancellation.whenCancelled.then<int?>((_) => null),
            ]);
      if (code == null) {
        await terminateStudioProcess(process);
        try {
          await exitCode.timeout(const Duration(seconds: 5));
          await drainStreams();
        } on TimeoutException {
          for (final stream in streams) {
            await stream.cancel();
          }
        }
        return CreateProjectResult(-1, output.toString(), cancelled: true);
      }
      await drainStreams();
      final text = output.toString();
      final missingFlutter =
          code != 0 &&
          RegExp(
            r"(flutter:\s*(command\s+)?not\s+found|'flutter'\s+is\s+not\s+recognized|ProcessException:.*flutter|No\s+such\s+file\s+or\s+directory.*flutter)",
            caseSensitive: false,
          ).hasMatch(text);
      return CreateProjectResult(code, text, flutterNotFound: missingFlutter);
    } on TimeoutException {
      await terminateStudioProcess(process);
      try {
        await process.exitCode.timeout(const Duration(seconds: 2));
        await drainStreams();
      } on TimeoutException {
        for (final stream in streams) {
          await stream.cancel();
        }
      }
      return CreateProjectResult(
        -1,
        '$output\n${StudioStrings.t('project.creationTimedOut', {'minutes': timeout.inMinutes})}',
      );
    }
  }

  final error = failures.isEmpty
      ? StudioStrings.t('project.executableNotFound')
      : failures.last;
  if (executable != 'zarvan') {
    return CreateProjectResult(
      -1,
      StudioStrings.t('project.couldNotStartExecutable', {
        'executable': executable,
        'error': error,
      }),
    );
  }
  return CreateProjectResult(
    -1,
    StudioStrings.t('project.couldNotStartZarvanCli', {
      'error': error,
      'command': zarvanCliInstallCommand,
    }),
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
