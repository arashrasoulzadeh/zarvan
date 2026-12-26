import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../lsp/sdk_locator.dart';
import '../assets/asset_workflow_panel.dart';
import 'local_build_dashboard.dart';
import 'content_index.dart';
import 'json_structure_editor.dart';
import 'project_runner.dart';

/// Project-wide content, references and run controls for any game layout.
class ContentWorkspace extends StatefulWidget {
  const ContentWorkspace({
    super.key,
    required this.root,
    required this.onOpenFile,
    required this.isFileOpen,
    required this.flutter,
    required this.cli,
    this.flutterSdk,
    this.environment,
  });

  final String root;
  final ValueChanged<String> onOpenFile;
  final bool Function(String) isFileOpen;
  final String flutter;
  final String cli;
  final String? flutterSdk;
  final Map<String, String>? environment;

  @override
  State<ContentWorkspace> createState() => _ContentWorkspaceState();
}

class _ContentWorkspaceState extends State<ContentWorkspace> with SingleTickerProviderStateMixin {
  ContentIndex? index;
  String? error;
  String? selected;
  ContentKind? filter;
  final search = TextEditingController();
  final entry = TextEditingController(text: 'lib/main.dart');
  final device = TextEditingController(text: Platform.operatingSystem);
  final output = <String>[];
  late final ProjectRunner runner;
  bool flutterMode = true;
  int generation = 0;
  late final TabController tabs = TabController(length: 5, vsync: this);

  @override
  void initState() {
    super.initState();
    runner = ProjectRunner(
      onOutput: (line) {
        if (!mounted) return;
        setState(() {
          output.add(line);
          if (output.length > 500) output.removeAt(0);
        });
      },
      onChanged: () { if (mounted) setState(() {}); },
    );
    unawaited(refresh());
  }

  Future<void> refresh() async {
    final current = ++generation;
    try {
      final result = await ContentIndex.read(widget.root);
      if (!mounted || current != generation) return;
      setState(() {
        index = result;
        error = null;
        if (!result.files.any((file) => file.path == selected)) {
          selected = result.files.isEmpty ? null : result.files.first.path;
        }
      });
    } on Object catch (e) {
      if (mounted && current == generation) setState(() => error = '$e');
    }
  }

  @override
  void dispose() {
    runner.dispose();
    tabs.dispose();
    search.dispose();
    entry.dispose();
    device.dispose();
    super.dispose();
  }

  Future<void> editJson(String path) async {
    if (widget.isFileOpen(path)) {
      setState(() => error = 'Close the open document before editing its JSON tree.');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => JsonStructureEditor(file: File(p.join(widget.root, path))),
    ));
    if (mounted) await refresh();
  }

  void openFile(String path) {
    Navigator.of(context).pop();
    widget.onOpenFile(path);
  }

  Future<void> runProject() async {
    try {
      final relative = entry.text.trim();
      final full = p.normalize(p.absolute(widget.root, relative));
      if (!p.isWithin(p.absolute(widget.root), full) || !File(full).existsSync()) {
        throw const FormatException('Choose an existing entry point inside the project.');
      }
      final target = device.text.trim();
      if (flutterMode && !RegExp(r'^[a-zA-Z0-9_.:-]+$').hasMatch(target)) {
        throw const FormatException('Enter a valid Flutter device ID.');
      }
      final executable = flutterMode ? widget.flutter : findDartBinary(
        flutterSdk: widget.flutterSdk, projectRoot: widget.root,
      );
      if (executable == null) throw StateError('Dart SDK not found. Configure the Flutter SDK in Settings.');
      setState(() { output.clear(); error = null; });
      await runner.start(
        executable: executable,
        arguments: [
          if (flutterMode) ...['run', '-d', target, '-t', p.relative(full, from: widget.root)]
          else ...['run', p.relative(full, from: widget.root)],
        ],
        root: widget.root,
        environment: widget.environment,
      );
    } on Object catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Widget browser() {
    final data = index;
    if (data == null) {
      return Center(child: error == null
          ? const CircularProgressIndicator() : Text(error!));
    }
    final query = search.text.trim().toLowerCase();
    final files = data.files.where((file) =>
        (filter == null || file.kind == filter) && file.path.toLowerCase().contains(query)).toList();
    return Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: search, onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'Search all project content', prefixIcon: Icon(Icons.search)),
      )),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Wrap(spacing: 8, children: [
        for (final kind in [null, ...ContentKind.values])
          ChoiceChip(label: Text(kind?.name ?? 'All'), selected: filter == kind,
            onSelected: (_) => setState(() => filter = kind)),
      ])),
      Text('${files.length} files'),
      if (error != null) Text(error!),
      Expanded(child: ListView.builder(itemCount: files.length, itemBuilder: (_, i) {
        final file = files[i];
        return ListTile(
          leading: Icon(switch (file.kind) {
            ContentKind.dart => Icons.code,
            ContentKind.json => Icons.data_object,
            ContentKind.image => Icons.image_outlined,
            ContentKind.audio => Icons.audio_file_outlined,
            _ => Icons.description_outlined,
          }),
          title: Text(file.path),
          subtitle: Text(file.kind.name),
          onTap: () => openFile(file.path),
          trailing: Wrap(children: [
            if (file.kind == ContentKind.json)
              IconButton(tooltip: 'Edit JSON tree', icon: const Icon(Icons.account_tree_outlined),
                onPressed: () => editJson(file.path)),
            IconButton(tooltip: 'Show references', icon: const Icon(Icons.link),
              onPressed: () {
                setState(() => selected = file.path);
                tabs.animateTo(1);
              }),
          ]),
        );
      })),
    ]);
  }

  Widget graph() {
    final data = index;
    final path = selected;
    if (data == null || path == null) return const Center(child: Text('No project files indexed.'));
    final incoming = data.incoming(path).toList();
    final outgoing = data.outgoing(path).toList();
    const cardWidth = 210.0;
    const cardHeight = 64.0;
    const rowHeight = 82.0;
    final height = math.max(1, math.max(incoming.length, outgoing.length)) * rowHeight + 48;
    final centerY = height / 2;
    Widget card(String name, double x, double y, {bool center = false}) => Positioned(
      left: x, top: y - cardHeight / 2, width: cardWidth, height: cardHeight,
      child: Card(child: InkWell(
        onTap: () => setState(() => selected = name),
        child: Padding(padding: const EdgeInsets.all(8), child: Center(
          child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: center ? const TextStyle(fontWeight: FontWeight.bold) : null),
        )),
      )),
    );
    final points = <(Offset, Offset)>[];
    for (var i = 0; i < incoming.length; i++) {
      points.add((Offset(cardWidth + 12, 24 + rowHeight * (i + .5)), Offset(cardWidth + 112, centerY)));
    }
    for (var i = 0; i < outgoing.length; i++) {
      points.add((Offset(cardWidth * 2 + 112, centerY), Offset(cardWidth * 2 + 212, 24 + rowHeight * (i + .5))));
    }
    return Column(children: [
      Padding(padding: const EdgeInsets.all(8), child: Wrap(spacing: 12, children: [
        Text('${incoming.length} incoming · ${outgoing.length} outgoing'),
        TextButton(onPressed: () => openFile(path), child: const Text('Open file')),
      ])),
      const Text('References from Dart directives and JSON file paths'),
      Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(child: SizedBox(
          width: cardWidth * 3 + 236, height: height,
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _LinksPainter(points))),
            for (var i = 0; i < incoming.length; i++)
              card(incoming[i].source, 12, 24 + rowHeight * (i + .5)),
            card(path, cardWidth + 112, centerY, center: true),
            for (var i = 0; i < outgoing.length; i++)
              card(outgoing[i].target, cardWidth * 2 + 212, 24 + rowHeight * (i + .5)),
          ]),
        )),
      )),
      if (data.problems.isNotEmpty)
        ExpansionTile(title: Text('${data.problems.length} indexing warning(s)'),
          children: [for (final problem in data.problems.take(20)) Text(problem)]),
    ]);
  }

  Widget runPanel() => Column(children: [
    Padding(padding: const EdgeInsets.all(12), child: Column(children: [
      SegmentedButton<bool>(segments: const [
        ButtonSegment(value: true, label: Text('Flutter')),
        ButtonSegment(value: false, label: Text('Dart')),
      ], selected: {flutterMode}, onSelectionChanged: runner.running ? null : (value) => setState(() {
        flutterMode = value.first;
        entry.text = flutterMode ? 'lib/main.dart' : 'bin/main.dart';
      })),
      TextField(controller: entry, enabled: !runner.running,
        decoration: const InputDecoration(labelText: 'Entry point')),
      if (flutterMode) TextField(controller: device, enabled: !runner.running,
        decoration: const InputDecoration(labelText: 'Flutter device ID')),
      Wrap(children: [
        TextButton(onPressed: runner.running ? null : runProject, child: const Text('Run')),
        TextButton(onPressed: runner.running ? () async {
          try { await runner.stop(); } on Object catch (e) {
            if (mounted) setState(() => error = '$e');
          }
        } : null, child: const Text('Stop')),
        TextButton(onPressed: () => setState(output.clear), child: const Text('Clear output')),
      ]),
      if (error != null) Text(error!),
    ])),
    Expanded(child: SingleChildScrollView(reverse: true,
      child: SelectableText(output.join('\n')))),
  ]);

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
        leading: IconButton(tooltip: 'Close workspace', icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop()),
        title: const Text('Project workspace'),
        actions: [IconButton(tooltip: 'Refresh content', onPressed: refresh, icon: const Icon(Icons.refresh))],
        bottom: TabBar(controller: tabs, tabs: const [
          Tab(text: 'Content'), Tab(text: 'Dependencies'), Tab(text: 'Run'),
          Tab(text: 'Assets'), Tab(text: 'Build'),
        ]),
      ),
      body: TabBarView(controller: tabs, children: [
        browser(), graph(), runPanel(),
        AssetWorkflowPanel(root: widget.root, index: index,
          isFileOpen: widget.isFileOpen, onChanged: () => unawaited(refresh())),
        LocalBuildDashboard(root: widget.root, cli: widget.cli, environment: widget.environment),
      ]),
  );
}

class _LinksPainter extends CustomPainter {
  _LinksPainter(this.points);
  final List<(Offset, Offset)> points;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xff78909c)..strokeWidth = 2;
    for (final (from, to) in points) {
      canvas.drawLine(from, to, paint);
      final angle = (to - from).direction;
      for (final delta in [-.5, .5]) {
        final end = to - Offset(math.cos(angle + delta), math.sin(angle + delta)) * 10;
        canvas.drawLine(to, end, paint);
      }
    }
  }
  @override
  bool shouldRepaint(_LinksPainter oldDelegate) => true;
}
