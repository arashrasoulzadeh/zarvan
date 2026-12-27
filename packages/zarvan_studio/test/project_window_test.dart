import 'dart:convert';
import 'dart:io';

import 'package:zarvan_studio/src/code/analysis.dart';
import 'package:zarvan_studio/src/code/code_editor_screen.dart';
import 'package:zarvan_studio/src/level/level_screen.dart';
import 'package:zarvan_studio/src/project/project_screen.dart';
import 'package:zarvan_studio/src/project/studio_project.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support/studio_ui_test_builder.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('project_window');
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: g\n');
    Directory('${root.path}/lib').createSync();
    Directory('${root.path}/assets/levels').createSync(recursive: true);
    File(
      '${root.path}/lib/main.dart',
    ).writeAsStringSync('void main() {\n  var x = 1;\n}\n');
    File(
      '${root.path}/assets/levels/a.level.json',
    ).writeAsStringSync('{"entities": []}');
  });
  tearDown(() => root.deleteSync(recursive: true));

  testWidgets(
    'the file tree lists the project, and picking a Dart file opens it in the editor',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: studioUiTestBuilder,
          home: ProjectScreen(
            project: StudioProject.open(root.path),
            useLanguageServer: false,
          ),
        ),
      );
      expect(find.byKey(const Key('file-tree')), findsOneWidget);
      expect(find.byKey(const Key('no-file-open')), findsOneWidget);

      await tester.tap(find.byKey(const Key('file-lib')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('file-lib/main.dart')));
      await tester.pump();
      expect(find.byKey(const Key('code-text')), findsOneWidget);
    },
  );

  testWidgets('absolute debugger source locations reuse project tabs', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final other = File('${root.path}/lib/other.dart')..writeAsStringSync('void other() {}');
    await tester.pumpWidget(MaterialApp(
      builder: studioUiTestBuilder,
      home: ProjectScreen(project: StudioProject.open(root.path), useLanguageServer: false),
    ));
    await tester.tap(find.byKey(const Key('file-lib')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('file-lib/main.dart')));
    await tester.pump();
    await tester.enterText(find.byType(EditableText), 'void main() { print(1); }');
    await tester.pump();
    await tester.tap(find.byKey(const Key('code-debug-open')));
    await tester.pump();
    expect(find.byKey(const Key('debug-panel')), findsOneWidget);
    final code = find.descendant(
      of: find.byKey(const Key('code-text')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(code).controller.text,
        'void main() { print(1); }');
    tester.widget<CodeEditorScreen>(find.byType(CodeEditorScreen)).onOpenLocation!(other.path, 0, 0);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('project-tab-lib/other.dart')), findsOneWidget);
    expect(find.byKey(const Key('debug-panel')), findsOneWidget);
    tester.widget<CodeEditorScreen>(find.byType(CodeEditorScreen)).onOpenLocation!(other.path, 0, 0);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('project-tab-lib/other.dart')), findsOneWidget);
  });

  testWidgets('only the selected document has enabled tickers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    File('${root.path}/lib/other.dart').writeAsStringSync('void other() {}');
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectScreen(
          project: StudioProject.open(root.path),
          useLanguageServer: false,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('file-lib')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('file-lib/main.dart')));
    await tester.pump();
    final otherFile = find.byKey(const Key('file-lib/other.dart'));
    await tester.ensureVisible(otherFile);
    await tester.pump();
    await tester.tap(otherFile);
    await tester.pump();

    Finder editor(String path) => find.descendant(
      of: find.byKey(
        ValueKey('document-focus-lib/$path'),
        skipOffstage: false,
      ),
      matching: find.byType(CodeEditorScreen, skipOffstage: false),
      skipOffstage: false,
    );
    final main = tester.element(editor('main.dart'));
    final other = tester.element(editor('other.dart'));
    expect(TickerMode.valuesOf(main).enabled, isFalse);
    expect(TickerMode.valuesOf(other).enabled, isTrue);

    await tester.tap(find.byKey(const Key('project-tab-lib/main.dart')));
    await tester.pump();
    expect(tester.element(editor('main.dart')), same(main));
    expect(TickerMode.valuesOf(main).enabled, isTrue);
    expect(TickerMode.valuesOf(other).enabled, isFalse);

    await tester.tap(find.byKey(const Key('project-tab-explorer')));
    await tester.pump();
    expect(TickerMode.valuesOf(main).enabled, isFalse);
    expect(TickerMode.valuesOf(other).enabled, isFalse);
  });

  testWidgets(
    'analyze shows this file\'s findings, and tapping one moves the cursor to its line',
    (tester) async {
      final path = '${root.path}/lib/main.dart';
      await tester.pumpWidget(
        MaterialApp(
          builder: studioUiTestBuilder,
          home: CodeEditorScreen(
            filePath: path,
            projectRoot: root.path,
            useLanguageServer: false,
            analyzer: _FakeAnalyzer([
              AnalysisIssue(
                severity: AnalysisSeverity.error,
                code: 'UNDEFINED_IDENTIFIER',
                file: path,
                line: 2,
                column: 7,
                message: "Undefined name 'x'",
              ),
              AnalysisIssue(
                severity: AnalysisSeverity.warning,
                code: 'OTHER',
                file: '${root.path}/lib/other.dart',
                line: 1,
                column: 1,
                message: 'in another file',
              ),
            ]),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('code-more-actions')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('code-menu-analyze')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('analysis-panel')), findsOneWidget);
      expect(find.textContaining("Undefined name 'x'"), findsOneWidget);
      expect(
        find.textContaining('in another file'),
        findsNothing,
        reason: 'only this file\'s findings are shown here',
      );

      await tester.tap(find.byKey(const Key('finding-2-7')));
      await tester.pump();
      final field = tester.widget<TextField>(
        find.byKey(const Key('code-text')),
      );
      expect(
        field.controller!.selection.baseOffset,
        'void main() {\n'.length,
        reason: 'the cursor is at the start of line 2',
      );
    },
  );

  testWidgets(
    'custom assets/levels JSON without entities opens in the code editor',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      File('${root.path}/assets/levels/wave.json').writeAsStringSync(
        jsonEncode({
          'id': 'a1',
          'wave': ['wolf'],
          'boss': 'kakuy',
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: studioUiTestBuilder,
          home: ProjectScreen(
            project: StudioProject.open(root.path),
            useLanguageServer: false,
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('file-assets')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('file-assets/levels')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('file-assets/levels/wave.json')));
      for (
        var attempt = 0;
        attempt < 10 && find.byKey(const Key('code-text')).evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(find.byKey(const Key('code-text')), findsOneWidget);
      expect(find.byType(LevelScreen), findsNothing);
    },
  );

  testWidgets('the tree opens closed; tapping a folder expands it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectScreen(
          project: StudioProject.open(root.path),
          useLanguageServer: false,
        ),
      ),
    );
    expect(find.byKey(const Key('file-lib')), findsOneWidget);
    expect(find.byKey(const Key('file-lib/main.dart')), findsNothing);

    await tester.tap(find.byKey(const Key('file-lib')));
    await tester.pump();
    expect(find.byKey(const Key('file-lib/main.dart')), findsOneWidget);
  });

  testWidgets(
    'the Images filter lists only images, and an image opens in the viewer',
    (tester) async {
      _writeTinyPng('${root.path}/assets/logo.png');
      await tester.pumpWidget(
        MaterialApp(
          builder: studioUiTestBuilder,
          home: ProjectScreen(
            project: StudioProject.open(root.path),
            useLanguageServer: false,
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('project-filter-menu')));

      await tester.pump();

      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.byKey(const Key('filter-image')));
      await tester.pump();
      expect(find.byKey(const Key('file-assets/logo.png')), findsOneWidget);
      expect(
        find.byKey(const Key('file-lib')),
        findsNothing,
        reason: 'the filter shows files only, not the tree',
      );

      await tester.tap(find.byKey(const Key('file-assets/logo.png')));
      await tester.pump();
      expect(find.byKey(const Key('image-view')), findsOneWidget);
      expect(find.byKey(const Key('image-name')), findsOneWidget);
    },
  );
}

void _writeTinyPng(String path) {
  // A real 1x1 PNG, so the viewer has a valid image to decode.
  File(path).writeAsBytesSync(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
    ),
  );
}

class _FakeAnalyzer extends ProjectAnalyzer {
  final List<AnalysisIssue> issues;

  _FakeAnalyzer(this.issues);

  @override
  Future<List<AnalysisIssue>> analyze(String projectRoot) async => issues;
}
