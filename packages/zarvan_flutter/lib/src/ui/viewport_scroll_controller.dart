import 'dart:math' as math;

/// Smooth, bounded scrolling state for a scene-owned viewport.
///
/// Input adapters can pass cumulative drag displacement from pointer-down;
/// the controller keeps the rendered offset separate from an animated target.
class ViewportScrollController {
  /// Creates a controller with the given maximum scroll range.
  ViewportScrollController({double maxOffset = 0, double offset = 0})
    : _maxOffset = math.max(0, maxOffset),
      _offset = offset,
      _targetOffset = offset {
    _clamp();
  }

  double _maxOffset;
  double _offset;
  double _targetOffset;
  double? _dragOrigin;

  /// Current rendered offset.
  double get offset => _offset;

  /// Requested offset followed by [update].
  double get targetOffset => _targetOffset;

  /// Largest valid offset.
  double get maxOffset => _maxOffset;

  /// Whether a pointer drag is active.
  bool get dragging => _dragOrigin != null;

  /// Updates the scroll range and clamps both offsets to it.
  void setMaxOffset(double value) {
    _maxOffset = math.max(0, value);
    _clamp();
  }

  /// Jumps immediately to [value] and cancels any in-flight drag.
  void jumpTo(double value) {
    _targetOffset = value;
    _clamp();
    _offset = _targetOffset;
    _dragOrigin = null;
  }

  /// Sets a new target, optionally following it smoothly.
  void scrollTo(double value, {bool smooth = false}) {
    _targetOffset = value;
    _clamp();
    if (!smooth) _offset = _targetOffset;
  }

  /// Moves the target by [delta].
  void scrollBy(double delta, {bool smooth = false}) =>
      scrollTo(_targetOffset + delta, smooth: smooth);

  /// Captures the current target as the origin of a pointer drag.
  void beginDrag() => _dragOrigin = _targetOffset;

  /// Applies cumulative vertical displacement from [beginDrag].
  void dragTo(double totalDy) {
    _dragOrigin ??= _targetOffset;
    _targetOffset = _dragOrigin! - totalDy;
    _clamp();
    _offset = _targetOffset;
  }

  /// Ends the pointer drag.
  void endDrag() => _dragOrigin = null;

  /// Advances smoothing by simulation time; no wall-clock reads are used.
  void update(double dt, {double timeConstant = .095, double threshold = .25}) {
    if (dt <= 0 || timeConstant <= 0) return;
    final distance = _targetOffset - _offset;
    if (distance.abs() < threshold) {
      _offset = _targetOffset;
      return;
    }
    _offset += distance * (1 - math.exp(-dt / timeConstant));
  }

  void _clamp() {
    _targetOffset = _targetOffset.clamp(0, _maxOffset).toDouble();
    _offset = _offset.clamp(0, _maxOffset).toDouble();
  }
}
