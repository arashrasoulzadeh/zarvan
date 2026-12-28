import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' show FrameStats;
import 'package:zarvan_studio/src/preview/performance_capture.dart';
import 'package:zarvan_studio/src/project/create_project.dart';
import 'package:zarvan_studio/src/project/studio_tool_paths.dart';
import 'package:zarvan_studio/src/studio_app.dart';

import 'test_support/studio_ui_test_builder.dart';

Widget _wrap(Widget child) => MaterialApp(
  builder: studioUiTestBuilder,
  home: Scaffold(body: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('PerformanceCapture summarizes, pauses, resumes and clears', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    expect(frameSummary(const []), isEmpty);
    final summary = frameSummary(const [5, 10, 15, 20]);
    expect(summary['mean'], 12.5);
    expect(summary['max'], 20);

    final world = World(width: 200, height: 200)
      ..profiler = WorldProfiler();
    world.step(1 / 60);
    final frames = FrameStats()
      ..paintMs = 3.2
      ..lightingMs = 0.8;

    await tester.pumpWidget(
      _wrap(PerformanceCapture(world: world, frames: frames)),
    );
    await tester.pump();
    expect(find.text('Preview performance capture'), findsOneWidget);

    await tester.tap(find.text('Pause capture'));
    await tester.pump();
    expect(find.text('Resume capture'), findsOneWidget);
    await tester.tap(find.text('Resume capture'));
    await tester.pump();
    await tester.tap(find.text('Clear'));
    await tester.pump();
  });

  test('create_project preflight, result and cancellation', () {
    final resOk = const CreateProjectResult(0, 'done');
    expect(resOk.succeeded, isTrue);
    final resFail = const CreateProjectResult(1, 'err', cliNotFound: true);
    expect(resFail.succeeded, isFalse);

    final cancel = CreateProjectCancellation();
    expect(cancel.isCancelled, isFalse);
    cancel.cancel();
    expect(cancel.isCancelled, isTrue);

    final dir = Directory.systemTemp.createTempSync('studio_cp_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final fakeCli = File('${dir.path}/zarvan')..writeAsStringSync('#!/bin/sh\n');
    final paths = StudioToolPaths(flutterSdk: dir.path);

    final configured = inspectCreateProjectTools(
      toolPaths: paths,
      configuredCliPath: fakeCli.path,
      environment: const {'PATH': ''},
    );
    expect(configured.cliSource, ZarvanCliSource.configured);
    expect(configured.hasCli, isTrue);
    expect(configured.hasFlutter, isTrue);
    expect(configured.ready, isTrue);

    final missing = inspectCreateProjectTools(
      toolPaths: paths,
      configuredCliPath: '${dir.path}/nope',
      environment: const {'PATH': ''},
    );
    expect(missing.cliSource, ZarvanCliSource.missing);
    expect(missing.ready, isFalse);
  });

  testWidgets('ZarvanStudioApp initializes home and invalid project error', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ZarvanStudioApp());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(find.byType(ZarvanStudioApp), findsOneWidget);

    await tester.pumpWidget(
      const ZarvanStudioApp(initialProjectRoot: '/nonexistent/project'),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(find.byType(ZarvanStudioApp), findsOneWidget);
  });
}
