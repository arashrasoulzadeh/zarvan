import 'dart:convert';
import 'dart:io';

import 'package:zarvan_studio/src/level/level_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support/studio_ui_test_builder.dart';

Map<String, dynamic> _level() => {
  'entities': [
    {
      'name': 'player',
      'components': {
        'position': {'x': 24.0, 'y': 8.0},
      },
    },
  ],
};

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('entity_palette'));
  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets(
    'picking a component then tapping the canvas places an entity carrying its template',
    (tester) async {
      final path = '${dir.path}/level.json';
      File(path).writeAsStringSync(jsonEncode(_level()));
      await tester.pumpWidget(
        MaterialApp(
          builder: studioUiTestBuilder,
          home: LevelScreen(levelPath: path, autosaveInterval: null),
        ),
      );
      await tester.ensureVisible(find.byKey(const Key('scene-add-entity')));
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('scene-add-entity')),
          matching: find.byType(IconButton),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('palette-search')),
        'pushable',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('palette-pushable')));
      await tester.pump();
      final canvas = find.byKey(const Key('level-canvas'));
      await tester.tapAt(tester.getTopLeft(canvas) + const Offset(40, 30));
      await tester.pump();
      await tester.tap(find.byKey(const Key('inspector-open-drawer')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('field-pushable.pushSpeed')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Selected: Entity 2'), findsOneWidget);
      expect(find.byKey(const Key('component-pushable')), findsOneWidget);
      expect(find.byKey(const Key('field-pushable.pushSpeed')), findsOneWidget);
    },
  );

  testWidgets(
    'zarvan_gameplay components are offered and templated with no studio-side code',
    (tester) async {
      final path = '${dir.path}/level.json';
      File(path).writeAsStringSync(jsonEncode(_level()));
      await tester.pumpWidget(
        MaterialApp(
          builder: studioUiTestBuilder,
          home: LevelScreen(levelPath: path, autosaveInterval: null),
        ),
      );
      await tester.ensureVisible(find.byKey(const Key('scene-add-entity')));
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('scene-add-entity')),
          matching: find.byType(IconButton),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('palette-search')),
        'generator',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('palette-generator')));
      await tester.pump();
      final canvas = find.byKey(const Key('level-canvas'));
      await tester.tapAt(tester.getTopLeft(canvas) + const Offset(40, 30));
      await tester.pump();
      await tester.tap(find.byKey(const Key('inspector-open-drawer')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('component-generator')), findsOneWidget);
      expect(find.byKey(const Key('field-generator.id')), findsOneWidget);
    },
  );

  testWidgets('the search box narrows the components offered', (tester) async {
    final path = '${dir.path}/level.json';
    File(path).writeAsStringSync(jsonEncode(_level()));
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: LevelScreen(levelPath: path, autosaveInterval: null),
      ),
    );
    await tester.ensureVisible(find.byKey(const Key('scene-add-entity')));
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('scene-add-entity')),
        matching: find.byType(IconButton),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('palette-search')), 'pushable');
    await tester.pump();

    expect(find.byKey(const Key('palette-pushable')), findsOneWidget);
    expect(find.byKey(const Key('palette-tween')), findsNothing);
  });
}
