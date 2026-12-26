import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'project_runner.dart';

/// Runs the project's local ZARVAN build pipeline and displays its events.
class LocalBuildDashboard extends StatefulWidget {
  const LocalBuildDashboard({
    super.key,
    required this.root,
    required this.cli,
    this.environment,
  });
  final String root;
  final String cli;
  final Map<String, String>? environment;

  @override
  State<LocalBuildDashboard> createState() => _LocalBuildDashboardState();
}

class _LocalBuildDashboardState extends State<LocalBuildDashboard> {
  late final ProjectRunner runner;
  String target = 'Pipeline';
  String mode = 'release';
  String? error;
  String? status;
  final events = <String>[];

  @override
  void initState() {
    super.initState();
    runner = ProjectRunner(onOutput: (line) {
      if (!mounted) return;
      var display = line;
      try {
        final data = jsonDecode(line);
        if (data is Map) {
          display = [data['kind'], data['stepId'], data['message']]
              .where((part) => part != null).join(' · ');
          if (display.isEmpty) display = line;
          if (data['kind'] != null) status = data['kind'].toString();
        }
      } on FormatException {
        // Keep plain CLI output as well as structured events.
      }
      setState(() {
        events.add(display);
        if (events.length > 2000) events.removeAt(0);
      });
    }, onChanged: () { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    runner.dispose();
    super.dispose();
  }

  Future<void> start(String action) async {
    try {
      setState(() { events.clear(); error = null; status = action; });
      await runner.start(
        executable: widget.cli,
        arguments: [
          'build',
          if (target != 'Pipeline') target.toLowerCase(),
          '--json',
          if (target != 'Pipeline') '--$mode',
          if (action == 'Plan') '--plan',
          if (action == 'Preflight') '--preflight',
        ],
        root: widget.root,
        environment: widget.environment,
      );
    } on Object catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: const EdgeInsets.all(12), child: Wrap(
      spacing: 12, crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<String>(value: target, items: [
          for (final item in ['Pipeline', 'Web', 'Linux', 'Windows', 'Macos', 'Android', 'Ios'])
            DropdownMenuItem(value: item, child: Text(item)),
        ], onChanged: runner.running ? null : (v) => setState(() => target = v!)),
        DropdownButton<String>(value: mode, items: [
          for (final item in ['release', 'profile', 'debug'])
            DropdownMenuItem(value: item, child: Text(item)),
        ], onChanged: runner.running || target == 'Pipeline' ? null : (v) => setState(() => mode = v!)),
        for (final action in ['Plan', 'Preflight', 'Build'])
          TextButton(onPressed: runner.running ? null : () => start(action), child: Text(action)),
        TextButton(onPressed: runner.running ? () async {
          try { await runner.stop(); } on Object catch (e) {
            if (mounted) setState(() => error = '$e');
          }
        } : null, child: const Text('Stop')),
        if (status != null) Text(status!),
      ],
    )),
    if (error != null) Text(error!),
    Expanded(child: SingleChildScrollView(reverse: true,
      child: SelectableText(events.join('\n'), style: const TextStyle(fontFamily: 'monospace')))),
  ]);
}
