import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/schemas.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_studio/src/plugins/studio_plugins.dart';
import 'package:zarvan_studio/src/preview/preview_world.dart';
import 'package:zarvan_studio/src/level/level_editor.dart';
import 'package:zarvan_studio/src/level/level_saver.dart';
import 'package:zarvan_studio/src/inspector/entity_inspector.dart' as studio_inspector;
import 'package:flutter_test/flutter_test.dart';

LevelDocument _fixture() => LevelDocument.fromJson(
  jsonDecode(File('test/fixtures/main_level.json').readAsStringSync())
      as Map<String, dynamic>,
);

void main() {
  test('level authoring round trip preserves tiles, entities and a trigger in preview', () {
    final dir = Directory.systemTemp.createTempSync('studio_level_workflow');
    addTearDown(() => dir.deleteSync(recursive: true));
    final editor = LevelEditor(_fixture())..tool = EditorTool.paintTile;
    editor.tap(const Offset(20, 20));
    editor.tool = EditorTool.placeEntity;
    for (var i = 0; i < 10; i++) {
      editor.tap(Offset(40.0 + i * 40, 100));
      editor.renameEntity(editor.selected!, 'object_$i');
    }
    editor.pendingComponent = 'triggerZone';
    editor.tap(const Offset(500, 100));
    editor.renameEntity(editor.selected!, 'checkpoint');
    expect(studio_inspector.EntityInspector(editor).setField(
      component: 'triggerZone', field: 'triggerId', value: 'checkpoint',
    ), isNull);

    final path = '${dir.path}/level.json';
    LevelSaver.save(path, editor.document);
    final restored = LevelDocument.fromJson(jsonDecode(File(path).readAsStringSync()));
    expect(restored.toJson(), editor.document.toJson());
    final preview = PreviewWorld.of(restored, width: 4000, height: 4000);
    expect(preview.named.keys, containsAll([
      'player', 'checkpoint', for (var i = 0; i < 10; i++) 'object_$i',
    ]));
    for (var i = 0; i < 10; i++) {
      preview.step(1 / 60);
    }
  });

  group('PreviewWorld', () {
    test('loads the level into a live engine world with the named player', () {
      final preview = PreviewWorld.of(_fixture(), width: 4000, height: 4000);
      expect(preview.named.containsKey('player'), isTrue);
      expect(preview.drawables, isNotEmpty);
    });

    test(
      'stepping the world runs the engine: the player falls under gravity',
      () {
        final preview = PreviewWorld.of(_fixture(), width: 4000, height: 4000);
        final player = preview.named['player']!;
        final startY = preview.world.components
            .storeOf<Position>()
            .get(player)!
            .y;

        for (var i = 0; i < 30; i++) {
          preview.step(1 / 60);
        }

        final endY = preview.world.components
            .storeOf<Position>()
            .get(player)!
            .y;
        expect(
          endY,
          isNot(startY),
          reason: 'the engine systems moved the player',
        );
      },
    );

    test('a level without a player still loads and steps', () {
      final doc = LevelDocument.fromJson({
        'entities': [
          {
            'components': {
              'position': {'x': 1.0, 'y': 2.0},
            },
          },
        ],
      });
      final preview = PreviewWorld.of(doc, width: 4000, height: 4000);
      preview.step(1 / 60);
      expect(preview.named, isEmpty);
    });
  });

  group('controls', () {
    test('holding right moves the player right; holding nothing does not', () {
      final preview = PreviewWorld.of(_fixture(), width: 4000, height: 4000);
      final player = preview.named['player']!;
      Position at() =>
          preview.world.components.storeOf<Position>().get(player)!;

      for (var i = 0; i < 30; i++) {
        preview.step(1 / 60);
      }
      final before = at().x;
      preview.pressActions({'right'});
      for (var i = 0; i < 30; i++) {
        preview.step(1 / 60);
      }
      expect(at().x, greaterThan(before));

      preview.pressActions({});
      final stopped = at().x;
      for (var i = 0; i < 30; i++) {
        preview.step(1 / 60);
      }
      expect(
        at().x,
        closeTo(stopped, 1),
        reason: 'no held action, no sideways motion',
      );
    });
  });

  test('an entity with a sprite is handed to the preview with that sprite', () {
    final doc = LevelDocument.fromJson({
      'entities': [
        {
          'components': {
            'position': {'x': 5.0, 'y': 6.0},
            'sprite': {'atlasId': 'kave', 'region': 'idle_0'},
          },
        },
        {
          'components': {
            'position': {'x': 9.0, 'y': 9.0},
          },
        },
      ],
    });
    final preview = PreviewWorld.of(doc, width: 4000, height: 4000);
    final drawables = preview.drawables.toList();
    expect(drawables, hasLength(2));
    expect(drawables.first.$2?.atlasId, 'kave');
    expect(
      drawables.last.$2,
      isNull,
      reason: 'no sprite, so the preview draws a marker',
    );
  });

  test('an animated sprite changes its region as its clip plays', () {
    final doc = LevelDocument.fromJson({
      'entities': [
        {
          'components': {
            'position': {'x': 5.0, 'y': 6.0},
            'sprite': {'atlasId': 'kave', 'region': 'idle_0'},
            'animationState': {
              'clip': {
                'name': 'idle',
                'frameRegions': ['idle_0', 'idle_1'],
                'frameDurationSeconds': 0.1,
                'loop': true,
              },
            },
          },
        },
      ],
    });
    final preview = PreviewWorld.of(doc, width: 4000, height: 4000);
    final entity = preview.world.components.storeOf<Sprite>().entityAt(0);
    for (var i = 0; i < 12; i++) {
      preview.step(1 / 60);
    }
    expect(
      preview.world.components.storeOf<Sprite>().get(entity)!.region,
      'idle_1',
    );
  });

  test(
    'loads physics, idle, wave-combat, and factory-puzzle components cleanly',
    () {
      final doc = LevelDocument.fromJson({
        'entities': [
          {
            'name': 'conveyor',
            'components': {
              'position': {'x': 10.0, 'y': 20.0},
              'conveyorZone': {
                'halfWidth': 32.0,
                'halfHeight': 8.0,
                'vx': 40.0,
                'vy': 0.0,
              },
            },
          },
          {
            'name': 'gen',
            'components': {
              'generator': {
                'id': 'g1',
                'owned': 1,
                'costResource': 'gold',
                'cost': {'type': 'geometric', 'base': '10', 'growth': 1.15},
                'output': {'gold': '1'},
              },
            },
          },
          {
            'name': 'fighter',
            'components': {
              'combatRole': allComponentSchemas['combatRole']!.template,
            },
          },
          {
            'name': 'station',
            'components': {
              'factoryTrackNode': {
                'nodeId': 'n1',
                'kind': 'station',
                'outgoingNodeIds': <String>[],
                'travelSeconds': 0.5,
              },
              'robotAssemblyStation': {
                'robotKind': 'scout',
                'recipe': {'gear': 1},
              },
            },
          },
        ],
      });

      final preview = PreviewWorld.of(doc, width: 1000, height: 1000);
      expect(preview.named.keys, containsAll(['conveyor', 'gen', 'fighter', 'station']));
    },
  );

  test('plugins can opt out of default platformer systems in Preview', () {
    addTearDown(StudioPlugins.clear);
    StudioPlugins.register(
      StudioPlugin(
        name: 'topdown-opt-out',
        previewSetup: (ctx) {
          if (ctx.stage == PreviewSetupStage.beforePlatformerSystems) {
            ctx.runtime?.installDefaultPlatformerSystems = false;
          }
        },
      ),
    );
    final doc = LevelDocument.fromJson({
      'entities': [
        {
          'name': 'player',
          'components': {
            'position': {'x': 100.0, 'y': 100.0},
            'velocity': {'x': 0.0, 'y': 0.0},
            'gravity': {'ay': 500.0},
          },
        },
      ],
    });
    final preview = PreviewWorld.of(doc, width: 1000, height: 1000);
    for (var i = 0; i < 10; i++) {
      preview.step(1 / 60);
    }
    final player = preview.named['player']!;
    expect(
      preview.world.components.storeOf<Position>().get(player)!.y,
      100.0,
      reason: 'GravitySystem was not installed when platformer pack is disabled',
    );
  });
}
