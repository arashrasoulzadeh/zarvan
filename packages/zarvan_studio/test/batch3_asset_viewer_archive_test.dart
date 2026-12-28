import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/assets.dart';
import 'package:zarvan_studio/src/project/studio_project.dart';
import 'package:zarvan_studio/src/tools/asset_viewer_screen.dart';
import 'package:zarvan_studio/src/tools/engine_workspace_screen.dart';

import 'test_support/studio_ui_test_builder.dart';

Widget _wrap(Widget child) => MaterialApp(
  builder: studioUiTestBuilder,
  home: Scaffold(body: child),
);

Future<Uint8List> _pngBytes() async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(
    const ui.Rect.fromLTWH(0, 0, 16, 16),
    ui.Paint()..color = const ui.Color(0xFF33AAFF),
  );
  final pic = rec.endRecording();
  final img = await pic.toImage(16, 16);
  final data = (await img.toByteData(format: ui.ImageByteFormat.png))!;
  img.dispose();
  pic.dispose();
  return data.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AssetViewerScreen opens real archive and previews all entry types', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_asset_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final png = await tester.runAsync(_pngBytes);
    final archiveBytes = ZarvanAssetArchive.encode({
      'notes.txt': Uint8List.fromList(utf8.encode('hello asset viewer')),
      'data.json': Uint8List.fromList(
        utf8.encode(jsonEncode({'key': 'value', 'count': 42})),
      ),
      'blob.bin': Uint8List.fromList([0, 1, 2, 3, 255, 128, 64, 32]),
      'sheet.png': png!,
      'sheet.json': Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'width': 16,
            'height': 16,
            'regions': {
              'hero': {'x': 0, 'y': 0, 'w': 8, 'h': 8},
            },
          }),
        ),
      ),
    });
    final archiveFile = File('${dir.path}/bundle.zarvanasset')
      ..writeAsBytesSync(archiveBytes);

    await tester.pumpWidget(
      _wrap(AssetViewerScreen(initialPath: archiveFile.path)),
    );
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.text('data.json').evaluate().isNotEmpty) break;
    }

    expect(find.text('data.json'), findsWidgets);
    for (final name in ['data.json', 'notes.txt', 'blob.bin', 'sheet.json', 'sheet.png']) {
      final f = find.text(name);
      if (f.evaluate().isNotEmpty) {
        await tester.tap(f.first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    // Also render narrow layout branch (< 760px)
    tester.view.physicalSize = const Size(600, 800);
    await tester.pump();
    tester.view.physicalSize = const Size(1400, 900);
    await tester.pump();

    // Filter entries
    final search = find.byType(TextField);
    if (search.evaluate().isNotEmpty) {
      await tester.enterText(search.first, 'sheet');
      await tester.pump();
      await tester.enterText(search.first, '');
      await tester.pump();
    }
  });

  testWidgets('EngineWorkspaceScreen expands groups and project tools', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('studio_eng_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/pubspec.yaml').writeAsStringSync(
      'name: g\n'
      'dependencies:\n'
      '  flutter:\n'
      '    sdk: flutter\n'
      '  zarvan_core:\n'
      '    path: ../zarvan_core\n',
    );
    Directory('${dir.path}/lib').createSync(recursive: true);
    Directory('${dir.path}/assets/levels').createSync(recursive: true);
    File('${dir.path}/lib/main.dart').writeAsStringSync('void main() {}\n');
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
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();

    final tiles = find.byType(ExpansionTile).evaluate().toList();
    for (final t in tiles.take(4)) {
      await tester.tap(find.byWidget(t.widget));
      await tester.pump();
    }
  });
}
