import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  test('InputBuffer stores, checks, and consumes buffered actions', () {
    final buffer = InputBuffer(defaultWindowSeconds: 0.15);
    expect(buffer.isBuffered('jump'), isFalse);
    expect(buffer.consume('jump'), isFalse);

    buffer.buffer('jump');
    expect(buffer.isBuffered('jump'), isTrue);
    expect(buffer.remainingSeconds('jump'), closeTo(0.15, 1e-6));

    expect(buffer.consume('jump'), isTrue);
    expect(buffer.isBuffered('jump'), isFalse);
    expect(buffer.consume('jump'), isFalse);
  });

  test('InputBuffer expires actions after dt advances past window', () {
    final buffer = InputBuffer(defaultWindowSeconds: 0.1);
    buffer.buffer('attack');
    buffer.update(0.06);
    expect(buffer.isBuffered('attack'), isTrue);
    buffer.update(0.05);
    expect(buffer.isBuffered('attack'), isFalse);
    expect(buffer.consume('attack'), isFalse);
  });

  test('InputBuffer refreshes only to a longer window and supports clear', () {
    final buffer = InputBuffer(defaultWindowSeconds: 0.2);
    buffer.buffer('dash', windowSeconds: 0.2);
    buffer.buffer('dash', windowSeconds: 0.05);
    expect(buffer.remainingSeconds('dash'), closeTo(0.2, 1e-6));

    buffer.clear('dash');
    expect(buffer.isBuffered('dash'), isFalse);
    buffer.buffer('a');
    buffer.buffer('b');
    buffer.clear();
    expect(buffer.isBuffered('a'), isFalse);
    expect(buffer.isBuffered('b'), isFalse);
  });
}
