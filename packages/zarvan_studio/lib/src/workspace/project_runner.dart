import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Runs a project independently of level editing.
class ProjectRunner {
  ProjectRunner({required this.onOutput, required this.onChanged});
  final void Function(String) onOutput;
  final void Function() onChanged;
  Process? _process;
  bool _starting = false;
  bool _disposed = false;
  int _generation = 0;

  bool get running => _starting || _process != null;

  /// Starts Flutter or Dart with an argument list. No command text is evaluated.
  Future<void> start({
    required String executable,
    required List<String> arguments,
    required String root,
    Map<String, String>? environment,
  }) async {
    if (_disposed || running) throw StateError('A run is already active');
    final generation = ++_generation;
    _starting = true;
    onChanged();
    try {
      final process = await Process.start(executable, arguments,
          workingDirectory: root, environment: environment);
      if (_disposed || generation != _generation) {
        process.kill();
        return;
      }
      _process = process;
      _starting = false;
      void listen(Stream<List<int>> stream) {
        stream.transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter()).listen((line) {
          if (!_disposed && generation == _generation) onOutput(line);
        }, onError: (Object error) {
          if (!_disposed && generation == _generation) onOutput('$error');
        });
      }
      listen(process.stdout);
      listen(process.stderr);
      onChanged();
      unawaited(process.exitCode.then((code) {
        if (_disposed || generation != _generation) return;
        _process = null;
        onOutput('Process exited with code $code');
        onChanged();
      }));
    } on Object {
      if (generation == _generation) {
        _starting = false;
        if (!_disposed) onChanged();
      }
      rethrow;
    }
  }

  /// Stops the owned process. A cancelled start cannot replace a later run.
  Future<void> stop() async {
    ++_generation;
    _starting = false;
    final process = _process;
    _process = null;
    if (process != null) {
      if (Platform.isWindows) {
        await Process.run('taskkill', ['/PID', '${process.pid}', '/T', '/F']);
      } else {
        process.kill(ProcessSignal.sigint);
        try {
          await process.exitCode.timeout(const Duration(seconds: 5));
        } on TimeoutException {
          process.kill(ProcessSignal.sigkill);
        }
      }
    }
    if (!_disposed) onChanged();
  }

  /// Stops a run when the workspace closes.
  void dispose() {
    _disposed = true;
    unawaited(stop().catchError((Object _) {}));
  }
}
