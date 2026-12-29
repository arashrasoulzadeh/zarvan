/// Smoothly adapts an offscreen shader or post-processing resolution scale
/// to maintain target frame pacing without lowering HUD or sprite sharpness.
///
/// Feed measured frame deltas (in milliseconds) to [recordFrameMs]. Large
/// spikes above [maxSampleMs] (such as tab switches or debugger pauses) are
/// ignored so they never trigger false downscaling.
class AdaptiveResolutionScaler {
  /// Creates a scaler bounded between [minScale] and [maxScale].
  AdaptiveResolutionScaler({
    this.minScale = 0.65,
    this.maxScale = 1.0,
    this.lowFpsThresholdMs = 19.2,
    this.highFpsThresholdMs = 14.5,
    this.stepDown = 0.03,
    this.stepUp = 0.01,
    this.maxSampleMs = 100.0,
  }) : assert(minScale > 0 && minScale <= maxScale && maxScale <= 1.0),
       assert(stepDown > 0 && stepUp > 0),
       assert(maxSampleMs > 0),
       _scale = maxScale;

  /// Lowest allowed resolution multiplier (default `0.65`).
  final double minScale;

  /// Highest allowed resolution multiplier (default `1.0`).
  final double maxScale;

  /// Smoothed frame-time threshold above which [scale] steps down (~52 FPS).
  final double lowFpsThresholdMs;

  /// Smoothed frame-time threshold below which [scale] recovers (~69 FPS).
  final double highFpsThresholdMs;

  /// Amount subtracted from [scale] on each slow smoothed sample.
  final double stepDown;

  /// Amount added to [scale] on each fast smoothed sample.
  final double stepUp;

  /// Samples above this duration are ignored (e.g. tab switch or breakpoint).
  final double maxSampleMs;

  double _scale;
  double _emaFrameMs = 16.0;

  /// Current resolution multiplier in `[minScale, maxScale]`.
  double get scale => _scale;

  /// Exponentially smoothed frame time in milliseconds.
  double get emaFrameMs => _emaFrameMs;

  /// Records a measured frame duration in milliseconds and returns the
  /// updated [scale].
  double recordFrameMs(double frameMs) {
    if (frameMs <= 0 || frameMs > maxSampleMs) return _scale;
    _emaFrameMs = _emaFrameMs * 0.85 + frameMs * 0.15;
    if (_emaFrameMs > lowFpsThresholdMs && _scale > minScale) {
      _scale = (_scale - stepDown).clamp(minScale, maxScale);
    } else if (_emaFrameMs < highFpsThresholdMs && _scale < maxScale) {
      _scale = (_scale + stepUp).clamp(minScale, maxScale);
    }
    return _scale;
  }

  /// Restores [scale] to [maxScale] and resets the smoothed frame-time EMA.
  void reset() {
    _scale = maxScale;
    _emaFrameMs = 16.0;
  }
}
