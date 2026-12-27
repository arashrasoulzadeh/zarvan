/// Standard easing curves for keyframe property interpolation.
enum EaseCurve {
  linear,
  easeInQuad,
  easeOutQuad,
  easeInOutQuad,
  easeInOutCubic,
  smoothstep,
}

/// Evaluates [curve] at normalized progress `t` clamped to `[0.0, 1.0]`.
double evaluateEaseCurve(EaseCurve curve, double t) {
  final x = t.clamp(0.0, 1.0);
  switch (curve) {
    case EaseCurve.linear:
      return x;
    case EaseCurve.easeInQuad:
      return x * x;
    case EaseCurve.easeOutQuad:
      return 1.0 - (1.0 - x) * (1.0 - x);
    case EaseCurve.easeInOutQuad:
      return x < 0.5 ? 2.0 * x * x : 1.0 - (-2.0 * x + 2.0) * (-2.0 * x + 2.0) * 0.5;
    case EaseCurve.easeInOutCubic:
      return x < 0.5 ? 4.0 * x * x * x : 1.0 - (-2.0 * x + 2.0) * (-2.0 * x + 2.0) * (-2.0 * x + 2.0) * 0.5;
    case EaseCurve.smoothstep:
      return x * x * (3.0 - 2.0 * x);
  }
}

/// Single scalar keyframe with timestamp, value, and outgoing easing curve.
class FloatKeyframe {
  const FloatKeyframe(
    this.time,
    this.value, {
    this.curve = EaseCurve.linear,
  });

  final double time;
  final double value;
  final EaseCurve curve;
}

/// Deterministic scalar keyframe track with easing curves and optional looping.
class FloatKeyframeTrack {
  FloatKeyframeTrack(List<FloatKeyframe> keys, {this.loop = false})
    : keys = List<FloatKeyframe>.from(keys)
        ..sort((a, b) => a.time.compareTo(b.time));

  final List<FloatKeyframe> keys;
  final bool loop;

  double get duration => keys.isEmpty ? 0.0 : keys.last.time;

  /// Samples the interpolated track value at [time] seconds.
  double sample(double time, {double defaultValue = 0.0}) {
    if (keys.isEmpty) return defaultValue;
    if (keys.length == 1) return keys.first.value;
    var t = time;
    if (loop && duration > 0) {
      t = t % duration;
      if (t < 0) t += duration;
    }
    if (t <= keys.first.time) return keys.first.value;
    if (t >= keys.last.time) return keys.last.value;

    for (var i = 0; i < keys.length - 1; i++) {
      final a = keys[i];
      final b = keys[i + 1];
      if (t >= a.time && t <= b.time) {
        final span = b.time - a.time;
        if (span <= 1e-9) return b.value;
        final u = evaluateEaseCurve(a.curve, (t - a.time) / span);
        return a.value + (b.value - a.value) * u;
      }
    }
    return keys.last.value;
  }
}

/// Groups optional transform/opacity keyframe tracks for a single animated node.
class TransformTrack {
  const TransformTrack({
    this.x,
    this.y,
    this.rotation,
    this.scaleX,
    this.scaleY,
    this.alpha,
  });

  final FloatKeyframeTrack? x;
  final FloatKeyframeTrack? y;
  final FloatKeyframeTrack? rotation;
  final FloatKeyframeTrack? scaleX;
  final FloatKeyframeTrack? scaleY;
  final FloatKeyframeTrack? alpha;

  /// Samples all channels at [time] seconds.
  ({double x, double y, double rotation, double scaleX, double scaleY, double alpha})
  sample(double time) => (
    x: x?.sample(time) ?? 0.0,
    y: y?.sample(time) ?? 0.0,
    rotation: rotation?.sample(time) ?? 0.0,
    scaleX: scaleX?.sample(time, defaultValue: 1.0) ?? 1.0,
    scaleY: scaleY?.sample(time, defaultValue: 1.0) ?? 1.0,
    alpha: alpha?.sample(time, defaultValue: 1.0) ?? 1.0,
  );
}
