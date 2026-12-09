import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/project/studio_file_poller.dart';

void main() {
  testWidgets('inactive windows poll slowly and resume with an immediate check', (
    tester,
  ) async {
    var checks = 0;
    final poller = StudioFilePoller(
      const Duration(seconds: 2),
      () => checks++,
    );
    try {
      poller.didChangeAppLifecycleState(AppLifecycleState.resumed);
      final initial = checks;
      await tester.pump(const Duration(seconds: 2));
      expect(checks, initial + 1);

      poller.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 8));
      expect(checks, initial + 1);
      await tester.pump(const Duration(seconds: 2));
      expect(checks, initial + 2);

      poller.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(checks, initial + 3);
      await tester.pump(const Duration(seconds: 2));
      expect(checks, initial + 4);
    } finally {
      poller.dispose();
    }
    final stopped = checks;
    await tester.pump(const Duration(seconds: 10));
    expect(checks, stopped);
  });
}
