import 'dart:io';

import 'package:zarvan_studio/src/project/project_screen.dart';
import 'package:zarvan_studio/src/project/studio_project.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support/studio_ui_test_builder.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('find_in_project');
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: g\n');
    Directory('${root.path}/lib').createSync();
    Directory('${root.path}/assets/levels').createSync(recursive: true);
    File(
      '${root.path}/lib/hero.dart',
    ).writeAsStringSync('class Hero {\n  void jump() {}\n}\n');
    File(
      '${root.path}/lib/enemy.dart',
    ).writeAsStringSync('class Enemy {\n  void jump() {}\n}\n');
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<void> openProject(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectScreen(
          project: StudioProject.open(root.path),
          useLanguageServer: false,
        ),
      ),
    );
  }

  Future<void> waitForSearch(
    WidgetTester tester, {
    required String expectedCount,
  }) async {
    String? countText;
    // Advance the fake clock through the search debounce before waiting for
    // the isolate on the real async clock.
    await tester.pump(const Duration(milliseconds: 250));
    for (var attempt = 0; attempt < 30; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      final count = tester.widget<Text>(
        find.byKey(const Key('project-search-count')),
      );
      countText = count.data;
      if (countText == expectedCount) return;
    }
    fail('Search did not complete with "$expectedCount"; got "$countText".');
  }

  testWidgets('the search icon opens the find-in-project panel', (
    tester,
  ) async {
    await openProject(tester);
    expect(find.byKey(const Key('project-search-panel')), findsNothing);
    await tester.tap(find.byKey(const Key('project-search')));
    await tester.pump();
    expect(find.byKey(const Key('project-search-panel')), findsOneWidget);
  });

  testWidgets('Cmd/Ctrl+Shift+F opens the panel too', (tester) async {
    await openProject(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(find.byKey(const Key('project-search-panel')), findsOneWidget);
  });

  testWidgets('typing a query lists matches across files, with a count', (
    tester,
  ) async {
    await openProject(tester);
    await tester.tap(find.byKey(const Key('project-search')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('project-search-input')),
      'jump',
    );
    await waitForSearch(tester, expectedCount: '2 matches');
    expect(find.text('2 matches'), findsOneWidget);
  });

  testWidgets('tapping a result opens that file in the code editor', (
    tester,
  ) async {
    await openProject(tester);
    await tester.tap(find.byKey(const Key('project-search')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('project-search-input')),
      'Enemy',
    );
    await waitForSearch(tester, expectedCount: '1 matches');
    await tester.tap(find.byKey(const Key('project-match-lib/enemy.dart-0-6')));
    await tester.pump();
    expect(find.byKey(const Key('code-text')), findsOneWidget);
  });

  testWidgets('the close button returns to the file tree', (tester) async {
    await openProject(tester);
    await tester.tap(find.byKey(const Key('project-search')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('project-search-close')));
    await tester.pump();
    expect(find.byKey(const Key('file-tree')), findsOneWidget);
  });
}
