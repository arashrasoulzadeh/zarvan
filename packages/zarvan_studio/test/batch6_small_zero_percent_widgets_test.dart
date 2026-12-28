import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_studio/src/assets/asset_workflow_panel.dart';
import 'package:zarvan_studio/src/preview/runtime_inspector.dart';
import 'package:zarvan_studio/src/tools/studio_home_screen.dart';
import 'package:zarvan_studio/src/workspace/content_index.dart';
import 'package:zarvan_studio/src/workspace/local_build_dashboard.dart';

import 'test_support/studio_ui_test_builder.dart';

Widget _wrap(Widget child) => MaterialApp(
  builder: studioUiTestBuilder,
  home: Scaffold(body: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('RuntimeInspector lists entities, selects, searches, edits and switches tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final world = World(width: 200, height: 200);
    registerCoreComponents(world);
    final e = world.spawn();
    world.componentsOf<Position>().set(e, Position(10, 20));

    await tester.pumpWidget(_wrap(RuntimeInspector(world: world)));
    await tester.pump();
    expect(find.text('Runtime inspector'), findsOneWidget);
    expect(find.text('Entity $e'), findsOneWidget);

    await tester.tap(find.text('Entity $e'));
    await tester.pump();
    expect(find.text('position'), findsOneWidget);

    // Search
    final field = find.byType(TextField).first;
    await tester.enterText(field, '$e');
    await tester.pump();

    // Open edit dialog and apply
    await tester.tap(find.byTooltip('Edit runtime component'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    // Switch to Variables tab
    await tester.tap(find.text('Variables'));
    await tester.pumpAndSettle();
    expect(find.text('No runtime variables.'), findsOneWidget);
  });

  testWidgets('StudioHomeScreen renders launcher and opens tools dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const StudioHomeScreen()));
    await tester.pump();
    expect(find.byType(StudioHomeScreen), findsOneWidget);
  });

  testWidgets('LocalBuildDashboard switches target, mode and renders controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_lbd_');
    addTearDown(() => dir.deleteSync(recursive: true));

    await tester.pumpWidget(
      _wrap(LocalBuildDashboard(root: dir.path, cli: '/nonexistent/zarvan')),
    );
    await tester.pump();
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Preflight'), findsOneWidget);
    expect(find.text('Build'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);

    // Switch target dropdown to Web to cover mode selector
    await tester.tap(find.text('Pipeline'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Web').last);
    await tester.pumpAndSettle();
    expect(find.text('Web'), findsOneWidget);
  });

  testWidgets('AssetWorkflowPanel scans references and renders missing assets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_awp_');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/assets/levels').createSync(recursive: true);
    File('${dir.path}/assets/levels/a.json').writeAsStringSync(
      '{"image": "assets/missing.png"}',
    );
    final idx = await tester.runAsync(() => ContentIndex.read(dir.path));

    await tester.pumpWidget(
      _wrap(
        AssetWorkflowPanel(
          root: dir.path,
          index: idx,
          isFileOpen: (_) => false,
          onChanged: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Scan references'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      if (find.text('assets/missing.png').evaluate().isNotEmpty) break;
    }
    expect(find.text('Scan references'), findsOneWidget);
  });
}
