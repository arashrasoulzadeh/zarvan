import 'dart:web_audio' as web_audio;

/// Plays a short synthesized sine/triangle chime using the browser's native
/// Web Audio API so the `Audio & Reverb Zones` showcase scene produces real,
/// spatialized audio (volume, stereo pan, and Doppler pitch) without external
/// audio files.
///
/// Returns a status string for the showcase Event Log.
String playShowcaseTestTone({
  required double volume,
  required double pan,
  required double pitch,
  double baseFrequencyHz = 440,
  double durationSeconds = 0.28,
}) {
  try {
    final ctx = web_audio.AudioContext();
    final now = ctx.currentTime?.toDouble() ?? 0.0;
    final osc = ctx.createOscillator();
    osc.type = 'triangle';
    osc.frequency?.value = (baseFrequencyHz * pitch.clamp(0.5, 2.0));

    final gain = ctx.createGain();
    final peak = volume.clamp(0.0, 1.0) * 0.25;
    gain.gain?.setValueAtTime(0.0001, now);
    gain.gain?.exponentialRampToValueAtTime(peak > 0.0001 ? peak : 0.0001, now + 0.02);
    gain.gain?.exponentialRampToValueAtTime(0.0001, now + durationSeconds);

    final panner = ctx.createStereoPanner();
    panner.pan?.value = pan.clamp(-1.0, 1.0);

    osc.connectNode(gain);
    gain.connectNode(panner);
    panner.connectNode(ctx.destination!);

    osc.start2(now);
    osc.stop(now + durationSeconds + 0.02);
    return 'Played tone: ${(baseFrequencyHz * pitch.clamp(0.5, 2.0)).round()}Hz vol=${volume.toStringAsFixed(2)} pan=${pan.toStringAsFixed(2)}';
  } catch (e) {
    return 'Audio playback failed: $e';
  }
}
