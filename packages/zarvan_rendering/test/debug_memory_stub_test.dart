import 'package:zarvan_rendering/src/rendering/debug_memory_stub.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web memory adapter reports unavailable', () {
    expect(currentMemoryUsageBytes(), isNull);
  });
}
