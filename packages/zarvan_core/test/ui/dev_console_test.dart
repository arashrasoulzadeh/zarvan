import 'dart:convert';

import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

class _NoopSystem extends System {
  _NoopSystem(this.name);
  @override
  final String name;
  @override
  void update(World world, double dt) {}
}

class _FlagComponent {
  bool active;
  int? count;
  String label;
  _FlagComponent({this.active = false, this.count, this.label = 'hi'});

  Map<String, dynamic> toJson() => {
    'active': active,
    'count': count,
    'label': label,
  };

  factory _FlagComponent.fromJson(Map<String, dynamic> json) => _FlagComponent(
    active: json['active'] as bool? ?? false,
    count: (json['count'] as num?)?.toInt(),
    label: json['label'] as String? ?? '',
  );
}

void main() {
  late World world;
  late PrefabRegistry prefabs;
  late DevConsole console;

  setUp(() {
    world = World(width: 800, height: 600);
    registerCoreComponents(world);
    world.components.register<_FlagComponent>(
      'flag',
      (c) => c.toJson(),
      _FlagComponent.fromJson,
    );
    prefabs = PrefabRegistry()
      ..register(
        Prefab(
          name: 'crate',
          entities: [
            LevelEntity(
              name: 'crate',
              components: {
                'position': {'x': 0.0, 'y': 0.0},
              },
            ),
          ],
        ),
      );
    console = DevConsole(worldOf: () => world, prefabs: prefabs);
  });

  group('parsing, errors, and custom commands', () {
    test('ignores empty/whitespace lines', () {
      expect(console.run(''), '');
      expect(console.run('   '), '');
      expect(console.history, isEmpty);
      expect(console.log, isEmpty);
    });

    test('handles quoted arguments and logs output', () {
      expect(console.run('echo "hello world" again'), 'hello world again');
      expect(console.log, ['> echo "hello world" again', 'hello world again']);
    });

    test('unknown command includes suggestion and help hint', () {
      final out = console.run('hepl');
      expect(out, contains('unknown command "hepl"'));
      expect(out, contains('help'));
    });

    test('ConsoleError and arbitrary exceptions are formatted cleanly', () {
      console.addCommand(
        ConsoleCommand('fail1', 'Throws ConsoleError', (_) {
          throw ConsoleError('bad input');
        }),
      );
      console.addCommand(
        ConsoleCommand('fail2', 'Throws StateError', (_) {
          throw StateError('boom');
        }),
      );
      expect(console.run('fail1'), 'error: bad input');
      expect(console.run('fail2'), 'error: Bad state: boom');
      expect(ConsoleError('msg').toString(), 'msg');
    });

    test('reports no world running when worldOf returns null', () {
      final detached = DevConsole(worldOf: () => null);
      expect(detached.run('tick'), 'error: no world is running');
      expect(detached.run('systems'), 'error: no world is running');
    });
  });

  group('history navigation', () {
    test('collapses consecutive duplicates and navigates up/down', () {
      expect(console.previous(), isNull);
      expect(console.next(), '');

      console.run('tick');
      console.run('tick');
      console.run('pause');
      expect(console.history, ['tick', 'pause']);

      expect(console.previous(), 'pause');
      expect(console.previous(), 'tick');
      expect(console.previous(), 'tick');
      expect(console.next(), 'pause');
      expect(console.next(), '');
      expect(console.next(), '');
    });

    test('running a new command resets navigation cursor', () {
      console.run('tick');
      console.run('pause');
      expect(console.previous(), 'pause');
      console.run('resume');
      expect(console.previous(), 'resume');
    });
  });

  group('completions', () {
    test('completes commands, prefabs, components, and help topics', () {
      expect(console.complete(''), equals(console.commandNames));
      expect(console.complete('ti'), ['tick', 'timescale']);
      expect(console.complete('spawn '), ['crate']);
      expect(console.complete('spawn c'), ['crate']);
      expect(console.complete('set 1 fl'), ['flag', 'flagRules']);
      expect(console.complete('help pa'), ['pause']);
      expect(console.complete('echo hi'), isEmpty);

      final noPrefabs = DevConsole(worldOf: () => null);
      expect(noPrefabs.complete('spawn '), isEmpty);
      expect(noPrefabs.complete('set 1 '), isEmpty);
    });
  });

  group('built-in info and time commands', () {
    test('help lists all commands and describes individual commands', () {
      final all = console.run('help');
      expect(all, contains('help'));
      expect(all, contains('teleport'));

      expect(
        console.run('help teleport'),
        'teleport <id> <x> <y>: Move an entity',
      );
      expect(
        console.run('help clear'),
        'clear: Clear the console log',
      );
      expect(
        console.run('help teleprot'),
        contains('no command "teleprot"'),
      );
    });

    test('clear empties log without adding an empty result line', () {
      console.run('tick');
      expect(console.log, isNotEmpty);
      expect(console.run('clear'), '');
      expect(console.log, isEmpty);
    });

    test('tick, timescale, pause, resume, step, and hitstop', () {
      expect(console.run('tick'), 'tick 0, timeScale 1.0');
      expect(console.run('timescale'), 'timeScale 1.0');
      expect(console.run('timescale 0.5'), 'timeScale 0.5');
      expect(console.run('timescale -1'), 'error: timescale must be 0 or more');
      expect(
        console.run('timescale nope'),
        'error: timescale must be a number, got "nope"',
      );

      expect(console.run('pause'), 'paused');
      expect(world.timeScale, 0);
      expect(console.run('resume'), 'timeScale 1.0');
      expect(world.timeScale, 1);

      expect(console.run('step'), 'stepped 1 x 0.0167s, tick 1');
      expect(console.run('step 3 0.1'), 'stepped 3 x 0.1000s, tick 4');
      expect(
        console.run('step abc'),
        'error: step count must be a whole number',
      );
      expect(console.run('step 1 xyz'), 'error: dt must be a number, got "xyz"');

      expect(console.run('hitstop'), 'error: usage: hitstop <seconds>');
      expect(console.run('hitstop 0.5'), 'hit-stop 0.5s');
      expect(console.run('tick'), contains('(hit-stop)'));
    });

    test('systems lists enabled and disabled systems in run order', () {
      world.addSystem(_NoopSystem('input'));
      world.addSystem(_NoopSystem('physics'));
      world.setSystemEnabled('physics', false);
      expect(console.run('systems'), 'input -> physics (off)');
    });
  });

  group('built-in entity commands', () {
    test('entities summarizes counts and filters by component', () {
      final a = world.spawn();
      final b = world.spawn();
      world.componentsOf<Position>().set(b, Position(10, 20));
      world.componentsOf<Position>().set(a, Position(1, 2));

      final summary = console.run('entities');
      expect(summary, contains('entities: 2'));
      expect(summary, contains('  position: 2'));

      expect(console.run('entities position'), '$a $b');
      expect(console.run('entities flag'), '(none)');
      expect(
        console.run('entities positon'),
        contains('no component "positon"'),
      );
    });

    test('inspect serializes live entity and validates id', () {
      final id = world.spawn();
      world.componentsOf<Position>().set(id, Position(3, 4));
      final decoded = jsonDecode(console.run('inspect $id')) as Map;
      expect(decoded['position'], {'x': 3.0, 'y': 4.0});

      expect(console.run('inspect'), 'error: usage: inspect <id>');
      expect(
        console.run('inspect abc'),
        'error: an entity id is a whole number, got "abc"',
      );
      expect(console.run('inspect 999'), 'error: entity 999 does not exist');
    });

    test('spawn handles missing registry, args, defaults, and coords', () {
      final noPrefabs = DevConsole(worldOf: () => world);
      expect(noPrefabs.run('spawn crate'), 'error: no prefabs are registered');

      expect(console.run('spawn'), 'error: usage: spawn <prefab> [x] [y]');
      expect(console.run('spawn crat'), contains('no prefab "crat"'));

      final outDefault = console.run('spawn crate');
      expect(outDefault, startsWith('spawned crate as '));
      final id1 = int.parse(outDefault.split(' ').last);
      expect(world.componentsOf<Position>().get(id1)!.x, 400);
      expect(world.componentsOf<Position>().get(id1)!.y, 300);

      final outPos = console.run('spawn crate 12 34');
      final id2 = int.parse(outPos.split(' ').last);
      expect(world.componentsOf<Position>().get(id2)!.x, 12);
      expect(world.componentsOf<Position>().get(id2)!.y, 34);
    });

    test('kill destroys an entity and reports invalid targets', () {
      final id = world.spawn();
      expect(console.run('kill'), 'error: usage: kill <id>');
      expect(console.run('kill $id'), 'destroyed $id');
      expect(world.entities.isAlive(id), isFalse);
      expect(console.run('kill $id'), 'error: entity $id does not exist');
    });

    test('teleport moves positioned entities and validates errors', () {
      final bare = world.spawn();
      final moved = world.spawn();
      world.componentsOf<Position>().set(moved, Position(1, 2));

      expect(console.run('teleport'), 'error: usage: teleport <id> <x> <y>');
      expect(
        console.run('teleport 999 0 0'),
        'error: entity 999 does not exist',
      );
      expect(
        console.run('teleport $bare 5 6'),
        'error: entity $bare has no position',
      );
      expect(console.run('teleport $moved 50 75'), 'moved $moved to 50 75');
      expect(world.componentsOf<Position>().get(moved)!.x, 50);
      expect(world.componentsOf<Position>().get(moved)!.y, 75);
    });

    test('set updates typed fields and reports missing args/fields', () {
      final id = world.spawn();
      final bare = world.spawn();
      world.componentsOf<_FlagComponent>().set(id, _FlagComponent());

      expect(
        console.run('set'),
        'error: usage: set <id> <component> <field> <value>',
      );
      expect(
        console.run('set 999 flag active true'),
        'error: entity 999 does not exist',
      );
      expect(
        console.run('set $id flga active true'),
        contains('no component "flga"'),
      );
      expect(
        console.run('set $bare flag active true'),
        'error: entity $bare has no flag',
      );
      expect(
        console.run('set $id flag actve true'),
        contains('flag has no field "actve"'),
      );

      expect(
        console.run('set $id flag active true'),
        '$id.flag.active = true',
      );
      expect(world.componentsOf<_FlagComponent>().get(id)!.active, isTrue);

      console.run('set $id flag active false');
      expect(world.componentsOf<_FlagComponent>().get(id)!.active, isFalse);

      console.run('set $id flag count 42');
      expect(world.componentsOf<_FlagComponent>().get(id)!.count, 42);

      console.run('set $id flag count null');
      expect(world.componentsOf<_FlagComponent>().get(id)!.count, isNull);

      console.run('set $id flag label hello');
      expect(world.componentsOf<_FlagComponent>().get(id)!.label, 'hello');
    });
  });
}
