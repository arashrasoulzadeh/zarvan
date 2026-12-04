import 'dart:convert';

import 'package:zarvan_core/zarvan_core.dart' show LevelEntity;
import 'package:zarvan_schema/zarvan_schema.dart';
import 'package:flutter/material.dart';
import 'package:zarvan_ui/zarvan_ui.dart';

import '../assets/asset_index.dart';
import '../assets/atlas_view.dart';
import '../level/level_editor.dart';
import 'entity_inspector.dart';
import '../prefs/strings.dart';
import '../plugins/studio_plugins.dart';

/// The property panel for the selected entity. One control per schema field,
/// chosen by the field's type. A value the schema rejects is shown under its
/// field and changes nothing. Components the engine has no schema for are shown
/// as read-only JSON.
class InspectorPanel extends StatefulWidget {
  final LevelEditor editor;

  /// Called after an edit lands, so the level view can redraw.
  final VoidCallback onChanged;

  /// The project's folder and assets. When both are given, a `sprite` component gets
  /// a "Pick sprite" button that chooses from the declared atlases.
  final String? projectRoot;
  final AssetIndex? assets;
  final double width;
  final String? focusComponent;
  final String? focusField;
  final int focusRequest;

  const InspectorPanel({
    super.key,
    required this.editor,
    required this.onChanged,
    this.projectRoot,
    this.assets,
    this.width = 300,
    this.focusComponent,
    this.focusField,
    this.focusRequest = 0,
  });

  @override
  State<InspectorPanel> createState() => _InspectorPanelState();
}

class _InspectorPanelState extends State<InspectorPanel> {
  /// Rejection messages by "component.field", cleared when that field next succeeds.
  final Map<String, String> _errors = {};
  final Map<String, GlobalKey> _componentKeys = {};
  final Map<String, GlobalKey> _fieldKeys = {};

  @override
  void initState() {
    super.initState();
    _scheduleComponentFocus();
  }

  @override
  void didUpdateWidget(covariant InspectorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusRequest != widget.focusRequest ||
        oldWidget.focusComponent != widget.focusComponent ||
        oldWidget.focusField != widget.focusField) {
      _scheduleComponentFocus();
    }
  }

  void _scheduleComponentFocus() {
    final name = widget.focusComponent;
    if (name == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target =
          _fieldKeys['$name.${widget.focusField}']?.currentContext ??
          _componentKeys[name]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: 0.15,
          duration: const Duration(milliseconds: 180),
        );
      }
    });
  }

  void _set(String component, String field, Object? value) {
    final error = EntityInspector(
      widget.editor,
    ).setField(component: component, field: field, value: value);
    setState(() {
      final key = '$component.$field';
      if (error == null) {
        _errors.remove(key);
      } else {
        _errors[key] = error;
      }
    });
    if (error == null) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final components = EntityInspector(widget.editor).components();
    final selected = widget.editor.selected;

    return SizedBox(
      width: widget.width,
      child: selected == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(StudioStrings.t('inspector.none')),
              ),
            )
          : SingleChildScrollView(
              key: const Key('inspector'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    context.zarvanUi.textField(
                      key: ValueKey(
                        'inspector-entity-name-${identityHashCode(selected)}-${selected.name ?? ''}',
                      ),
                      initialValue: selected.name ?? '',
                      prefixIcon: Icons.layers_outlined,
                      labelText: 'Entity name',
                      hintText: 'Unnamed entity',
                      onSubmitted: (value) {
                        final name = value.trim();
                        widget.editor.renameEntity(
                          selected,
                          name.isEmpty ? null : name,
                        );
                        widget.onChanged();
                      },
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: KeyedSubtree(
                            key: const Key('inspector-entity-visible'),
                            child: context.zarvanUi.toggle(
                              label: 'Visible',
                              value: widget.editor.isEntityVisible(selected),
                              onChanged: (value) {
                                widget.editor.setEntityVisible(selected, value);
                                widget.onChanged();
                              },
                            ),
                          ),
                        ),
                        Expanded(
                          child: KeyedSubtree(
                            key: const Key('inspector-entity-locked'),
                            child: context.zarvanUi.toggle(
                              label: 'Locked',
                              value: widget.editor.isEntityLocked(selected),
                              onChanged: (value) {
                                widget.editor.setEntityLocked(selected, value);
                                widget.onChanged();
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                    _layerSelector(context, selected),
                    const Divider(height: 16),
                    for (final component in components)
                      KeyedSubtree(
                        key: _componentKeys.putIfAbsent(
                          component.name,
                          GlobalKey.new,
                        ),
                        child: _componentSection(component),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _layerSelector(BuildContext context, LevelEntity entity) {
    final values = <int>[];
    for (final entry in entity.components.entries) {
      final schema = StudioPlugins.schemas[entry.key];
      final field = schema?.fields
          .where(
            (field) => field.name == 'zIndex' && field.type == FieldType.int,
          )
          .firstOrNull;
      if (field == null) continue;
      final rawZIndex = entry.value['zIndex'];
      final defaultZIndex = field.defaultValue;
      values.add(
        rawZIndex is num
            ? rawZIndex.toInt()
            : defaultZIndex is num
            ? defaultZIndex.toInt()
            : 0,
      );
    }
    final supportsDrawOrder = values.isNotEmpty;
    final current =
        supportsDrawOrder && values.every((value) => value == values.first)
        ? values.first
        : null;
    final options = <ZarvanOption<int?>>[
      if (supportsDrawOrder && current == null)
        const ZarvanOption(value: null, label: 'Mixed draw order'),
      if (current != null && ![-100, 0, 100].contains(current))
        ZarvanOption(value: current, label: 'Custom · $current'),
      const ZarvanOption(value: -100, label: 'Background · -100'),
      const ZarvanOption(value: 0, label: 'World · 0'),
      const ZarvanOption(value: 100, label: 'Foreground · 100'),
      if (!supportsDrawOrder)
        const ZarvanOption(value: null, label: 'No render layer'),
    ];
    return context.zarvanUi.select<int?>(
      value: current,
      label: 'Layer',
      options: options,
      onChanged: (value) {
        if (value == null) return;
        widget.editor.setEntityZIndex(entity, value);
        widget.onChanged();
      },
      enabled: supportsDrawOrder,
    );
  }

  Future<void> _pickSprite(InspectedComponent component) async {
    final picked = await showSpritePicker(
      context,
      projectRoot: widget.projectRoot!,
      index: widget.assets!,
      currentAtlas: component.json['atlasId'] as String?,
      currentRegion: component.json['region'] as String?,
    );
    if (picked == null) return;
    _set('sprite', 'atlasId', picked.$1);
    _set('sprite', 'region', picked.$2);
  }

  Future<void> _editStructuredField(
    InspectedComponent component,
    FieldSchema field,
    Object? current,
  ) async {
    final initial = current ?? _newValueForSchema(field);
    final result = await showDialog<Object?>(
      context: context,
      builder: (context) => _StructuredFieldDialog(
        key: Key('structured-editor-${component.name}.${field.name}'),
        component: component.name,
        field: field,
        value: initial,
      ),
    );
    if (result == null || !mounted) return;
    _set(component.name, field.name, result);
  }

  Widget _componentSection(InspectedComponent component) {
    final schema = component.schema;
    return ExpansionTile(
      key: Key('component-${component.name}'),
      initiallyExpanded: true,
      title: Text(component.name),
      childrenPadding: const EdgeInsets.only(left: 12, right: 12, bottom: 8),
      children: schema == null
          ? [
              Text(
                'No schema for this component, so it is shown read-only.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              SelectableText(jsonEncode(component.json)),
            ]
          : [
              if (component.name == 'sprite' &&
                  widget.assets != null &&
                  widget.projectRoot != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: KeyedSubtree(
                    key: const Key('pick-sprite'),
                    child: context.zarvanUi.button(
                      variant: ZarvanActionVariant.secondary,
                      icon: Icons.image_search,
                      onPressed: () => _pickSprite(component),
                      child: Text(StudioStrings.t('inspector.pickSprite')),
                    ),
                  ),
                ),
              ..._componentFieldRows(component),
            ],
    );
  }

  List<Widget> _componentFieldRows(InspectedComponent component) {
    final fields = component.schema!.fields;
    final rows = <Widget>[];
    var index = 0;
    while (index < fields.length) {
      final field = fields[index];
      final pairNames = field.name == 'x'
          ? const ('x', 'y')
          : field.name == 'width'
          ? const ('width', 'height')
          : null;
      final canPair =
          widget.width >= 300 &&
          pairNames != null &&
          index + 1 < fields.length &&
          fields[index + 1].name == pairNames.$2 &&
          field.type != FieldType.object &&
          field.type != FieldType.list &&
          field.type != FieldType.bool &&
          fields[index + 1].type != FieldType.object &&
          fields[index + 1].type != FieldType.list &&
          fields[index + 1].type != FieldType.bool;
      if (canPair) {
        rows.add(
          Row(
            children: [
              Expanded(child: _keyedFieldRow(component, field)),
              const SizedBox(width: 8),
              Expanded(child: _keyedFieldRow(component, fields[index + 1])),
            ],
          ),
        );
        index += 2;
      } else {
        rows.add(_keyedFieldRow(component, field));
        index++;
      }
    }
    return rows;
  }

  Widget _keyedFieldRow(InspectedComponent component, FieldSchema field) =>
      KeyedSubtree(
        key: _fieldKeys.putIfAbsent(
          '${component.name}.${field.name}',
          GlobalKey.new,
        ),
        child: _fieldRow(component, field),
      );

  Widget _fieldRow(InspectedComponent component, FieldSchema field) {
    final key = '${component.name}.${field.name}';
    final current = component.json[field.name] ?? field.defaultValue;
    final error = _errors[key];
    final custom = StudioPlugins.fieldEditorFor(component.name, field.name);
    final Widget control = custom != null
        ? custom(
            context,
            FieldEditorContext(
              component: component.name,
              field: field,
              value: current,
              set: (v) => _set(component.name, field.name, v),
            ),
          )
        : switch (field.type) {
            FieldType.bool => context.zarvanUi.switchControl(
              key: Key('field-$key'),
              label: field.name,
              value: current == true,
              onChanged: (v) => _set(component.name, field.name, v),
            ),
            FieldType.enumeration => KeyedSubtree(
              key: Key('field-$key'),
              child: context.zarvanUi.select<String?>(
                value: field.options.contains(current)
                    ? current as String
                    : null,
                options: [
                  for (final option in field.options)
                    ZarvanOption<String?>(value: option, label: option),
                ],
                onChanged: (value) {
                  if (value != null) _set(component.name, field.name, value);
                },
              ),
            ),
            FieldType.list || FieldType.object => KeyedSubtree(
              key: Key('field-$key'),
              child: context.zarvanUi.button(
                variant: ZarvanActionVariant.secondary,
                onPressed: () =>
                    _editStructuredField(component, field, current),
                icon: Icons.data_object,
                child: Text(
                  'Edit ${current is List
                      ? '${current.length} items'
                      : current is Map
                      ? '${current.length} keys'
                      : 'JSON'}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            _ => _TextFieldRow(
              fieldKey: Key('field-$key'),
              field: field,
              initialText: _asText(current, field.type),
              onSubmit: (text) {
                final parsed = parseFieldText(field, text);
                if (parsed.error != null) {
                  setState(() => _errors[key] = parsed.error!);
                  return;
                }
                _set(component.name, field.name, parsed.value);
              },
            ),
          };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(field.name)),
              Flexible(child: control),
            ],
          ),
          if (error != null)
            Text(
              error,
              key: Key('error-$key'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
        ],
      ),
    );
  }

  /// The text a text field starts with: vectors as "x, y", everything else as
  /// its plain value.
  String _asText(Object? value, FieldType type) {
    if (value == null) return '';
    if (type == FieldType.vector2 && value is List) return value.join(', ');
    return value.toString();
  }
}

class _StructuredFieldDialog extends StatefulWidget {
  final String component;
  final FieldSchema field;
  final Object? value;

  const _StructuredFieldDialog({
    super.key,
    required this.component,
    required this.field,
    required this.value,
  });

  @override
  State<_StructuredFieldDialog> createState() => _StructuredFieldDialogState();
}

class _StructuredFieldDialogState extends State<_StructuredFieldDialog> {
  final List<_StructuredJsonValue> _items = [];
  final List<_JsonObjectEntry> _entries = [];
  String? _error;

  bool get _isObject => widget.field.type == FieldType.object;

  @override
  void initState() {
    super.initState();
    if (_isObject && widget.value is Map) {
      final properties = widget.field.propertiesFor(widget.value);
      for (final entry in (widget.value as Map).entries) {
        final name = '${entry.key}';
        _entries.add(
          _JsonObjectEntry(
            name,
            entry.value,
            schema: properties.where((field) => field.name == name).firstOrNull,
          ),
        );
      }
    } else if (!_isObject && widget.value is List) {
      for (final value in widget.value as List) {
        _items.add(_StructuredJsonValue(value, schema: widget.field.items));
      }
    }
    for (final property in widget.field.propertiesFor(widget.value)) {
      final present = _entries.any((entry) => entry.name.text == property.name);
      if (!present && (property.required || property.defaultValue != null)) {
        _entries.add(
          _JsonObjectEntry(
            property.name,
            _newValueForSchema(property),
            schema: property,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    for (final item in _items) {
      item.dispose();
    }
    for (final entry in _entries) {
      entry.dispose();
    }
    super.dispose();
  }

  void _addItem() => setState(() {
    _items.add(
      _StructuredJsonValue(
        _newValueForSchema(widget.field.items),
        schema: widget.field.items,
      ),
    );
    _error = null;
  });

  void _removeItem(int index) {
    setState(() {
      _items.removeAt(index).dispose();
      _error = null;
    });
  }

  void _moveItem(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _items.length) return;
    setState(() {
      final item = _items.removeAt(index);
      _items.insert(target, item);
    });
  }

  void _addEntry() {
    final names = _entries.map((entry) => entry.name.text).toSet();
    final nextSchema = widget.field
        .propertiesFor(_discriminatorValue())
        .where((field) => !names.contains(field.name))
        .firstOrNull;
    var suffix = _entries.length + 1;
    var name = nextSchema?.name ?? 'field$suffix';
    while (nextSchema == null && names.contains(name)) {
      name = 'field${++suffix}';
    }
    setState(() {
      _entries.add(
        _JsonObjectEntry(
          name,
          _newValueForSchema(nextSchema),
          schema: nextSchema ?? widget.field.values,
        ),
      );
      _error = null;
    });
  }

  void _removeEntry(int index) {
    setState(() {
      _entries.removeAt(index).dispose();
      _error = null;
    });
  }

  void _apply() {
    Object value;
    try {
      if (_isObject) {
        final object = <String, Object?>{};
        for (final entry in _entries) {
          final name = entry.name.text.trim();
          if (name.isEmpty) {
            throw const FormatException('Property names cannot be empty.');
          }
          if (object.containsKey(name)) {
            throw FormatException('Property "$name" is repeated.');
          }
          final schema = _schemaForProperty(name);
          try {
            object[name] = _decodeValue(entry.value, schema);
          } on FormatException catch (error) {
            throw FormatException('Property "$name": ${error.message}');
          }
        }
        value = object;
      } else {
        value = [
          for (var index = 0; index < _items.length; index++)
            _decodeItem(index),
        ];
      }
    } on FormatException catch (error) {
      setState(() => _error = error.message);
      return;
    }
    final validationError = widget.field.validate(value);
    if (validationError != null) {
      setState(() => _error = validationError);
      return;
    }
    Navigator.of(context).pop(value);
  }

  Object? _decodeItem(int index) {
    try {
      return _decodeValue(_items[index], widget.field.items);
    } on FormatException catch (error) {
      throw FormatException('Item ${index + 1}: ${error.message}');
    }
  }

  FieldSchema? _schemaForProperty(String name) {
    return widget.field
            .propertiesFor(_discriminatorValue())
            .where((field) => field.name == name)
            .firstOrNull ??
        widget.field.values;
  }

  Object? _discriminatorValue() {
    final discriminator = widget.field.discriminator;
    if (discriminator == null) return const <String, Object?>{};
    final entry = _entries
        .where((candidate) => candidate.name.text == discriminator)
        .firstOrNull;
    return entry == null
        ? const <String, Object?>{}
        : {discriminator: entry.value.controller.text};
  }

  void _syncVariantProperties() {
    final active = widget.field.propertiesFor(_discriminatorValue());
    final activeNames = active.map((field) => field.name).toSet();
    final variantNames = widget.field.variants.values
        .expand((fields) => fields)
        .map((field) => field.name)
        .toSet();
    for (var index = _entries.length - 1; index >= 0; index--) {
      final entry = _entries[index];
      if (variantNames.contains(entry.name.text) &&
          !activeNames.contains(entry.name.text)) {
        _entries.removeAt(index).dispose();
      }
    }
    final present = _entries.map((entry) => entry.name.text).toSet();
    for (final property in active) {
      if (present.contains(property.name) ||
          (!property.required && property.defaultValue == null)) {
        continue;
      }
      _entries.add(
        _JsonObjectEntry(
          property.name,
          _newValueForSchema(property),
          schema: property,
        ),
      );
    }
  }

  Future<void> _editNestedValue(
    _StructuredJsonValue value,
    FieldSchema schema,
    String label,
  ) async {
    Object? initial;
    try {
      initial = _decodeValue(value, schema);
    } on FormatException catch (error) {
      setState(() => _error = '$label: ${error.message}');
      return;
    }
    final result = await showDialog<Object?>(
      context: context,
      builder: (context) => _StructuredFieldDialog(
        key: ValueKey('nested-structured-$label'),
        component: widget.component,
        field: schema,
        value: initial,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      value.setValue(result, schema: schema);
      _error = null;
    });
  }

  Object? _decodeValue(_StructuredJsonValue value, FieldSchema? schema) {
    if (schema == null || value.kind == _StructuredJsonKind.nullValue) {
      return value.decode();
    }
    switch (schema.type) {
      case FieldType.int:
        final parsed = int.tryParse(value.controller.text.trim());
        if (parsed == null) {
          throw FormatException('${schema.name} must be a whole number.');
        }
        return parsed;
      case FieldType.double:
        final parsed = double.tryParse(value.controller.text.trim());
        if (parsed == null) {
          throw FormatException('${schema.name} must be a number.');
        }
        return parsed;
      case FieldType.vector2:
        final parsed = parseFieldText(schema, value.controller.text);
        if (parsed.error != null) throw FormatException(parsed.error!);
        return parsed.value;
      case FieldType.string:
      case FieldType.enumeration:
        return value.controller.text;
      case FieldType.bool:
        return value.booleanValue;
      case FieldType.list:
      case FieldType.object:
        return value.decode();
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _isObject ? _entries.length : _items.length;
    final noun = _isObject ? 'properties' : 'items';
    final id = '${widget.component}.${widget.field.name}';
    return AlertDialog(
      title: Text('Edit ${widget.component}.${widget.field.name}'),
      content: SizedBox(
        width: 560,
        height: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$count $noun · nested fields use their declared schema'),
            const SizedBox(height: 8),
            Expanded(child: _isObject ? _objectList() : _arrayList()),
            Align(
              alignment: Alignment.centerLeft,
              child: KeyedSubtree(
                key: Key('structured-add-$id'),
                child: context.zarvanUi.button(
                  variant: ZarvanActionVariant.secondary,
                  onPressed: _isObject ? _addEntry : _addItem,
                  icon: Icons.add,
                  child: Text(_isObject ? 'Add property' : 'Add item'),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(
                _error!,
                key: Key('structured-error-$id'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        context.zarvanUi.button(
          variant: ZarvanActionVariant.quiet,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        KeyedSubtree(
          key: Key('apply-structured-$id'),
          child: context.zarvanUi.button(
            variant: ZarvanActionVariant.primary,
            onPressed: _apply,
            child: const Text('Apply'),
          ),
        ),
      ],
    );
  }

  Widget _arrayList() => _items.isEmpty
      ? const Center(child: Text('No items yet. Add an item to begin.'))
      : ListView.separated(
          key: const Key('structured-list-items'),
          itemCount: _items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) => Row(
            key: ObjectKey(_items[index]),
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  context.zarvanUi.iconButton(
                    icon: Icons.keyboard_arrow_up,
                    tooltip: 'Move item up',
                    onPressed: index == 0 ? null : () => _moveItem(index, -1),
                  ),
                  context.zarvanUi.iconButton(
                    icon: Icons.keyboard_arrow_down,
                    tooltip: 'Move item down',
                    onPressed: index == _items.length - 1
                        ? null
                        : () => _moveItem(index, 1),
                  ),
                ],
              ),
              if (widget.field.items == null) ...[
                _kindPicker(_items[index], 'structured-item-kind-$index'),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _valueEditor(
                  _items[index],
                  Key('structured-item-$index'),
                  'Item ${index + 1}',
                  schema: widget.field.items,
                ),
              ),
              context.zarvanUi.iconButton(
                icon: Icons.delete_outline,
                tooltip: 'Remove item ${index + 1}',
                onPressed: () => _removeItem(index),
              ),
            ],
          ),
        );

  Widget _objectList() => _entries.isEmpty
      ? const Center(child: Text('No properties yet. Add a property to begin.'))
      : ListView.separated(
          key: const Key('structured-object-properties'),
          itemCount: _entries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final entry = _entries[index];
            final schema = _schemaForProperty(entry.name.text);
            return Row(
              key: ObjectKey(entry),
              children: [
                SizedBox(
                  width: 150,
                  child: widget.field.properties != null && schema != null
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Text(entry.name.text),
                        )
                      : context.zarvanUi.textField(
                          key: Key('structured-key-$index'),
                          controller: entry.name,
                          hintText: '',
                          labelText: 'Property',
                          onChanged: (_) => setState(() => _error = null),
                        ),
                ),
                const SizedBox(width: 8),
                if (schema == null) ...[
                  _kindPicker(entry.value, 'structured-value-kind-$index'),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: _valueEditor(
                    entry.value,
                    Key('structured-value-$index'),
                    entry.name.text,
                    schema: schema,
                  ),
                ),
                context.zarvanUi.iconButton(
                  icon: Icons.delete_outline,
                  tooltip: 'Remove property ${entry.name.text}',
                  onPressed: () => _removeEntry(index),
                ),
              ],
            );
          },
        );

  Widget _kindPicker(_StructuredJsonValue value, String key) => SizedBox(
    width: 112,
    child: context.zarvanUi.select<_StructuredJsonKind>(
      key: Key(key),
      value: value.kind,
      options: [
        for (final kind in _StructuredJsonKind.values)
          ZarvanOption(value: kind, label: kind.label),
      ],
      onChanged: (kind) {
        if (kind == null) return;
        setState(() {
          value.changeKind(kind);
          _error = null;
        });
      },
    ),
  );

  Widget _valueEditor(
    _StructuredJsonValue value,
    Key key,
    String label, {
    FieldSchema? schema,
  }) {
    if (schema != null) {
      if (value.kind == _StructuredJsonKind.nullValue) {
        return context.zarvanUi.button(
          variant: ZarvanActionVariant.quiet,
          onPressed: () => setState(() {
            value.setValue(_newValueForSchema(schema), schema: schema);
            _error = null;
          }),
          child: const Text('Set value'),
        );
      }
      return switch (schema.type) {
        FieldType.bool => context.zarvanUi.switchControl(
          key: key,
          label: label,
          value: value.booleanValue,
          onChanged: (enabled) => setState(() {
            value.setValue(enabled, schema: schema);
            _error = null;
          }),
        ),
        FieldType.enumeration => context.zarvanUi.select<String?>(
          key: key,
          value: schema.options.contains(value.controller.text)
              ? value.controller.text
              : null,
          options: [
            for (final option in schema.options)
              ZarvanOption<String?>(value: option, label: option),
          ],
          onChanged: (option) {
            if (option == null) return;
            setState(() {
              value.setValue(option, schema: schema);
              if (schema.name == widget.field.discriminator) {
                _syncVariantProperties();
              }
              _error = null;
            });
          },
        ),
        FieldType.list || FieldType.object => KeyedSubtree(
          key: key,
          child: context.zarvanUi.button(
            variant: ZarvanActionVariant.secondary,
            onPressed: () => _editNestedValue(value, schema, label),
            icon: Icons.account_tree_outlined,
            child: Text(_structuredSummary(value, schema)),
          ),
        ),
        _ => context.zarvanUi.textField(
          key: key,
          controller: value.controller,
          keyboardType:
              schema.type == FieldType.int ||
                  schema.type == FieldType.double ||
                  schema.type == FieldType.vector2
              ? const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                )
              : TextInputType.text,
          labelText: label,
          hintText: '',
          onChanged: (_) => setState(() => _error = null),
        ),
      };
    }
    return switch (value.kind) {
      _StructuredJsonKind.nullValue => const Align(
        alignment: Alignment.centerLeft,
        child: Text('null'),
      ),
      _StructuredJsonKind.boolean => Row(
        children: [
          Text(value.booleanValue ? 'true' : 'false'),
          context.zarvanUi.switchControl(
            key: key,
            label: label,
            value: value.booleanValue,
            onChanged: (enabled) => setState(() {
              value.booleanValue = enabled;
              _error = null;
            }),
          ),
        ],
      ),
      _StructuredJsonKind.number => context.zarvanUi.textField(
        key: key,
        controller: value.controller,
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        labelText: label,
        hintText: '',
        onChanged: (_) => setState(() => _error = null),
      ),
      _StructuredJsonKind.string => context.zarvanUi.textField(
        key: key,
        controller: value.controller,
        labelText: label,
        hintText: '',
        onChanged: (_) => setState(() => _error = null),
      ),
      _StructuredJsonKind.array || _StructuredJsonKind.object => TextField(
        key: key,
        controller: value.controller,
        minLines: 1,
        maxLines: 3,
        style: const TextStyle(fontFamily: 'monospace'),
        decoration: InputDecoration(
          isDense: true,
          border: const OutlineInputBorder(),
          labelText: '$label · JSON',
          alignLabelWithHint: true,
        ),
        onChanged: (_) => setState(() => _error = null),
      ),
    };
  }

  String _structuredSummary(_StructuredJsonValue value, FieldSchema schema) {
    try {
      final result = _decodeValue(value, schema);
      if (result is List) return 'Edit ${result.length} items';
      if (result is Map) return 'Edit ${result.length} fields';
    } on FormatException {
      return 'Fix structure';
    }
    return 'Edit structure';
  }
}

enum _StructuredJsonKind {
  nullValue('Null'),
  boolean('Boolean'),
  number('Number'),
  string('String'),
  array('List'),
  object('Object');

  const _StructuredJsonKind(this.label);
  final String label;
}

Object? _newValueForSchema(FieldSchema? schema) {
  if (schema == null) return null;
  if (schema.defaultValue != null) return schema.defaultValue;
  switch (schema.type) {
    case FieldType.int:
      return (schema.min ?? 0).toInt();
    case FieldType.double:
      return (schema.min ?? 0).toDouble();
    case FieldType.bool:
      return false;
    case FieldType.string:
      return '';
    case FieldType.enumeration:
      return schema.options.isEmpty ? '' : schema.options.first;
    case FieldType.vector2:
      return [0.0, 0.0];
    case FieldType.list:
      final itemSchema = schema.items;
      if (itemSchema == null || schema.minItems == null) {
        return <Object?>[];
      }
      return [
        for (var index = 0; index < schema.minItems!; index++)
          _newValueForSchema(itemSchema),
      ];
    case FieldType.object:
      final object = <String, Object?>{
        for (final property in schema.properties ?? const <FieldSchema>[])
          if (property.required || property.defaultValue != null)
            property.name: _newValueForSchema(property),
      };
      for (final property in schema.variantPropertiesFor(object)) {
        if (property.required || property.defaultValue != null) {
          object[property.name] = _newValueForSchema(property);
        }
      }
      return object;
  }
}

class _StructuredJsonValue {
  _StructuredJsonKind kind;
  final TextEditingController controller;
  bool booleanValue;

  _StructuredJsonValue(Object? value, {FieldSchema? schema})
    : kind = _kindFor(value, schema),
      controller = TextEditingController(text: _textFor(value, schema)),
      booleanValue = value == true;

  static _StructuredJsonKind _kindFor(Object? value, FieldSchema? schema) {
    if (value == null) return _StructuredJsonKind.nullValue;
    return switch (schema?.type) {
      FieldType.bool => _StructuredJsonKind.boolean,
      FieldType.int || FieldType.double => _StructuredJsonKind.number,
      FieldType.string ||
      FieldType.enumeration ||
      FieldType.vector2 => _StructuredJsonKind.string,
      FieldType.list => _StructuredJsonKind.array,
      FieldType.object => _StructuredJsonKind.object,
      null => switch (value) {
        bool() => _StructuredJsonKind.boolean,
        num() => _StructuredJsonKind.number,
        String() => _StructuredJsonKind.string,
        List() => _StructuredJsonKind.array,
        Map() => _StructuredJsonKind.object,
        _ => _StructuredJsonKind.string,
      },
    };
  }

  static String _textFor(Object? value, FieldSchema? schema) {
    if (schema?.type == FieldType.vector2 && value is List) {
      return value.join(', ');
    }
    return switch (value) {
      String text => text,
      List() || Map() => const JsonEncoder.withIndent('  ').convert(value),
      null || bool() => '',
      _ => value.toString(),
    };
  }

  void setValue(Object? next, {FieldSchema? schema}) {
    kind = _kindFor(next, schema);
    booleanValue = next == true;
    controller.text = _textFor(next, schema);
  }

  void changeKind(_StructuredJsonKind next) {
    kind = next;
    booleanValue = false;
    controller.text = switch (next) {
      _StructuredJsonKind.nullValue || _StructuredJsonKind.boolean => '',
      _StructuredJsonKind.number => '0',
      _StructuredJsonKind.string => '',
      _StructuredJsonKind.array => '[]',
      _StructuredJsonKind.object => '{}',
    };
  }

  Object? decode() => switch (kind) {
    _StructuredJsonKind.nullValue => null,
    _StructuredJsonKind.boolean => booleanValue,
    _StructuredJsonKind.number => _decodeNumber(),
    _StructuredJsonKind.string => controller.text,
    _StructuredJsonKind.array => _decodeCollection(isArray: true),
    _StructuredJsonKind.object => _decodeCollection(isArray: false),
  };

  num _decodeNumber() {
    final value = num.tryParse(controller.text.trim());
    if (value == null) throw const FormatException('Value must be a number.');
    return value;
  }

  Object _decodeCollection({required bool isArray}) {
    final value = jsonDecode(controller.text);
    if (isArray && value is List) return value;
    if (!isArray && value is Map) return Map<String, Object?>.from(value);
    throw FormatException(
      isArray ? 'Value must be a JSON list.' : 'Value must be a JSON object.',
    );
  }

  void dispose() => controller.dispose();
}

class _JsonObjectEntry {
  final TextEditingController name;
  final _StructuredJsonValue value;

  _JsonObjectEntry(String name, Object? value, {FieldSchema? schema})
    : name = TextEditingController(text: name),
      value = _StructuredJsonValue(value, schema: schema);

  void dispose() {
    name.dispose();
    value.dispose();
  }
}

/// A text field that applies its value when submitted, not on every keystroke, so
/// a half-typed number is never sent to the schema check.
class _TextFieldRow extends StatefulWidget {
  final Key fieldKey;
  final FieldSchema field;
  final String initialText;
  final ValueChanged<String> onSubmit;

  const _TextFieldRow({
    required this.fieldKey,
    required this.field,
    required this.initialText,
    required this.onSubmit,
  });

  @override
  State<_TextFieldRow> createState() => _TextFieldRowState();
}

class _TextFieldRowState extends State<_TextFieldRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 140,
      child: context.zarvanUi.textField(
        key: widget.fieldKey,
        controller: _controller,
        hintText: '',
        onSubmitted: widget.onSubmit,
      ),
    );
  }
}
