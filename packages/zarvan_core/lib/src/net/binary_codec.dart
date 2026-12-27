import 'dart:convert';
import 'dart:typed_data';

/// Compact, zero-dependency little-endian binary writer for network packets.
class BinaryWriter {
  BinaryWriter([int initialCapacity = 64])
    : _bytes = Uint8List(initialCapacity) {
    _view = ByteData.sublistView(_bytes);
  }

  Uint8List _bytes;
  late ByteData _view;
  int _offset = 0;

  int get length => _offset;

  void _ensure(int extra) {
    final need = _offset + extra;
    if (need <= _bytes.length) return;
    var nextCap = _bytes.length;
    while (nextCap < need) {
      nextCap *= 2;
    }
    final next = Uint8List(nextCap)..setRange(0, _offset, _bytes);
    _bytes = next;
    _view = ByteData.sublistView(_bytes);
  }

  void writeBool(bool value) => writeUint8(value ? 1 : 0);

  void writeUint8(int value) {
    _ensure(1);
    _view.setUint8(_offset, value & 0xFF);
    _offset += 1;
  }

  void writeInt32(int value) {
    _ensure(4);
    _view.setInt32(_offset, value, Endian.little);
    _offset += 4;
  }

  void writeFloat32(double value) {
    _ensure(4);
    _view.setFloat32(_offset, value, Endian.little);
    _offset += 4;
  }

  void writeFloat64(double value) {
    _ensure(8);
    _view.setFloat64(_offset, value, Endian.little);
    _offset += 8;
  }

  void writeString(String value) {
    final encoded = utf8.encode(value);
    writeInt32(encoded.length);
    _ensure(encoded.length);
    _bytes.setRange(_offset, _offset + encoded.length, encoded);
    _offset += encoded.length;
  }

  /// Returns an exact-length copy of the written bytes.
  Uint8List toBytes() => Uint8List.fromList(Uint8List.sublistView(_bytes, 0, _offset));

  /// Returns a zero-copy view over the written bytes (valid until the next
  /// write on this writer).
  Uint8List toBytesView() => Uint8List.sublistView(_bytes, 0, _offset);
}

/// Compact little-endian binary reader paired with [BinaryWriter].
class BinaryReader {
  BinaryReader(this._bytes) : _view = ByteData.sublistView(_bytes);

  final Uint8List _bytes;
  final ByteData _view;
  int _offset = 0;

  int get position => _offset;
  int get remaining => _bytes.length - _offset;

  bool readBool() => readUint8() != 0;

  int readUint8() {
    final v = _view.getUint8(_offset);
    _offset += 1;
    return v;
  }

  int readInt32() {
    final v = _view.getInt32(_offset, Endian.little);
    _offset += 4;
    return v;
  }

  double readFloat32() {
    final v = _view.getFloat32(_offset, Endian.little);
    _offset += 4;
    return v;
  }

  double readFloat64() {
    final v = _view.getFloat64(_offset, Endian.little);
    _offset += 8;
    return v;
  }

  String readString() {
    final len = readInt32();
    final str = utf8.decode(Uint8List.sublistView(_bytes, _offset, _offset + len));
    _offset += len;
    return str;
  }
}
