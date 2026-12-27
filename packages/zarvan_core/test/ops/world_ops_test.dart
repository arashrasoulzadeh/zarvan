import 'package:zarvan_core/zarvan_core.dart' show World;
import 'package:zarvan_core/zarvan_core_ops.dart';
import 'package:test/test.dart';

import 'support.dart';

const moving = {
  'entities': [
    {
      'name': 'ball',
      'components': {
        'position': {'x': 0.0, 'y': 0.0},
        'velocity': {'x': 60.0, 'y': 0.0},
      },
    },
    {
      'name': 'still',
      'components': {
        'position': {'x': 5.0, 'y': 5.0},
      },
    },
  ],
};

void main() {
  worldPatchModeTests();
  test('world.snapshot projects components and regions', () async {
    final s = await Scratch.create();
    final built = await s.map('world.build', {'json': moving});
    final id = built['worldId'] as String;
    final projected = await s.map('world.snapshot', {
      'worldId': id,
      'components': ['position'],
      'region': {'x': 0, 'y': 0, 'width': 1, 'height': 1},
    });
    expect(projected['partial'], isTrue);
    final entities = projected['entities'] as List;
    expect(entities, hasLength(1));
    expect((entities.first as Map)['components'], {'position': {'x': 0.0, 'y': 0.0}});
    expect(await s.failure('world.snapshot', {
      'worldId': id, 'components': ['unknown'],
    }), ErrorCode.validationFailed);
    expect(await s.failure('world.snapshot', {
      'worldId': id, 'region': {'x': 0, 'y': 0, 'width': -1, 'height': 1},
    }), ErrorCode.validationFailed);
    expect(await s.failure('world.snapshot', {
      'worldId': id, 'region': {'x': 0, 'y': 0, 'width': 1, 'height': 1, 'extra': 2},
    }), ErrorCode.validationFailed);
  });
  test(
    'variable operations inspect, preview and write sandbox values',
    () async {
      final s = await Scratch.create();
      final built = await s.map('world.build', {
        'json': {'entities': []},
        'variables': [
          {
            'id': 'coins',
            'name': 'coins',
            'scope': 'game',
            'type': 'integer',
            'defaultValue': 0,
            'min': 0,
          },
        ],
      });
      final worldId = built['worldId'] as String;
      expect(
        (await s.map('variable.list', {'worldId': worldId}))['definitions'],
        hasLength(1),
      );
      final args = {'worldId': worldId, 'id': 'coins'};
      expect(
        (await s.map('variable.preview', {...args, 'value': 5}))['value'],
        5,
      );
      expect((await s.map('variable.read', args))['value'], 0);
      expect(
        (await s.map('variable.write', {...args, 'value': 5}))['value'],
        5,
      );
      expect(
        await s.failure('variable.write', {...args, 'value': -1}),
        ErrorCode.validationFailed,
      );
      expect((await s.map('variable.read', args))['value'], 5);
      final writes = [
        {'id': 'coins', 'value': 7},
      ];
      expect(
        (await s.map('variable.preview_batch', {
          'worldId': worldId,
          'writes': writes,
        }))['writes'],
        isNotEmpty,
      );
      expect((await s.map('variable.read', args))['value'], 5);
      await s.map('variable.write_batch', {
        'worldId': worldId,
        'writes': writes,
      });
      expect((await s.map('variable.read', args))['value'], 7);
    },
  );
  test(
    'build, step, snapshot: physics is opt-in for headless worlds',
    () async {
      final s = await Scratch.create();
      final built = await s.map('world.build', {'json': moving});
      expect(built['entities'], 2);
      expect(built['systems'], isEmpty);
      final id = built['worldId']! as String;

      final stepped = await s.map('world.step', {'worldId': id, 'ticks': 60});
      expect(stepped['tick'], 60);

      final snap = await s.map('world.snapshot', {'worldId': id});
      final byId = {
        for (final e in snap['entities']! as List)
          (e as Map)['id']: e['components'] as Map,
      };
      final ball = byId[(built['named']! as Map)['ball']]!['position'] as Map;
      expect(ball['x'], 0.0, reason: 'no physics systems were selected');
      final still = byId[(built['named']! as Map)['still']]!['position'] as Map;
      expect(still['x'], 5.0);
    },
  );

  test('build from a project level; worlds touch no files', () async {
    final s = await Scratch.create();
    final before = s.read('assets/levels/level1.json');
    final id =
        (await s.map('world.build', {
              'path': 'assets/levels/level1.json',
            }))['worldId']!
            as String;
    await s.data('world.step', {'worldId': id, 'ticks': 10});
    expect(s.read('assets/levels/level1.json'), before);
  });

  test('query by component and field, patch, discard', () async {
    final s = await Scratch.create();
    final built = await s.map('world.build', {'json': moving});
    final id = built['worldId']! as String;
    final q =
        await s.data('world.query', {
              'worldId': id,
              'component': 'position',
              'where': {'x': 5.0},
            })
            as List;
    expect(q, hasLength(1));
    final entityId = (q.single as Map)['id'];
    await s.data('world.patch', {
      'worldId': id,
      'patch': {
        'entities': [
          {
            'id': entityId,
            'components': {
              'position': {'x': 99.0, 'y': 5.0},
            },
          },
        ],
      },
    });
    expect(
      ((await s.data('world.query', {
            'worldId': id,
            'component': 'position',
            'where': {'x': 99.0},
          }))
          as List),
      hasLength(1),
    );
    expect(
      await s.failure('world.patch', {
        'worldId': id,
        'patch': {'entities': 5},
      }),
      ErrorCode.validationFailed,
    );
    await s.data('world.discard', {'worldId': id});
    expect(await s.failure('world.step', {'worldId': id}), ErrorCode.notFound);
    expect(
      await s.failure('world.discard', {'worldId': id}),
      ErrorCode.notFound,
    );
  });

  test('a rejected world.patch returns machine-readable details', () async {
    final s = await Scratch.create();
    final built = await s.map('world.build', {'json': moving});
    final id = built['worldId']! as String;
    final entityId =
        ((await s.data('world.query', {'worldId': id, 'component': 'position'})
                    as List)
                .first
            as Map)['id'];
    final r = await s.call('world.patch', {
      'worldId': id,
      'strict': true,
      'patch': {
        'entities': [
          {
            'id': entityId,
            'components': {
              'positon': {'x': 1, 'y': 2},
            },
          },
        ],
      },
    });
    expect(r.ok, isFalse);
    final details = r.error!.details!;
    expect(details['code'], 'patch_invalid');
    final problems = (details['problems']! as List).cast<Map>();
    expect(problems.single['path'], 'entities[0].components.positon');
    expect(problems.single['message'], contains('did you mean'));
  });

  test('world.describe returns the data summary of a built world', () async {
    final s = await Scratch.create();
    final built = await s.map('world.build', {'json': moving});
    final d = await s.map('world.describe', {
      'worldId': built['worldId']! as String,
    });
    expect(d['entities'], greaterThan(0));
    expect((d['components'] as Map).containsKey('position'), isTrue);
    expect(d['systems'], isA<List>());
  });

  test('bad systems, the world cap and expiry', () async {
    final s = await Scratch.create();
    expect(
      await s.failure('world.build', {
        'json': moving,
        'systems': ['nope'],
      }),
      ErrorCode.invalidParams,
    );
    for (var i = 0; i < 4; i++) {
      await s.data('world.build', {'json': moving});
    }
    expect(
      await s.failure('world.build', {'json': moving}),
      ErrorCode.rateLimited,
    );

    var now = DateTime(2026, 1, 1);
    final sandbox = WorldSandbox(ttl: const Duration(minutes: 10));
    final world = (await Scratch.create())
        .ctx
        .sandbox; // unused; ensures the context exposes a sandbox
    expect(world.count, 0);
    final id = sandbox.add(_world(), now)!;
    expect(sandbox.get(id, now), isNotNull);
    now = now.add(const Duration(minutes: 11));
    expect(sandbox.get(id, now), isNull, reason: 'idle worlds expire');
  });

  test('worlds are allowed on a read-only server', () async {
    final s = await Scratch.create(readOnly: true);
    expect((await s.call('world.build', {'json': moving})).ok, isTrue);
  });
}

World _world() => World(width: 10, height: 10);

void worldPatchModeTests() {
  test(
    'world.patch dryRun reports problems with paths and changes nothing',
    () async {
      final s = await Scratch.create();
      final built = await s.map('world.build', {'json': moving});
      final id = built['worldId']! as String;
      final q =
          await s.data('world.query', {'worldId': id, 'component': 'position'})
              as List;
      final entityId = (q.first as Map)['id'];
      final out = await s.map('world.patch', {
        'worldId': id,
        'dryRun': true,
        'patch': {
          'entities': [
            {
              'id': entityId,
              'components': {
                'warp': {},
                'position': {'x': 77.0, 'y': 0.0},
              },
            },
            {'id': 9999},
          ],
        },
      });
      expect(out['applied'], isFalse);
      expect(out['ok'], isFalse);
      final paths = [
        for (final p in out['problems']! as List) (p as Map)['path'],
      ];
      expect(paths, ['entities[0].components.warp', 'entities[1].id']);
      final unchanged =
          await s.data('world.query', {
                'worldId': id,
                'component': 'position',
                'where': {'x': 77.0},
              })
              as List;
      expect(unchanged, isEmpty);
    },
  );

  test(
    'world.patch strict fails on a dead entity but lenient skips it',
    () async {
      final s = await Scratch.create();
      final id =
          (await s.map('world.build', {'json': moving}))['worldId']! as String;
      final patch = {
        'entities': [
          {'id': 9999},
        ],
      };
      expect(
        await s.failure('world.patch', {
          'worldId': id,
          'strict': true,
          'patch': patch,
        }),
        ErrorCode.validationFailed,
      );
      final lenient = await s.map('world.patch', {
        'worldId': id,
        'patch': patch,
      });
      expect(lenient['applied'], isTrue);
    },
  );
}
