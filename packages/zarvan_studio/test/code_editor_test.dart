import 'dart:io';

import 'package:zarvan_studio/src/code/code_editor_screen.dart';
import 'package:zarvan_studio/src/code/code_flow.dart';
import 'package:zarvan_studio/src/code/json_document.dart';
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

  testWidgets('debugger stays beside the editable source and closes inline', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final path = '${root.path}/lib/main.dart';
    File(path).writeAsStringSync('void main() {\n  print(42);\n}\n');
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: CodeEditorScreen(
          filePath: path, projectRoot: root.path, useLanguageServer: false,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('code-debug-open')));
    await tester.pump();
    expect(find.byKey(const Key('debug-panel')), findsOneWidget);
    expect(find.byType(EditableText), findsWidgets);
    await tester.tap(find.byKey(const Key('breakpoint-2')));
    await tester.pump();
    expect(File('${root.path}/.studio/breakpoints.json').existsSync(), isTrue);
    await tester.tap(find.byTooltip('Close debugger and stop launched programs'));
    await tester.pump();
    expect(find.byKey(const Key('debug-panel')), findsNothing);
  });

  test('JSON outline tracks nested and escaped keys in partial documents', () {
    const source = '{\n  "items": [{"na\\u006de": "a: b"}],\n  "unfinished"';
    final entries = jsonOutline(source);
    expect(entries.map((entry) => entry.name), ['items', 'name']);
    expect(entries.map((entry) => entry.depth), [0, 2]);
    expect(entries.last.line, 1);
    expect(entries.last.column, 13);
    final tokens = scanJsonTokens(source).toList();
    expect(
      tokens.map((token) => source.substring(token.start, token.end)).join(),
      source,
    );
    expect(jsonOutline(source, limit: 1), hasLength(1));
  });

  testWidgets('Go to JSON Pointer selects the addressed value', (tester) async {
    const source = '{"items": [10, 20]}';
    final path = '${root.path}/assets/data.json';
    File(path).writeAsStringSync(source);
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: CodeEditorScreen(filePath: path, useLanguageServer: false),
      ),
    );
    await tester.tap(find.byKey(const Key('code-more-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go to JSON Pointer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '/items/1');
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    final editor = tester.widget<EditableText>(find.byType(EditableText));
    expect(editor.controller.selection.baseOffset, source.indexOf('20'));
  });

  test('JSON breadcrumb labels decode escapes and retain parent pointers', () {
    final crumbs = jsonPointerCrumbs('/a~1b/0/~0key/');
    expect(crumbs.map((crumb) => crumb.label), ['', 'a/b', '0', '~key', '']);
    expect(crumbs.map((crumb) => crumb.pointer), [
      '',
      '/a~1b',
      '/a~1b/0',
      '/a~1b/0/~0key',
      '/a~1b/0/~0key/',
    ]);
    expect(jsonPointerCrumbs('/bad~2'), isEmpty);
  });

  test('JSON pointers navigate to value starts and reject invalid paths', () {
    const source = '{"a/b": [{"~key": 42}, null], "": true}';
    expect(jsonOffsetForPointer(source, ''), 0);
    expect(jsonOffsetForPointer(source, '/a~1b/0/~0key'), source.indexOf('42'));
    expect(jsonOffsetForPointer(source, '/a~1b/1'), source.indexOf('null'));
    expect(jsonOffsetForPointer(source, '/'), source.indexOf('true'));
    expect(jsonOffsetForPointer(source, '/a~1b/01'), isNull);
    expect(jsonOffsetForPointer(source, '/a~2b'), isNull);
    expect(jsonOffsetForPointer(source, '#/a'), isNull);
    expect(jsonOffsetForPointer('{', ''), isNull);
  });

  test('JSON pointers identify nested values and escape property names', () {
    const source = '{"a/b": [{"~key": 42}, null]}';
    expect(jsonPointerAtOffset(source, source.indexOf('42')), '/a~1b/0/~0key');
    expect(
      jsonPointerAtOffset(source, source.indexOf('42') + 2),
      '/a~1b/0/~0key',
    );
    expect(
      jsonPointerAtOffset(source, source.indexOf('~key')),
      '/a~1b/0/~0key',
    );
    expect(jsonPointerAtOffset(source, source.indexOf('null')), '/a~1b/1');
    expect(jsonPointerAtOffset(source, 0), '');
    expect(jsonPointerAtOffset(source, source.length), '');
    expect(jsonPointerAtOffset('{', 0), isNull);
  });

  test('JSON validation reports UTF-16 locations and accepts scalar roots', () {
    expect(validateJson('null'), isNull);
    expect(validateJson('{"ok": true}'), isNull);
    final issue = validateJson('{\n  "x": ]\n}');
    expect(issue, isNotNull);
    expect(issue!.line, 1);
    expect(issue.column, 7);
    expect(issue.offset, 9);
  });

  testWidgets('JSON errors update and link to the problems panel', (
    tester,
  ) async {
    final path = '${root.path}/assets/data.json';
    File(path).writeAsStringSync('{"value": ]}');
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: CodeEditorScreen(filePath: path, useLanguageServer: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('JSON error'), findsOneWidget);
    await tester.tap(find.byKey(const Key('code-problem-count')));
    await tester.pump();
    expect(find.byKey(const Key('live-problems')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('code-text')), '{"value": 1}');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Valid JSON'), findsOneWidget);
  });

  test('script dependency graph links relative and package imports to files', () async {
    final lib = Directory('${root.path}/lib');
    File('${lib.path}/main.dart').writeAsStringSync(
      "import 'package:my_game/helper.dart';\nexport 'other.dart';\n",
    );
    File('${lib.path}/helper.dart').writeAsStringSync('// no functions');
    File('${lib.path}/other.dart').writeAsStringSync('// no functions');
    final config = File('${root.path}/.dart_tool/package_config.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '{"packages":[{"name":"my_game","rootUri":"../","packageUri":"lib/"}]}',
      );
    expect(config.existsSync(), isTrue);
    final nodes = await loadCodeFlowScope(
      rootPath: root.path,
      scope: 'Project',
      currentFile: '${lib.path}/main.dart',
      currentSource: File('${lib.path}/main.dart').readAsStringSync(),
    );
    final main = nodes.singleWhere(
      (node) => node.isFile && node.name == 'main.dart',
    );
    expect(
      main.nodes.single.calls.map((call) => call.name),
      unorderedEquals(['${lib.path}/helper.dart', '${lib.path}/other.dart']),
    );
  });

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
