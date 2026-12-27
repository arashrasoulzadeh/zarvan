import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/studio_ui.dart';

import '../prefs/strings.dart';
import 'studio_diagnostics.dart';
import 'process_tree.dart';

/// How a studio terminal starts a process. Same injectability shape as
/// pub-get's starter so widget tests never need a real shell.
typedef TerminalProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments, {
  required String workingDirectory,
});

/// One shell command run in a project folder, with a live transcript.
class TerminalSession {
  TerminalSession({
    required this.command,
    required this.workingDirectory,
    TerminalProcessStarter? start,
  }) : _start =
           start ??
           ((exe, args, {required workingDirectory}) =>
               Process.start(exe, args, workingDirectory: workingDirectory));

  final String command;
  final String workingDirectory;
  final TerminalProcessStarter _start;

  /// Maximum retained transcript size, in UTF-16 code units.
  static const maxTranscriptLength = 256 * 1024;

  String _output = '';
  final _outputController = StreamController<String>.broadcast();
  Process? _process;
  int? exitCode;
  bool _running = false;
  bool _stopRequested = false;
  bool _disposed = false;

  Stream<String> get output => _outputController.stream;
  String get transcript => _output;
  bool get isRunning => _running;

  /// Runs [command] in the host shell in [workingDirectory].
  Future<void> run() async {
    if (_running || _disposed) return;
    _running = true;
    _stopRequested = false;
    exitCode = null;
    _append('\$ $command\n');
    try {
      final windows = Platform.isWindows;
      final process = await _start(
        windows ? (Platform.environment['COMSPEC'] ?? 'cmd.exe') : '/bin/sh',
        windows ? ['/d', '/c', command] : ['-c', command],
        workingDirectory: workingDirectory,
      );
      if (_stopRequested || _disposed) {
        final drained = Future.wait([
          process.stdout.drain<void>(),
          process.stderr.drain<void>(),
        ]);
        await terminateStudioProcess(process);
        await drained.timeout(const Duration(seconds: 5));
        return;
      }
      _process = process;
      // Each stream has its own decoder so a character split across pipe
      // chunks is retained until its remaining bytes arrive.
      const decoder = Utf8Decoder(allowMalformed: true);
      final stdoutDone = process.stdout
          .transform(decoder)
          .listen(_append)
          .asFuture<void>();
      final stderrDone = process.stderr
          .transform(decoder)
          .listen(_append)
          .asFuture<void>();
      final code = await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);
      exitCode = code;
      _append('\n[exit $code]\n');
    } on Object catch (e) {
      exitCode = -1;
      _append('\n[failed to start: $e]\n');
    } finally {
      _running = false;
      _process = null;
      if (!_outputController.isClosed) {
        _outputController.add(transcript);
      }
    }
  }

  void kill() {
    _stopRequested = true;
    final process = _process;
    _process = null;
    if (process != null) unawaited(terminateStudioProcess(process));
  }

  void dispose() {
    _disposed = true;
    kill();
    _outputController.close();
  }

  void _append(String chunk) {
    _output += chunk;
    if (_output.length > maxTranscriptLength) {
      var start = _output.length - maxTranscriptLength;
      // Do not retain half of a UTF-16 surrogate pair at the boundary.
      final unit = _output.codeUnitAt(start);
      if (unit >= 0xDC00 && unit <= 0xDFFF) start++;
      _output = _output.substring(start);
    }
    if (!_outputController.isClosed) {
      _outputController.add(transcript);
    }
  }
}

/// Bottom drawer: type a command, run it in the project root, stream output.
class StudioTerminalPanel extends StatefulWidget {
  final String projectRoot;
  final VoidCallback onClose;
  final TerminalProcessStarter? processStarter;
  final String? initialCommand;
  final void Function(String file, int line, int column)? onOpenLocation;

  const StudioTerminalPanel({
    super.key,
    required this.projectRoot,
    required this.onClose,
    this.processStarter,
    this.initialCommand,
    this.onOpenLocation,
  });

  @override
  State<StudioTerminalPanel> createState() => _StudioTerminalPanelState();
}

class _StudioTerminalPanelState extends State<StudioTerminalPanel> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  TerminalSession? _session;
  StreamSubscription<String>? _sub;
  String _transcript = '';
  bool _running = false;
  String? _cachedDiagnosticsTranscript;
  List<StudioDiagnostic> _cachedDiagnostics = const [];

  List<StudioDiagnostic> get _diagnostics {
    if (_cachedDiagnosticsTranscript == _transcript) return _cachedDiagnostics;
    _cachedDiagnosticsTranscript = _transcript;
    _cachedDiagnostics = parseStudioDiagnostics(
      _transcript,
      projectRoot: widget.projectRoot,
    );
    return _cachedDiagnostics;
  }

  Future<void> _showDiagnostics() => showStudioDiagnostics(
    context,
    _diagnostics,
    title: StudioStrings.t('diagnostics.commandTitle'),
    onOpenLocation: widget.onOpenLocation,
  );

  @override
  void initState() {
    super.initState();
    _input.text = widget.initialCommand ?? '';
  }

  @override
  void dispose() {
    _sub?.cancel();
    _session?.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final command = _input.text.trim();
    if (command.isEmpty || _running) return;
    await _sub?.cancel();
    _session?.dispose();
    final session = TerminalSession(
      command: command,
      workingDirectory: widget.projectRoot,
      start: widget.processStarter,
    );
    _session = session;
    setState(() {
      _running = true;
      _transcript = '';
    });
    _sub = session.output.listen((text) {
      if (!mounted) return;
      setState(() => _transcript = text);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    });
    await session.run();
    if (!mounted) return;
    setState(() {
      _running = false;
      _transcript = session.transcript;
    });
  }

  @override
  Widget build(BuildContext context) {
    final diagnostics = _diagnostics;
    return Material(
      elevation: 4,
      child: SizedBox(
        height: 220,
        child: Column(
          key: const Key('studio-terminal'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              dense: true,
              title: Text(StudioStrings.t('terminal.title')),
              subtitle: Text(
                widget.projectRoot,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (diagnostics.isNotEmpty)
                    KeyedSubtree(
                      key: const Key('terminal-diagnostics'),
                      child: context.zarvanUi.iconButton(
                        icon: Icons.bug_report_outlined,
                        badgeLabel: '${diagnostics.length}',
                        tooltip: StudioStrings.t(
                          'terminal.diagnosticsTooltip',
                          {'count': diagnostics.length},
                        ),
                        onPressed: _showDiagnostics,
                      ),
                    ),
                  if (_running)
                    KeyedSubtree(
                      key: const Key('terminal-kill'),
                      child: context.zarvanUi.iconButton(
                        icon: Icons.stop_circle_outlined,
                        tooltip: StudioStrings.t('terminal.kill'),
                        variant: ZarvanActionVariant.destructive,
                        onPressed: () => _session?.kill(),
                      ),
                    ),
                  KeyedSubtree(
                    key: const Key('terminal-close'),
                    child: context.zarvanUi.iconButton(
                      icon: Icons.close,
                      tooltip: StudioStrings.t('project.close'),
                      onPressed: widget.onClose,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ColoredBox(
                color: const Color(0xFF1E1E1E),
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(8),
                  children: [
                    SelectableText(
                      _transcript.isEmpty
                          ? StudioStrings.t('terminal.empty')
                          : _transcript,
                      key: const Key('terminal-output'),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: Color(0xFFE0E0E0),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('terminal-input'),
                      controller: _input,
                      enabled: !_running,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: StudioStrings.t('terminal.hint'),
                        border: const OutlineInputBorder(),
                      ),
                      style: const TextStyle(fontFamily: 'monospace'),
                      onSubmitted: (_) => _run(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  KeyedSubtree(
                    key: const Key('terminal-run'),
                    child: context.zarvanUi.iconButton(
                      icon: Icons.play_arrow,
                      tooltip: StudioStrings.t('terminal.run'),
                      variant: ZarvanActionVariant.primary,
                      onPressed: _running ? null : _run,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
