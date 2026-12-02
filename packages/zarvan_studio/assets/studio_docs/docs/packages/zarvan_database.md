# zarvan_database

`zarvan_database` is Zarvan's pure-Dart document database package. It works
with named collections of JSON documents and stable string `_id` values. It is
not SQL and does not use SQLite.

```yaml
dependencies:
  zarvan_database:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_database
      ref: main
```

## Open a database

The game chooses the durable backend and injects it. `KeyValueDatabaseStorage`
from `zarvan_core_ops` adapts Zarvan's `KeyValueStore`; custom adapters can
store a snapshot in IndexedDB, a file, or another platform facility.
`MemoryDatabaseStorage` is available for tests and previews.

```dart
final db = await Database.open(
  name: 'quiz',
  storage: KeyValueDatabaseStorage(saveStore, key: 'quiz-db'),
  schema: const DatabaseSchema(
    version: 1,
    indexedFields: {'questions': {'categoryId'}},
  ),
);

await db.collection('questions').insert({
  '_id': 'space.earth',
  'categoryId': 'space',
  'image': 'assets/images/earth.webp',
});
final spaceQuestions = db.collection('questions').findBy('categoryId', 'space');
```

## Behavior and security

- Reads return copies. Writes happen through serialized transactions; a thrown
  error rolls back the transaction and successful commits persist one snapshot.
- Optional exact-value indexes are rebuilt in memory from the snapshot.
- Schema migrations are explicit one-version steps. Missing steps and newer
  unsupported schemas fail with stable `DatabaseException.code` values.
- Snapshots are plain JSON by default. For private data, pass
  `AesGcmDatabaseCipher` with a 256-bit key retrieved from the platform's secure
  key storage. The key must not be stored beside the database. The package
  provides authenticated encryption, but the host application remains
  responsible for key storage, access control, and choosing a durable backend.
- `zarvan db keygen` creates one random key per game in that project's local
  `.env`, restricts file permissions on macOS/Linux, adds the file to
  `.gitignore`, and never prints the key. CLI and MCP load `ZARVAN_DB_KEY` from
  this file, falling back to the process environment if the project has no key.
  App builds must retrieve their key
  from the device's secure storage; never bundle `.env` or the key in an APK,
  IPA, or web app.
- Load and save outside the fixed simulation tick. Keep network and file I/O
  out of transaction callbacks.

The package is designed for local game state and content catalogs. It does not
provide a remote database server, multi-process locking, SQL, or semantic image
matching.
