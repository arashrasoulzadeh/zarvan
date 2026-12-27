import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  test('BeatClock advances deterministically and fires beat/bar callbacks', () {
    final beats = <int>[];
    final bars = <int>[];
    final clock = BeatClock(
      bpm: 120, // 0.5s per beat
      beatsPerBar: 4,
      onBeat: beats.add,
      onBar: bars.add,
    );

    expect(clock.secondsPerBeat, closeTo(0.5, 1e-9));
    expect(clock.advance(0.25), 0);
    expect(clock.beatPhase, closeTo(0.5, 1e-9));

    // Cross beats 1, 2, 3, and 4 (bar 1 downbeat).
    expect(clock.advance(2.0), 4);
    expect(beats, [1, 2, 3, 4]);
    expect(bars, [1]);
    expect(clock.barIndex, 1);
    expect(clock.beatInBar, 0);

    clock.bpm = 60;
    expect(clock.secondsPerBeat, closeTo(1.0, 1e-9));
    clock.reset();
    expect(clock.beatIndex, 0);
    expect(clock.elapsedSeconds, 0);
  });
}
