import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../prefs/strings.dart';
import 'process_tree.dart';

/// What `flutter pub get` printed and how it ended.
class PubGetResult {
  const PubGetResult(this.exitCode, this.output);

  /// 0 on success; -1 if the command could not even be started.
  final int exitCode;

  /// Standard output and standard error, in order of arrival.
  final String output;

  bool get succeeded => exitCode == 0;
}

/// Starts a process. Injected so tests need no Flutter SDK (same shape as `ProcessStarter` in play-test).
typedef PubProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments, {
  required String workingDirectory,
});

/// Runs `flutter pub get` in [projectRoot] and collects its output; never throws. The Flutter command may need to
/// be an absolute path when the studio was started from Finder, which does not inherit the shell's PATH.
Future<PubGetResult> runPubGet(
  String projectRoot, {
  String flutter = 'flutter',
  PubProcessStarter? start,
  Duration timeout = const Duration(minutes: 5),
}) async {
  final starter =
      start ??
      (exe, args, {required workingDirectory}) =>
          Process.start(exe, args, workingDirectory: workingDirectory);
  final windowsCommand =
      Platform.isWindows &&
      !flutter.toLowerCase().endsWith('.exe') &&
      !flutter.toLowerCase().endsWith('.com');
  final executable = windowsCommand ? 'cmd.exe' : flutter;
  final arguments = windowsCommand
      ? ['/d', '/c', flutter, 'pub', 'get']
      : ['pub', 'get'];
  final Process process;
  try {
    process = await starter(
      executable,
      arguments,
      workingDirectory: projectRoot,
    );
  } on Object catch (e) {
    return PubGetResult(
      -1,
      StudioStrings.t('project.couldNotRunPubGet', {
        'flutter': flutter,
        'error': e,
      }),
    );
  }
  final out = StringBuffer();
  final subs = [
    process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(out.write),
    process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(out.write),
  ];
  Future<void> drainStreams() async {
    try {
      await Future.wait([
        for (final subscription in subs)
          subscription.asFuture<void>().catchError((_) {}),
      ]).timeout(const Duration(seconds: 2));
    } on TimeoutException {
      await Future.wait([
        for (final subscription in subs)
          subscription.cancel().catchError((_) {}),
      ]);
    }
  }

  try {
    final code = await process.exitCode.timeout(timeout);
    await drainStreams();
    return PubGetResult(code, out.toString());
  } on TimeoutException {
    await terminateStudioProcess(process);
    try {
      await process.exitCode.timeout(const Duration(seconds: 2));
      await drainStreams();
    } on TimeoutException {
      await Future.wait([
        for (final subscription in subs)
          subscription.cancel().catchError((_) {}),
      ]);
    }
    return PubGetResult(
      -1,
      '$out\nTimed out after ${timeout.inMinutes} minutes.',
    );
  }
}
