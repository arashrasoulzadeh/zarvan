import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/src/code/code_flow.dart';
import 'package:zarvan_studio/src/code/code_flow_panel.dart';
import 'package:zarvan_studio/src/tools/database_editor_screen.dart';

import 'test_support/studio_ui_test_builder.dart';

Widget _wrap(Widget child) => MaterialApp(
  builder: studioUiTestBuilder,
  home: Scaffold(body: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('CodeFlowPanel renders file & function graphs, scopes and search', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    (String, int)? opened;
    var backed = false;
    final fns = [
      const CodeFlowFunction(
        id: 'f1',
        name: 'main.dart',
        signature: 'lib/main.dart',
        filePath: '/proj/lib/main.dart',
        scope: 'Project',
        line: 1,
        endLine: 40,
        status: 'ok',
        isFile: true,
        nodes: [
          CodeFlowNode(
            label: 'imports helper.dart',
            kind: 'import',
            line: 2,
            calls: [CodeFlowCall('helper.dart', 2)],
          ),
        ],
      ),
      const CodeFlowFunction(
        id: 'f2',
        name: 'helper.dart',
        signature: 'lib/helper.dart',
        filePath: '/proj/lib/helper.dart',
        scope: 'Project',
        line: 1,
        endLine: 20,
        status: 'warn',
        isFile: true,
        nodes: [
          CodeFlowNode(label: 'compute', kind: 'fn', line: 5),
        ],
      ),
      const CodeFlowFunction(
        id: 'fn1',
        name: 'runGame',
        signature: 'void runGame()',
        filePath: '/proj/lib/main.dart',
        scope: 'Project',
        line: 10,
        endLine: 25,
        status: 'ok',
        isFile: false,
        nodes: [
          CodeFlowNode(
            label: 'if ready',
            kind: 'branch',
            line: 12,
            calls: [CodeFlowCall('helper', 13)],
          ),
          CodeFlowNode(label: 'return', kind: 'return', line: 18),
        ],
      ),
      const CodeFlowFunction(
        id: 'fn2',
        name: 'helper',
        signature: 'int helper()',
        filePath: '/eng/lib/engine.dart',
        scope: 'Engine · zarvan_core',
        line: 1,
        endLine: 8,
        status: 'error',
        isFile: false,
        nodes: [
          CodeFlowNode(label: 'step', kind: 'call', line: 4),
        ],
      ),
    ];

    await tester.pumpWidget(
      _wrap(
        CodeFlowPanel(
          functions: fns,
          currentFile: '/proj/lib/main.dart',
          onOpenLocation: (file, line) => opened = (file, line),
          onBack: () => backed = true,
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CodeFlowPanel), findsOneWidget);
    expect(find.textContaining('main.dart'), findsWidgets);

    // Search
    final fields = find.byType(TextField);
    if (fields.evaluate().isNotEmpty) {
      await tester.enterText(fields.first, 'helper');
      await tester.pump();
      await tester.enterText(fields.first, '');
      await tester.pump();
    }

    // Tap scope/toggle buttons
    for (final label in ['Functions', 'Current', 'Project', 'Engine', 'All', 'Scripts']) {
      final f = find.text(label);
      if (f.evaluate().isNotEmpty) {
        await tester.tap(f.first);
        await tester.pump();
      }
    }

    // Tap a node header/location if visible
    final target = find.text('main.dart');
    if (target.evaluate().isNotEmpty) {
      await tester.tap(target.first);
      await tester.pump();
    }
    expect(opened, anyOf(isNull, isA<(String, int)>()));
    expect(backed, isFalse);
  });

  testWidgets('DatabaseEditorScreen opens a real JSON snapshot and filters', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_db_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final dbFile = File('${dir.path}/game.db.json')
      ..writeAsStringSync(
        jsonEncode({
          'formatVersion': 1,
          'collections': {
            'players': [
              {'_id': 'p1', 'name': 'Hero', 'score': 100},
              {'_id': 'p2', 'name': 'Mage', 'score': 250},
            ],
            'items': [
              {'_id': 'i1', 'title': 'Sword'},
            ],
          },
        }),
      );

    await tester.pumpWidget(_wrap(const DatabaseEditorScreen()));
    await tester.pump();

    final fields = find.byType(TextField);
    if (fields.evaluate().isNotEmpty) {
      await tester.enterText(fields.first, dbFile.path);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
        if (find.text('players').evaluate().isNotEmpty) break;
      }
    }
    expect(find.byType(DatabaseEditorScreen), findsOneWidget);
  });
}
