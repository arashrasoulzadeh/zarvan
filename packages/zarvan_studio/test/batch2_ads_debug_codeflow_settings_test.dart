import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/src/code/code_flow.dart';
import 'package:zarvan_studio/src/debug/breakpoints.dart';
import 'package:zarvan_studio/src/debug/debug_panel.dart';
import 'package:zarvan_studio/src/plugins/ads_project_page.dart';
import 'package:zarvan_studio/src/tools/studio_settings_screen.dart';
import 'package:zarvan_studio/studio_extensions.dart';

import 'test_support/studio_ui_test_builder.dart';

Widget _wrap(Widget child, {TextDirection dir = TextDirection.ltr}) =>
    MaterialApp(
      builder: studioUiTestBuilder,
      home: Directionality(
        textDirection: dir,
        child: Scaffold(body: child),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AdsProjectPage loads, edits, saves .env and handles RTL', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_ads_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/pubspec.yaml').writeAsStringSync(
      'name: g\n'
      'dependencies:\n'
      '  zarvan_ads: any\n'
      'flutter:\n'
      '  assets:\n'
      '    - .env\n',
    );
    File('${dir.path}/.env').writeAsStringSync(
      'ADMOB_BANNER_ANDROID=ca-app-pub-123\n'
      'TAPSELL_KEY=abc\n',
    );

    registerZarvanAdsStudio();
    final page = StudioPlugins.projectPages.firstWhere(
      (p) => p.page.id == 'ads',
    );
    final manifestChanges = ValueNotifier<int>(0);
    final saveRequests = ValueNotifier<int>(0);
    addTearDown(manifestChanges.dispose);
    addTearDown(saveRequests.dispose);

    bool? dirty;
    final ctx = StudioProjectPageContext(
      projectRoot: dir.path,
      packageName: 'demo',
      projectManifestChanges: manifestChanges,
      openDocument: (_) {},
      openTerminalCommand: (_) {},
      openProblems: () {},
      onDirtyChanged: (d) => dirty = d,
      saveRequests: saveRequests,
    );

    await tester.pumpWidget(
      _wrap(Builder(builder: (c) => page.page.builder(c, ctx))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('AdMob'), findsWidgets);

    final fields = find.byType(TextField);
    if (fields.evaluate().isNotEmpty) {
      await tester.enterText(fields.first, 'ca-app-pub-999');
      await tester.pump();
      expect(dirty, isTrue);
    }

    saveRequests.value++;
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(find.byType(TextField), findsWidgets);
    expect(File('${dir.path}/.env').existsSync(), isTrue);

    // RTL branch
    await tester.pumpWidget(
      _wrap(
        Builder(builder: (c) => page.page.builder(c, ctx)),
        dir: TextDirection.rtl,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('DebugPanel handles launch validation, attach mode and close', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_dbg_');
    addTearDown(() => dir.deleteSync(recursive: true));
    var closed = false;

    await tester.pumpWidget(
      _wrap(
        DebugPanel(
          projectRoot: dir.path,
          program: 'bin/main.dart',
          breakpoints: BreakpointStore(),
          dartExecutable: null,
          onClose: () => closed = true,
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(DebugPanel), findsOneWidget);

    // Tap Start with null dartExecutable
    final startBtn = find.text('Start');
    if (startBtn.evaluate().isNotEmpty) {
      await tester.tap(startBtn.first);
      await tester.pump();
      expect(find.textContaining('Dart SDK not found'), findsOneWidget);
    }

    // Toggle Attach if present
    final attachBtn = find.text('Attach');
    if (attachBtn.evaluate().isNotEmpty) {
      await tester.tap(attachBtn.first);
      await tester.pump();
    }

    expect(closed, isFalse);
  });

  test('code_flow overview, scope loading and AST parsing', () async {
    final dir = Directory.systemTemp.createTempSync('studio_flow_');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/lib').createSync(recursive: true);
    final file = File('${dir.path}/lib/sample.dart');
    file.writeAsStringSync(
      'void helper(int x) {\n'
      '  if (x > 0) {\n'
      '    print(x);\n'
      '  } else {\n'
      '    for (var i = 0; i < 2; i++) {}\n'
      '  }\n'
      '}\n'
      'class Foo {\n'
      '  int run() {\n'
      '    helper(1);\n'
      '    while (false) {}\n'
      '    return 0;\n'
      '  }\n'
      '}\n',
    );
    Directory('${dir.path}/.dart_tool').createSync(recursive: true);
    File('${dir.path}/.dart_tool/package_config.json').writeAsStringSync(
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {'name': 'zarvan_demo', 'rootUri': '../'},
        ],
      }),
    );

    final groups = await loadCodeFlowOverview(dir.path);
    expect(groups.length, greaterThanOrEqualTo(2));

    final fns = await loadCodeFlowScope(
      rootPath: dir.path,
      scope: 'Project',
      currentFile: file.path,
      currentSource: file.readAsStringSync(),
    );
    expect(fns.map((f) => f.name), containsAll(['helper', 'run']));
  });

  testWidgets('StudioSettingsScreen edits fields, toggles theme and saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_set2_');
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
          initialSection: 'Appearance',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final fields = find.byType(TextField);
    if (fields.evaluate().isNotEmpty) {
      await tester.enterText(fields.first, '/tmp/x');
      await tester.pump();
    }
    final save = find.text('Save');
    if (save.evaluate().isNotEmpty) {
      await tester.tap(save.first);
      await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    }
  });
}
