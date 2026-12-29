import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/debug/breakpoints.dart';
import 'package:zarvan_studio/src/debug/debug_panel.dart';

void main() {
  testWidgets('DebugPanel handles missing SDK, empty program, attach URI validation, session conflict and close', (
    tester,
  ) async {
    var closed = 0;
    final store = BreakpointStore();

    // 1. Missing Dart SDK
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DebugPanel(
            projectRoot: '/tmp',
            program: 'bin/main.dart',
            breakpoints: store,
            dartExecutable: null,
            onClose: () => closed++,
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('debug-panel')), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.textContaining('Dart SDK not found'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(closed, 1);

    // 2. Empty program path
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DebugPanel(
            key: const ValueKey('dp2'),
            projectRoot: '/tmp',
            program: '',
            breakpoints: store,
            dartExecutable: '/usr/bin/false',
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Enter a Dart program path.'), findsOneWidget);

    // 3. Attach mode with invalid URI
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    expect(find.text('VM service URI'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'not-a-uri');
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Enter a valid VM service URI.'), findsOneWidget);

    // 4. Session already claimed by another tab
    final fakeOwner = Object();
    expect(store.claimSession(fakeOwner), isTrue);
    await tester.enterText(find.byType(TextField), 'ws://127.0.0.1:8181/ws');
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(
      find.text('A debugger is already active in another editor tab.'),
      findsOneWidget,
    );
    store.releaseSession(fakeOwner);
  });
}
