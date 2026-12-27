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

  test('ShapeKind.polygon round-trips and paints filled, stroked, and dashed', () {
    final shape = Shape(
      kind: ShapeKind.polygon,
      points: [0, -20, 18, 12, -18, 12],
      colorArgb: 0xFFFFCA28,
    );
    final decoded = Shape.fromJson(shape.toJson());
    expect(decoded.kind, ShapeKind.polygon);
    expect(decoded.points, [0.0, -20.0, 18.0, 12.0, -18.0, 12.0]);

    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    paintShape(canvas, decoded, const Offset(40, 40), 1.0);
    decoded.strokeWidth = 3;
    paintShape(canvas, decoded, const Offset(80, 40), 1.0);
    decoded.dashLength = 4;
    decoded.gapLength = 2;
    paintShape(canvas, decoded, const Offset(120, 40), 1.0);
    recorder.endRecording().dispose();
  });
}
