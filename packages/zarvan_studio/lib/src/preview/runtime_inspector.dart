import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/zarvan_core.dart';

import '../level/variable_editor.dart';

/// Inspects the live preview world. Edits affect runtime state only.
class RuntimeInspector extends StatefulWidget {
  const RuntimeInspector({super.key, required this.world});
  final World world;

  @override
  State<RuntimeInspector> createState() => _RuntimeInspectorState();
}

class _RuntimeInspectorState extends State<RuntimeInspector> {
  Timer? timer;
  int? selected;
  int? generation;
  String search = '';
  String? error;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> edit(int id, int incarnation, String component, Object? value) async {
    final text = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(value));
    final result = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: Text('Edit $component on entity $id'),
      content: TextField(controller: text, minLines: 5, maxLines: 16,
        decoration: const InputDecoration(labelText: 'Runtime component JSON')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, text.text), child: const Text('Apply')),
      ],
    ));
    text.dispose();
    if (!mounted || result == null) return;
    try {
      if (!widget.world.entities.isAlive(id) || widget.world.generationOf(id) != incarnation) {
        throw StateError('The entity has been removed or replaced.');
      }
      final decoded = jsonDecode(result);
      if (decoded is! Map<String, dynamic>) throw const FormatException('Expected an object');
      widget.world.applyPatch({
        'entities': [{'id': id, 'components': {component: decoded}}],
      }, strict: true);
      setState(() => error = null);
    } on Object catch (e) {
      setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final world = widget.world;
    final ids = world.entities.all.toList();
    final id = selected;
    final valid = id != null && world.entities.isAlive(id) && world.generationOf(id) == generation;
    final components = valid
        ? world.components.serializeEntityWith(id, world.components.activeRegistrations())
        : <String, dynamic>{};
    final body = SizedBox(width: 720, height: 480, child: Column(children: [
      if (error != null) Text(error!),
      Expanded(child: Row(children: [
        SizedBox(width: 220, child: Column(children: [
          TextField(onChanged: (value) => setState(() => search = value),
            decoration: const InputDecoration(labelText: 'Find entity')),
          Expanded(child: ListView(children: [
            for (final entity in ids)
              if ('$entity'.contains(search))
                ListTile(dense: true, selected: valid && entity == id,
                  title: Text('Entity $entity'),
                  onTap: () => setState(() {
                    selected = entity;
                    generation = world.generationOf(entity);
                    error = null;
                  })),
          ])),
        ])),
        const VerticalDivider(width: 1),
        Expanded(child: ListView(children: [
          if (!valid) const Text('Select a live entity.'),
          for (final entry in components.entries)
            Card(child: ListTile(
              title: Text(entry.key),
              subtitle: SelectableText(const JsonEncoder.withIndent('  ').convert(entry.value)),
              trailing: IconButton(tooltip: 'Edit runtime component',
                onPressed: () => edit(id!, generation!, entry.key, entry.value),
                icon: const Icon(Icons.edit_outlined)),
            )),
        ])),
      ])),
    ]));
    return AlertDialog(
      title: const Text('Runtime inspector'),
      content: DefaultTabController(length: 2, child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TabBar(tabs: [Tab(text: 'Entities'), Tab(text: 'Variables')]),
          SizedBox(width: 720, height: 480, child: TabBarView(children: [
            body,
            if (world.variables != null)
              VariableLivePanel(world: world)
            else const Center(child: Text('No runtime variables.')),
          ])),
        ],
      )),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}
