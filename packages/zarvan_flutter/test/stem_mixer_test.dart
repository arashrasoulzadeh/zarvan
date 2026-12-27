import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  test('StemMixer applies quantized BeatClock transitions and ramps smoothly', () {
    final clock = BeatClock(bpm: 120); // 0.5s per beat
    final mixer = StemMixer(
      clock: clock,
      stems: [
        MusicStem(name: 'drums', volume: 0.0, targetVolume: 0.0, fadeRatePerSec: 4.0),
      ],
    );
    mixer.scheduleTransition('drums', 1.0, everyBeats: 4);

    // Advance 3 beats (1.5s) — transition at beat 4 must NOT fire yet.
    clock.advance(1.5);
    mixer.update(0.25);
    expect(mixer['drums']!.targetVolume, 0.0);

    // Cross beat 4 (0.5s more) — transition activates and ramps.
    clock.advance(0.5);
    mixer.update(0.125);
    expect(mixer['drums']!.targetVolume, 1.0);
    expect(mixer['drums']!.volume, closeTo(0.5, 1e-6));

    mixer.update(0.25);
    expect(mixer['drums']!.volume, 1.0);
  });
}
