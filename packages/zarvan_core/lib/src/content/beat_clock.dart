/// Deterministic fixed-step musical beat/bar clock for beat-synced gameplay,
/// visual pulses, and interactive music transitions.
///
/// Advances purely from simulation `dt` (no wall-clock reads), so replays and
/// rhythm checks stay reproducible across frame rates and devices.
class BeatClock {
  BeatClock({
    required double bpm,
    this.beatsPerBar = 4,
    this.onBeat,
    this.onBar,
  }) : assert(bpm > 0, 'bpm must be > 0'),
       assert(beatsPerBar > 0, 'beatsPerBar must be > 0'),
       _bpm = bpm;

  double _bpm;

  /// Beats per musical bar (time signature numerator, e.g. `4` for 4/4).
  final int beatsPerBar;

  /// Optional callback invoked on every beat crossed during [advance].
  void Function(int beatIndex)? onBeat;

  /// Optional callback invoked on every bar downbeat crossed during [advance].
  void Function(int barIndex)? onBar;

  double _elapsedSeconds = 0.0;
  double _beatPosition = 0.0;
  int _beatIndex = 0;

  /// Current tempo in beats per minute.
  double get bpm => _bpm;

  /// Updates the tempo cleanly without resetting the current beat position.
  set bpm(double value) {
    if (value <= 0) {
      throw ArgumentError.value(value, 'bpm', 'must be > 0');
    }
    _bpm = value;
  }

  /// Seconds per single beat at the current [bpm].
  double get secondsPerBeat => 60.0 / _bpm;

  /// Total elapsed simulation time in seconds.
  double get elapsedSeconds => _elapsedSeconds;

  /// Continuous beat count since start/reset.
  double get beatPosition => _beatPosition;

  /// Zero-based integer index of the most recent completed beat.
  int get beatIndex => _beatIndex;

  /// Zero-based index of the current musical bar.
  int get barIndex => _beatIndex ~/ beatsPerBar;

  /// Zero-based beat index within the current bar (`0..beatsPerBar - 1`).
  int get beatInBar => _beatIndex % beatsPerBar;

  /// Fractional progress within the current beat (`0..1`).
  double get beatPhase => _beatPosition - _beatPosition.floor();

  /// Advances the clock by [dt] seconds and fires [onBeat]/[onBar] for every
  /// beat boundary crossed (returns the number of beats crossed).
  int advance(double dt) {
    if (dt <= 0) return 0;
    _elapsedSeconds += dt;
    _beatPosition += dt * (_bpm / 60.0);
    final newBeat = _beatPosition.floor();
    final crossed = newBeat - _beatIndex;
    if (crossed > 0) {
      for (var b = _beatIndex + 1; b <= newBeat; b++) {
        onBeat?.call(b);
        if (b % beatsPerBar == 0) {
          onBar?.call(b ~/ beatsPerBar);
        }
      }
      _beatIndex = newBeat;
    }
    return crossed;
  }

  /// Resets elapsed time and beat/bar counters back to zero.
  void reset() {
    _elapsedSeconds = 0.0;
    _beatPosition = 0.0;
    _beatIndex = 0;
  }
}
