import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  test('ShapeKind.ribbon round-trips through JSON and paints cleanly', () {
    final shape = Shape(
      kind: ShapeKind.ribbon,
      strokeWidth: 6.5,
      colorArgb: 0xFF22D3EE,
      points: [0, 0, 20, -15, 40, 10, 60, -5],
    );
    final decoded = Shape.fromJson(shape.toJson());
    expect(decoded.kind, ShapeKind.ribbon);
    expect(decoded.strokeWidth, 6.5);
    expect(decoded.points, [0.0, 0.0, 20.0, -15.0, 40.0, 10.0, 60.0, -5.0]);

    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    paintShape(canvas, decoded, const Offset(100, 100), 1.0);
    final picture = recorder.endRecording();
    expect(picture, isNotNull);
    picture.dispose();
  });
}
