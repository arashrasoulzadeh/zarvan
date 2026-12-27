import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  test('FloatKeyframeTrack interpolates easing curves and loops', () {
    final track = FloatKeyframeTrack(
      const [
        FloatKeyframe(0.0, 0.0, curve: EaseCurve.easeInQuad),
        FloatKeyframe(1.0, 100.0),
      ],
      loop: true,
    );
    expect(track.sample(0.0), closeTo(0.0, 1e-6));
    expect(track.sample(0.5), closeTo(25.0, 1e-6));
    expect(track.sample(1.5), closeTo(25.0, 1e-6));

    final t = TransformTrack(x: track);
    final sampled = t.sample(0.5);
    expect(sampled.x, closeTo(25.0, 1e-6));
    expect(sampled.scaleX, 1.0);
    expect(sampled.alpha, 1.0);
  });
}
