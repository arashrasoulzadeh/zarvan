import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/debug/dart_adapter.dart';

void main() {
  test('reports an unavailable Dart executable', () async {
    await expectLater(
      DartDebugAdapter.start(
        dartExecutable: 'zarvan-nonexistent-dart-executable',
        workingDirectory: '.',
      ),
      throwsA(isA<Exception>()),
    );
  });
}
