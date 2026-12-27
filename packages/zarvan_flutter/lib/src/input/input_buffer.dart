/// Deterministic, tick-driven action input buffer.
///
/// Records player action presses with a finite lifetime so actions pressed
/// slightly before they become legal (e.g., jumping before touching ground,
/// attacking during hitstop/recovery) can be consumed on the first valid tick.
class InputBuffer {
  final double defaultWindowSeconds;
  final Map<String, double> _remaining = <String, double>{};

  InputBuffer({this.defaultWindowSeconds = 0.12});

  /// Records [action] as buffered for [windowSeconds] (defaults to
  /// [defaultWindowSeconds]). Refreshes to the larger of the existing or new
  /// remaining time.
  void buffer(String action, {double? windowSeconds}) {
    final duration = windowSeconds ?? defaultWindowSeconds;
    if (duration <= 0) return;
    final current = _remaining[action] ?? 0.0;
    if (duration > current) {
      _remaining[action] = duration;
    }
  }

  /// Whether [action] is currently buffered without consuming it.
  bool isBuffered(String action) => (_remaining[action] ?? 0.0) > 0;

  /// Consumes [action] if buffered and returns `true`; otherwise returns
  /// `false`.
  bool consume(String action) {
    final remaining = _remaining[action];
    if (remaining == null || remaining <= 0) return false;
    _remaining.remove(action);
    return true;
  }

  /// Remaining buffered duration in seconds for [action] (`0.0` if absent).
  double remainingSeconds(String action) => _remaining[action] ?? 0.0;

  /// Advances all buffered timers by [dt] seconds and removes expired entries.
  void update(double dt) {
    if (dt <= 0 || _remaining.isEmpty) return;
    final expired = <String>[];
    _remaining.forEach((action, time) {
      final next = time - dt;
      if (next <= 0) {
        expired.add(action);
      } else {
        _remaining[action] = next;
      }
    });
    for (final action in expired) {
      _remaining.remove(action);
    }
  }

  /// Clears all buffered actions (or only [action] when provided).
  void clear([String? action]) {
    if (action == null) {
      _remaining.clear();
    } else {
      _remaining.remove(action);
    }
  }
}
