import 'package:zarvan_core/zarvan_core.dart' show BeatClock;

/// One synchronized music layer/stem managed by [StemMixer].
class MusicStem {
  MusicStem({
    required this.name,
    this.volume = 0.0,
    this.targetVolume = 0.0,
    this.fadeRatePerSec = 2.0,
  });

  final String name;
  double volume;
  double targetVolume;
  double fadeRatePerSec;
}

/// Deterministic stem/layer music mixer with beat-quantized transitions driven
/// by [BeatClock].
class StemMixer {
  StemMixer({required this.clock, List<MusicStem>? stems}) {
    if (stems != null) {
      for (final s in stems) {
        _stems[s.name] = s;
      }
    }
  }

  final BeatClock clock;
  final Map<String, MusicStem> _stems = {};
  final List<({int targetBeat, String stemName, double volume})> _pending = [];

  Iterable<MusicStem> get stems => _stems.values;

  MusicStem? operator [](String name) => _stems[name];

  void addStem(MusicStem stem) => _stems[stem.name] = stem;

  /// Immediately sets a stem's target volume for smooth crossfading.
  void setTargetVolume(String stemName, double volume) {
    final stem = _stems[stemName];
    if (stem != null) stem.targetVolume = volume.clamp(0.0, 1.0);
  }

  /// Schedules a stem volume change quantized to the next multiple of
  /// [everyBeats] (e.g. `4` for the next bar in 4/4 time).
  void scheduleTransition(
    String stemName,
    double volume, {
    int everyBeats = 4,
  }) {
    final step = everyBeats <= 0 ? 1 : everyBeats;
    final currentBeat = clock.beatIndex;
    final nextBeat = ((currentBeat ~/ step) + 1) * step;
    _pending.add((
      targetBeat: nextBeat,
      stemName: stemName,
      volume: volume.clamp(0.0, 1.0),
    ));
  }

  /// Advances the mixer by [dt] seconds, applying quantized transitions whose
  /// beat has arrived and ramping each stem toward its [MusicStem.targetVolume].
  void update(double dt) {
    if (dt <= 0) return;
    final beat = clock.beatIndex;
    if (_pending.isNotEmpty) {
      _pending.removeWhere((p) {
        if (beat >= p.targetBeat) {
          setTargetVolume(p.stemName, p.volume);
          return true;
        }
        return false;
      });
    }
    for (final stem in _stems.values) {
      final delta = stem.targetVolume - stem.volume;
      if (delta.abs() < 1e-6) {
        stem.volume = stem.targetVolume;
        continue;
      }
      final step = stem.fadeRatePerSec * dt;
      stem.volume = delta.abs() <= step
          ? stem.targetVolume
          : stem.volume + (delta > 0 ? step : -step);
    }
  }
}
