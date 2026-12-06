import 'dart:convert';
import 'dart:io';

import 'package:zarvan_studio/src/level/level_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support/studio_ui_test_builder.dart';

Map<String, dynamic> _level() => {
  'entities': [
    {
      'name': 'map',
      'components': {
        'position': {'x': 0.0, 'y': 0.0},
        'tileMap': {
          'tileWidth': 16.0,
          'tileHeight': 16.0,
          'legend': {'.': 0, '#': 1},
          'rows': ['..#', '###'],
        },
      },
    },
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
  setUp(() => dir = Directory.systemTemp.createTempSync('level_screen'));
  tearDown(() => dir.deleteSync(recursive: true));

  String write(String name, String contents) {
    final file = File('${dir.path}/$name')..writeAsStringSync(contents);
    return file.path;
  }

  testWidgets('draws the canvas and asks for a selection before any tap', (
    tester,
  ) async {
    final path = write('level.json', jsonEncode(_level()));
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: LevelScreen(levelPath: path),
      ),
    );

    expect(find.byKey(const Key('level-canvas')), findsOneWidget);
    expect(find.byKey(const Key('selection-status')), findsOneWidget);
  });

  testWidgets('tapping an entity marker selects it by name', (tester) async {
    final path = write('level.json', jsonEncode(_level()));
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: LevelScreen(levelPath: path),
      ),
    );

    // The canvas is drawn at its own origin, so the player at world (24, 8) is
    // at the same offset within the canvas. Tap there.
    final canvas = find.byKey(const Key('level-canvas'));
    await tester.tapAt(tester.getTopLeft(canvas) + const Offset(24, 8));
    await tester.pump();

    expect(
      tester.widget<Text>(find.byKey(const Key('selection-status'))).data,
      contains('Selected: player'),
    );
  });

  testWidgets('a tap on empty space clears the selection', (tester) async {
    final path = write('level.json', jsonEncode(_level()));
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: LevelScreen(levelPath: path),
      ),
    );

    final canvas = find.byKey(const Key('level-canvas'));
    await tester.tapAt(tester.getTopLeft(canvas) + const Offset(24, 8));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('selection-status'))).data,
      contains('Selected: player'),
    );

    // Well away from the map origin (0, 0) and the player (24, 8), so no entity
    // is within the pick radius.
    await tester.tapAt(tester.getTopLeft(canvas) + const Offset(40, 28));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('selection-status'))).data,
      contains('Select'),
    );
  });

  testWidgets('a level that cannot be read shows its error, not a crash', (
    tester,
  ) async {
    final path = write('broken.json', '{ not json');
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: LevelScreen(levelPath: path),
      ),
    );

    expect(find.byKey(const Key('level-error')), findsOneWidget);
    expect(find.textContaining('Could not open'), findsOneWidget);
  });

  testWidgets(
    'the place tool adds an entity where the canvas is tapped, and undo removes it',
    (tester) async {
      final path = write('level.json', jsonEncode(_level()));
      await tester.pumpWidget(
        MaterialApp(
          builder: studioUiTestBuilder,
          home: LevelScreen(levelPath: path),
        ),
      );

      await tester.tap(find.byTooltip(RegExp(r'^Place')));
      await tester.pump();
      final canvas = find.byKey(const Key('level-canvas'));
      await tester.tapAt(tester.getTopLeft(canvas) + const Offset(100, 60));
      await tester.pump();

      final status = tester
          .widget<Text>(find.byKey(const Key('selection-status')))
          .data;
      expect(status, contains('Selected: Entity 3'));
      final undo = tester.widget<IconButton>(
        find.descendant(
          of: find.byKey(const Key('undo')),
          matching: find.byType(IconButton),
        ),
      );
      expect(undo.onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('undo')));
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('selection-status'))).data,
        contains('Place'),
      );
    },
  );

  testWidgets('undo and redo are disabled until there is something to undo', (
    tester,
  ) async {
    final path = write('level.json', jsonEncode(_level()));
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: LevelScreen(levelPath: path),
      ),
    );

    final undo = tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(const Key('undo')),
        matching: find.byType(IconButton),
      ),
    );
    final redo = tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(const Key('redo')),
        matching: find.byType(IconButton),
      ),
    );
    expect(undo.onPressed, isNull);
    expect(redo.onPressed, isNull);
  });

  testWidgets('the delete button is disabled until an entity is selected', (
    tester,
  ) async {
    final path = write('level.json', jsonEncode(_level()));
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: LevelScreen(levelPath: path),
      ),
    );
    await tester.tap(find.byKey(const Key('level-more-actions')));
    await tester.pumpAndSettle();
    final delete = tester.widget<PopupMenuItem<String>>(
      find.byKey(const Key('delete-selected')),
    );
    expect(delete.enabled, isFalse);
  });

  testWidgets('canvas zoom controls clamp scale and pan mode is discoverable', (
    tester,
  ) async {
    final big = {
      'entities': [
        {
          'name': 'far',
          'components': {
            'position': {'x': 900.0, 'y': 700.0},
          },
        },
      ],
    };
    final path = write('big.json', jsonEncode(big));
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: LevelScreen(levelPath: path, autosaveInterval: null),
      ),
    );

    final viewer = tester.widget<InteractiveViewer>(
      find.byKey(const Key('level-canvas-viewer')),
    );
    expect(viewer.panEnabled, isFalse);
    expect(viewer.minScale, 0.25);
    expect(viewer.maxScale, 2.5);
    expect(find.byKey(const Key('level-pan-mode')), findsOneWidget);
    expect(find.byKey(const Key('level-zoom-fit')), findsOneWidget);
    final initialZoom = viewer.transformationController!.value
        .getMaxScaleOnAxis();

    await tester.tap(find.byKey(const Key('level-zoom-in')));
    await tester.pump();
    expect(
      viewer.transformationController!.value.getMaxScaleOnAxis(),
      closeTo(initialZoom * 1.25, 1e-9),
    );
    await tester.tap(find.byKey(const Key('level-zoom-fit')));
    await tester.pump();
    expect(
      viewer.transformationController!.value.getMaxScaleOnAxis(),
      lessThanOrEqualTo(1),
    );
    await tester.tap(find.byKey(const Key('level-pan-mode')));
    await tester.pump();
    expect(
      tester
          .widget<InteractiveViewer>(
            find.byKey(const Key('level-canvas-viewer')),
          )
          .panEnabled,
      isTrue,
    );
    final beforePan = viewer.transformationController!.value.clone();
    await tester.drag(
      find.byKey(const Key('level-canvas-viewer')),
      const Offset(48, 32),
    );
    await tester.pump();
    expect(
      viewer.transformationController!.value.getTranslation().x,
      isNot(beforePan.getTranslation().x),
    );
  });

  testWidgets('palette and inspector panes resize and collapse independently', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final path = write('level.json', jsonEncode(_level()));
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: LevelScreen(levelPath: path),
      ),
    );

    final initialPaletteWidth = tester
        .getSize(find.byKey(const Key('palette-pane')))
        .width;
    expect(initialPaletteWidth, greaterThanOrEqualTo(240));
    final initialInspectorWidth = tester
        .getSize(find.byKey(const Key('inspector-pane')))
        .width;
    expect(initialInspectorWidth, greaterThan(240));

    await tester.drag(
      find.byKey(const Key('palette-resize-handle')),
      const Offset(32, 0),
    );
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const Key('palette-pane'))).width,
      isNot(initialPaletteWidth),
    );

    await tester.tap(find.byKey(const Key('palette-collapse')));
    await tester.pump();
    expect(tester.getSize(find.byKey(const Key('palette-pane'))).width, 44);
    expect(find.byKey(const Key('palette-search')), findsNothing);
    await tester.tap(find.byKey(const Key('palette-expand')));
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const Key('palette-pane'))).width,
      greaterThanOrEqualTo(240),
    );

    await tester.drag(
      find.byKey(const Key('inspector-resize-handle')),
      const Offset(-40, 0),
    );
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const Key('inspector-pane'))).width,
      isNot(initialInspectorWidth),
    );

    await tester.tap(find.byKey(const Key('inspector-collapse')));
    await tester.pump();
    expect(tester.getSize(find.byKey(const Key('inspector-pane'))).width, 44);
    expect(find.text('Select an entity to edit its properties.'), findsNothing);
    await tester.tap(find.byKey(const Key('inspector-expand')));
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const Key('inspector-pane'))).width,
      greaterThanOrEqualTo(240),
    );
  });
}
