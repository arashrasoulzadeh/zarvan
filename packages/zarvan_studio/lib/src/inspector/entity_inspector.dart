import 'package:zarvan_core/zarvan_core.dart';

import '../level/level_editor.dart';
import '../plugins/studio_plugins.dart';
import '../prefs/strings.dart';

/// One component on the selected entity as the inspector shows it: its name,
/// its schema if the engine has one, and its current JSON.
class InspectedComponent {
  final String name;
  final ComponentSchema? schema;
  final Map<String, dynamic> json;

  const InspectedComponent({
    required this.name,
    required this.schema,
    required this.json,
  });
}

/// The rules behind the property inspector, separated from the widget so they
/// can be tested directly. Changes are [SetComponentFieldCommand] entries in the
/// editor's undo history, and values rejected by a schema never reach the document.
class EntityInspector {
  final LevelEditor editor;

  /// Schemas to check edits against. Defaults to built-in and registered plugin schemas.
  final Map<String, ComponentSchema> schemas;

  EntityInspector(this.editor, {Map<String, ComponentSchema>? schemas})
    : schemas = schemas ?? StudioPlugins.schemas;

  /// The components on the selected entity, in the order the file lists them, or
  /// an empty list when nothing is selected.
  List<InspectedComponent> components() {
    final entity = editor.selected;
    if (entity == null) return const [];
    return [
      for (final entry in entity.components.entries)
        InspectedComponent(
          name: entry.key,
          schema: schemas[entry.key],
          json: entry.value,
        ),
    ];
  }

  /// Sets [field] of [component] on the selected entity to [value], after the
  /// schema checks it. Returns null on success, or the message to show the
  /// designer when the value is rejected (in which case nothing changes).
  String? setField({
    required String component,
    required String field,
    required Object? value,
  }) {
    final entity = editor.selected;
    if (entity == null) {
      return 'Select an entity first.';
    }
    final schema = schemas[component];
    if (schema == null) {
      return '$component has no schema, so its fields cannot be edited here.';
    }
    final error = schema.validateField(
      field,
      value,
      siblings: entity.components[component] ?? const {},
    );
    if (error != null) return error;

    editor.history.execute(
      SetComponentFieldCommand(
        entity: entity,
        component: component,
        field: field,
        value: value,
      ),
    );
    return null;
  }

  /// Sets several fields on one component as a single undo step after validating
  /// every value against that component's schema.
  String? setFields({
    required String component,
    required Map<String, Object?> fields,
    required String historyLabel,
  }) {
    final entity = editor.selected;
    if (entity == null) return 'Select an entity first.';
    final schema = schemas[component];
    if (schema == null) {
      return '$component has no schema, so its fields cannot be edited here.';
    }
    final siblings = <String, dynamic>{
      ...?entity.components[component],
      ...fields,
    };
    final commands = <EditCommand>[];
    for (final entry in fields.entries) {
      final error = schema.validateField(
        entry.key,
        entry.value,
        siblings: siblings,
      );
      if (error != null) return error;
      commands.add(
        SetComponentFieldCommand(
          entity: entity,
          component: component,
          field: entry.key,
          value: entry.value,
        ),
      );
    }
    if (commands.isNotEmpty) {
      editor.history.executeGroup(historyLabel, commands);
    }
    return null;
  }
}

/// The result of reading a designer's text for a field: the typed value, or the
/// message to show when the text does not fit the field's type.
class ParsedField {
  final Object? value;
  final String? error;

  const ParsedField.ok(this.value) : error = null;
  const ParsedField.invalid(this.error) : value = null;
}

/// Turns the text a designer typed into the value a [FieldSchema] expects. A
/// number field accepts "2" and "2.5"; a vector accepts "3, 4"; a bool and an
/// enum come from their widgets and never reach here as text.
ParsedField parseFieldText(FieldSchema field, String text) {
  final trimmed = text.trim();
  switch (field.type) {
    case FieldType.int:
      final value = int.tryParse(trimmed);
      return value == null
          ? ParsedField.invalid(
              StudioStrings.t('inspector.mustWholeNumber', {
                'name': field.name,
              }),
            )
          : ParsedField.ok(value);
    case FieldType.double:
      final value = double.tryParse(trimmed);
      return value == null || !value.isFinite
          ? ParsedField.invalid(
              StudioStrings.t('inspector.mustBeNumber', {'name': field.name}),
            )
          : ParsedField.ok(value);
    case FieldType.string:
      return ParsedField.ok(text);
    case FieldType.vector2:
      final parts = trimmed
          .split(',')
          .map((p) => double.tryParse(p.trim()))
          .toList();
      if (parts.length != 2 || parts.any((p) => p == null || !p.isFinite)) {
        return ParsedField.invalid(
          StudioStrings.t('inspector.mustBeVector2', {'name': field.name}),
        );
      }
      return ParsedField.ok([parts[0], parts[1]]);
    case FieldType.bool:
      if (trimmed == 'true') return const ParsedField.ok(true);
      if (trimmed == 'false') return const ParsedField.ok(false);
      return ParsedField.invalid('${field.name} must be true or false');
    case FieldType.enumeration:
      return field.options.contains(trimmed)
          ? ParsedField.ok(trimmed)
          : ParsedField.invalid(
              '${field.name} must be one of ${field.options.join(', ')}',
            );
    case FieldType.list:
    case FieldType.object:
      return const ParsedField.invalid(
        'lists and objects are edited as JSON, not as text fields',
      );
  }
}
