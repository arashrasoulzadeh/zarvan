import 'package:cryptography/cryptography.dart';
import 'package:test/test.dart';
import 'package:zarvan_database/zarvan_database.dart';

void main() {
  test('persists documents and rebuilds declared equality indexes', () async {
    final storage = MemoryDatabaseStorage();
    final schema = DatabaseSchema(
      indexedFields: {
        'questions': {'categoryId'},
      },
    );
    var db = await Database.open(
      name: 'catalog',
      storage: storage,
      schema: schema,
    );

    await db.collection('questions').insert({
      '_id': 'space.earth',
      'categoryId': 'space',
      'images': ['assets/images/earth.webp'],
    });
    expect(
      db.collection('questions').findBy('categoryId', 'space'),
      hasLength(1),
    );
    await db.close();

    db = await Database.open(name: 'catalog', storage: storage, schema: schema);
    expect(
      db.collection('questions').get('space.earth')!['categoryId'],
      'space',
    );
    expect(
      db.collection('questions').findBy('categoryId', 'space'),
      hasLength(1),
    );
  });

  test(
    'transactions commit once and roll back when the action fails',
    () async {
      final storage = MemoryDatabaseStorage();
      final db = await Database.open(name: 'items', storage: storage);
      await db.transaction((tx) {
        tx.insert('items', {'_id': 'one', 'value': 1});
        tx.insert('items', {'_id': 'two', 'value': 2});
      });
      final committed = storage.value;

      await expectLater(
        db.transaction((tx) {
          tx.delete('items', 'one');
          tx.insert('items', {'_id': 'three', 'value': 3});
          throw StateError('rollback');
        }),
        throwsStateError,
      );
      expect(storage.value, committed);
      expect(db.collection('items').length, 2);
    },
  );

  test('serializes concurrent transactions in call order', () async {
    final db = await Database.open(
      name: 'counter',
      storage: MemoryDatabaseStorage(),
    );
    await db.collection('values').insert({'_id': 'counter', 'value': 0});

    await Future.wait([
      db.transaction((tx) async {
        final row = tx.get('values', 'counter')!;
        await Future<void>.delayed(Duration.zero);
        tx.upsert('values', {...row, 'value': (row['value'] as int) + 1});
      }),
      db.transaction((tx) {
        final row = tx.get('values', 'counter')!;
        tx.upsert('values', {...row, 'value': (row['value'] as int) + 1});
      }),
    ]);

    expect(db.collection('values').get('counter')!['value'], 2);
  });

  test('runs one-version migrations before exposing the database', () async {
    final storage = MemoryDatabaseStorage();
    final old = await Database.open(
      name: 'migration',
      storage: storage,
      schema: const DatabaseSchema(version: 1),
    );
    await old.collection('items').insert({'_id': 'a', 'old': true});
    await old.close();

    final migrated = await Database.open(
      name: 'migration',
      storage: storage,
      schema: const DatabaseSchema(version: 2),
      migrations: {
        1: (snapshot) {
          final collections = (snapshot['collections'] as Map)
              .cast<String, Object?>();
          final rows = (collections['items'] as List).cast<Map>();
          collections['items'] = [
            for (final row in rows)
              {...row.cast<String, Object?>(), 'new': row['old']},
          ];
          return snapshot;
        },
      },
    );

    expect(migrated.collection('items').get('a')!['new'], isTrue);
    await migrated.close();
    final reopened = await Database.open(
      name: 'migration',
      storage: storage,
      schema: const DatabaseSchema(version: 2),
    );
    expect(reopened.collection('items').get('a')!['new'], isTrue);
  });

  test('AES-GCM hides stored data and detects tampering', () async {
    final key = SecretKeyData(List<int>.filled(32, 7));
    final cipher = AesGcmDatabaseCipher(key);
    final storage = MemoryDatabaseStorage();
    final db = await Database.open(
      name: 'private',
      storage: storage,
      cipher: cipher,
    );
    await db.collection('profiles').insert({
      '_id': 'player-1',
      'email': 'private@example.test',
    });
    expect(storage.value, startsWith('zarvan-db-aesgcm-v1:'));
    expect(storage.value, isNot(contains('private@example.test')));
    await db.close();

    final reopened = await Database.open(
      name: 'private',
      storage: storage,
      cipher: cipher,
    );
    expect(
      reopened.collection('profiles').get('player-1')!['email'],
      'private@example.test',
    );

    storage.value = '${storage.value}tampered';
    await expectLater(
      Database.open(name: 'private', storage: storage, cipher: cipher),
      throwsA(
        isA<DatabaseException>().having(
          (error) => error.code,
          'code',
          'decrypt_failed',
        ),
      ),
    );
  });

  test(
    'lists documents in stable order and indexes null consistently',
    () async {
      final db = await Database.open(
        name: 'listing',
        storage: MemoryDatabaseStorage(),
        schema: const DatabaseSchema(
          indexedFields: {
            'items': {'optional'},
          },
        ),
      );
      final items = db.collection('items');
      await items.insert({'_id': 'z'});
      await items.insert({'_id': 'a', 'optional': null});
      await items.insert({'_id': 'm', 'optional': 'set'});

      expect(items.all().map((row) => row['_id']), ['a', 'm', 'z']);
      expect(items.all(limit: 2).map((row) => row['_id']), ['a', 'm']);
      expect(items.all(limit: 2, offset: 1).map((row) => row['_id']), [
        'm',
        'z',
      ]);
      expect(items.findBy('optional', null), hasLength(2));
      await expectLater(
        () => items.all(limit: 0),
        throwsA(
          isA<DatabaseException>().having(
            (error) => error.code,
            'code',
            'invalid_limit',
          ),
        ),
      );
    },
  );

  test('reports duplicate ids with a stable recovery code', () async {
    final db = await Database.open(
      name: 'dupes',
      storage: MemoryDatabaseStorage(),
    );
    await db.collection('items').insert({'_id': 'one'});
    await expectLater(
      db.collection('items').insert({'_id': 'one'}),
      throwsA(
        isA<DatabaseException>().having(
          (error) => error.code,
          'code',
          'duplicate_id',
        ),
      ),
    );
  });
}
