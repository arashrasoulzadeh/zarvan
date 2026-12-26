import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../project/atomic_file.dart';
import 'json_structure.dart';

/// Edits a JSON document as a tree, preserving the original file until save.
class JsonStructureEditor extends StatefulWidget {
  const JsonStructureEditor({super.key, required this.file});
  final File file;

  @override
  State<JsonStructureEditor> createState() => _JsonStructureEditorState();
}

class _JsonStructureEditorState extends State<JsonStructureEditor> {
  dynamic value;
  String original = '';
  String? error;
  Map<String, dynamic>? schema;
  List<JsonFieldIssue> get issues => schema == null ? [] : validateStructure(value, schema!);
  bool loaded = false;
  final expanded = <String>{''};
  final search = TextEditingController();
  Set<String>? matching;

  void find(String query) {
    final needle = query.trim().toLowerCase();
    final paths = <String>{};
    bool visit(dynamic item, String path) {
      var found = path.toLowerCase().contains(needle) ||
          (item is! Map && item is! List && jsonEncode(item).toLowerCase().contains(needle));
      if (item is Map) {
        for (final key in item.keys.cast<String>()) {
          if (visit(item[key], '$path/${pointerSegment(key)}')) found = true;
        }
      } else if (item is List) {
        for (var i = 0; i < item.length; i++) {
          if (visit(item[i], '$path/$i')) found = true;
        }
      }
      if (found) { paths.add(path); expanded.add(path); }
      return found;
    }
    if (needle.isNotEmpty && loaded) visit(value, '');
    setState(() => matching = needle.isEmpty ? null : paths);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }
  String get encoded => const JsonEncoder.withIndent('  ').convert(value);
  bool get dirty => loaded && encoded != _originalEncoded;
  String _originalEncoded = '';
  final undo = <String>[];
  final redo = <String>[];
  void remember() {
    undo.add(encoded);
    if (undo.length > 100) undo.removeAt(0);
    redo.clear();
  }

  void restore(List<String> from, List<String> to) {
    if (from.isEmpty) return;
    setState(() {
      to.add(encoded);
      value = jsonDecode(from.removeLast());
      error = null;
    });
  }

  Future<void> replaceAllValues() async {
    final input = TextEditingController();
    final replacement = TextEditingController();
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Replace matching values'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: input, decoration: const InputDecoration(labelText: 'Exact JSON value')),
        TextField(controller: replacement, decoration: const InputDecoration(labelText: 'Replacement JSON value')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace all')),
      ],
    ));
    final before = input.text;
    final after = replacement.text;
    input.dispose();
    replacement.dispose();
    if (!mounted || confirmed != true) return;
    try {
      final match = jsonDecode(before);
      final next = jsonDecode(after);
      if (match is Map || match is List || next is Map || next is List) {
        throw const FormatException('Bulk replacement supports scalar values only.');
      }
      var count = 0;
      dynamic visit(dynamic node) {
        if (node is Map) return {for (final key in node.keys) key: visit(node[key])};
        if (node is List) return [for (final item in node) visit(item)];
        if (node == match) { count++; return next; }
        return node;
      }
      final updated = visit(value);
      setState(() {
        if (count > 0) { remember(); value = updated; }
        error = '$count value(s) replaced';
      });
    } on Object catch (e) {
      setState(() => error = '$e');
    }
  }

  @override
  void initState() {
    super.initState();
    try {
      original = widget.file.readAsStringSync();
      value = jsonDecode(original);
      _originalEncoded = encoded;
      loaded = true;
    } on Object catch (e) {
      error = '$e';
    }
  }

  Future<void> edit(String pointer, {bool append = false}) async {
    final current = jsonAt(value, pointer);
    final input = TextEditingController(
      text: append ? (current is Map ? '"key": null' : 'null') : jsonEncode(current),
    );
    final result = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: Text(append ? 'Add JSON item' : 'Edit JSON value'),
      content: TextField(controller: input, autofocus: true, minLines: 2, maxLines: 12,
        decoration: const InputDecoration(labelText: 'JSON value')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, input.text), child: const Text('Apply')),
      ],
    ));
    input.dispose();
    if (!mounted || result == null) return;
    try {
      final decoded = jsonDecode(append && current is Map ? '{$result}' : result);
      setState(() {
        if (append && current is Map &&
            (decoded is! Map || decoded.length != 1 || current.containsKey(decoded.keys.first))) {
          throw const FormatException('Enter one new property');
        }
        remember();
        if (append && current is Map) {
          if (decoded is! Map || decoded.length != 1 || current.containsKey(decoded.keys.first)) {
            throw const FormatException('Enter one new property');
          }
          current.addAll(decoded);
        } else if (append && current is List) {
          current.add(decoded);
        } else {
          value = replaceJsonAt(value, pointer, decoded);
        }
        expanded.add(pointer);
        error = null;
      });
    } on Object catch (e) {
      setState(() => error = '$e');
    }
  }

  void remove(String pointer) {
    final slash = pointer.lastIndexOf('/');
    if (slash < 0) return;
    final parent = jsonAt(value, pointer.substring(0, slash));
    final key = pointer.substring(slash + 1).replaceAll('~1', '/').replaceAll('~0', '~');
    remember();
    if (parent is Map) parent.remove(key);
    if (parent is List) parent.removeAt(int.parse(key));
    setState(() => error = null);
  }

  Future<void> loadSchema() async {
    try {
      final picked = await openFile(acceptedTypeGroups: const [
        XTypeGroup(label: 'JSON schema', extensions: ['json']),
      ]);
      if (picked == null) return;
      final decoded = jsonDecode(await picked.readAsString());
      if (decoded is! Map<String, dynamic>) throw const FormatException('Expected a schema object');
      if (mounted) setState(() { schema = decoded; error = null; });
    } on Object catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  void save() {
    if (issues.isNotEmpty) {
      setState(() => error = 'Resolve schema issues before saving.');
      return;
    }
    try {
      if (widget.file.readAsStringSync() != original) {
        throw StateError('File changed on disk. Close and reopen to load the latest version.');
      }
      final text = '$encoded\n';
      writeTextAtomically(widget.file, text);
      setState(() {
        original = text;
        _originalEncoded = encoded;
        error = null;
      });
    } on Object catch (e) {
      setState(() => error = '$e');
    }
  }

  Future<bool> canClose() async {
    if (!dirty) return true;
    return await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Discard unsaved JSON changes?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep editing')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Discard')),
      ],
    )) ?? false;
  }

  Widget node(dynamic data, String path, String label, int depth) {
    final container = data is Map || data is List;
    final open = expanded.contains(path);
    final children = <Widget>[];
    if (container && open && depth < 100) {
      if (data is Map) {
        for (final key in data.keys.cast<String>()) {
          final childPath = '$path/${pointerSegment(key)}';
          if (matching == null || matching!.contains(childPath)) {
            children.add(node(data[key], childPath, key, depth + 1));
          }
        }
      } else if (data is List) {
        for (var i = 0; i < data.length; i++) {
          final childPath = '$path/$i';
          if (matching == null || matching!.contains(childPath)) {
            children.add(node(data[i], childPath, '[$i]', depth + 1));
          }
        }
      }
    }
    return Padding(
      padding: EdgeInsets.only(left: depth * 14.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (container)
            IconButton(tooltip: open ? 'Collapse' : 'Expand',
              onPressed: () => setState(() => open ? expanded.remove(path) : expanded.add(path)),
              icon: Icon(open ? Icons.expand_more : Icons.chevron_right))
          else const SizedBox(width: 48),
          Expanded(child: Text(container ? '$label · ${data.length} items' : '$label: ${jsonEncode(data)}')),
          if (container)
            IconButton(tooltip: 'Add item', onPressed: () => edit(path, append: true), icon: const Icon(Icons.add)),
          IconButton(tooltip: 'Edit value', onPressed: () => edit(path), icon: const Icon(Icons.edit_outlined)),
          if (path.isNotEmpty)
            IconButton(tooltip: 'Remove item', onPressed: () => remove(path), icon: const Icon(Icons.delete_outline)),
        ]),
        ...children,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !dirty,
    onPopInvokedWithResult: (didPop, _) async {
      if (!didPop && await canClose() && context.mounted) Navigator.of(context).pop();
    },
    child: Scaffold(
      appBar: AppBar(title: Text(widget.file.uri.pathSegments.last),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: () async {
          if (await canClose() && context.mounted) Navigator.of(context).pop();
        }),
        actions: [
          IconButton(tooltip: 'Undo', onPressed: undo.isEmpty ? null : () => restore(undo, redo), icon: const Icon(Icons.undo)),
          IconButton(tooltip: 'Redo', onPressed: redo.isEmpty ? null : () => restore(redo, undo), icon: const Icon(Icons.redo)),
          TextButton(onPressed: loaded ? replaceAllValues : null, child: const Text('Replace values')),
          TextButton(onPressed: loaded ? loadSchema : null, child: const Text('Load schema')),
          if (schema != null) TextButton(onPressed: () => setState(() => schema = null), child: const Text('Clear schema')),
          TextButton(onPressed: dirty ? save : null, child: const Text('Save')),
        ]),
      body: Column(children: [
        if (loaded) TextField(controller: search, onChanged: find,
          decoration: const InputDecoration(labelText: 'Find JSON paths or values')),
        if (error != null) SelectableText(error!),
        if (schema != null) Text('Supported schema checks: ${issues.length} issue(s)'),
        if (schema != null)
          for (final issue in issues.take(20)) Text('${issue.pointer}: ${issue.message}'),
        if (loaded) Expanded(child: ListView(children: [node(value, '', 'Root', 0)])),
      ]),
    ),
  );
}
