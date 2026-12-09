import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' show EngineView;
import 'package:zarvan_studio/src/preview/preview_view.dart';

import 'test_support/studio_ui_test_builder.dart';

void main() {
  testWidgets('hidden preview pauses and resumes the same world', (
    tester,
  ) async {
    final document = LevelDocument.fromJson({'entities': []});

    Future<void> show(bool visible) => tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: Scaffold(
          body: TickerMode(
            enabled: visible,
            child: PreviewView(document: document, running: true),
          ),
        ),
      ),
    );

    EngineView engine() => tester.widget<EngineView>(find.byType(EngineView));
    await show(true);
    final world = engine().world;
    expect(engine().paused, isFalse);

    await show(false);
    expect(engine().paused, isTrue);
    expect(engine().world, same(world));

    await show(true);
    expect(engine().paused, isFalse);
    expect(engine().world, same(world));
  });
}
