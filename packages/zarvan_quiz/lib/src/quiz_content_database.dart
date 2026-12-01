import 'dart:convert';

import 'package:zarvan_database/zarvan_database.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' show loadTextAsset;

/// A validated, read-only database of image quiz categories and questions.
///
/// Games ship one authenticated encrypted asset so a question's category,
/// names, image variants and tags are loaded from the same record.
class QuizContentDatabase {
  QuizContentDatabase._(this.categories, this.questions)
    : _categoriesById = {for (final category in categories) category.id: category},
      _questionsById = {for (final question in questions) question.id: question};

  /// The database schema version currently supported by this reader.
  static const supportedSchemaVersion = 1;

  /// Categories in the order they were authored in the database.
  final List<QuizContentCategory> categories;

  /// Questions in the order they were authored in the database.
  final List<QuizContentQuestion> questions;

  final Map<String, QuizContentCategory> _categoriesById;
  final Map<String, QuizContentQuestion> _questionsById;

  /// Loads and validates an unencrypted development JSON asset.
  static Future<QuizContentDatabase> load(String assetPath) async =>
      QuizContentDatabase.fromJson(
        jsonDecode(await loadTextAsset(assetPath)) as Map<String, dynamic>,
      );

  /// Loads the AES-GCM text envelope produced by the game's build step.
  static Future<QuizContentDatabase> loadEncrypted(
    String assetPath, {
    required String key,
  }) async {
    if (key.isEmpty) {
      throw StateError(
        'Quiz database key is missing. Build with the encrypted quiz '
        'database tool so ZARVAN_DB_KEY is passed as a Dart define.',
      );
    }
    final cipher = AesGcmDatabaseCipher.fromBase64Url(key);
    // Flutter text assets may retain a trailing newline across packaging or
    // cached web builds; whitespace is outside the authenticated envelope.
    final encrypted = (await loadTextAsset(assetPath)).trim();
    final json = await cipher.decrypt(encrypted);
    return QuizContentDatabase.fromJson(
      jsonDecode(json) as Map<String, dynamic>,
    );
  }

  /// Parses the versioned JSON representation and rejects broken relations.
  factory QuizContentDatabase.fromJson(Map<String, dynamic> json) {
    final version = json['schemaVersion'];
    if (version != supportedSchemaVersion) {
      throw FormatException(
        'Unsupported quiz content database schema $version '
        '(expected $supportedSchemaVersion).',
      );
    }
    final categories = [
      for (final raw in (json['categories'] as List? ?? const []))
        QuizContentCategory.fromJson((raw as Map).cast<String, dynamic>()),
    ];
    final questions = [
      for (final raw in (json['questions'] as List? ?? const []))
        QuizContentQuestion.fromJson((raw as Map).cast<String, dynamic>()),
    ];
    final categoryIds = <String>{};
    for (final category in categories) {
      if (!categoryIds.add(category.id)) {
        throw FormatException('Duplicate category id "${category.id}".');
      }
    }
    final questionIds = <String>{};
    for (final question in questions) {
      if (!questionIds.add(question.id)) {
        throw FormatException('Duplicate question id "${question.id}".');
      }
      if (!categoryIds.contains(question.categoryId)) {
        throw FormatException(
          'Question "${question.id}" references unknown category '
          '"${question.categoryId}".',
        );
      }
    }
    for (final category in categories) {
      final parentId = category.parentId;
      if (parentId != null && !categoryIds.contains(parentId)) {
        throw FormatException(
          'Category "${category.id}" references unknown parent "$parentId".',
        );
      }
      var ancestor = parentId;
      final ancestors = <String>{category.id};
      while (ancestor != null) {
        if (!ancestors.add(ancestor)) {
          throw FormatException(
            'Category hierarchy contains a cycle at "$ancestor".',
          );
        }
        ancestor = categories
            .firstWhere((candidate) => candidate.id == ancestor)
            .parentId;
      }
    }
    return QuizContentDatabase._(
      List.unmodifiable(categories),
      List.unmodifiable(questions),
    );
  }

  /// Returns a category by its stable id, or null when absent.
  QuizContentCategory? categoryById(String id) => _categoriesById[id];

  /// Returns a question by its stable id, or null when absent.
  QuizContentQuestion? questionById(String id) => _questionsById[id];

  /// Returns the questions assigned to [categoryId], in authored order.
  List<QuizContentQuestion> questionsFor(String categoryId) =>
      List.unmodifiable(
        questions.where((question) => question.categoryId == categoryId),
      );

  /// Returns direct children of [parentId], or root categories when null.
  List<QuizContentCategory> categoriesUnder(String? parentId) =>
      List.unmodifiable(
        categories.where((category) => category.parentId == parentId),
      );

  /// Converts the complete database to its versioned JSON representation.
  Map<String, dynamic> toJson() => {
    'schemaVersion': supportedSchemaVersion,
    'categories': [for (final category in categories) category.toJson()],
    'questions': [for (final question in questions) question.toJson()],
  };
}

/// A named category in a quiz content database.
class QuizContentCategory {
  /// Creates a category with localized display names and an optional cover.
  QuizContentCategory({
    required this.id,
    required Map<String, String> names,
    this.parentId,
    this.coverAsset,
    this.sourceFolder,
  }) : names = Map.unmodifiable(names) {
    if (id.trim().isEmpty) throw const FormatException('Category id is empty.');
    if (names['en']?.trim().isEmpty ?? true) {
      throw FormatException('Category "$id" has no English name.');
    }
    if (names['fa']?.trim().isEmpty ?? true) {
      throw FormatException('Category "$id" has no Persian name.');
    }
    if (coverAsset != null) _validateAssetPath(coverAsset!, 'category "$id"');
  }

  /// Stable category identifier.
  final String id;

  /// Localized display names keyed by language code.
  final Map<String, String> names;

  /// Parent category id, or null for a root category.
  final String? parentId;

  /// Optional bundled cover image path.
  final String? coverAsset;

  /// Optional source folder used by content tools.
  final String? sourceFolder;

  /// Creates a category from one database JSON row.
  factory QuizContentCategory.fromJson(Map<String, dynamic> json) {
    final names = _localizedNames(json['name'], 'category ${json['id']}');
    return QuizContentCategory(
      id: json['id'] as String,
      parentId: json['parentId'] as String?,
      names: names,
      coverAsset: json['coverAsset'] as String?,
      sourceFolder: json['sourceFolder'] as String?,
    );
  }

  /// Converts this category to its database JSON row.
  Map<String, dynamic> toJson() => {
    'id': id,
    if (parentId != null) 'parentId': parentId,
    'name': names,
    if (coverAsset != null) 'coverAsset': coverAsset,
    if (sourceFolder != null) 'sourceFolder': sourceFolder,
  };
}

/// One image question and its category relation in a quiz content database.
class QuizContentQuestion {
  /// Creates a validated, localized image question.
  QuizContentQuestion({
    required this.id,
    required this.categoryId,
    required Map<String, String> names,
    required List<String> imageAssets,
    List<String> tags = const [],
  }) : names = Map.unmodifiable(names),
       imageAssets = List.unmodifiable(imageAssets),
       tags = List.unmodifiable(tags) {
    if (id.trim().isEmpty) throw const FormatException('Question id is empty.');
    if (categoryId.trim().isEmpty) {
      throw FormatException('Question "$id" has no category id.');
    }
    if (names['en']?.trim().isEmpty ?? true) {
      throw FormatException('Question "$id" has no English name.');
    }
    if (names['fa']?.trim().isEmpty ?? true) {
      throw FormatException('Question "$id" has no Persian name.');
    }
    if (imageAssets.isEmpty) {
      throw FormatException('Question "$id" has no image assets.');
    }
    for (final asset in imageAssets) {
      _validateAssetPath(asset, 'question "$id"');
    }
  }

  /// Stable question identifier.
  final String id;

  /// Stable id of the category that owns this question.
  final String categoryId;

  /// Localized display names keyed by language code.
  final Map<String, String> names;

  /// Bundled image variants, in the order used by the game.
  final List<String> imageAssets;

  /// Search and curation tags.
  final List<String> tags;

  /// Creates a question from one database JSON row.
  factory QuizContentQuestion.fromJson(Map<String, dynamic> json) =>
      QuizContentQuestion(
        id: json['id'] as String,
        categoryId: json['categoryId'] as String,
        names: _localizedNames(json['name'], 'question ${json['id']}'),
        imageAssets: (json['images'] as List).cast<String>(),
        tags: (json['tags'] as List? ?? const []).cast<String>(),
      );

  /// Converts this question to its database JSON row.
  Map<String, dynamic> toJson() => {
    'id': id,
    'categoryId': categoryId,
    'name': names,
    'images': imageAssets,
    if (tags.isNotEmpty) 'tags': tags,
  };
}

Map<String, String> _localizedNames(Object? raw, String label) {
  if (raw is! Map) throw FormatException('$label has no localized name map.');
  return raw.cast<String, String>();
}

void _validateAssetPath(String path, String label) {
  final segments = path.split('/');
  if (!path.startsWith('assets/images/') ||
      segments.any((segment) => segment.isEmpty || segment == '.' || segment == '..')) {
    throw FormatException('$label has an invalid image asset path "$path".');
  }
}
