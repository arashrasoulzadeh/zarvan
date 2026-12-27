import 'dart:convert';
import 'dart:html' as html;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:web_audio' as web_audio;

web_audio.AudioContext? _cachedCtx;

/// Synthesizes a short 16-bit mono PCM WAV chime as a `data:audio/wav;base64`
/// URI (guaranteed to work across browsers without external asset files).
String _buildWavDataUri({
  required double frequencyHz,
  required double durationSeconds,
  required double volume,
}) {
  const sampleRate = 22050;
  final numSamples = (sampleRate * durationSeconds).round();
  final dataBytes = numSamples * 2;
  final buffer = ByteData(44 + dataBytes);

  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      buffer.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  // RIFF / WAVE header
  writeAscii(0, 'RIFF');
  buffer.setUint32(4, 36 + dataBytes, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  buffer.setUint32(16, 16, Endian.little); // PCM chunk size
  buffer.setUint16(20, 1, Endian.little); // PCM format
  buffer.setUint16(22, 1, Endian.little); // mono
  buffer.setUint32(24, sampleRate, Endian.little);
  buffer.setUint32(28, sampleRate * 2, Endian.little); // byte rate
  buffer.setUint16(32, 2, Endian.little); // block align
  buffer.setUint16(34, 16, Endian.little); // bits per sample
  writeAscii(36, 'data');
  buffer.setUint32(40, dataBytes, Endian.little);

  final amp = (volume.clamp(0.0, 1.0) * 0.45 * 32767).round();
  for (var i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    final env = math.sin(math.pi * (i / numSamples)); // smooth fade in/out
    final sample = (math.sin(2 * math.pi * frequencyHz * t) * amp * env)
        .round()
        .clamp(-32768, 32767);
    buffer.setInt16(44 + i * 2, sample, Endian.little);
  }

  final encoded = base64Encode(buffer.buffer.asUint8List());
  return 'data:audio/wav;base64,$encoded';
}

/// Plays a real audible spatialized chime in the browser:
/// 1. Tries a cached Web Audio API `AudioContext` with `resume()` for true
///    stereo panning (`StereoPannerNode`) + gain + Doppler pitch.
/// 2. Falls back to an HTML `<audio>` element with an in-memory PCM WAV data
///    URI if Web Audio is unavailable or blocked.
String playShowcaseTestTone({
  required double volume,
  required double pan,
  required double pitch,
  double baseFrequencyHz = 440,
  double durationSeconds = 0.32,
}) {
  final clampedPitch = pitch.clamp(0.5, 2.0);
  final clampedVol = volume.clamp(0.0, 1.0);
  final clampedPan = pan.clamp(-1.0, 1.0);
  final freq = baseFrequencyHz * clampedPitch;

  try {
    final ctx = _cachedCtx ??= web_audio.AudioContext();
    if (ctx.state == 'suspended') {
      ctx.resume();
    }
    final now = ctx.currentTime?.toDouble() ?? 0.0;
    final osc = ctx.createOscillator();
    osc.type = 'sine';
    osc.frequency?.value = freq;

    final gain = ctx.createGain();
    final peak = math.max(0.001, clampedVol * 0.35);
    gain.gain?.setValueAtTime(0.001, now);
    gain.gain?.linearRampToValueAtTime(peak, now + 0.02);
    gain.gain?.exponentialRampToValueAtTime(0.001, now + durationSeconds);

    final panner = ctx.createStereoPanner();
    panner.pan?.value = clampedPan;

    osc.connectNode(gain);
    gain.connectNode(panner);
    panner.connectNode(ctx.destination!);

    osc.start2(now);
    osc.stop(now + durationSeconds + 0.02);
    return 'Played WebAudio (${ctx.state}): ${freq.round()}Hz vol=${clampedVol.toStringAsFixed(2)} pan=${clampedPan.toStringAsFixed(2)}';
  } catch (_) {
    try {
      final uri = _buildWavDataUri(
        frequencyHz: freq,
        durationSeconds: durationSeconds,
        volume: clampedVol,
      );
      final el = html.AudioElement(uri);
      el.volume = clampedVol;
      el.play();
      return 'Played WAV fallback: ${freq.round()}Hz vol=${clampedVol.toStringAsFixed(2)}';
    } catch (e) {
      return 'Audio playback failed: $e';
    }
  }
}
