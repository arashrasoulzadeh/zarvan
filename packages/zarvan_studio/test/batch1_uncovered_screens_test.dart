import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/src/project/studio_project.dart';
import 'package:zarvan_studio/src/tools/asset_viewer_screen.dart';
import 'package:zarvan_studio/src/tools/documentation_screen.dart';
import 'package:zarvan_studio/src/tools/engine_workspace_screen.dart';
import 'package:zarvan_studio/src/tools/studio_settings_screen.dart';
import 'package:zarvan_studio/src/workspace/content_workspace.dart';
import 'package:zarvan_studio/src/workspace/json_structure_editor.dart';

import 'test_support/studio_ui_test_builder.dart';

Widget _wrap(Widget child) => MaterialApp(
  builder: studioUiTestBuilder,
  home: Scaffold(body: child),
);

Directory _tempProject() {
  final dir = Directory.systemTemp.createTempSync('studio_cov_');
  File('${dir.path}/pubspec.yaml').writeAsStringSync(
    'name: demo_game\n'
    'dependencies:\n'
    '  flutter:\n'
    '    sdk: flutter\n'
    '  zarvan_core:\n'
    '    path: ../zarvan_core\n',
  );
  Directory('${dir.path}/lib').createSync(recursive: true);
  File('${dir.path}/lib/main.dart').writeAsStringSync('void main() {}\n');
  Directory('${dir.path}/assets/levels').createSync(recursive: true);
  File('${dir.path}/assets/levels/one.level.json').writeAsStringSync(
    jsonEncode({
      'name': 'One',
      'count': 3,
      'enabled': true,
      'tags': ['a', 'b'],
      'meta': {'nested': 'value'},
    }),
  );
  return dir;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('StudioSettingsScreen renders and switches all sections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_settings_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final prefsFile = File('${dir.path}/prefs.json');
    prefsFile.writeAsStringSync(
      jsonEncode({
        'defaultProjectDirectory': dir.path,
        'themeMode': 'dark',
        'locale': 'en',
      }),
    );

    String? lastLocale;
    ThemeMode? lastTheme;
    var openedUpdates = false;

    await tester.pumpWidget(
      _wrap(
        StudioSettingsScreen(
          prefsFile: prefsFile,
          availableLocales: const ['en', 'fa'],
          initialLocale: 'en',
          initialThemeMode: ThemeMode.dark,
          onLocaleChanged: (l) => lastLocale = l,
          onThemeChanged: (t) => lastTheme = t,
          onOpenUpdates: () => openedUpdates = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(StudioSettingsScreen), findsOneWidget);

    for (final label in ['Appearance', 'Shortcuts', 'Updates', 'General']) {
      final f = find.text(label);
      if (f.evaluate().isNotEmpty) {
        await tester.tap(f.first);
        await tester.pumpAndSettle();
      }
    }
    expect(lastLocale, isNull);
    expect(lastTheme, isNull);
    expect(openedUpdates, isFalse);
  });

  testWidgets('AssetViewerScreen renders empty, embedded and missing path states', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const AssetViewerScreen()));
    await tester.pump();
    expect(find.byType(AssetViewerScreen), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const AssetViewerScreen(
          embedded: true,
          initialPath: '/nonexistent/path/missing.zarvanasset',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AssetViewerScreen), findsOneWidget);
  });

  testWidgets('DocumentationScreen loads bundled docs and searches', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const DocumentationScreen()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(DocumentationScreen), findsOneWidget);

    final fields = find.byType(TextField);
    if (fields.evaluate().isNotEmpty) {
      await tester.enterText(fields.first, 'engine');
      await tester.pump();
      await tester.enterText(fields.first, '');
      await tester.pump();
    }
  });

  testWidgets('EngineWorkspaceScreen renders groups, search and project tools', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = _tempProject();
    addTearDown(() => dir.deleteSync(recursive: true));
    final project = StudioProject.open(dir.path);

    await tester.pumpWidget(
      _wrap(
        EngineWorkspaceScreen(
          projectRoot: dir.path,
          projectManifestRevision: 1,
          project: project,
          onOpenManifest: () {},
          onOpenBuildConfig: () {},
          onGetPackages: () async {},
          packagePages: const [],
          onOpenPackagePage: (_) {},
          onOpenTerminalCommand: (_) {},
          onOpenProblems: () {},
          onOpenProblem: (_) {},
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(find.byType(EngineWorkspaceScreen), findsOneWidget);

    final fields = find.byType(TextField);
    if (fields.evaluate().isNotEmpty) {
      await tester.enterText(fields.first, 'Core');
      await tester.pump();
    }
  });

  testWidgets('JsonStructureEditor loads, searches, expands and renders tree', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = _tempProject();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/assets/levels/one.level.json');

    await tester.pumpWidget(_wrap(JsonStructureEditor(file: file)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(find.byType(JsonStructureEditor), findsOneWidget);

    final fields = find.byType(TextField);
    if (fields.evaluate().isNotEmpty) {
      await tester.enterText(fields.first, 'nested');
      await tester.pump();
      await tester.enterText(fields.first, '');
      await tester.pump();
    }
  });

  testWidgets('ContentWorkspace loads project and switches tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = _tempProject();
    addTearDown(() => dir.deleteSync(recursive: true));

    await tester.pumpWidget(
      _wrap(
        ContentWorkspace(
          root: dir.path,
          onOpenFile: (_) {},
          isFileOpen: (_) => false,
          flutter: 'flutter',
          cli: 'zarvan',
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(find.byType(ContentWorkspace), findsOneWidget);

    for (final tab in find.byType(Tab).evaluate().toList()) {
      await tester.tap(find.byWidget(tab.widget));
      await tester.pump();
    }
  });
}
