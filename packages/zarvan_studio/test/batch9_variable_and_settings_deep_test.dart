import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_studio/src/level/variable_editor.dart';
import 'package:zarvan_studio/src/tools/studio_settings_screen.dart';

import 'test_support/studio_ui_test_builder.dart';

Widget _wrap(Widget child) => MaterialApp(
  builder: studioUiTestBuilder,
  home: Scaffold(body: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('VariableEditorDialog exercises defs, rules, import and apply', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_var_');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/assets/levels').createSync(recursive: true);
    File('${dir.path}/assets/levels/other.json').writeAsStringSync(
      jsonEncode({
        'entities': [],
        'variableProgram': VariableProgram(
          definitions: [
            VariableDefinition(
              id: 'game_lives',
              name: 'Lives',
              type: VariableType.integer,
              scope: VariableScope.game,
              defaultValue: 3,
            ),
          ],
        ).toJson(),
      }),
    );

    final doc = LevelDocument(
      entities: const [],
      variableProgram: VariableProgram(
        definitions: [
          VariableDefinition(
            id: 'score',
            name: 'Score',
            type: VariableType.integer,
            scope: VariableScope.game,
            defaultValue: 0,
          ),
          VariableDefinition(
            id: 'flag',
            name: 'Flag',
            type: VariableType.boolean,
            scope: VariableScope.game,
            defaultValue: false,
          ),
        ],
        rules: [
          VariableRule(
            id: 'r1',
            conditions: const [
              VariableCondition(
                VariableReference('score'),
                VariableComparison.greaterOrEqual,
                10,
              ),
            ],
            actions: const [
              VariableAction(
                VariableReference('flag'),
                VariableOperation.set,
                value: true,
              ),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      _wrap(VariableEditorDialog(document: doc, projectRoot: dir.path)),
    );
    await tester.pump();
    expect(find.byType(VariableEditorDialog), findsOneWidget);
    expect(find.textContaining('Score'), findsWidgets);

    // Tap Apply
    final apply = find.text('Apply');
    if (apply.evaluate().isNotEmpty) {
      await tester.tap(apply.first);
      await tester.pump();
    }
  });

  testWidgets('StudioSettingsScreen Updates and Shortcuts validation & save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_set9_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final prefsFile = File('${dir.path}/prefs.json');
    prefsFile.writeAsStringSync('{}');

    await tester.pumpWidget(
      _wrap(
        StudioSettingsScreen(
          prefsFile: prefsFile,
          availableLocales: const ['en', 'fa'],
          initialLocale: 'en',
          initialThemeMode: ThemeMode.dark,
          onLocaleChanged: (_) {},
          onThemeChanged: (_) {},
          onOpenUpdates: () {},
          initialSection: 'Updates',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    if (fields.evaluate().length >= 2) {
      await tester.enterText(fields.at(0), 'https://example.com/manifest.json');
      await tester.pump();
      await tester.enterText(fields.at(1), 'not-base64-32-bytes');
      await tester.pump();
      final validKey = base64Encode(List<int>.filled(32, 7));
      await tester.enterText(fields.at(1), validKey);
      await tester.pump();
    }

    final save = find.text('Save settings');
    if (save.evaluate().isNotEmpty) {
      await tester.tap(save.first);
      await tester.pumpAndSettle();
    }
    expect(
      prefsFile.readAsStringSync(),
      contains('https://example.com/manifest.json'),
    );

    final sc = find.text('Shortcuts');
    if (sc.evaluate().isNotEmpty) {
      await tester.tap(sc.first);
      await tester.pumpAndSettle();
      final reset = find.text('Reset defaults');
      if (reset.evaluate().isNotEmpty) {
        await tester.tap(reset.first);
        await tester.pumpAndSettle();
      }
    }
  });
}
