import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  group('AdaptiveResolutionScaler', () {
    test('starts at maxScale and ignores invalid or pause samples', () {
      final scaler = AdaptiveResolutionScaler(minScale: 0.65, maxScale: 1.0);
      expect(scaler.scale, 1.0);
      expect(scaler.recordFrameMs(0), 1.0);
      expect(scaler.recordFrameMs(-12), 1.0);
      expect(scaler.recordFrameMs(500), 1.0);
      expect(scaler.emaFrameMs, 16.0);
    });

    test('steps down on sustained slow frames and clamps at minScale', () {
      final scaler = AdaptiveResolutionScaler(minScale: 0.70, maxScale: 1.0);
      for (var i = 0; i < 40; i++) {
        scaler.recordFrameMs(28.0);
      }
      expect(scaler.scale, 0.70);
      expect(scaler.emaFrameMs, greaterThan(19.2));
    });

    test('recovers on sustained fast frames and resets cleanly', () {
      final scaler = AdaptiveResolutionScaler(minScale: 0.65, maxScale: 1.0);
      for (var i = 0; i < 20; i++) {
        scaler.recordFrameMs(28.0);
      }
      final dipped = scaler.scale;
      expect(dipped, lessThan(1.0));

      for (var i = 0; i < 30; i++) {
        scaler.recordFrameMs(12.0);
      }
      expect(scaler.scale, greaterThan(dipped));
      expect(scaler.scale, lessThanOrEqualTo(1.0));

      scaler.reset();
      expect(scaler.scale, 1.0);
      expect(scaler.emaFrameMs, 16.0);
    });
  });
}
