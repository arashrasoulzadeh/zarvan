/// Time-based interpolation state for a row of scene tabs.
///
/// It reports a fractional tab position and a brief motion blur amount; the
/// game remains responsible for drawing its own labels, icons, and indicator.
class TabTransitionController {
  /// Creates a controller positioned on [initialIndex].
  TabTransitionController({double initialIndex = 0})
    : value = initialIndex,
      _fromIndex = initialIndex,
      _targetIndex = initialIndex;

  /// Current fractional tab position.
  double value;

  double _fromIndex;
  double _targetIndex;
  double _elapsed = 0;
  double _duration = 0;
  double _peakBlur = 0;
  double _blurSigma = 0;

  /// Destination integer tab index.
  int get targetIndex => _targetIndex.round();

  /// Whether a transition is still advancing.
  bool get isAnimating => _duration > 0;

  /// Current blur strength, returning to zero at both endpoints.
  double get blurSigma => _blurSigma;

  /// Starts a transition to [index], beginning at the current fractional value.
  void select(int index) {
    if (!isAnimating && value == index) return;
    _fromIndex = value;
    _targetIndex = index.toDouble();
    final distance = (_targetIndex - _fromIndex).abs();
    if (distance == 0) {
      _duration = 0;
      _blurSigma = 0;
      return;
    }
    _elapsed = 0;
    _duration = distance < 1.5 ? .30 : .23 + .022 * distance;
    _peakBlur = distance < 1.5 ? 0 : 2.5 * distance;
  }

  /// Advances the transition by deterministic frame delta [dt].
  void update(double dt) {
    if (!isAnimating || dt <= 0) return;
    _elapsed += dt;
    final progress = (_elapsed / _duration).clamp(0.0, 1.0);
    final eased = progress * progress * (3 - 2 * progress);
    value = _fromIndex + (_targetIndex - _fromIndex) * eased;
    _blurSigma = _peakBlur * 4 * progress * (1 - progress);
    if (progress >= 1) {
      value = _targetIndex;
      _duration = 0;
      _blurSigma = 0;
    }
  }
}
