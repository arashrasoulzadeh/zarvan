import 'dart:async';
import 'dart:convert';

import 'database_cipher.dart';
import 'database_storage.dart';

/// A pure-Dart JSON document database backed by an injected storage adapter.
///
/// Reads use in-memory maps and declared equality indexes. Transactions are
/// serialized, rollback on exceptions and write one snapshot on commit.
class Database {
  Database._({
    required this.name,
    required this.storage,
    required this.schema,
    required this.cipher,
    required Map<String, Map<String, Map<String, Object?>>> collections,
  }) : _collections = collections {
    _rebuildIndexes();
  }

  /// Opens, restores, and validates a database snapshot.
  static Future<Database> open({
    required String name,
    required DatabaseStorage storage,
    DatabaseSchema schema = const DatabaseSchema(),
    DatabaseCipher? cipher,
    Map<int, DatabaseMigration> migrations = const {},
  }) async {
    if (name.trim().isEmpty) {
      throw const DatabaseException('invalid_name', 'Database name is empty.');
    }
    if (schema.version < 1) {
      throw const DatabaseException(
        'invalid_schema_version',
        'Schema version must be a positive integer.',
      );
    }
    for (final entry in schema.indexedFields.entries) {
      if (entry.key.trim().isEmpty ||
          entry.value.any((field) => field.trim().isEmpty)) {
        throw const DatabaseException(
          'invalid_index',
          'Indexed collection and field names must not be empty.',
        );
      }
    }
    final stored = await storage.read();
    var migrated = false;
    var snapshot = <String, Object?>{
      'formatVersion': _formatVersion,
      'schemaVersion': schema.version,
      'collections': <String, Object?>{},
    };
    if (stored != null) {
      final String clear;
      if (cipher == null) {
        clear = stored;
      } else {
        try {
          clear = await cipher.decrypt(stored);
        } on Object {
          throw const DatabaseException(
            'decrypt_failed',
            'Snapshot authentication failed; check the key and stored data.',
          );
        }
      }
      final decoded = jsonDecode(clear);
      if (decoded is! Map) {
        throw const FormatException('Database root must be a JSON object.');
      }
      snapshot = decoded.cast<String, Object?>();
      if (snapshot['formatVersion'] != _formatVersion) {
        throw DatabaseException(
          'unsupported_format',
          'This database uses format ${snapshot['formatVersion']}; '
              'the reader supports $_formatVersion.',
        );
      }
      final storedVersion = snapshot['schemaVersion'];
      if (storedVersion is! int || storedVersion < 1) {
        throw const FormatException('Database schemaVersion must be positive.');
      }
      var version = storedVersion;
      if (version > schema.version) {
        throw DatabaseException(
          'schema_too_new',
          'Database schema $version is newer than supported schema '
              '${schema.version}.',
        );
      }
      while (version < schema.version) {
        final migrate = migrations[version];
        if (migrate == null) {
          throw DatabaseException(
            'migration_missing',
            'No migration is registered from schema $version to ${version + 1}.',
          );
        }
        snapshot = migrate(_copyObject(snapshot));
        version++;
        snapshot['schemaVersion'] = version;
        snapshot['formatVersion'] = _formatVersion;
        migrated = true;
      }
    }
    final database = Database._(
      name: name,
      storage: storage,
      schema: schema,
      cipher: cipher,
      collections: _decodeCollections(snapshot['collections']),
    );
    if (stored != null && migrated) {
      await database._persist(database._collections);
    } else if (stored == null) {
      await database._persist(database._collections);
    }
    return database;
  }

  static const _formatVersion = 1;

  /// Stable logical database name, used in diagnostics and storage adapters.
  final String name;

  /// The adapter that persists this database's snapshots.
  final DatabaseStorage storage;

  /// The schema and indexes used by this database instance.
  final DatabaseSchema schema;

  /// Optional authenticated encryption for data at rest.
  final DatabaseCipher? cipher;

  /// Collection names, sorted for stable tool and agent output.
  List<String> get collectionNames {
    _checkOpen();
    return _collections.keys.toList()..sort();
  }

  Map<String, Map<String, Map<String, Object?>>> _collections;
  Map<String, Map<String, Map<String, Set<String>>>> _indexes = {};
  Future<void> _tail = Future<void>.value();
  bool _closed = false;
  bool _closing = false;

  /// Opens a named collection handle for stable-id document operations.
  DatabaseCollection collection(String name) {
    _checkOpen();
    if (name.trim().isEmpty) {
      throw const DatabaseException(
        'invalid_collection',
        'Collection name is empty.',
      );
    }
    return DatabaseCollection._(this, name);
  }

  /// Runs a serialized snapshot transaction; a thrown error rolls it back.
  Future<T> transaction<T>(
    FutureOr<T> Function(DatabaseTransaction tx) action,
  ) {
    _checkOpen();
    final previous = _tail;
    final released = Completer<void>();
    _tail = released.future;
    final result = Completer<T>();
    () async {
      await previous;
      final working = _cloneCollections(_collections);
      final tx = DatabaseTransaction._(working);
      try {
        final value = await action(tx);
        tx._close();
        if (tx._dirty) {
          await _persist(working);
          _collections = working;
          _rebuildIndexes();
        }
        result.complete(value);
      } on Object catch (error, stackTrace) {
        tx._close();
        result.completeError(error, stackTrace);
      } finally {
        released.complete();
      }
    }();
    return result.future;
  }

  /// Flushes no-op because every committed transaction is already durable.
  Future<void> flush() async {
    _checkOpen();
    await _tail;
  }

  /// Prevents further operations through this handle.
  Future<void> close() async {
    if (_closed) return;
    _closing = true;
    await _tail;
    _closed = true;
  }

  Future<void> _persist(
    Map<String, Map<String, Map<String, Object?>>> collections,
  ) async {
    final snapshot = <String, Object?>{
      'formatVersion': _formatVersion,
      'schemaVersion': schema.version,
      'collections': {
        for (final name in (collections.keys.toList()..sort()))
          name: [
            for (final id in (collections[name]!.keys.toList()..sort()))
              collections[name]![id],
          ],
      },
    };
    final json = jsonEncode(snapshot);
    await storage.write(cipher == null ? json : await cipher!.encrypt(json));
  }

  void _rebuildIndexes() {
    final indexes = <String, Map<String, Map<String, Set<String>>>>{};
    for (final entry in schema.indexedFields.entries) {
      final documents = _collections[entry.key];
      if (documents == null) continue;
      final collectionIndexes = <String, Map<String, Set<String>>>{};
      for (final field in entry.value) {
        final values = <String, Set<String>>{};
        for (final document in documents.values) {
          final value = document[field];
          values
              .putIfAbsent(jsonEncode(value), () => <String>{})
              .add(document['_id']! as String);
        }
        collectionIndexes[field] = values;
      }
      indexes[entry.key] = collectionIndexes;
    }
    _indexes = indexes;
  }

  Map<String, Object?>? _get(String collection, String id) {
    _checkOpen();
    final document = _collections[collection]?[id];
    return document == null ? null : _copyObject(document);
  }

  List<Map<String, Object?>> _findBy(
    String collection,
    String field,
    Object? value,
  ) {
    _checkOpen();
    final documents = _collections[collection];
    if (documents == null) return const [];
    final ids = schema.indexedFields[collection]?.contains(field) == true
        ? (_indexes[collection]?[field]?[jsonEncode(value)] ?? const <String>{})
        : (documents.entries
              .where((entry) => _sameJson(entry.value[field], value))
              .map((entry) => entry.key)
              .toSet());
    final orderedIds = ids.toList()..sort();
    return [
      for (final id in orderedIds)
        if (documents[id] case final document?) _copyObject(document),
    ];
  }

  List<Map<String, Object?>> _all(
    String collection, {
    int? limit,
    int offset = 0,
  }) {
    _checkOpen();
    if (limit != null && limit < 1) {
      throw const DatabaseException('invalid_limit', 'Limit must be positive.');
    }
    if (offset < 0) {
      throw const DatabaseException(
        'invalid_offset',
        'Offset cannot be negative.',
      );
    }
    final documents = _collections[collection];
    if (documents == null) return const [];
    final ids = documents.keys.toList()..sort();
    final page = ids.skip(offset);
    final selected = limit == null ? page.toList() : page.take(limit).toList();
    return [for (final id in selected) _copyObject(documents[id]!)];
  }

  int _count(String collection) {
    _checkOpen();
    return _collections[collection]?.length ?? 0;
  }

  void _checkOpen() {
    if (_closed || _closing) {
      throw DatabaseException('closed', 'Database "$name" is closed.');
    }
  }
}

/// Schema metadata used for snapshot versions and declared equality indexes.
class DatabaseSchema {
  /// Creates a schema. [indexedFields] maps each collection to indexed fields.
  const DatabaseSchema({this.version = 1, this.indexedFields = const {}});

  /// Version persisted with every database snapshot.
  final int version;

  /// Fields that should be indexed for exact-value lookups.
  final Map<String, Set<String>> indexedFields;
}

/// Converts one stored schema snapshot to its next version.
typedef DatabaseMigration =
    Map<String, Object?> Function(Map<String, Object?> snapshot);

/// An actionable database failure with a stable machine-readable [code].
class DatabaseException implements Exception {
  /// Creates an error suitable for both a developer and an agent caller.
  const DatabaseException(this.code, this.message);

  /// Stable error code such as `duplicate_id` or `migration_missing`.
  final String code;

  /// Human-readable details for logs and agent recovery.
  final String message;

  @override
  String toString() => 'DatabaseException($code): $message';
}

/// CRUD operations for one named collection.
class DatabaseCollection {
  const DatabaseCollection._(this._database, this.name);

  final Database _database;

  /// Collection name.
  final String name;

  /// Returns a copied document with stable `_id`, or null when absent.
  Map<String, Object?>? get(String id) => _database._get(name, id);

  /// Returns documents whose [field] exactly equals [value], sorted by `_id`.
  List<Map<String, Object?>> findBy(String field, Object? value) =>
      _database._findBy(name, field, value);

  /// Returns documents ordered by `_id`, optionally capped to [limit].
  List<Map<String, Object?>> all({int? limit, int offset = 0}) =>
      _database._all(name, limit: limit, offset: offset);

  /// Number of stored documents.
  int get length => _database._count(name);

  /// Inserts a document and fails if its `_id` already exists.
  Future<void> insert(Map<String, Object?> document) =>
      _database.transaction((tx) => tx.insert(name, document));

  /// Inserts or replaces a document with the same stable `_id`.
  Future<void> upsert(Map<String, Object?> document) =>
      _database.transaction((tx) => tx.upsert(name, document));

  /// Removes [id], returning false when it did not exist.
  Future<bool> delete(String id) =>
      _database.transaction((tx) => tx.delete(name, id));
}

/// Mutable transaction view. It becomes invalid as soon as its callback ends.
class DatabaseTransaction {
  DatabaseTransaction._(this._collections);

  final Map<String, Map<String, Map<String, Object?>>> _collections;
  bool _dirty = false;
  bool _closed = false;

  /// Reads a copied document inside this transaction's snapshot.
  Map<String, Object?>? get(String collection, String id) {
    _checkOpen();
    final document = _collections[collection]?[id];
    return document == null ? null : _copyObject(document);
  }

  /// Inserts a JSON document with a unique, stable string `_id`.
  void insert(String collection, Map<String, Object?> document) {
    _checkOpen();
    _validateCollectionName(collection);
    final id = _documentId(document);
    final documents = _collections.putIfAbsent(
      collection,
      () => <String, Map<String, Object?>>{},
    );
    if (documents.containsKey(id)) {
      throw DatabaseException(
        'duplicate_id',
        'Document "$id" already exists in "$collection".',
      );
    }
    documents[id] = _copyObject(document);
    _dirty = true;
  }

  /// Inserts or replaces a JSON document with a stable string `_id`.
  void upsert(String collection, Map<String, Object?> document) {
    _checkOpen();
    _validateCollectionName(collection);
    final id = _documentId(document);
    _collections.putIfAbsent(
      collection,
      () => <String, Map<String, Object?>>{},
    )[id] = _copyObject(
      document,
    );
    _dirty = true;
  }

  /// Deletes a document, returning whether a row changed.
  bool delete(String collection, String id) {
    _checkOpen();
    _validateCollectionName(collection);
    final removed = _collections[collection]?.remove(id) != null;
    _dirty = _dirty || removed;
    return removed;
  }

  void _close() => _closed = true;

  void _checkOpen() {
    if (_closed) {
      throw const DatabaseException(
        'transaction_closed',
        'A transaction can only be used inside its callback.',
      );
    }
  }
}

void _validateCollectionName(String collection) {
  if (collection.trim().isEmpty) {
    throw const DatabaseException(
      'invalid_collection',
      'Collection name is empty.',
    );
  }
}

Map<String, Map<String, Map<String, Object?>>> _decodeCollections(Object? raw) {
  if (raw is! Map)
    throw const FormatException('Database collections must be an object.');
  final output = <String, Map<String, Map<String, Object?>>>{};
  for (final entry in raw.entries) {
    final name = entry.key as String;
    final rows = entry.value;
    if (rows is! List) {
      throw FormatException('Database collection "$name" must be a list.');
    }
    final documents = <String, Map<String, Object?>>{};
    for (final row in rows) {
      if (row is! Map) {
        throw FormatException('Collection "$name" contains a non-object row.');
      }
      final document = row.cast<String, Object?>();
      final id = _documentId(document);
      if (documents.containsKey(id)) {
        throw FormatException('Collection "$name" has duplicate id "$id".');
      }
      documents[id] = _copyObject(document);
    }
    output[name] = documents;
  }
  return output;
}

Map<String, Map<String, Map<String, Object?>>> _cloneCollections(
  Map<String, Map<String, Map<String, Object?>>> source,
) => {
  for (final collection in source.entries)
    collection.key: {
      for (final document in collection.value.entries)
        document.key: _copyObject(document.value),
    },
};

Map<String, Object?> _copyObject(Map<dynamic, dynamic> value) =>
    (jsonDecode(jsonEncode(value)) as Map).cast<String, Object?>();

String _documentId(Map<String, Object?> document) {
  final id = document['_id'];
  if (id is! String || id.trim().isEmpty) {
    throw const DatabaseException(
      'invalid_id',
      'Every document needs a non-empty string `_id`.',
    );
  }
  try {
    jsonEncode(document);
  } on Object {
    throw const DatabaseException(
      'invalid_document',
      'Documents must contain only JSON-compatible values.',
    );
  }
  return id;
}

bool _sameJson(Object? left, Object? right) =>
    left == right ||
    (left != null && right != null && jsonEncode(left) == jsonEncode(right));
