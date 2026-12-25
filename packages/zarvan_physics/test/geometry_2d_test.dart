import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

void main() {
  group('geometry_2d', () {
    test('segmentIntersection2D finds strict crossing point', () {
      final hit = segmentIntersection2D(0, 0, 10, 10, 0, 10, 10, 0);
      expect(hit, isNotNull);
      expect(hit!.x, closeTo(5.0, 1e-6));
      expect(hit.y, closeTo(5.0, 1e-6));
      expect(hit.t, closeTo(0.5, 1e-6));
      expect(hit.u, closeTo(0.5, 1e-6));
    });

    test('segmentIntersection2D returns null for parallel or disjoint segments', () {
      expect(segmentIntersection2D(0, 0, 10, 0, 0, 5, 10, 5), isNull);
      expect(segmentIntersection2D(0, 0, 4, 0, 5, -5, 5, 5), isNull);
    });

    test('pointInClosedTrail2D classifies inside and outside points', () {
      final xs = Float64List.fromList([0, 100, 100, 0]);
      final ys = Float64List.fromList([0, 0, 100, 100]);

      expect(
        pointInClosedTrail2D(
          50,
          50,
          xs,
          ys,
          startIndex: 0,
          endIndex: 4,
          closeX: 0,
          closeY: 0,
        ),
        isTrue,
      );
      expect(
        pointInClosedTrail2D(
          150,
          50,
          xs,
          ys,
          startIndex: 0,
          endIndex: 4,
          closeX: 0,
          closeY: 0,
        ),
        isFalse,
      );
    });
  });
}
