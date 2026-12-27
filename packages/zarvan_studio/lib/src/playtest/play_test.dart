import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:path/path.dart' as p;

import '../project/atomic_file.dart';
import '../project/process_tree.dart';
import '../project/studio_project.dart';

/// The snapshot file play-test writes into a project's levels folder. The game
/// loads it when started with `--dart-define=PLAYTEST_LEVEL=<this name>`.
const playtestLevelFile = 'playtest.level.json';

/// Where a play-test's output is kept, inside the project's `.studio` folder.
const playtestLogFile = 'playtest.log';

/// The `flutter run` arguments that start a game on a play-test snapshot. Pure, so
/// the exact command is tested without launching anything.
///
/// [assetDir] is the project's `assets` folder. Passing it as `ASSET_DIR` makes the
/// game read levels from disk and watch them, so saving a level in the studio updates
/// the running game without a restart.
List<String> playTestArguments({required String device, String? assetDir}) => [
  'run',
  '-d',
  device,
  '--dart-define=PLAYTEST_LEVEL=$playtestLevelFile',
  if (assetDir != null) '--dart-define=ASSET_DIR=$assetDir',
];

/// Starts a process. Injected so tests can record the command instead of running it.
typedef ProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments, {
  required String workingDirectory,
});

/// A device `flutter run` can target.
class PlayTestDevice {
  final String id;
  final String name;
  const PlayTestDevice(this.id, this.name);

  @override
  bool operator ==(Object other) =>
      other is PlayTestDevice && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

/// Parses the output of `flutter devices --machine`. Anything that is not a JSON list of objects with an `id`
/// yields no devices rather than an error: a missing or broken SDK just means an empty choice list.
List<PlayTestDevice> parseFlutterDevices(String machineOutput) {
  try {
    final decoded = jsonDecode(machineOutput);
    if (decoded is! List) return const [];
    return [
      for (final d in decoded)
        if (d is Map && d['id'] is String)
          PlayTestDevice(
            d['id'] as String,
            (d['name'] as String?) ?? d['id'] as String,
          ),
    ];
  } on FormatException {
    return const [];
  }
}

/// Runs a command to completion and returns its standard output. Injected so tests need no Flutter SDK.
typedef ProcessRunner = Future<String> Function(
  String executable,
  List<String> arguments,
);

/// One output update from a particular play-test run.
class PlayTestOutput {
  const PlayTestOutput({
    required this.runId,
    required this.text,
    this.reset = false,
    this.phase,
  });

  final int runId;
  final String text;

  /// True when this run starts and the previous run's output should be cleared.
  final bool reset;
  final PlayTestPhase? phase;
}

/// Lifecycle of the separate game process, including time spent locating and
/// starting Flutter before a [Process] is available.
enum PlayTestPhase {
  idle,
  starting,
  running,
  stopping,
  stopped,
  exited,
  failed,
}

/// Runs the level being edited inside the game, as a separate process, so a game
/// crash cannot take the editor down (ADR 0003).
///
/// The snapshot is the in-memory document, edits included, not the saved file: a
/// designer tries the level they are looking at, even before saving it.
class PlayTest {
  /// The Flutter command. Apps launched from Finder do not inherit the shell's
  /// PATH, so this may need to be an absolute path to the SDK.
  final String flutter;

  /// The device the game runs on, for example `macos`. Change it between launches (see [listDevices]).
  String device;

  final ProcessStarter _start;
  final ProcessRunner _run;
  final StreamController<PlayTestOutput> _output =
      StreamController<PlayTestOutput>.broadcast();
  Process? _process;
  int _runId = 0;
  PlayTestPhase _phase = PlayTestPhase.idle;

  PlayTest({
    this.flutter = 'flutter',
    this.device = 'macos',
    ProcessStarter? start,
    ProcessRunner? run,
  }) : _start = start ?? _defaultStart,
       _run = run ?? _defaultRun;

  static Future<String> _defaultRun(
    String executable,
    List<String> arguments,
  ) async => (await Process.run(executable, arguments)).stdout as String;

  /// Whether a launched game is starting or currently running.
  bool get isRunning => _process != null || _phase == PlayTestPhase.starting;

  /// Current lifecycle state, including a start that has not yielded a process yet.
  PlayTestPhase get phase => _phase;

  /// Whether [process] is still the process owned by the latest run.
  bool owns(Process process) => identical(_process, process);

  /// Live stdout/stderr updates, tagged so consumers can ignore an older process
  /// that exits after a newer play-test has already started.
  Stream<PlayTestOutput> get output => _output.stream;

  /// The devices `flutter devices` reports, or none if the SDK cannot be run.
  Future<List<PlayTestDevice>> listDevices() async {
    try {
      return parseFlutterDevices(await _run(flutter, ['devices', '--machine']));
    } on Object {
      return const [];
    }
  }

  /// Stops any running game process and closes the output stream.
  void dispose() {
    stop();
    if (!_output.isClosed) _output.close();
  }

  /// Stops the running game, if any. Safe to call when nothing runs.
  void stop() {
    final process = _process;
    final runId = _runId;
    if (_phase == PlayTestPhase.starting && process == null) {
      _runId++;
      _setPhase(PlayTestPhase.stopping, runId);
      return;
    }
    if (process == null) return;
    _process = null;
    _setPhase(PlayTestPhase.stopping, runId);
    _requestStop(process);
    process.exitCode
        .then((_) {
          if (runId == _runId && _phase == PlayTestPhase.stopping) {
            _setPhase(PlayTestPhase.stopped, runId);
          }
        })
        .catchError((Object _) {});
  }

  static Future<Process> _defaultStart(
    String executable,
    List<String> arguments, {
    required String workingDirectory,
  }) =>
      Process.start(executable, arguments, workingDirectory: workingDirectory);

  /// Writes [document] as the project's play-test snapshot and starts the game on
  /// it. Returns the started process.
  Future<Process> launch(StudioProject project, LevelDocument document) async {
    stop();
    final runId = ++_runId;
    _phase = PlayTestPhase.starting;
    _publish(
      PlayTestOutput(
        runId: runId,
        text: '',
        reset: true,
        phase: PlayTestPhase.starting,
      ),
    );
    try {
      final snapshot = File(
        p.join(project.root, 'assets', 'levels', playtestLevelFile),
      );
      writeTextAtomically(snapshot, encodeLevelJson(document.toJson()));
      final process = await _start(
        flutter,
        playTestArguments(
          device: device,
          assetDir: p.join(project.root, 'assets'),
        ),
        workingDirectory: project.root,
      );
      if (runId != _runId) {
        // A cancelled startup can resolve after a newer run has begun. Drain
        // its pipes so it cannot block, but never truncate that run's log.
        _discardOutput(process);
        _requestStop(process);
        if (_runId == runId + 1 && _phase == PlayTestPhase.stopping) {
          process.exitCode
              .then((_) {
                if (_runId == runId + 1 && _phase == PlayTestPhase.stopping) {
                  _setPhase(PlayTestPhase.stopped, runId);
                }
              })
              .catchError((Object _) {});
        }
        return process;
      }
      _process = process;
      _setPhase(PlayTestPhase.running, runId);
      process.exitCode.then((code) {
        if (identical(_process, process) && runId == _runId) {
          _process = null;
          _setPhase(PlayTestPhase.exited, runId);
        }
      });
      _capture(process, project, runId);
      return process;
    } on Object catch (error) {
      if (runId == _runId) {
        _setPhase(
          PlayTestPhase.failed,
          runId,
          text: '[failed to start: $error]\n',
        );
      } else if (_runId == runId + 1 && _phase == PlayTestPhase.stopping) {
        _setPhase(PlayTestPhase.stopped, runId);
      }
      rethrow;
    }
  }

  /// Writes the game's output to `.studio/playtest.log`, so a play-test that exits
  /// straight away leaves its reason behind for the designer to read. Each run
  /// starts the log afresh.
  void _capture(Process process, StudioProject project, int runId) {
    IOSink? sink;
    try {
      final log = File(p.join(project.root, '.studio', playtestLogFile))
        ..createSync(recursive: true)
        ..writeAsStringSync('');
      sink = log.openWrite(mode: FileMode.append);
    } on Object {
      // Live diagnostics still work when the project log cannot be written.
    }
    // The log is best effort: if the project folder disappears while the game
    // is still running (a closed project, a test's temp directory), the write
    // error must not escape as an unhandled async error.
    sink?.done.catchError((Object _) {});
    void capture(String text) {
      sink?.write(text);
      _publish(PlayTestOutput(runId: runId, text: text));
    }

    final stdoutDone = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(capture, onError: (Object _) {})
        .asFuture<void>();
    final stderrDone = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(capture, onError: (Object _) {})
        .asFuture<void>();
    process.exitCode
        .then((code) async {
          try {
            await Future.wait([stdoutDone, stderrDone]);
            sink
              ?..writeln('\n[play-test exited with code $code]')
              ..close();
            _publish(
              PlayTestOutput(
                runId: runId,
                text: '\n[play-test exited with code $code]\n',
              ),
            );
          } on Object {
            // Same reason as above: a lost log is not worth a crash.
          }
        })
        .catchError((Object _) {});
  }

  void _publish(PlayTestOutput event) {
    if (!_output.isClosed) _output.add(event);
  }

  void _discardOutput(Process process) {
    for (final stream in [process.stdout, process.stderr]) {
      stream
          .listen((_) {}, onError: (Object _) {})
          .asFuture<void>()
          .catchError((Object _) {});
    }
  }

  void _requestStop(Process process) {
    // `q` asks the Flutter tool to close the launched app and unwind its own
    // child processes. If it has no interactive stdin, force-terminate it shortly.
    try {
      process.stdin.writeln('q');
    } on Object {
      // Without stdin there is no graceful shutdown path, so terminate now.
      unawaited(terminateStudioProcess(process));
      return;
    }
    late final Timer timeout;
    timeout = Timer(const Duration(seconds: 3), () {
      unawaited(terminateStudioProcess(process));
    });
    process.exitCode.then((_) => timeout.cancel()).catchError((Object _) {});
  }

  void _setPhase(PlayTestPhase phase, int runId, {String text = ''}) {
    _phase = phase;
    _publish(PlayTestOutput(runId: runId, text: text, phase: phase));
  }
}
