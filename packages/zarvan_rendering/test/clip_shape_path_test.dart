import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  test('clipShapeToPath builds polygon, circle, and rect paths scaled by zoom', () {
    final poly = ClipShape(
      polygon: const [(0, -10), (10, 10), (-10, 10)],
    );
    final polyPath = clipShapeToPath(poly, const Offset(100, 100), 2.0);
    expect(polyPath.contains(const Offset(100, 100)), isTrue);
    expect(polyPath.contains(const Offset(100, 70)), isFalse);
    expect(polyPath.getBounds().height, closeTo(40.0, 1e-6));

    final circle = ClipShape(isCircle: true, radius: 10);
    final circlePath = clipShapeToPath(circle, const Offset(50, 50), 2.0);
    expect(circlePath.contains(const Offset(50, 50)), isTrue);
    expect(circlePath.contains(const Offset(75, 50)), isFalse);

    final rect = ClipShape(isCircle: false, width: 20, height: 10);
    final rectPath = clipShapeToPath(rect, const Offset(20, 20), 2.0);
    expect(rectPath.getBounds().width, closeTo(40.0, 1e-6));
    expect(rectPath.getBounds().height, closeTo(20.0, 1e-6));
  });
}
