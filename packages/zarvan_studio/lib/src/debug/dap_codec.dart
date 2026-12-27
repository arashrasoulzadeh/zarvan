import 'dart:convert';

/// Encodes Debug Adapter Protocol messages using UTF-8 byte lengths.
List<int> encodeDapMessage(Map<String, dynamic> message) {
  final body = utf8.encode(jsonEncode(message));
  return [...ascii.encode('Content-Length: ${body.length}\r\n\r\n'), ...body];
}

/// Incrementally decodes DAP frames from a byte stream.
class DapDecoder {
  final int maxMessageBytes;
  final List<int> _buffer = [];

  DapDecoder({this.maxMessageBytes = 16 * 1024 * 1024});

  /// Returns every complete message in [chunk], retaining partial frames.
  List<Map<String, dynamic>> add(List<int> chunk) {
    _buffer.addAll(chunk);
    final messages = <Map<String, dynamic>>[];
    while (true) {
      var end = -1;
      for (var i = 0; i + 3 < _buffer.length; i++) {
        if (_buffer[i] == 13 &&
            _buffer[i + 1] == 10 &&
            _buffer[i + 2] == 13 &&
            _buffer[i + 3] == 10) {
          end = i;
          break;
        }
      }
      if (end < 0) {
        if (_buffer.length > 8192) {
          throw const FormatException('DAP header too large');
        }
        break;
      }
      if (end > 8192) throw const FormatException('DAP header too large');
      final header = ascii.decode(_buffer.sublist(0, end));
      final lengths = RegExp(
        r'^Content-Length:\s*(\d+)\s*$',
        caseSensitive: false,
        multiLine: true,
      ).allMatches(header).toList();
      if (lengths.length != 1) {
        throw const FormatException('Invalid DAP length');
      }
      final length = int.tryParse(lengths.single.group(1)!);
      if (length == null || length > maxMessageBytes) {
        throw const FormatException('DAP message too large');
      }
      final start = end + 4;
      if (_buffer.length < start + length) break;
      final decoded = jsonDecode(
        utf8.decode(_buffer.sublist(start, start + length)),
      );
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('DAP message must be an object');
      }
      messages.add(decoded);
      _buffer.removeRange(0, start + length);
    }
    return messages;
  }
}
