import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:zarvan_core/database.dart';

import '../context.dart';
import '../operation.dart';
import '../param.dart';
import '../result.dart';

const _defaultDatabase = 'game';
const _databaseDirectory = '.zarvan/databases';

class _OpenedDatabase {
  const _OpenedDatabase(
    this.name,
    this.path,
    this.before,
    this.storage,
    this.db,
  );

  final String name;
  final String path;
  final String? before;
  final MemoryDatabaseStorage storage;
  final Database db;
}

String _databaseName(Object? value) {
  final name = value as String? ?? _defaultDatabase;
  if (!RegExp(r'^[a-z][a-z0-9_-]{0,47}$').hasMatch(name)) {
    throw OpError(
      ErrorCode.invalidParams,
      'Database name must start with a lowercase letter and contain only lowercase letters, digits, `_` or `-`.',
    );
  }
  return name;
}

Future<_OpenedDatabase> _open(
  OpContext ctx,
  String name, {
  bool create = false,
}) async {
  final key = ctx.activeDatabaseKey;
  if (key == null) {
    throw OpError(
      ErrorCode.forbidden,
      'This game has no Zarvan database key configured.',
      hint:
          'Run `zarvan db keygen` in the game project, then restart the MCP server.',
    );
  }
  final relative = '$_databaseDirectory/$name.json';
  final absolute = ctx.project!.resolve(relative);
  final before = ctx.files.read(absolute);
  if (before == null && !create) {
    throw OpError(
      ErrorCode.notFound,
      'Database "$name" does not exist.',
      hint: 'Create it with `zarvan db create --database $name`.',
    );
  }
  final AesGcmDatabaseCipher cipher;
  try {
    cipher = AesGcmDatabaseCipher.fromBase64Url(key);
  } on FormatException {
    throw OpError(
      ErrorCode.validationFailed,
      'ZARVAN_DB_KEY is not a valid AES-256 database key.',
      hint: 'Run `zarvan db key-status` to inspect configuration.',
    );
  }
  try {
    final storage = MemoryDatabaseStorage(before);
    final db = await Database.open(
      name: name,
      storage: storage,
      cipher: cipher,
    );
    return _OpenedDatabase(name, relative, before, storage, db);
  } on DatabaseException catch (error) {
    throw _operationError(error);
  } on FormatException catch (error) {
    throw OpError(
      ErrorCode.validationFailed,
      'Database snapshot is not valid JSON: ${error.message}',
    );
  }
}

OpError _operationError(DatabaseException error) => OpError(
  switch (error.code) {
    'duplicate_id' => ErrorCode.alreadyExists,
    'invalid_id' ||
    'invalid_document' ||
    'invalid_collection' ||
    'invalid_limit' => ErrorCode.validationFailed,
    'decrypt_failed' => ErrorCode.unauthorized,
    'closed' => ErrorCode.conflict,
    _ => ErrorCode.validationFailed,
  },
  error.message,
  hint: switch (error.code) {
    'decrypt_failed' =>
      'Check that this game uses the same key that created the database.',
    'migration_missing' =>
      'Upgrade the database using the game’s registered Dart migration.',
    _ => null,
  },
);

Future<T> _translate<T>(FutureOr<T> Function() work) async {
  try {
    return await work();
  } on DatabaseException catch (error) {
    throw _operationError(error);
  }
}

Future<OpOutcome> _save(_OpenedDatabase opened, Object? data) async {
  await opened.db.close();
  final after = opened.storage.value;
  return OpOutcome.proposal(
    Proposal([
      FileChange(path: opened.path, before: opened.before, after: after),
    ], summary: 'Update encrypted database "${opened.name}".'),
    data: data,
  );
}

List<Operation> databaseOperations() => [
  Operation(
    name: 'db.key_status',
    summary: 'Check whether this game has a database key configured.',
    description:
        'Reports only whether `ZARVAN_DB_KEY` is available. The key itself is never returned. Configure it with `zarvan db keygen` or the environment of the MCP server.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    handler: (ctx, args) => OpOutcome.data({
      'configured': ctx.activeDatabaseKey != null,
      'databaseDirectory': _databaseDirectory,
    }),
  ),
  Operation(
    name: 'db.create',
    summary: 'Create an encrypted game database snapshot.',
    description:
        'Creates an empty AES-256-GCM protected database under `.zarvan/databases/`. The project key comes from `ZARVAN_DB_KEY` in the process environment or local `.env`. This operation is undoable through the normal proposal pipeline.',
    kind: OperationKind.write,
    scope: OperationScope.project,
    params: const [
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
    ],
    errors: {
      ErrorCode.alreadyExists: 'A database with this name already exists.',
      ErrorCode.forbidden: 'No project database key is configured.',
    },
    handler: (ctx, args) async {
      final name = _databaseName(args['database']);
      final path = '$_databaseDirectory/$name.json';
      final absolute = ctx.project!.resolve(path);
      if (ctx.files.exists(absolute)) {
        throw OpError(
          ErrorCode.alreadyExists,
          'Database "$name" already exists.',
        );
      }
      final opened = await _open(ctx, name, create: true);
      return _save(opened, {'name': name, 'collections': []});
    },
  ),
  Operation(
    name: 'db.collection_names',
    summary: 'List collections in a game database.',
    description: 'Returns collection names in stable alphabetical order.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    params: const [
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
    ],
    handler: (ctx, args) async {
      final opened = await _open(ctx, _databaseName(args['database']));
      try {
        return OpOutcome.data({'collections': opened.db.collectionNames});
      } finally {
        await opened.db.close();
      }
    },
  ),
  Operation(
    name: 'db.list',
    summary: 'List documents in a database collection.',
    description:
        'Returns documents in stable `_id` order. Results default to 100 documents and are capped at 1000 to keep MCP responses bounded. Use `offset` to fetch the next page.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    params: const [
      Param(
        'collection',
        ParamType.string,
        required: true,
        description: 'Collection name.',
      ),
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
      Param(
        'limit',
        ParamType.integer,
        defaultValue: 100,
        min: 1,
        max: 1000,
        description: 'Maximum documents to return (1 to 1000).',
      ),
      Param(
        'offset',
        ParamType.integer,
        defaultValue: 0,
        min: 0,
        description: 'Number of earlier `_id`-ordered documents to skip.',
      ),
    ],
    handler: (ctx, args) async {
      final opened = await _open(ctx, _databaseName(args['database']));
      try {
        final rows = opened.db
            .collection(args['collection']! as String)
            .all(limit: args['limit']! as int, offset: args['offset']! as int);
        final limit = args['limit']! as int;
        final offset = args['offset']! as int;
        return OpOutcome.data({
          'documents': rows,
          'count': rows.length,
          if (rows.length == limit) 'nextOffset': offset + rows.length,
        });
      } finally {
        await opened.db.close();
      }
    },
  ),
  Operation(
    name: 'db.get',
    summary: 'Read one document by stable `_id`.',
    description: 'Returns one document or `not_found`.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    params: const [
      Param(
        'collection',
        ParamType.string,
        required: true,
        description: 'Collection name.',
      ),
      Param(
        'id',
        ParamType.string,
        required: true,
        positional: true,
        description: 'Stable document `_id`.',
      ),
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
    ],
    errors: {ErrorCode.notFound: 'The document does not exist.'},
    handler: (ctx, args) async {
      final opened = await _open(ctx, _databaseName(args['database']));
      try {
        final row = opened.db
            .collection(args['collection']! as String)
            .get(args['id']! as String);
        if (row == null)
          throw OpError(ErrorCode.notFound, 'Document not found.');
        return OpOutcome.data({'document': row});
      } finally {
        await opened.db.close();
      }
    },
  ),
  Operation(
    name: 'db.find',
    summary: 'Find documents by exact field value.',
    description:
        'The agent operation scans the selected collection for an exact match. Game code can use the package API with declared indexes for fast repeated lookups. Pass any JSON value; null also matches a missing field.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    params: const [
      Param(
        'collection',
        ParamType.string,
        required: true,
        description: 'Collection name.',
      ),
      Param(
        'field',
        ParamType.string,
        required: true,
        description: 'Document field to compare.',
      ),
      Param(
        'value',
        ParamType.json,
        required: true,
        description: 'Exact JSON value to match.',
      ),
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
    ],
    handler: (ctx, args) async {
      final opened = await _open(ctx, _databaseName(args['database']));
      try {
        final rows = opened.db
            .collection(args['collection']! as String)
            .findBy(args['field']! as String, args['value']);
        return OpOutcome.data({'documents': rows, 'count': rows.length});
      } finally {
        await opened.db.close();
      }
    },
  ),
  Operation(
    name: 'db.insert',
    summary: 'Insert a JSON document with a unique `_id`.',
    description:
        'The transaction fails with `already_exists` if the stable `_id` is already in the collection.',
    kind: OperationKind.write,
    scope: OperationScope.project,
    params: const [
      Param(
        'collection',
        ParamType.string,
        required: true,
        description: 'Collection name.',
      ),
      Param(
        'document',
        ParamType.object,
        required: true,
        description: 'JSON object with a unique non-empty string `_id`.',
      ),
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
    ],
    errors: {ErrorCode.alreadyExists: 'That `_id` already exists.'},
    handler: (ctx, args) async {
      final opened = await _open(ctx, _databaseName(args['database']));
      try {
        await _translate(
          () => opened.db
              .collection(args['collection']! as String)
              .insert((args['document']! as Map).cast<String, Object?>()),
        );
        return await _save(opened, {'inserted': true});
      } catch (_) {
        await opened.db.close();
        rethrow;
      }
    },
  ),
  Operation(
    name: 'db.upsert',
    summary: 'Insert or replace a document by stable `_id`.',
    description:
        'Atomically replaces the existing document with the same `_id`.',
    kind: OperationKind.write,
    scope: OperationScope.project,
    params: const [
      Param(
        'collection',
        ParamType.string,
        required: true,
        description: 'Collection name.',
      ),
      Param(
        'document',
        ParamType.object,
        required: true,
        description: 'JSON object with a stable non-empty string `_id`.',
      ),
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
    ],
    handler: (ctx, args) async {
      final opened = await _open(ctx, _databaseName(args['database']));
      try {
        await _translate(
          () => opened.db
              .collection(args['collection']! as String)
              .upsert((args['document']! as Map).cast<String, Object?>()),
        );
        return await _save(opened, {'saved': true});
      } catch (_) {
        await opened.db.close();
        rethrow;
      }
    },
  ),
  Operation(
    name: 'db.delete',
    summary: 'Delete one document after a preview and confirmation.',
    description:
        'Destructive. Preview the target document, then repeat with its confirmation token to commit the deletion.',
    kind: OperationKind.destructive,
    scope: OperationScope.project,
    params: const [
      Param(
        'collection',
        ParamType.string,
        required: true,
        description: 'Collection name.',
      ),
      Param(
        'id',
        ParamType.string,
        required: true,
        positional: true,
        description: 'Stable document `_id` to remove.',
      ),
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
    ],
    handler: (ctx, args) async {
      final opened = await _open(ctx, _databaseName(args['database']));
      try {
        final collection = opened.db.collection(args['collection']! as String);
        final old = collection.get(args['id']! as String);
        if (old == null)
          throw OpError(ErrorCode.notFound, 'Document not found.');
        final pendingKey = crypto.sha256
            .convert(
              utf8.encode(
                jsonEncode({
                  'database': opened.name,
                  'collection': args['collection'],
                  'id': args['id'],
                  'snapshot': opened.before,
                }),
              ),
            )
            .toString();
        await collection.delete(args['id']! as String);
        final confirmation = args['confirmation'] as String?;
        final pending = ctx.pendingDatabaseSnapshots[pendingKey];
        if (confirmation == null) {
          final after = opened.storage.value;
          if (after != null) ctx.pendingDatabaseSnapshots[pendingKey] = after;
        } else if (pending != null) {
          opened.storage.value = pending;
          ctx.pendingDatabaseSnapshots.remove(pendingKey);
        }
        return await _save(opened, {'deleted': old});
      } catch (_) {
        await opened.db.close();
        rethrow;
      }
    },
  ),
  Operation(
    name: 'db.import',
    summary: 'Import documents into a collection by stable `_id`.',
    description:
        'Upserts each JSON document in one transaction. This merges those IDs and leaves other documents untouched.',
    kind: OperationKind.write,
    scope: OperationScope.project,
    params: const [
      Param(
        'collection',
        ParamType.string,
        required: true,
        description: 'Collection name.',
      ),
      Param(
        'documents',
        ParamType.array,
        required: true,
        items: Param('', ParamType.object),
        description: 'JSON document objects. Use --args or MCP for objects.',
      ),
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
    ],
    handler: (ctx, args) async {
      final opened = await _open(ctx, _databaseName(args['database']));
      try {
        final documents = (args['documents']! as List).cast<Map>();
        await _translate(
          () => opened.db.transaction((tx) {
            for (final raw in documents) {
              tx.upsert(
                args['collection']! as String,
                raw.cast<String, Object?>(),
              );
            }
          }),
        );
        return await _save(opened, {'imported': documents.length});
      } catch (_) {
        await opened.db.close();
        rethrow;
      }
    },
  ),
  Operation(
    name: 'db.export',
    summary: 'Export a collection as JSON documents.',
    description:
        'Returns decrypted document data for backup or migration. MCP callers must be trusted to receive the contents.',
    kind: OperationKind.read,
    scope: OperationScope.project,
    idempotent: true,
    params: const [
      Param(
        'collection',
        ParamType.string,
        required: true,
        description: 'Collection name.',
      ),
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
      Param(
        'limit',
        ParamType.integer,
        defaultValue: 1000,
        min: 1,
        max: 1000,
        description: 'Maximum documents to return (1 to 1000).',
      ),
      Param(
        'offset',
        ParamType.integer,
        defaultValue: 0,
        min: 0,
        description: 'Number of earlier `_id`-ordered documents to skip.',
      ),
    ],
    handler: (ctx, args) async {
      final opened = await _open(ctx, _databaseName(args['database']));
      try {
        final documents = opened.db
            .collection(args['collection']! as String)
            .all(limit: args['limit']! as int, offset: args['offset']! as int);
        return OpOutcome.data({
          'schemaVersion': opened.db.schema.version,
          'collection': args['collection'],
          'documents': documents,
          if (documents.length == args['limit'])
            'nextOffset': (args['offset']! as int) + documents.length,
        });
      } finally {
        await opened.db.close();
      }
    },
  ),
  Operation(
    name: 'db.drop',
    summary: 'Delete an encrypted database after a preview and confirmation.',
    description:
        'Destructive. This removes the whole database snapshot; preview and confirm it before deleting.',
    kind: OperationKind.destructive,
    scope: OperationScope.project,
    params: const [
      Param(
        'database',
        ParamType.string,
        defaultValue: _defaultDatabase,
        description: 'Database name; defaults to `game`.',
      ),
    ],
    handler: (ctx, args) {
      final name = _databaseName(args['database']);
      final path = '$_databaseDirectory/$name.json';
      final before = ctx.files.read(ctx.project!.resolve(path));
      if (before == null)
        throw OpError(ErrorCode.notFound, 'Database "$name" not found.');
      return OpOutcome.proposal(
        Proposal([
          FileChange(path: path, before: before),
        ], summary: 'Delete encrypted database "$name".'),
        data: {'dropped': name},
      );
    },
  ),
];
