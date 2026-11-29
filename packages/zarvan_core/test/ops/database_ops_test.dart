import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core_ops.dart';

void main() {
  late Directory project;
  late MemoryFiles files;
  late OpContext context;
  late OperationRegistry registry;

  setUp(() {
    project = Directory.systemTemp.createTempSync('zarvan_db_ops_');
    files = MemoryFiles();
    context = OpContext(
      project: ProjectRoot(project.path),
      files: files,
      databaseKey: 'AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE',
      actor: 'test',
    );
    registry = buildRegistry();
  });

  tearDown(() => project.deleteSync(recursive: true));

  test(
    'CLI and MCP registry share encrypted create, write, query and export',
    () async {
      final create = await registry.call('db.create', {}, context);
      expect(create.ok, isTrue, reason: create.error?.message);
      final path = p.join(context.project!.root, '.zarvan/databases/game.json');
      final snapshot = files.read(path)!;
      expect(snapshot, startsWith('zarvan-db-aesgcm-v1:'));

      final write = await registry.call('db.insert', {
        'collection': 'questions',
        'document': {
          '_id': 'space.earth',
          'categoryId': 'space',
          'answer': 'Earth',
        },
      }, context);
      expect(write.ok, isTrue, reason: write.error?.message);
      expect(files.read(path), isNot(contains('space.earth')));

      final query = await registry.call('db.find', {
        'collection': 'questions',
        'field': 'categoryId',
        'value': 'space',
      }, context);
      expect(query.ok, isTrue, reason: query.error?.message);
      expect((query.data! as Map)['count'], 1);

      final nullQuery = await registry.call('db.find', {
        'collection': 'questions',
        'field': 'optionalMetadata',
        'value': null,
      }, context);
      expect(nullQuery.ok, isTrue, reason: nullQuery.error?.message);
      expect((nullQuery.data! as Map)['count'], 1);

      final export = await registry.call('db.export', {
        'collection': 'questions',
      }, context);
      expect(export.ok, isTrue, reason: export.error?.message);
      expect(
        (((export.data! as Map)['documents']! as List).single as Map)['_id'],
        'space.earth',
      );
    },
  );

  test('database writes require the generated per-project key', () async {
    context = OpContext(project: ProjectRoot(project.path), files: files);
    final status = await registry.call('db.key_status', {}, context);
    expect((status.data! as Map)['configured'], isFalse);
    final create = await registry.call('db.create', {}, context);
    expect(create.ok, isFalse);
    expect(create.error?.code, ErrorCode.forbidden);
  });

  test(
    'project key provider resolves per-game .env without exposing the key',
    () async {
      final key = context.databaseKey!;
      File(
        p.join(project.path, '.env'),
      ).writeAsStringSync('ZARVAN_DB_KEY=$key\n');
      final providerContext = OpContext(
        project: ProjectRoot(project.path),
        files: files,
        databaseKeyProvider: readDatabaseKey,
      );
      final status = await registry.call('db.key_status', {}, providerContext);
      expect((status.data! as Map)['configured'], isTrue);
      expect((status.data! as Map).containsKey('key'), isFalse);
    },
  );

  test('delete previews and requires its confirmation token', () async {
    await registry.call('db.create', {}, context);
    await registry.call('db.insert', {
      'collection': 'items',
      'document': {'_id': 'one', 'value': 1},
    }, context);
    final path = p.join(context.project!.root, '.zarvan/databases/game.json');
    final before = files.read(path);
    final preview = await registry.call('db.delete', {
      'collection': 'items',
      'id': 'one',
    }, context);
    expect(preview.ok, isTrue);
    expect((preview.data! as Map)['preview'], isTrue);
    expect(files.read(path), before);
    final confirmation = (preview.data! as Map)['confirmation'] as String;
    final applied = await registry.call('db.delete', {
      'collection': 'items',
      'id': 'one',
      'confirmation': confirmation,
      'apply': true,
    }, context);
    expect(applied.ok, isTrue, reason: applied.error?.message);
    expect(files.read(path), isNot(before));
    final remaining = await registry.call('db.list', {
      'collection': 'items',
    }, context);
    expect((remaining.data! as Map)['count'], 0);
  });
}
