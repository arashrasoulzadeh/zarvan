import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'dart_adapter.dart';
import 'dap_session.dart';
import 'breakpoints.dart';

/// Controls a user-initiated Dart debugging session.
class DebugPanel extends StatefulWidget {
  final String projectRoot;
  final String program;
  final BreakpointStore breakpoints;
  final String? dartExecutable;
  final VoidCallback onClose;
  final void Function(String, int, int)? onOpenLocation;

  const DebugPanel({
    super.key,
    required this.projectRoot,
    required this.program,
    required this.breakpoints,
    required this.dartExecutable,
    required this.onClose,
    this.onOpenLocation,
  });

  @override
  State<DebugPanel> createState() => _DebugPanelState();
}

class _DebugPanelState extends State<DebugPanel> {
  late final _program = TextEditingController(text: widget.program);
  final _uri = TextEditingController();
  DartDebugAdapter? _adapter;
  StreamSubscription<Map<String, dynamic>>? _events;
  StreamSubscription<String>? _edits;
  Future<void> _syncQueue = Future<void>.value();
  int _generation = 0;
  String _output = '';

  Future<void> _queueSync(DapSession session, String path) {
    final task = _syncQueue.then((_) async {
      if (_adapter?.session != session) return;
      await widget.breakpoints.synchronize(session, path);
    });
    _syncQueue = task.catchError((Object error) {
      if (mounted) setState(() => _status = 'Breakpoint error: $error');
    });
    return task;
  }

  List<dynamic> _frames = [];
  List<dynamic> _variables = [];
  int _inspection = 0;
  int? _selectedFrame;
  int? _thread;
  bool _paused = false;
  bool _attach = false;
  bool _busy = false;
  String _status = 'Ready';

  Future<void> _start() async {
    if (widget.dartExecutable == null) {
      setState(
        () => _status =
            'Dart SDK not found. Configure the Flutter SDK in Studio settings.',
      );
      return;
    }
    final generation = ++_generation;
    final uri = Uri.tryParse(_uri.text.trim());
    if (!_attach && _program.text.trim().isEmpty) {
      setState(() => _status = 'Enter a Dart program path.');
      return;
    }
    if (_attach &&
        (uri == null ||
            !const {'http', 'https', 'ws', 'wss'}.contains(uri.scheme) ||
            uri.host.isEmpty)) {
      setState(() => _status = 'Enter a valid VM service URI.');
      return;
    }
    if (!widget.breakpoints.claimSession(this)) {
      setState(
        () => _status = 'A debugger is already active in another editor tab.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _status = 'Starting adapter';
    });
    DartDebugAdapter? adapter;
    try {
      adapter = await DartDebugAdapter.start(
        dartExecutable: widget.dartExecutable!,
        workingDirectory: widget.projectRoot,
        onDiagnostic: (text) {
          if (mounted && generation == _generation) {
            setState(() => _appendOutput(text));
          }
        },
      );
      if (!mounted) {
        await adapter.close();
        widget.breakpoints.releaseSession(this);
        return;
      }
      _adapter = adapter;
      widget.breakpoints.resetVerification();
      final initialized = Completer<void>();
      _events = adapter.session.events.listen(
        (event) {
          if (event['event'] == 'terminated' && identical(_adapter, adapter)) {
            unawaited(_stop());
            return;
          }
          if (event['event'] == 'breakpoint') {
            widget.breakpoints.applyEvent(event);
          }
          if (event['event'] == 'output' && event['body'] is Map) {
            _appendOutput('${(event['body'] as Map)['output'] ?? ''}');
          }
          if (event['event'] == 'initialized' && !initialized.isCompleted) {
            initialized.complete();
          }
          if (event['event'] == 'stopped' && event['body'] is Map) {
            final thread = (event['body'] as Map)['threadId'];
            if (thread is int) unawaited(_inspect(thread));
          }
          if (mounted) {
            setState(() {
              _status = 'Event: ${event['event']}';
              final body = event['body'];
              if (event['event'] == 'stopped') {
                _paused = true;
                _thread = body is Map ? body['threadId'] as int? : null;
              } else if (event['event'] == 'continued' ||
                  event['event'] == 'terminated') {
                _paused = false;
                _inspection++;
                _frames = [];
                _variables = [];
                _selectedFrame = null;
                if (event['event'] == 'terminated') _thread = null;
              }
            });
          }
        },
        onDone: () {
          if (identical(_adapter, adapter)) unawaited(_stop());
        },
      );
      await adapter.session.request('initialize', {
        'adapterID': 'dart',
        'clientID': 'zarvan-studio',
        'linesStartAt1': true,
        'columnsStartAt1': true,
      });
      final launch = _attach
          ? adapter.attach(uri!)
          : adapter.launch(_program.text.trim(), cwd: widget.projectRoot);
      // Launch may finish only after configurationDone.
      final session = adapter.session;
      final configured = initialized.future
          .timeout(const Duration(seconds: 15))
          .then((_) async {
            _edits = widget.breakpoints.edits.listen(
              (path) => unawaited(
                _queueSync(session, path).catchError((Object _) {}),
              ),
            );
            for (final path in widget.breakpoints.sources.toList()) {
              await _queueSync(session, path);
            }
            await session.request('configurationDone', {});
          });
      await Future.wait([launch, configured]);
      // Some SDKs acknowledge attach before the running VM's isolates have
      // been registered. Discover the thread before enabling Pause, and
      // synchronize existing breakpoints again once those isolates are known.
      final List<dynamic> list;
      if (_attach) {
        list = await session.waitForThreads();
        if (list.isNotEmpty) {
          for (final path in widget.breakpoints.sources.toList()) {
            await _queueSync(session, path);
          }
        }
      } else {
        final response = await session.request('threads', {});
        list = (response['body'] as Map?)?['threads'] as List? ?? [];
      }
      if (mounted && generation == _generation) {
        setState(() {
          if (_thread == null && list.isNotEmpty && list.first is Map) {
            _thread = (list.first as Map)['id'] as int?;
          }
          _status = 'Debugger connected';
        });
      }
    } on Object catch (error) {
      await adapter?.close(terminateDebuggee: !_attach);
      if (generation != _generation) return;
      await _events?.cancel();
      await _edits?.cancel();
      widget.breakpoints.releaseSession(this);
      _adapter = null;
      _inspection++;
      if (mounted) {
        setState(() {
          _status = '$error';
          _thread = null;
          _paused = false;
          _frames = [];
          _variables = [];
        });
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  void _appendOutput(String text) {
    _output += text;
    if (_output.length > 20000) {
      _output = _output.substring(_output.length - 20000);
    }
  }

  Future<void> _inspect(int thread) async {
    final session = _adapter?.session;
    if (session == null) return;
    final generation = ++_inspection;
    try {
      final result = await session.request('stackTrace', {'threadId': thread});
      if (!mounted || generation != _inspection) return;
      final frames = (result['body'] as Map?)?['stackFrames'] as List? ?? [];
      setState(() {
        _frames = frames;
        _variables = [];
        _selectedFrame = null;
      });
      if (frames.isNotEmpty &&
          frames.first is Map &&
          frames.first['id'] is int) {
        await _inspectFrame(frames.first['id'] as int);
      }
    } on Object catch (error) {
      if (mounted && generation == _inspection) {
        setState(() => _status = '$error');
      }
    }
  }

  Future<void> _inspectFrame(int frame) async {
    final session = _adapter?.session;
    if (session == null) return;
    final generation = ++_inspection;
    setState(() {
      _selectedFrame = frame;
      _variables = [];
    });
    try {
      final scopes = await session.request('scopes', {'frameId': frame});
      final list = (scopes['body'] as Map?)?['scopes'] as List? ?? [];
      final variables = <dynamic>[];
      for (final scope in list) {
        if (scope is! Map || scope['variablesReference'] is! int) continue;
        final result = await session.request('variables', {
          'variablesReference': scope['variablesReference'],
        });
        variables.addAll((result['body'] as Map?)?['variables'] as List? ?? []);
      }
      if (mounted && generation == _inspection) {
        setState(() => _variables = variables);
      }
    } on Object catch (error) {
      if (mounted && generation == _inspection) {
        setState(() => _status = '$error');
      }
    }
  }

  Future<void> _control(String command) async {
    final session = _adapter?.session;
    final thread = _thread;
    if (session == null || thread == null || _busy) return;
    final generation = _inspection;
    setState(() => _busy = true);
    try {
      await session.request(command, {'threadId': thread});
      if (mounted && generation == _inspection) {
        setState(() {
          _status = command;
          if (command != 'pause') {
            _paused = false;
            _inspection++;
            _frames = [];
            _variables = [];
            _selectedFrame = null;
          }
        });
      }
    } on Object catch (error) {
      if (mounted) setState(() => _status = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    _generation++;
    if (mounted) setState(() => _busy = true);
    final adapter = _adapter;
    _adapter = null;
    _inspection++;
    _variables = [];
    _frames = [];
    _thread = null;
    _paused = false;
    await _events?.cancel();
    await _edits?.cancel();
    await adapter?.close(terminateDebuggee: !_attach);
    widget.breakpoints.releaseSession(this);
    if (mounted) {
      widget.breakpoints.resetVerification();
      setState(() {
        _status = 'Disconnected';
        _busy = false;
      });
    }
  }

  @override
  void dispose() {
    _generation++;
    unawaited(_events?.cancel());
    unawaited(_edits?.cancel());
    final store = widget.breakpoints;
    final owner = this;
    final closing = _adapter?.close(terminateDebuggee: !_attach);
    if (closing == null) {
      store.releaseSession(owner);
    } else {
      unawaited(closing.whenComplete(() => store.releaseSession(owner)));
    }
    _program.dispose();
    _uri.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('debug-panel'),
    color: Theme.of(context).colorScheme.surface,
    child: Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 12),
            const Expanded(child: Text('Dart debugger')),
            IconButton(
              tooltip: 'Close debugger and stop launched programs',
              icon: const Icon(Icons.close),
              onPressed: widget.onClose,
            ),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('Attach to running VM'),
                  value: _attach,
                  onChanged: _busy || _adapter != null
                      ? null
                      : (value) => setState(() => _attach = value),
                ),
                TextField(
                  controller: _attach ? _uri : _program,
                  enabled: !_busy && _adapter == null,
                  decoration: InputDecoration(
                    labelText: _attach ? 'VM service URI' : 'Dart program',
                  ),
                ),
                const SizedBox(height: 12),
                Text(_status),
                if (_paused) ...[
                  const Text('Stack frames'),
                  for (final frame in _frames)
                    if (frame is Map && frame['id'] is int)
                      TextButton(
                        onPressed: () => _inspectFrame(frame['id'] as int),
                        child: Text(
                          '${frame['name']} · line ${frame['line']}',
                          style: TextStyle(
                            fontWeight: frame['id'] == _selectedFrame
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                  for (final frame in _frames)
                    if (frame is Map &&
                        frame['id'] == _selectedFrame &&
                        frame['source'] is Map &&
                        (frame['source'] as Map)['path'] is String)
                      Builder(
                        builder: (context) {
                          final path =
                              (frame['source'] as Map)['path'] as String;
                          final location = '$path:${frame['line'] ?? 1}';
                          return ListTile(
                            title: SelectableText(location),
                            trailing: IconButton(
                              tooltip: 'Open source',
                              icon: const Icon(Icons.open_in_new),
                              onPressed: widget.onOpenLocation == null
                                  ? null
                                  : () => widget.onOpenLocation!(
                                      path,
                                      ((frame['line'] as int?) ?? 1) - 1,
                                      0,
                                    ),
                            ),
                          );
                        },
                      ),
                  const Text('Variables'),
                  for (final variable in _variables)
                    if (variable is Map)
                      _DebugVariable(
                        key: ValueKey(
                          '$_selectedFrame:${variable['name']}:${variable['variablesReference']}',
                        ),
                        variable: variable,
                        session: _adapter!.session,
                      ),
                ],
                if (_output.isNotEmpty) ...[
                  const Text('Output'),
                  SelectableText(_output),
                ],
                if (widget.breakpoints.lastError != null)
                  Text(widget.breakpoints.lastError!),
                if (_adapter != null)
                  Wrap(
                    children: [
                      for (final (label, command) in const [
                        ('Continue', 'continue'),
                        ('Step over', 'next'),
                        ('Step in', 'stepIn'),
                        ('Step out', 'stepOut'),
                      ])
                        TextButton(
                          onPressed: !_busy && _paused && _thread != null
                              ? () => _control(command)
                              : null,
                          child: Text(label),
                        ),
                      TextButton(
                        onPressed: !_busy && !_paused && _thread != null
                            ? () => _control('pause')
                            : null,
                        child: const Text('Pause'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        if (_adapter == null)
          TextButton(
            onPressed: _busy ? null : _start,
            child: const Text('Start'),
          )
        else
          TextButton(
            onPressed: _busy ? null : _stop,
            child: Text(_attach ? 'Disconnect' : 'Stop'),
          ),
      ],
    ),
  );
}

/// Lazily loads child values while a debugger frame is paused.
class _DebugVariable extends StatefulWidget {
  final Map variable;
  final DapSession session;

  const _DebugVariable({
    super.key,
    required this.variable,
    required this.session,
  });

  @override
  State<_DebugVariable> createState() => _DebugVariableState();
}

class _DebugVariableState extends State<_DebugVariable> {
  List<dynamic>? _children;
  String? _error;
  bool _loading = false;

  Future<void> _expand(bool expanded) async {
    final reference = widget.variable['variablesReference'];
    if (!expanded ||
        reference is! int ||
        reference <= 0 ||
        _children != null ||
        _loading) {
      return;
    }
    setState(() => _loading = true);
    try {
      final result = await widget.session.request('variables', {
        'variablesReference': reference,
      });
      if (mounted) {
        setState(() {
          _children = (result['body'] as Map?)?['variables'] as List? ?? [];
          _error = null;
        });
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = "${widget.variable['name']}: ${widget.variable['value']}";
    final reference = widget.variable['variablesReference'];
    if (reference is! int || reference <= 0) return Text(label);
    return ExpansionTile(
      title: Text(label),
      onExpansionChanged: _expand,
      children: [
        if (_loading) const CircularProgressIndicator(),
        if (_error != null) Text(_error!),
        for (final child in _children ?? const [])
          if (child is Map)
            _DebugVariable(
              key: ValueKey('${child['name']}:${child['variablesReference']}'),
              variable: child,
              session: widget.session,
            ),
      ],
    );
  }
}
