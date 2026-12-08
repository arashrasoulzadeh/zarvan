import 'dart:convert' show jsonEncode;

import 'did_you_mean.dart';

/// The JSON-level type of one component field, as the studio's inspector
/// and `zarvan studio validate` need to see it. Deliberately coarse:
/// these map to the widgets/validators a field needs, not to Dart's type
/// system (a `double` and an `int` field both edit as a number, but the
/// validator still rejects `1.5` for an `int`).
enum FieldType { int, double, bool, string, enumeration, vector2, list, object }

/// One field of a component or nested JSON value, including recursive
/// collection rules when the field is a list or object.
///
/// Schemas are explicit lists written next to each component, not
/// reflection over its fields — see docs/studio/design.md decision D1. That
/// keeps the field list reviewable and lets a test assert it matches the
/// component's `toJson` keys.
class FieldSchema {
  final String name;
  final FieldType type;
  final num? min;
  final num? max;
  final List<String> options;
  final Object? defaultValue;

  /// Schema applied to every list member when [type] is [FieldType.list].
  final FieldSchema? items;

  /// Inclusive bounds for the number of list members.
  final int? minItems;
  final int? maxItems;

  /// Declared members of an object. Unlisted members remain allowed.
  final List<FieldSchema>? properties;

  /// Selects an object property set by a string-valued discriminator.
  final String? discriminator;

  /// Variant-specific object properties, keyed by [discriminator] value.
  final Map<String, List<FieldSchema>> variants;

  /// Schema applied to values in a dynamic-key object map.
  final FieldSchema? values;

  /// For list fields, the sibling list field that must have the same length.
  /// The relation is checked when both lists are present.
  final String? sameLengthAs;

  /// For list fields, the sibling integer fields whose product is its length.
  /// The relation is checked when both integers are present.
  final List<String>? lengthEqualsProductOf;

  /// True when the component's `fromJson` cannot load without this key: it
  /// casts the value with no fallback. A missing required key is an error. A
  /// field that is not required is allowed to be absent, because `fromJson`
  /// supplies a default for it.
  final bool required;

  /// True for fields a component only serializes when set (`if (x != null)`
  /// in its `toJson`), or that serialize as `null` when unset. A null optional
  /// value is valid; any other value is still checked against [type].
  final bool optional;

  const FieldSchema(
    this.name,
    this.type, {
    this.min,
    this.max,
    this.options = const [],
    this.defaultValue,
    this.items,
    this.minItems,
    this.maxItems,
    this.properties,
    this.discriminator,
    this.variants = const {},
    this.values,
    this.sameLengthAs,
    this.lengthEqualsProductOf,
    this.required = false,
    this.optional = false,
  });

  /// Base properties and the fields selected by the object's discriminator.
  List<FieldSchema> propertiesFor(Object? value) => [
    ...?properties,
    ...variantPropertiesFor(value),
  ];

  /// Variant-only properties selected by the object's discriminator.
  List<FieldSchema> variantPropertiesFor(Object? value) {
    final discriminatorName = discriminator;
    if (discriminatorName == null || value is! Map) return const [];
    return variants[value[discriminatorName]] ?? const [];
  }

  /// Returns null when [value] is valid for this field, otherwise a
  /// message naming the field and why it was rejected. The message is
  /// shown verbatim in the studio's validation panel, so it names the
  /// field rather than just saying "invalid".
  String? validate(Object? value) {
    return _validate(value, name);
  }

  String? _validate(Object? value, String path) {
    if (value == null && optional) return null;
    switch (type) {
      case FieldType.int:
        if (value is! int) return '$path must be an integer';
        return _checkRange(value, path);
      case FieldType.double:
        if (value is! num || !value.isFinite) return '$path must be a number';
        return _checkRange(value, path);
      case FieldType.bool:
        return value is bool ? null : '$path must be true or false';
      case FieldType.string:
        return value is String ? null : '$path must be a string';
      case FieldType.enumeration:
        if (value is! String || !options.contains(value)) {
          final hint = value is String ? didYouMean(value, options) : '';
          return '$path must be one of ${options.join(', ')}$hint';
        }
        return null;
      case FieldType.list:
        if (value is! List) return '$path must be a list';
        if (minItems != null && value.length < minItems!) {
          return '$path must contain at least $minItems items';
        }
        if (maxItems != null && value.length > maxItems!) {
          return '$path must contain at most $maxItems items';
        }
        final itemSchema = items;
        if (itemSchema == null) return null;
        for (var index = 0; index < value.length; index++) {
          final error = itemSchema._validate(value[index], '$path[$index]');
          if (error != null) return error;
        }
        return null;
      case FieldType.object:
        if (value is! Map) return '$path must be an object';
        if (variants.isNotEmpty) {
          final discriminatorName = discriminator;
          if (discriminatorName == null) {
            return '$path has variants but no discriminator';
          }
          final selected = value[discriminatorName];
          if (selected is! String || !variants.containsKey(selected)) {
            return '$path.$discriminatorName must be one of '
                '${variants.keys.join(', ')}';
          }
        }
        final fields = propertiesFor(value);
        for (final field in fields) {
          final fieldPath = '$path.${field.name}';
          if (!value.containsKey(field.name)) {
            if (field.required) {
              final example = jsonEncode(ComponentSchema._templateValue(field));
              return '$fieldPath is missing (add "${field.name}": $example)';
            }
            continue;
          }
          final error = field._validate(value[field.name], fieldPath);
          if (error != null) return error;
        }
        final valueSchema = values;
        if (valueSchema != null) {
          for (final entry in value.entries) {
            if (fields.any((field) => field.name == entry.key)) {
              continue;
            }
            final error = valueSchema._validate(
              entry.value,
              '$path.${entry.key}',
            );
            if (error != null) return error;
          }
        }
        final lengthError = _validateCollectionRelations(fields, value, path);
        if (lengthError != null) return lengthError;
        return null;
      case FieldType.vector2:
        final ok =
            value is List &&
            value.length == 2 &&
            value.every((component) => component is num && component.isFinite);
        return ok ? null : '$path must be a [x, y] pair of numbers';
    }
  }

  String? _checkRange(num value, String path) {
    if (min != null && value < min!) return '$path must be at least $min';
    if (max != null && value > max!) return '$path must be at most $max';
    return null;
  }

  static String? _validateCollectionRelations(
    List<FieldSchema>? fields,
    Map values,
    String path,
  ) {
    if (fields == null) return null;
    final prefix = path.isEmpty ? '' : '$path.';
    for (final field in fields) {
      final otherName = field.sameLengthAs;
      final current = values[field.name];
      if (otherName != null) {
        final other = values[otherName];
        if (current is List &&
            other is List &&
            current.length != other.length) {
          return '${prefix}${field.name} must have the same number of items as '
              '$prefix$otherName';
        }
      }
      final productFields = field.lengthEqualsProductOf;
      if (productFields != null && productFields.length == 2) {
        final left = values[productFields[0]];
        final right = values[productFields[1]];
        if (current is List && left is int && right is int) {
          final expected = left * right;
          if (current.length != expected) {
            return '${prefix}${field.name} must contain $expected items '
                '(${productFields[0]} × ${productFields[1]})';
          }
        }
      }
    }
    return null;
  }
}

/// The full field list of one registered component type, keyed by the
/// same name the component is registered under in
/// `World.components` — so the studio can go from a registered name to
/// its inspector layout without knowing the Dart type.
class ComponentSchema {
  final String name;
  final List<FieldSchema> fields;

  const ComponentSchema(this.name, this.fields);

  /// A JSON object with every field set to a valid starting value, for placing a
  /// new component in an editor. A declared default wins; otherwise the field's
  /// zero value, raised to its minimum so it is never out of range.
  Map<String, Object?> get template {
    final values = <String, Object?>{
      for (final field in fields) field.name: _templateValue(field),
    };
    for (final field in fields.where((field) => field.type == FieldType.list)) {
      final peerName = field.sameLengthAs;
      final peer = peerName == null ? null : values[peerName];
      final productFields = field.lengthEqualsProductOf;
      final left = productFields == null ? null : values[productFields[0]];
      final right = productFields == null ? null : values[productFields[1]];
      final relationLength = peer is List
          ? peer.length
          : (left is int && right is int ? left * right : null);
      final current = values[field.name];
      if (relationLength != null && current is List && current.isEmpty) {
        final itemSchema = field.items;
        values[field.name] = [
          for (var index = 0; index < relationLength; index++)
            itemSchema == null ? null : _templateValue(itemSchema),
        ];
      }
    }
    return values;
  }

  static Object? _templateValue(FieldSchema field) {
    if (field.defaultValue != null) return field.defaultValue;
    switch (field.type) {
      case FieldType.int:
        return (field.min ?? 0).toInt();
      case FieldType.double:
        return (field.min ?? 0).toDouble();
      case FieldType.bool:
        return false;
      case FieldType.string:
        return '';
      case FieldType.enumeration:
        return field.options.isEmpty ? '' : field.options.first;
      case FieldType.vector2:
        return [0.0, 0.0];
      case FieldType.list:
        final itemSchema = field.items;
        if (itemSchema == null || field.minItems == null) {
          return <Object?>[];
        }
        return [
          for (var index = 0; index < field.minItems!; index++)
            _templateValue(itemSchema),
        ];
      case FieldType.object:
        final object = <String, Object?>{
          for (final property in field.properties ?? const <FieldSchema>[])
            if (property.required || property.defaultValue != null)
              property.name: _templateValue(property),
        };
        for (final property in field.variantPropertiesFor(object)) {
          if (property.required || property.defaultValue != null) {
            object[property.name] = _templateValue(property);
          }
        }
        return object;
    }
  }

  /// The field called [name], or null when this schema does not declare it.
  FieldSchema? fieldNamed(String name) {
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }

  /// Validates a single edited field and any collection relations it owns.
  /// This lets an inspector report errors against the value being changed
  /// without blocking unrelated edits on a component that has other issues.
  String? validateField(
    String fieldName,
    Object? value, {
    Map<String, Object?> siblings = const {},
  }) {
    final field = fieldNamed(fieldName);
    if (field == null) return '$name has no field "$fieldName".';
    final error = field.validate(value);
    if (error != null) return error;
    if (field.type != FieldType.list) return null;
    return FieldSchema._validateCollectionRelations(fields, {
      ...siblings,
      fieldName: value,
    }, '');
  }

  /// The JSON keys this schema declares, in declaration order. Used to
  /// check the schema against a component's real `toJson` output.
  List<String> get fieldNames => [for (final field in fields) field.name];

  /// A JSON object holding every field's [FieldSchema.defaultValue], for a
  /// new entity's component. Fields without a default are omitted, so
  /// `fromJson` can reject them loudly rather than inventing a value.
  Map<String, Object?> get defaults => {
    for (final field in fields)
      if (field.defaultValue != null) field.name: field.defaultValue,
  };

  /// Every field error in [json], empty when the object is valid. Returns
  /// all of them rather than the first so the inspector can show the
  /// full list at once.
  List<String> validate(Map<String, Object?> json) {
    final errors = <String>[];
    for (final field in fields) {
      if (!json.containsKey(field.name)) {
        if (field.required) {
          final example = jsonEncode(_templateValue(field));
          errors.add(
            '${field.name} is missing (add "${field.name}": $example)',
          );
        }
        continue;
      }
      final error = field.validate(json[field.name]);
      if (error != null) errors.add(error);
    }
    final lengthError = FieldSchema._validateCollectionRelations(
      fields,
      json,
      '',
    );
    if (lengthError != null) errors.add(lengthError);
    return errors;
  }
}
