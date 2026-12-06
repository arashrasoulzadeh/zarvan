import 'dart:io';

import 'package:zarvan_studio/src/code/code_editor_screen.dart';
import 'package:zarvan_studio/src/project/studio_project.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support/studio_ui_test_builder.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('code_editor');
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: my_game\n');
    Directory('${root.path}/assets/levels').createSync(recursive: true);
    Directory('${root.path}/lib').createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  testWidgets('shows the file, marks it dirty on edit, and saves it to disk', (
    tester,
  ) async {
    final path = '${root.path}/lib/main.dart';
    File(path).writeAsStringSync('void main() {}\n');
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: CodeEditorScreen(filePath: path),
      ),
    );

    expect(find.text('void main() {}\n'), findsOneWidget);
    expect(find.byKey(const Key('code-document-state')), findsOneWidget);
    expect(find.byTooltip('Saved'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('code-text')),
      'void main() { print(1); }\n',
    );
    await tester.pump();
    expect(find.byTooltip('Unsaved changes'), findsOneWidget);

    await tester.tap(find.byKey(const Key('code-save')));
    await tester.pump();
    expect(find.byTooltip('Saved'), findsOneWidget);
    expect(File(path).readAsStringSync(), 'void main() { print(1); }\n');
    expect(File('$path.tmp').existsSync(), isFalse);
  });

  testWidgets('saving recreates a removed project path', (tester) async {
    final path = '${root.path}/lib/main.dart';
    File(path).writeAsStringSync('a');
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: CodeEditorScreen(filePath: path),
      ),
    );
    // Removing the folder makes the temp-file write fail, the way a read-only or
    // vanished project would.
    root.deleteSync(recursive: true);
    await tester.enterText(find.byKey(const Key('code-text')), 'b');
    await tester.pump();
    await tester.tap(find.byKey(const Key('code-save')));
    await tester.pump();

    expect(find.byKey(const Key('code-error')), findsNothing);
    expect(find.byTooltip('Saved'), findsOneWidget);
    expect(File(path).readAsStringSync(), 'b');
    root = Directory.systemTemp.createTempSync('code_editor_again');
  });

  test(
    'codeFiles lists the Dart source under lib/, sorted, and nothing else',
    () {
      File('${root.path}/lib/zeta.dart').writeAsStringSync('');
      File('${root.path}/lib/alpha.dart').writeAsStringSync('');
      File('${root.path}/lib/notes.txt').writeAsStringSync('');
      File('${root.path}/assets/levels/a.json').writeAsStringSync('{}');

      expect(StudioProject.open(root.path).codeFiles(), [
        'lib/alpha.dart',
        'lib/zeta.dart',
      ]);
    },
  );
}
