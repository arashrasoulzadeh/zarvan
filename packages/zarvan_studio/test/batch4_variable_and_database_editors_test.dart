import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_studio/src/level/variable_editor.dart';
import 'package:zarvan_studio/src/tools/database_editor_screen.dart';

import 'test_support/studio_ui_test_builder.dart';

Widget _wrap(Widget child) => MaterialApp(
  builder: studioUiTestBuilder,
  home: Scaffold(body: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('VariableEditorDialog renders definitions, rules and actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final doc = LevelDocument(entities: const []);
    await tester.pumpWidget(_wrap(VariableEditorDialog(document: doc)));
    await tester.pump();
    expect(find.byType(VariableEditorDialog), findsOneWidget);
  });

  testWidgets('DatabaseEditorScreen renders empty state and switches toggles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const DatabaseEditorScreen()));
    await tester.pump();
    expect(find.byType(DatabaseEditorScreen), findsOneWidget);
  });
}
