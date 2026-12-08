---
title: "Core · Portable document database"
description: "Pure-Dart JSON document database with stable _id collections, exact-value indexes, serialized transactions, schema migrations, and optional AES-256-GCM encryption."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">PURE DART · ZERO FLUTTER · NOT SQLITE</p>

# Portable document database

`zarvan_core/database.dart` is ZARVAN's pure-Dart JSON document database for local game state and content catalogs. It stores named collections of JSON documents keyed by stable string `_id` values, maintains in-memory exact-value indexes, runs serialized rollback-capable transactions, enforces explicit single-step schema migrations, and supports optional AES-256-GCM snapshot encryption. It is **not SQL and does not use SQLite**.

**Runtime:** Pure Dart (`sdk: ^3.9.0`) · **Audience:** developers, game makers, agents · **Internal dependencies:** none (`cryptography` only)
</div>

## Install and import

Not published on pub.dev yet (pre-1.0). Depend on it via Git in `pubspec.yaml`:

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
```

```dart
import 'package:zarvan_core/database.dart';
```

## Quick start: open, query, transact, and migrate

The game chooses the durable backend and injects it as a `DatabaseStorage`. `KeyValueDatabaseStorage` from `package:zarvan_core/zarvan_core_ops.dart` adapts ZARVAN's `KeyValueStore`; custom adapters can persist a snapshot to IndexedDB, a file, or platform preferences, and `MemoryDatabaseStorage` is built in for tests and previews.

```dart
import 'package:zarvan_core/database.dart';

Future<void> main() async {
  final storage = MemoryDatabaseStorage();

  // 1. Open database v1 with an equality index on questions.categoryId.
  var db = await Database.open(
    name: 'quiz',
    storage: storage,
    schema: const DatabaseSchema(
      version: 1,
      indexedFields: {'questions': {'categoryId'}},
    ),
  );

  // 2. Insert and query documents (reads return defensive copies).
  await db.collection('questions').insert({
    '_id': 'space.earth',
    'categoryId': 'space',
    'image': 'assets/images/earth.webp',
  });
  final spaceQuestions = db.collection('questions').findBy('categoryId', 'space');
  print('Found ${spaceQuestions.length} space question(s)');

  // 3. Multi-document atomic transaction (rolls back on any thrown error).
  await db.transaction((tx) {
    tx.upsert('questions', {
      '_id': 'space.mars',
      'categoryId': 'space',
      'image': 'assets/images/mars.webp',
    });
    tx.upsert('meta', {'_id': 'stats', 'count': 2});
  });
  await db.close();

  // 4. Re-open at v2 with an explicit 1 -> 2 migration step.
  db = await Database.open(
    name: 'quiz',
    storage: storage,
    schema: const DatabaseSchema(
      version: 2,
      indexedFields: {'questions': {'categoryId'}},
    ),
    migrations: {
      1: (snapshot) {
        final collections = (snapshot['collections'] as Map).cast<String, Object?>();
        final rows = (collections['questions'] as List).cast<Map>();
        collections['questions'] = [
          for (final row in rows)
            {...row.cast<String, Object?>(), 'difficulty': 'normal'},
        ];
        return snapshot;
      },
    },
  );
  print(db.collection('questions').get('space.earth'));
}
```

When integrating with `zarvan_core`'s `KeyValueStore`, pass `KeyValueDatabaseStorage(saveStore, key: 'quiz-db')` from `package:zarvan_core/zarvan_core_ops.dart` as `storage`.

## Key exported APIs

| Symbol | Role | Key members |
|---|---|---|
| `Database` | Root handle managing snapshot lifecycle & transactions | `open(...)`, `name`, `storage`, `schema`, `cipher`, `collectionNames`, `collection(name)`, `transaction(action)`, `flush()`, `close()` |
| `DatabaseCollection` | Typed handle for CRUD on one collection | `name`, `get(id)`, `findBy(field, value)`, `all({limit, offset})`, `length`, `insert(doc)`, `upsert(doc)`, `delete(id)` |
| `DatabaseTransaction` | Isolated transaction context (valid inside callback only) | `get(collection, id)`, `insert(collection, doc)`, `upsert(collection, doc)`, `delete(collection, id)` |
| `DatabaseSchema` | Positive schema version and equality-indexed fields | `DatabaseSchema({version = 1, indexedFields = const {}})` |
| `DatabaseMigration` | Typedef for one-version snapshot upgrade functions | `Map<String, Object?> Function(Map<String, Object?> snapshot)` |
| `DatabaseStorage` | Pluggable snapshot persistence boundary | `read()`, `write(String value)`, `clear()` |
| `MemoryDatabaseStorage` | In-memory `DatabaseStorage` for tests and previews | `MemoryDatabaseStorage([this.value])`, `value` |
| `DatabaseCipher` | Authenticated encryption boundary for snapshots | `encrypt(String plaintext)`, `decrypt(String ciphertext)` |
| `AesGcmDatabaseCipher` | AES-256-GCM cipher (`zarvan-db-aesgcm-v1:` envelope) | `AesGcmDatabaseCipher(SecretKey key)`, `AesGcmDatabaseCipher.fromBase64Url(String encodedKey)` |
| `DatabaseException` | Structured error with machine-readable `code` | `code`, `message` |

## Encryption and `zarvan db` CLI workflow

Snapshots are plain JSON by default. For private data, pass `AesGcmDatabaseCipher` with a 256-bit key retrieved from the platform's secure key storage:

```dart
final cipher = AesGcmDatabaseCipher.fromBase64Url(base64UrlKey32Bytes);
final db = await Database.open(
  name: 'player-save',
  storage: mySecureFileStorage,
  cipher: cipher,
);
```

For project content authoring, the CLI and MCP/HTTP API in `zarvan_tools` manage encrypted databases under `.zarvan/databases/<name>.json`:

```bash
zarvan db keygen
zarvan db key-status --json
zarvan db create
zarvan db insert --collection questions --args '{"document":{"_id":"space.earth","categoryId":"space","answer":"Earth"}}'
zarvan db find --collection questions --field categoryId --value space
zarvan db export --collection questions
```

- `zarvan db keygen` creates one random key per game in that project's local `.env`, restricts file permissions (`0600`) on macOS/Linux, adds `.env` to `.gitignore`, and never prints the key.
- CLI and MCP load `ZARVAN_DB_KEY` from `.env`, falling back to the process environment if the project has no key.
- App builds must retrieve their key from the device's secure storage; **never bundle `.env` or the key in an APK, IPA, or web app**.

## Error codes (`DatabaseException.code`)

| `code` | When thrown |
|---|---|
| `invalid_name` / `invalid_collection` | Database or collection name is empty or whitespace. |
| `invalid_schema_version` / `invalid_index` | `schema.version < 1` or empty indexed collection/field name. |
| `invalid_id` / `invalid_document` | Missing/empty string `_id` or non-JSON-encodable value. |
| `duplicate_id` | `insert` called with an `_id` that already exists in the collection. |
| `decrypt_failed` | Wrong AES-256-GCM key or tampered/corrupted ciphertext. |
| `unsupported_format` | Snapshot `formatVersion` is not `1`. |
| `schema_too_new` / `migration_missing` | Stored `schemaVersion` exceeds `schema.version`, or a step `v -> v + 1` is missing. |
| `invalid_limit` / `invalid_offset` | `all(limit: ...)` received `limit < 1` or `offset < 0`. |
| `closed` / `transaction_closed` | Operation attempted after `close()` or outside `transaction(...)` callback. |

## Behavior, simulation safety, and limits

- **Defensive copies & ordering:** `get`, `findBy`, and `all` return deep JSON copies; `findBy` and `all` return results sorted by `_id`, and `collectionNames` is sorted.
- **Transactions:** Writes run through serialized transactions in call order; a thrown error rolls back all changes, and successful commits persist one snapshot.
- **Encryption boundary:** `AesGcmDatabaseCipher` uses a fresh 12-byte nonce and 16-byte authentication tag per write, but the host application remains responsible for key storage, access control, and durable backend choice.
- **Simulation ticks:** Load and save outside the fixed simulation tick; keep network and file I/O out of transaction callbacks.
- **Scope:** Designed for local game state and content catalogs. It does not provide a remote database server, multi-process locking, SQL, or semantic image matching.

## Next steps

- [Database Editor in ZARVAN Studio](../studio/database-editor.md) — visual inspection and editing of encrypted `.zarvan/databases/` snapshots
- [`zarvan_tools`](../packages/zarvan_tools.md) and [Operations reference](../reference/operations.md#db) — all `db.*` CLI, MCP, REST, and JSON-RPC operations
- [Package README and source](../../packages/zarvan_core/README.md#core-modules) · [All packages](../packages.md)
