import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/zarvan_core.dart';

import '../prefs/strings.dart';

String _t(String en, String fa) => StudioStrings.isRtl ? fa : en;

String _nextId(Iterable<String> used, String prefix) {
  final ids = used.toSet();
  final random = Random.secure();
  String id;
  do {
    id =
        '${prefix}_${List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join()}';
  } while (ids.contains(id));
  return id;
}

Object _parse(String text, VariableType type) => switch (type) {
  VariableType.string => text,
  VariableType.boolean => switch (text.trim()) {
    'true' => true,
    'false' => false,
    _ => throw const FormatException('Use true or false.'),
  },
  VariableType.integer => int.parse(text.trim()),
  VariableType.decimal => double.parse(text.trim()),
};

/// Edits a level's definitions and rules without modifying the document until
/// the caller accepts the returned program as one undoable command.
class VariableEditorDialog extends StatefulWidget {
  const VariableEditorDialog({
    super.key,
    required this.document,
    this.projectRoot,
    this.hookRegistry,
  });
  final LevelDocument document;
  final String? projectRoot;
  final VariableHookRegistry? hookRegistry;

  @override
  State<VariableEditorDialog> createState() => _VariableEditorDialogState();
}

class _VariableEditorDialogState extends State<VariableEditorDialog> {
  late final _registry = widget.hookRegistry ?? VariableHookRegistry();
  late final _hooks = List<VariableHookBinding>.of(
    widget.document.variableProgram.hooks,
  );
  late final _definitions = List<VariableDefinition>.of(
    widget.document.variableProgram.definitions,
  );
  late final _rules = List<VariableRule>.of(
    widget.document.variableProgram.rules,
  );
  String? _error;

  Future<void> _importGameVariables() async {
    final root = widget.projectRoot;
    if (root == null) return;
    final directory = Directory(
      '$root${Platform.pathSeparator}assets${Platform.pathSeparator}levels',
    );
    final found = <String, VariableDefinition>{};
    try {
      if (directory.existsSync()) {
        await for (final file in directory.list(
          recursive: true,
          followLinks: false,
        )) {
          if (file is! File || !file.path.endsWith('.json')) continue;
          try {
            final json = jsonDecode(await file.readAsString());
            if (json is! Map || json['variableProgram'] is! Map) continue;
            final program = VariableProgram.fromJson(
              (json['variableProgram'] as Map).cast<String, dynamic>(),
            );
            for (final d in program.definitions.where(
              (d) => d.scope == VariableScope.game,
            )) {
              if (!_definitions.any((existing) => existing.id == d.id)) {
                found[d.id] = d;
              }
            }
          } on Object {
            // Other JSON assets need not be level documents.
          }
        }
      }
      if (!mounted) return;
      final selected = await showDialog<VariableDefinition>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(_t('Import game variable', 'وارد کردن متغیر بازی')),
          children: [
            if (found.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _t(
                    'No other game variables found.',
                    'متغیر بازی دیگری پیدا نشد.',
                  ),
                ),
              ),
            for (final d in found.values)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, d),
                child: Text('${d.name} · ${d.type.name} · ${d.id}'),
              ),
          ],
        ),
      );
      if (mounted && selected != null) {
        setState(() => _definitions.add(selected));
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _definition([VariableDefinition? existing]) async {
    final result = await showDialog<VariableDefinition>(
      context: context,
      builder: (_) => _DefinitionDialog(
        existing: existing,
        id: existing?.id ?? _nextId(_definitions.map((d) => d.id), 'var'),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (existing == null) {
        _definitions.add(result);
      } else {
        _definitions[_definitions.indexOf(existing)] = result;
      }
      _error = null;
    });
  }

  List<String> _uses(String id) => [
    for (final hook in _hooks)
      if (hook.variableId == id) 'Hook: ${hook.hook}',
    for (final rule in _rules) ...[
      if (rule.conditions.any((c) => c.reference.id == id))
        '${rule.id} · ${_t('reader', 'خواننده')}',
      if (rule.actions.any((a) => a.reference.id == id))
        '${rule.id} · ${_t('writer', 'نویسنده')}',
    ],
    for (final entity in widget.document.entities)
      if (entity.variableBinding?.overrides.containsKey(id) ?? false)
        entity.name ?? _t('Unnamed entity', 'موجودیت بی‌نام'),
  ];

  Future<void> _hook([int? index]) async {
    final result = await showDialog<VariableHookBinding>(
      context: context,
      builder: (_) => _HookDialog(
        definitions: _definitions,
        registry: _registry,
        existing: index == null ? null : _hooks[index],
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (index == null) {
        _hooks.add(result);
      } else {
        _hooks[index] = result;
      }
    });
  }

  void _remove(VariableDefinition d) {
    final uses = _uses(d.id);
    setState(() {
      if (uses.isNotEmpty) {
        _error =
            '${_t('Remove references first', 'ابتدا ارجاع‌ها را حذف کنید')}: ${uses.join(', ')}';
      } else {
        _definitions.remove(d);
        _error = null;
      }
    });
  }

  Future<void> _rule([VariableRule? existing]) async {
    final result = await showDialog<VariableRule>(
      context: context,
      builder: (_) => _RuleDialog(
        existing: existing,
        id: existing?.id ?? _nextId(_rules.map((r) => r.id), 'rule'),
        definitions: _definitions,
        entities: widget.document.entities,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (existing == null) {
        _rules.add(result);
      } else {
        _rules[_rules.indexOf(existing)] = result;
      }
      _error = null;
    });
  }

  void _apply() {
    try {
      final program = VariableProgram(
        definitions: _definitions,
        rules: _rules,
        hooks: _hooks,
      );
      final checkStore = VariableStore(_definitions);
      for (final hook in _hooks) {
        _registry.install(checkStore, hook);
      }
      final problems = program.validateReferences({
        for (final e in widget.document.entities)
          if (e.name != null) e.name!: e.variableBinding?.template,
      });
      if (problems.isNotEmpty) {
        throw VariableError('reference', problems.join('\n'));
      }
      final ids = _definitions.map((d) => d.id).toSet();
      for (final rule in _rules) {
        for (final ref in [
          for (final c in rule.conditions) c.reference,
          for (final a in rule.actions) a.reference,
        ]) {
          if (!ids.contains(ref.id)) {
            throw VariableError('reference', 'Missing definition ${ref.id}.');
          }
        }
      }
      for (final entity in widget.document.entities) {
        final binding = entity.variableBinding;
        if (binding == null) continue;
        final template = _definitions.where(
          (d) => d.entityTemplate == binding.template,
        );
        if (template.isEmpty) {
          throw VariableError(
            'template',
            'Template ${binding.template} is in use.',
          );
        }
        for (final entry in binding.overrides.entries) {
          final d = template.where((d) => d.id == entry.key).firstOrNull;
          if (d == null) {
            throw VariableError('reference', 'Missing override ${entry.key}.');
          }
          d.validate(entry.value);
        }
      }
      Navigator.of(context).pop(program);
    } on Object catch (e) {
      setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_t('Variables and rules', 'متغیرها و قواعد')),
    content: SizedBox(
      width: 720,
      height: 480,
      child: Column(
        children: [
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          Expanded(
            child: ListView(
              children: [
                ListTile(
                  title: Text(_t('Definitions', 'تعریف‌ها')),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.projectRoot != null)
                        IconButton(
                          tooltip: _t(
                            'Import game variable',
                            'وارد کردن متغیر بازی',
                          ),
                          onPressed: _importGameVariables,
                          icon: const Icon(Icons.file_download_outlined),
                        ),
                      IconButton(
                        tooltip: _t('Add variable', 'افزودن متغیر'),
                        onPressed: () => _definition(),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
                for (final d in _definitions)
                  ListTile(
                    title: Text('${d.name} · ${d.type.name}'),
                    subtitle: Text(
                      '${d.scope.name} · ${d.id} · ${d.defaultValue}'
                      '${d.entityTemplate == null ? '' : ' · ${d.entityTemplate}'}'
                      '${_uses(d.id).isEmpty ? '' : '\n${_t('References', 'ارجاع‌ها')}: ${_uses(d.id).join(', ')}'}',
                    ),
                    onTap: () => _definition(d),
                    trailing: IconButton(
                      tooltip: _t('Delete', 'حذف'),
                      onPressed: () => _remove(d),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
                const Divider(),
                ListTile(
                  title: Text(_t('Hooks', 'هوک‌ها')),
                  trailing: IconButton(
                    tooltip: _t('Add hook', 'افزودن هوک'),
                    onPressed: _definitions.isEmpty ? null : () => _hook(),
                    icon: const Icon(Icons.add),
                  ),
                ),
                for (var i = 0; i < _hooks.length; i++)
                  ListTile(
                    title: Text('${_hooks[i].variableId} · ${_hooks[i].hook}'),
                    subtitle: Text('${_hooks[i].parameters}'),
                    onTap: () => _hook(i),
                    trailing: IconButton(
                      onPressed: () => setState(() => _hooks.removeAt(i)),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
                const Divider(),
                ListTile(
                  title: Text(_t('Rules', 'قواعد')),
                  trailing: IconButton(
                    tooltip: _t('Add rule', 'افزودن قاعده'),
                    onPressed: _definitions.isEmpty ? null : () => _rule(),
                    icon: const Icon(Icons.add),
                  ),
                ),
                for (final rule in _rules)
                  ListTile(
                    title: Text(rule.id),
                    subtitle: Text(
                      '${rule.signal ?? _t('On value change', 'هنگام تغییر مقدار')} · ${rule.conditions.length} / ${rule.actions.length}',
                    ),
                    onTap: () => _rule(rule),
                    trailing: IconButton(
                      tooltip: _t('Delete', 'حذف'),
                      onPressed: () => setState(() => _rules.remove(rule)),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(_t('Cancel', 'لغو')),
      ),
      FilledButton(onPressed: _apply, child: Text(_t('Apply', 'اعمال'))),
    ],
  );
}

class _HookDialog extends StatefulWidget {
  const _HookDialog({
    required this.definitions,
    required this.registry,
    this.existing,
  });
  final List<VariableDefinition> definitions;
  final VariableHookRegistry registry;
  final VariableHookBinding? existing;
  @override
  State<_HookDialog> createState() => _HookDialogState();
}

class _HookDialogState extends State<_HookDialog> {
  late String variable =
      widget.existing?.variableId ?? widget.definitions.first.id;
  late String hook = widget.existing?.hook ?? widget.registry.schemas.first.id;
  late final values = <String, String>{
    for (final entry
        in widget.existing?.parameters.entries ??
            const <MapEntry<String, Object>>[])
      entry.key: '${entry.value}',
  };
  String? error;

  @override
  Widget build(BuildContext context) {
    final schema = widget.registry.schemas
        .where((s) => s.id == hook)
        .firstOrNull;
    return AlertDialog(
      title: Text(_t('Variable hook', 'هوک متغیر')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: variable,
                items: [
                  for (final d in widget.definitions)
                    DropdownMenuItem(value: d.id, child: Text(d.name)),
                ],
                onChanged: (v) => setState(() => variable = v!),
              ),
              DropdownButtonFormField<String>(
                initialValue: schema == null ? null : hook,
                items: [
                  for (final s in widget.registry.schemas)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text('${s.id} · ${s.before ? 'before' : 'after'}'),
                    ),
                ],
                onChanged: (v) => setState(() {
                  hook = v!;
                  values.clear();
                }),
              ),
              if (schema != null)
                for (final entry in schema.parameters.entries)
                  TextFormField(
                    key: ValueKey((hook, entry.key)),
                    initialValue: values[entry.key] ?? '',
                    decoration: InputDecoration(
                      labelText: '${entry.key} · ${entry.value.name}',
                    ),
                    onChanged: (v) => values[entry.key] = v,
                  ),
              if (error != null) Text(error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_t('Cancel', 'لغو')),
        ),
        FilledButton(
          onPressed: () {
            try {
              if (schema == null) {
                throw const VariableError('hook', 'Unknown hook.');
              }
              final binding = VariableHookBinding(variable, hook, {
                for (final entry in schema.parameters.entries)
                  entry.key: _parse(values[entry.key] ?? '', entry.value),
              });
              widget.registry.install(
                VariableStore(widget.definitions),
                binding,
              );
              Navigator.pop(context, binding);
            } on Object catch (e) {
              setState(() => error = '$e');
            }
          },
          child: Text(_t('Save', 'ذخیره')),
        ),
      ],
    );
  }
}

class _DefinitionDialog extends StatefulWidget {
  const _DefinitionDialog({required this.id, this.existing});
  final String id;
  final VariableDefinition? existing;
  @override
  State<_DefinitionDialog> createState() => _DefinitionDialogState();
}

class _DefinitionDialogState extends State<_DefinitionDialog> {
  late String name = widget.existing?.name ?? '';
  late String template = widget.existing?.entityTemplate ?? '';
  late String value = '${widget.existing?.defaultValue ?? 0}';
  late String min = '${widget.existing?.min ?? ''}';
  late String max = '${widget.existing?.max ?? ''}';
  late String length = '${widget.existing?.maxLength ?? ''}';
  late String writers = widget.existing?.writers?.join(',') ?? '';
  late VariableScope scope = widget.existing?.scope ?? VariableScope.game;
  late VariableType type = widget.existing?.type ?? VariableType.integer;
  String? error;

  void save() {
    try {
      final d = VariableDefinition(
        id: widget.id,
        name: name.trim(),
        scope: scope,
        type: type,
        defaultValue: _parse(value, type),
        entityTemplate: scope == VariableScope.entity ? template.trim() : null,
        min:
            (type != VariableType.integer && type != VariableType.decimal) ||
                min.trim().isEmpty
            ? null
            : num.parse(min),
        max:
            (type != VariableType.integer && type != VariableType.decimal) ||
                max.trim().isEmpty
            ? null
            : num.parse(max),
        maxLength: type != VariableType.string || length.trim().isEmpty
            ? null
            : int.parse(length),
        writers: writers.trim().isEmpty
            ? null
            : writers
                  .split(',')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toSet(),
      );
      Navigator.pop(context, d);
    } on Object catch (e) {
      setState(() => error = '$e');
    }
  }

  Widget field(String label, String initial, ValueChanged<String> change) =>
      TextFormField(
        initialValue: initial,
        decoration: InputDecoration(labelText: label),
        onChanged: change,
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_t('Variable definition', 'تعریف متغیر')),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.id),
            field(_t('Name', 'نام'), name, (v) => name = v),
            DropdownButtonFormField<VariableScope>(
              initialValue: scope,
              decoration: InputDecoration(labelText: _t('Scope', 'دامنه')),
              items: [
                for (final s in VariableScope.values)
                  DropdownMenuItem(value: s, child: Text(s.name)),
              ],
              onChanged: (v) => setState(() => scope = v!),
            ),
            if (scope == VariableScope.entity)
              field(
                _t('Entity template', 'الگوی موجودیت'),
                template,
                (v) => template = v,
              ),
            DropdownButtonFormField<VariableType>(
              initialValue: type,
              decoration: InputDecoration(labelText: _t('Type', 'نوع')),
              items: [
                for (final t in VariableType.values)
                  DropdownMenuItem(value: t, child: Text(t.name)),
              ],
              onChanged: (v) => setState(() => type = v!),
            ),
            field(
              _t('Default value', 'مقدار پیش‌فرض'),
              value,
              (v) => value = v,
            ),
            if (type == VariableType.integer ||
                type == VariableType.decimal) ...[
              field(_t('Minimum', 'حداقل'), min, (v) => min = v),
              field(_t('Maximum', 'حداکثر'), max, (v) => max = v),
            ],
            if (type == VariableType.string)
              field(
                _t('Maximum length', 'حداکثر طول'),
                length,
                (v) => length = v,
              ),
            field(
              _t(
                'Allowed writers, comma separated',
                'نویسنده‌های مجاز با ویرگول',
              ),
              writers,
              (v) => writers = v,
            ),
            if (error != null) Text(error!),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(_t('Cancel', 'لغو')),
      ),
      FilledButton(onPressed: save, child: Text(_t('Save', 'ذخیره'))),
    ],
  );
}

class _RuleDialog extends StatefulWidget {
  const _RuleDialog({
    required this.id,
    required this.definitions,
    required this.entities,
    this.existing,
  });
  final String id;
  final VariableRule? existing;
  final List<VariableDefinition> definitions;
  final List<LevelEntity> entities;
  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  late String signal = widget.existing?.signal ?? '';
  late final conditions = List<VariableCondition>.of(
    widget.existing?.conditions ?? [],
  );
  late final actions = List<VariableAction>.of(widget.existing?.actions ?? []);
  String? error;

  Future<void> clause(bool condition, [int? index]) async {
    final result = await showDialog<Object>(
      context: context,
      builder: (_) => _ClauseDialog(
        condition: condition,
        definitions: widget.definitions,
        entities: widget.entities,
        initial: index == null
            ? null
            : condition
            ? conditions[index]
            : actions[index],
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (result is VariableCondition) {
        if (index == null) {
          conditions.add(result);
        } else {
          conditions[index] = result;
        }
      } else if (result is VariableAction) {
        if (index == null) {
          actions.add(result);
        } else {
          actions[index] = result;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.id),
    content: SizedBox(
      width: 540,
      height: 380,
      child: ListView(
        children: [
          TextFormField(
            initialValue: signal,
            decoration: InputDecoration(
              labelText: _t('Signal name (optional)', 'نام سیگنال (اختیاری)'),
              helperText: _t(
                'Leave empty to react to value changes.',
                'برای واکنش به تغییر مقدار خالی بگذارید.',
              ),
            ),
            onChanged: (value) => signal = value.trim(),
          ),
          for (final condition in [true, false]) ...[
            ListTile(
              title: Text(
                condition
                    ? _t('Conditions (all)', 'شرط‌ها (همه)')
                    : _t('Actions', 'کنش‌ها'),
              ),
              trailing: IconButton(
                onPressed: () => clause(condition),
                icon: const Icon(Icons.add),
              ),
            ),
            if (condition)
              for (var i = 0; i < conditions.length; i++)
                ListTile(
                  title: Text(
                    '${conditions[i].reference.id} ${conditions[i].comparison.name} ${conditions[i].value}',
                  ),
                  subtitle: Text(conditions[i].reference.entityName ?? ''),
                  onTap: () => clause(true, i),
                  trailing: IconButton(
                    onPressed: () => setState(() => conditions.removeAt(i)),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
            if (!condition)
              for (var i = 0; i < actions.length; i++)
                ListTile(
                  title: Text(
                    '${actions[i].reference.id} ${actions[i].operation.name} ${actions[i].value ?? ''}',
                  ),
                  subtitle: Text(actions[i].reference.entityName ?? ''),
                  onTap: () => clause(false, i),
                  trailing: IconButton(
                    onPressed: () => setState(() => actions.removeAt(i)),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
          ],
          if (error != null) Text(error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(_t('Cancel', 'لغو')),
      ),
      FilledButton(
        onPressed: () {
          try {
            Navigator.pop(
              context,
              VariableRule(
                id: widget.id,
                signal: signal.isEmpty ? null : signal,
                conditions: conditions,
                actions: actions,
              ),
            );
          } on Object catch (e) {
            setState(() => error = '$e');
          }
        },
        child: Text(_t('Save', 'ذخیره')),
      ),
    ],
  );
}

class _ClauseDialog extends StatefulWidget {
  const _ClauseDialog({
    required this.condition,
    required this.definitions,
    required this.entities,
    this.initial,
  });
  final bool condition;
  final List<VariableDefinition> definitions;
  final List<LevelEntity> entities;
  final Object? initial;
  @override
  State<_ClauseDialog> createState() => _ClauseDialogState();
}

class _ClauseDialogState extends State<_ClauseDialog> {
  late final reference = widget.initial is VariableCondition
      ? (widget.initial as VariableCondition).reference
      : widget.initial is VariableAction
      ? (widget.initial as VariableAction).reference
      : null;
  late String id = reference?.id ?? widget.definitions.first.id;
  late String? entity = reference?.entityName;
  late VariableComparison comparison = widget.initial is VariableCondition
      ? (widget.initial as VariableCondition).comparison
      : VariableComparison.equal;
  late VariableOperation operation = widget.initial is VariableAction
      ? (widget.initial as VariableAction).operation
      : VariableOperation.set;
  late String value =
      '${widget.initial is VariableCondition
          ? (widget.initial as VariableCondition).value
          : widget.initial is VariableAction
          ? (widget.initial as VariableAction).value ?? ''
          : ''}';
  String? error;
  VariableDefinition get definition =>
      widget.definitions.firstWhere((d) => d.id == id);
  List<String> get targets => [
    for (final e in widget.entities)
      if (e.name != null &&
          e.variableBinding?.template == definition.entityTemplate)
        e.name!,
  ];

  void save() {
    try {
      if (definition.scope == VariableScope.entity &&
          !targets.contains(entity)) {
        throw const FormatException(
          'Select a named entity with the matching template.',
        );
      }
      final ref = VariableReference(
        id,
        entityName: definition.scope == VariableScope.entity ? entity : null,
      );
      if (widget.condition) {
        final v = _parse(value, definition.type);
        Navigator.pop(context, VariableCondition(ref, comparison, v));
      } else {
        Object? v;
        if (operation == VariableOperation.set) {
          v = definition.validate(_parse(value, definition.type));
        }
        if (operation == VariableOperation.increment ||
            operation == VariableOperation.decrement) {
          v = _parse(value, definition.type);
        }
        Navigator.pop(context, VariableAction(ref, operation, value: v));
      }
    } on Object catch (e) {
      setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final numeric =
        definition.type == VariableType.integer ||
        definition.type == VariableType.decimal;
    final comparisons = numeric
        ? VariableComparison.values
        : [VariableComparison.equal, VariableComparison.notEqual];
    final operations = [
      VariableOperation.set,
      if (numeric) ...[
        VariableOperation.increment,
        VariableOperation.decrement,
      ],
      if (definition.type == VariableType.boolean) VariableOperation.toggle,
    ];
    return AlertDialog(
      title: Text(
        widget.condition ? _t('Condition', 'شرط') : _t('Action', 'کنش'),
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: id,
                decoration: InputDecoration(labelText: _t('Variable', 'متغیر')),
                items: [
                  for (final d in widget.definitions)
                    DropdownMenuItem(value: d.id, child: Text(d.name)),
                ],
                onChanged: (v) => setState(() {
                  id = v!;
                  value = '${definition.defaultValue}';
                  entity = null;
                  comparison = VariableComparison.equal;
                  operation = VariableOperation.set;
                }),
              ),
              if (definition.scope == VariableScope.entity)
                DropdownButtonFormField<String>(
                  key: ValueKey(('entity', id)),
                  initialValue: targets.contains(entity) ? entity : null,
                  decoration: InputDecoration(
                    labelText: _t('Entity', 'موجودیت'),
                  ),
                  items: [
                    for (final n in targets.toSet())
                      DropdownMenuItem(value: n, child: Text(n)),
                  ],
                  onChanged: (v) => setState(() => entity = v),
                ),
              if (widget.condition)
                DropdownButtonFormField<VariableComparison>(
                  key: ValueKey(('comparison', id)),
                  initialValue: comparisons.contains(comparison)
                      ? comparison
                      : VariableComparison.equal,
                  items: [
                    for (final c in comparisons)
                      DropdownMenuItem(value: c, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => comparison = v!),
                )
              else
                DropdownButtonFormField<VariableOperation>(
                  key: ValueKey(('operation', id)),
                  initialValue: operations.contains(operation)
                      ? operation
                      : VariableOperation.set,
                  items: [
                    for (final op in operations)
                      DropdownMenuItem(value: op, child: Text(op.name)),
                  ],
                  onChanged: (v) => setState(() => operation = v!),
                ),
              if (widget.condition || operation != VariableOperation.toggle)
                TextFormField(
                  key: ValueKey(('value', id)),
                  initialValue: value,
                  decoration: InputDecoration(labelText: _t('Value', 'مقدار')),
                  onChanged: (v) => value = v,
                ),
              if (error != null) Text(error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_t('Cancel', 'لغو')),
        ),
        FilledButton(onPressed: save, child: Text(_t('Save', 'ذخیره'))),
      ],
    );
  }
}

/// Edits one entity's template and its initial value overrides.
class VariableBindingDialog extends StatefulWidget {
  const VariableBindingDialog({
    super.key,
    required this.program,
    required this.entity,
  });
  final VariableProgram program;
  final LevelEntity entity;
  @override
  State<VariableBindingDialog> createState() => _VariableBindingDialogState();
}

class _VariableBindingDialogState extends State<VariableBindingDialog> {
  late String? template = widget.entity.variableBinding?.template;
  late final values = <String, String>{
    for (final e
        in widget.entity.variableBinding?.overrides.entries ??
            const <MapEntry<String, Object>>[])
      e.key: '${e.value}',
  };
  String? error;

  @override
  Widget build(BuildContext context) {
    final templates = {
      for (final d in widget.program.definitions)
        if (d.entityTemplate != null) d.entityTemplate!,
    };
    return AlertDialog(
      title: Text(_t('Entity variables', 'متغیرهای موجودیت')),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: templates.contains(template) ? template : '',
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(_t('No template', 'بدون الگو')),
                  ),
                  for (final t in templates)
                    DropdownMenuItem(value: t, child: Text(t)),
                ],
                onChanged: (v) => setState(() {
                  template = v;
                  values.clear();
                }),
              ),
              for (final d in widget.program.definitions.where(
                (d) =>
                    d.entityTemplate == template &&
                    template != null &&
                    template!.isNotEmpty,
              ))
                TextFormField(
                  key: ValueKey(d.id),
                  initialValue: values[d.id] ?? '',
                  decoration: InputDecoration(
                    labelText: '${d.name} (${d.defaultValue})',
                  ),
                  onChanged: (v) => values[d.id] = v,
                ),
              if (error != null) Text(error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_t('Cancel', 'لغو')),
        ),
        FilledButton(
          onPressed: () {
            try {
              final binding = template == null || template!.isEmpty
                  ? null
                  : VariableBinding(
                      template!,
                      overrides: {
                        for (final d in widget.program.definitions)
                          if (d.entityTemplate == template &&
                              (values[d.id]?.isNotEmpty ?? false))
                            d.id: d.validate(_parse(values[d.id]!, d.type)),
                      },
                    );
              Navigator.pop(context, (binding: binding));
            } on Object catch (e) {
              setState(() => error = '$e');
            }
          },
          child: Text(_t('Apply', 'اعمال')),
        ),
      ],
    );
  }
}

/// Inspectors are mounted only during playtest. Edits affect the preview world.
class VariableLivePanel extends StatefulWidget {
  const VariableLivePanel({super.key, required this.world});
  final World world;

  @override
  State<VariableLivePanel> createState() => _VariableLivePanelState();
}

class _VariableLivePanelState extends State<VariableLivePanel> {
  final _subscriptions = <(VariableAddress, int?), VariableSubscription>{};
  final _history = <String>[];
  Timer? _timer;
  String? _error;

  VariableStore get store => widget.world.variables!;

  @override
  void initState() {
    super.initState();
    _sync();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      _sync();
      setState(() {});
    });
  }

  void _sync() {
    final active = <(VariableAddress, int?)>{
      for (final row in store.snapshot(VariableScope.values.toSet()))
        (
          VariableAddress(row['id']! as String, entity: row['entity'] as int?),
          row['entity'] == null
              ? null
              : widget.world.generationOf(row['entity']! as int),
        ),
    };
    for (final key in _subscriptions.keys.toList()) {
      if (!active.contains(key)) _subscriptions.remove(key)!.cancel();
    }
    for (final key in active) {
      _subscriptions.putIfAbsent(
        key,
        () => store.listen(key.$1, (change) {
          _history.insert(
            0,
            '${widget.world.tick} · ${change.address.id}'
            '${change.address.entity == null ? '' : ' [${change.address.entity}]'}'
            ' · ${change.oldValue} → ${change.newValue} · ${change.source}'
            ' · #${change.correlationId ?? '-'}'
            '${change.causeId == null ? '' : ' ← #${change.causeId}'}',
          );
          if (_history.length > 100) _history.removeLast();
        }),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final sub in _subscriptions.values) {
      sub.cancel();
    }
    super.dispose();
  }

  Future<void> _edit(VariableAddress address) async {
    final definition = store.definition(address.id);
    var value = '${store.read(address)}';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(definition.name),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: value,
                  onChanged: (v) => value = v,
                  decoration: InputDecoration(
                    labelText: _t('Live value', 'مقدار زنده'),
                  ),
                ),
                Text('${_t('Default', 'پیش‌فرض')}: ${definition.defaultValue}'),
                Text(
                  '${_t('Runtime dependencies', 'وابستگی‌های زمان اجرا')}: ${store.inspect(address.id)}',
                ),
                for (final rule in widget.world.variableRules)
                  if (rule.conditions.any(
                        (c) => c.reference.id == address.id,
                      ) ||
                      rule.actions.any((a) => a.reference.id == address.id))
                    Text(
                      '${rule.id} · ${rule.signal ?? _t('value change', 'تغییر مقدار')}',
                    ),
                Text(
                  _t(
                    'Custom code references are unknown.',
                    'ارجاع‌های کد سفارشی نامشخص هستند.',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_t('Cancel', 'لغو')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_t('Apply', 'اعمال')),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    try {
      store.write(address, _parse(value, definition.type), source: 'studio');
      setState(() => _error = null);
    } on Object catch (e) {
      setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = store.snapshot(VariableScope.values.toSet());
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: _t('Live values', 'مقادیر زنده')),
              Tab(text: _t('Change history', 'تاریخچهٔ تغییر')),
            ],
          ),
          if (_error != null) Text(_error!),
          Expanded(
            child: TabBarView(
              children: [
                ListView(
                  children: [
                    for (final row in rows.take(500))
                      ListTile(
                        dense: true,
                        title: Text(
                          '${store.definition(row['id']! as String).name}'
                          '${row['entity'] == null ? '' : ' [${row['entity']}]'} = ${row['value']}',
                        ),
                        onTap: () => _edit(
                          VariableAddress(
                            row['id']! as String,
                            entity: row['entity'] as int?,
                          ),
                        ),
                      ),
                  ],
                ),
                ListView(children: [for (final entry in _history) Text(entry)]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
