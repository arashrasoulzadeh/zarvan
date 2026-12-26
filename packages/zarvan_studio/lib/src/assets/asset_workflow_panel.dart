import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../workspace/content_index.dart';
import 'asset_workflow.dart';

/// Import files and repair missing JSON asset paths in a project.
class AssetWorkflowPanel extends StatefulWidget {
  const AssetWorkflowPanel({
    super.key,
    required this.root,
    required this.index,
    required this.isFileOpen,
    required this.onChanged,
  });
  final String root;
  final ContentIndex? index;
  final bool Function(String) isFileOpen;
  final VoidCallback onChanged;

  @override
  State<AssetWorkflowPanel> createState() => _AssetWorkflowPanelState();
}

class _AssetWorkflowPanelState extends State<AssetWorkflowPanel> {
  late final workflow = AssetWorkflow(widget.root);
  final folder = TextEditingController(text: 'imported');
  List<MissingAsset> missing = [];
  String? message;
  bool busy = false;

  @override
  void dispose() {
    folder.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() { busy = true; message = null; });
    try {
      await action();
    } on Object catch (e) {
      if (mounted) setState(() => message = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> scan() async {
    final files = widget.index?.files.where((file) => file.kind == ContentKind.json)
        .map((file) => file.path) ?? const <String>[];
    final result = await workflow.findMissing(files);
    if (mounted) setState(() => missing = result);
  }

  Future<void> importAsset() async {
    final source = await openFile();
    if (source == null) return;
    final destination = folder.text.trim();
    if (destination.isEmpty || p.isAbsolute(destination)) {
      throw const FormatException('Enter a folder relative to assets.');
    }
    final path = await workflow.importFile(File(source.path), destination);
    widget.onChanged();
    if (mounted) setState(() => message = 'Imported $path');
  }

  Future<void> repair(MissingAsset asset) async {
    if (asset.documents.any(widget.isFileOpen)) {
      throw StateError('Close affected documents before repairing references.');
    }
    final selected = await openFile();
    if (selected == null || !mounted) return;
    final replacement = p.relative(selected.path, from: widget.root).split(p.separator).join('/');
    workflow.assetPath(replacement);
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Repair references?'),
      content: Text('Replace ${asset.path} with $replacement in ${asset.documents.length} JSON file(s)?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace')),
      ],
    ));
    if (confirmed != true) return;
    final count = await workflow.repair(asset, replacement);
    widget.onChanged();
    if (mounted) setState(() { message = 'Replaced $count reference(s).'; });
    await scan();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: const EdgeInsets.all(12), child: Row(children: [
      Expanded(child: TextField(controller: folder,
        decoration: const InputDecoration(labelText: 'Import folder inside assets'))),
      TextButton(onPressed: busy ? null : () => run(importAsset), child: const Text('Import file')),
      TextButton(onPressed: busy ? null : () => run(scan), child: const Text('Scan references')),
    ])),
    if (message != null) Text(message!),
    const Text('Checks exact assets/ paths in project JSON files.'),
    Expanded(child: ListView(children: [
      for (final asset in missing)
        ListTile(title: Text(asset.path), subtitle: Text(asset.documents.join('\n')),
          trailing: TextButton(onPressed: busy ? null : () => run(() => repair(asset)),
            child: const Text('Repair'))),
    ])),
  ]);
}
