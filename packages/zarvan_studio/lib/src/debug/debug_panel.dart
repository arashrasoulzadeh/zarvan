import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'dart_adapter.dart';
import 'breakpoints.dart';

/// Controls a user-initiated Dart debugging session.
class DebugPanel extends StatefulWidget {
  final String projectRoot;
  final String program;
  final BreakpointStore breakpoints;

  const DebugPanel({
    super.key,
    required this.projectRoot,
    required this.program,
    required this.breakpoints,
  });

  @override
  State<DebugPanel> createState() => _DebugPanelState();
}

class _DebugPanelState extends State<DebugPanel> {
  late final _program = TextEditingController(text: widget.program);
  final _uri = TextEditingController();
  DartDebugAdapter? _adapter;
  StreamSubscription<Map<String, dynamic>>? _events;
  int? _thread;
  bool _paused = false;
  bool _attach = false;
  bool _busy = false;
  String _status = 'Ready';

  Future<void> _start() async {
    final uri = Uri.tryParse(_uri.text.trim());
    if (_attach && (uri == null || !uri.hasScheme)) {
      setState(() => _status = 'Enter a valid VM service URI.');
      return;
    }
    setState(() {
      _busy = true;
      _status = 'Starting adapter';
    });
    DartDebugAdapter? adapter;
    try {
      adapter = await DartDebugAdapter.start(
        workingDirectory: widget.projectRoot,
      );
      if (!mounted) {
        await adapter.close();
        return;
      }
      _adapter = adapter;
      final initialized = Completer<void>();
      _events = adapter.session.events.listen((event) {
        if (event['event'] == 'initialized' && !initialized.isCompleted) {
          initialized.complete();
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
              if (event['event'] == 'terminated') _thread = null;
            }
          });
        }
      });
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
            await widget.breakpoints.synchronize(session, widget.program);
            await session.request('configurationDone', {});
          });
      await Future.wait([launch, configured]);
      if (mounted) setState(() => _status = 'Debugger connected');
    } on Object catch (error) {
      await adapter?.close();
      await _events?.cancel();
      _adapter = null;
      if (mounted) setState(() => _status = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _control(String command) async {
    final session = _adapter?.session;
    final thread = _thread;
    if (session == null || thread == null || _busy) return;
    setState(() => _busy = true);
    try {
      await session.request(command, {'threadId': thread});
      if (mounted) setState(() => _status = command);
    } on Object catch (error) {
      if (mounted) setState(() => _status = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    final adapter = _adapter;
    _adapter = null;
    _thread = null;
    _paused = false;
    await _events?.cancel();
    await adapter?.close();
    if (mounted) setState(() => _status = 'Disconnected');
  }

  @override
  void dispose() {
    unawaited(_events?.cancel());
    unawaited(_adapter?.close());
    _program.dispose();
    _uri.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Dart debugger'),
    content: SizedBox(
      width: 440,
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
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
      if (_adapter == null)
        TextButton(onPressed: _busy ? null : _start, child: const Text('Start'))
      else
        TextButton(
          onPressed: _busy ? null : _stop,
          child: const Text('Disconnect'),
        ),
    ],
  );
}
