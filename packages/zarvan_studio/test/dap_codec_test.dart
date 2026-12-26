import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/debug/dap_codec.dart';

void main() {
  test('decodes fragmented UTF-8 and consecutive frames', () {
    final message = {'type': 'event', 'body': 'سلام'};
    final bytes = [...encodeDapMessage(message), ...encodeDapMessage(message)];
    final decoder = DapDecoder();
    final result = <Map<String, dynamic>>[];
    for (final byte in bytes) {
      result.addAll(decoder.add([byte]));
    }
    expect(result, [message, message]);
  });

  test('rejects invalid lengths, oversized frames and non-object messages', () {
    for (final frame in [
      'Content-Length: nope\r\n\r\n',
      'Content-Length: 100\r\n\r\n',
      'Content-Length: 2\r\n\r\n[]',
    ]) {
      expect(
        () => DapDecoder(maxMessageBytes: 10).add(utf8.encode(frame)),
        throwsFormatException,
      );
    }
  });
}
