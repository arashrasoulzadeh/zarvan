import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  test('BinaryWriter and BinaryReader round-trip primitives and UTF-8 strings', () {
    final w = BinaryWriter(8);
    w.writeBool(true);
    w.writeUint8(255);
    w.writeInt32(-123456);
    w.writeFloat32(3.5);
    w.writeFloat64(123456.789);
    w.writeString('zarvan-زروان');

    final r = BinaryReader(w.toBytes());
    expect(r.readBool(), isTrue);
    expect(r.readUint8(), 255);
    expect(r.readInt32(), -123456);
    expect(r.readFloat32(), closeTo(3.5, 1e-6));
    expect(r.readFloat64(), closeTo(123456.789, 1e-9));
    expect(r.readString(), 'zarvan-زروان');
    expect(r.remaining, 0);
  });
}
