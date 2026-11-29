# zarvan_database

A small, pure-Dart JSON document database for ZARVAN games, tools and agents.
It is **not SQL and does not use SQLite**. Documents use stable string `_id`
values, named collections, versioned snapshots, optional equality indexes, and
serialized transactions. Storage is injected, so `zarvan_core` does not depend
on Flutter, a filesystem, or a platform database.

```dart
final database = await Database.open(
  name: 'quiz-content',
  storage: KeyValueDatabaseStorage(store, key: 'quiz-content'),
  schema: const DatabaseSchema(
    version: 1,
    indexedFields: {'questions': {'categoryId'}},
  ),
);

await database.collection('questions').insert({
  '_id': 'space.earth',
  'categoryId': 'space',
  'name': {'en': 'Earth', 'fa': 'زمین'},
  'images': ['assets/images/space/earth.webp'],
});
final planets = database.collection('questions').findBy('categoryId', 'space');
final firstPage = database.collection('questions').all(limit: 20);
```

## Persistence and security

`KeyValueDatabaseStorage` from `zarvan_core_ops` adapts ZARVAN's
platform-neutral `KeyValueStore`; a game can implement `DatabaseStorage` for
IndexedDB, a file, or another backend.
Snapshots are plain JSON unless a `DatabaseCipher` is supplied. For private
data, use `AesGcmDatabaseCipher` and obtain its key from the operating system's
secure key store. Zarvan never stores the encryption key beside the snapshot.
The encrypted envelope uses AES-256-GCM, a fresh nonce per write, and an
authentication tag; modified snapshots or incorrect keys fail to open.
For CLI and MCP use, `zarvan db keygen` writes one random key per project to
`.env` without printing it and adds `.env` to `.gitignore`. Shipped apps must
retrieve their key from OS secure storage; never bundle the development `.env`.

`DatabaseSchema` declares a positive schema version and fields to index. Indexes
are rebuilt in memory on open and after each commit. `Database.open` accepts
one-step migrations keyed by their source version; it refuses unknown newer
schemas or missing migration steps rather than silently dropping data.

Collections can be enumerated in stable `_id` order with `all(limit: ...)` or
queried by exact field value with `findBy`. Both return defensive copies, so
callers cannot mutate committed data outside a transaction.

## Transactions and deterministic simulation

Transactions operate on an isolated snapshot, run in call order, roll back on
an exception, and persist once at commit. Keep file/network work outside the
transaction callback. The engine simulation should not read storage during a
fixed tick; load a snapshot before a run and apply committed changes between
simulation steps. Agent-facing code can inspect collection/index metadata and
use stable ids, exact-value filters, and machine-readable `DatabaseException`
codes without receiving executable query strings.

This first version targets local game data and content catalogs. It does not
provide a network server, SQL compatibility, multi-process locking, or automatic
semantic image recognition.
