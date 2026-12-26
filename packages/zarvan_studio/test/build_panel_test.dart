import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/project/build_panel.dart';

import 'test_support/studio_ui_test_builder.dart';

void main() {
  testWidgets('build service dialog fits a compact window', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const StudioBuildPanel(),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(StudioBuildPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('build client requires a secure origin or loopback HTTP', () {
    for (final origin in [
      'http://127.0.0.1:7422',
      'http://localhost:7422',
      'https://build.example',
    ]) {
      final client = StudioBuildClient(origin, 'token');
      client.close();
    }
    for (final origin in [
      'http://build.example',
      'https://user@build.example',
      'https://build.example/path',
      'https://build.example/?token=x',
    ]) {
      expect(() => StudioBuildClient(origin, 'token'), throwsFormatException);
    }
  });
}
