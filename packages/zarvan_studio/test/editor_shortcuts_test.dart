import 'dart:convert';
import 'dart:io';

import 'package:zarvan_studio/src/level/editor_shortcuts.dart';
import 'package:zarvan_studio/src/level/level_editor.dart';
import 'package:zarvan_studio/src/level/level_screen.dart';
import 'package:zarvan_studio/src/prefs/shortcuts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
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
  setUp(() => ShortcutMap.current = ShortcutMap());
  tearDown(() => ShortcutMap.current = ShortcutMap());

  group('shortcutFor', () {
    ShortcutResult? press(
      LogicalKeyboardKey key, {
      bool command = false,
      bool shift = false,
    }) => shortcutFor(key, command: command, shift: shift);

    test('Cmd or Ctrl with Z undoes, and with Shift redoes', () {
      expect(
        press(LogicalKeyboardKey.keyZ, command: true)?.action,
        EditorAction.undo,
      );
      expect(
        press(LogicalKeyboardKey.keyZ, command: true, shift: true)?.action,
        EditorAction.redo,
      );
    });

    test('Cmd or Ctrl with S saves and with G toggles the grid', () {
      expect(
        press(LogicalKeyboardKey.keyS, command: true)?.action,
        EditorAction.save,
      );
      expect(
        press(LogicalKeyboardKey.keyG, command: true)?.action,
        EditorAction.toggleGrid,
      );
    });

    test('Delete and Backspace delete the selection', () {
      expect(
        press(LogicalKeyboardKey.delete)?.action,
        EditorAction.deleteSelected,
      );
      expect(
        press(LogicalKeyboardKey.backspace)?.action,
        EditorAction.deleteSelected,
      );
    });

    test('bare letters select tools', () {
      expect(press(LogicalKeyboardKey.keyV)?.tool, EditorTool.select);
      expect(press(LogicalKeyboardKey.keyM)?.tool, EditorTool.move);
      expect(press(LogicalKeyboardKey.keyB)?.tool, EditorTool.paintTile);
      expect(press(LogicalKeyboardKey.keyE)?.tool, EditorTool.eraseTile);
      expect(press(LogicalKeyboardKey.keyF)?.tool, EditorTool.fill);
      expect(press(LogicalKeyboardKey.keyP)?.tool, EditorTool.placeEntity);
    });

    test('a key with no meaning here does nothing', () {
      expect(press(LogicalKeyboardKey.keyQ), isNull);
      expect(press(LogicalKeyboardKey.keyQ, command: true), isNull);
    });

    test(
      'a tool letter with Cmd is not a tool, so Cmd+B cannot switch tools',
      () {
        expect(press(LogicalKeyboardKey.keyB, command: true), isNull);
      },
    );
  });

  group('screen keys', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('shortcuts_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<void> pumpLevel(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final path = '${dir.path}/level.json';
      File(path).writeAsStringSync(jsonEncode(_level()));
      await tester.pumpWidget(
        MaterialApp(
          builder: studioUiTestBuilder,
          home: LevelScreen(levelPath: path, autosaveInterval: null),
        ),
      );
    }

    SegmentedButton<EditorTool> toolBar(WidgetTester tester) => tester.widget(
      find.descendant(
        of: find.byKey(const Key('tool-bar')),
        matching: find.byType(SegmentedButton<EditorTool>),
      ),
    );

    testWidgets('the P key selects the place tool', (tester) async {
      await pumpLevel(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.pump();
      expect(toolBar(tester).selected, {EditorTool.placeEntity});
    });

    testWidgets('Ctrl+Z undoes the last edit', (tester) async {
      await pumpLevel(tester);
      await tester.tap(find.byKey(const Key('scene-add-entity')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('palette-empty')));
      await tester.pumpAndSettle();
      final canvas = find.byKey(const Key('level-canvas'));
      await tester.tapAt(tester.getTopLeft(canvas) + const Offset(40, 30));
      await tester.pump();
      expect(find.text('Unsaved changes'), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('typing a tool letter in the inspector does not switch tools', (
      tester,
    ) async {
      await pumpLevel(tester);
      await tester.tap(find.byKey(const Key('scene-entity-0')));
      await tester.pump();
      final field = find.byKey(const Key('field-position.x'));
      await tester.tap(field);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.pump();
      expect(
        toolBar(tester).selected,
        {EditorTool.select},
        reason: 'the P went into the field, not to the tool shortcut',
      );
    });
  });
}
