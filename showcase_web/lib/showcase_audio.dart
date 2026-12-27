import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

web.AudioContext? _cachedCtx;

/// Synthesizes a clear 16-bit mono PCM WAV chime as a `data:audio/wav;base64`
/// URI (works synchronously inside user click gestures across Chrome, Safari,
/// Firefox, and embedded WebViews).
String _buildWavDataUri({
  required double frequencyHz,
  required double durationSeconds,
  required double volume,
}) {
  const sampleRate = 44100;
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
  buffer.setUint32(16, 16, Endian.little);
  buffer.setUint16(20, 1, Endian.little);
  buffer.setUint16(22, 1, Endian.little);
  buffer.setUint32(24, sampleRate, Endian.little);
  buffer.setUint32(28, sampleRate * 2, Endian.little);
  buffer.setUint16(32, 2, Endian.little);
  buffer.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  buffer.setUint32(40, dataBytes, Endian.little);

  // Use strong, clearly audible amplitude with gentle attack/decay envelope.
  final amp = (volume.clamp(0.15, 1.0) * 0.85 * 32767).round();
  for (var i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    final norm = i / numSamples;
    final env = norm < 0.05
        ? norm / 0.05
        : (norm > 0.85 ? (1.0 - norm) / 0.15 : 1.0);
    // Fundamental + soft octave harmonic so small laptop/phone speakers clearly cut through.
    final wave =
        0.75 * math.sin(2 * math.pi * frequencyHz * t) +
        0.25 * math.sin(2 * math.pi * frequencyHz * 2 * t);
    final sample = (wave * amp * env).round().clamp(-32768, 32767);
    buffer.setInt16(44 + i * 2, sample, Endian.little);
  }

  final encoded = base64Encode(buffer.buffer.asUint8List());
  return 'data:audio/wav;base64,$encoded';
}

/// Plays a real audible spatialized chime in the browser via `package:web`:
/// - Uses Web Audio API **only when** `AudioContext.state == 'running'` so
///   suspended contexts never swallow or expire the scheduled note.
/// - Otherwise plays a synchronous 44.1 kHz PCM WAV via `HTMLAudioElement`
///   inside the user click gesture while resuming `AudioContext` for next time.
String playShowcaseTestTone({
  required double volume,
  required double pan,
  required double pitch,
  double baseFrequencyHz = 440,
  double durationSeconds = 0.45,
}) {
  final clampedPitch = pitch.clamp(0.5, 2.0);
  final clampedVol = volume.clamp(0.05, 1.0);
  final clampedPan = pan.clamp(-1.0, 1.0);
  final freq = baseFrequencyHz * clampedPitch;

  var wavStatus = '';
  try {
    final ctx = _cachedCtx ??= web.AudioContext();
    if (ctx.state == 'suspended') {
      ctx.resume();
    }
    if (ctx.state == 'running') {
      final now = ctx.currentTime;
      final osc = ctx.createOscillator();
      osc.type = 'triangle';
      osc.frequency.value = freq;

      final gain = ctx.createGain();
      final peak = math.max(0.08, clampedVol * 0.75);
      gain.gain.setValueAtTime(0.001, now);
      gain.gain.linearRampToValueAtTime(peak, now + 0.02);
      gain.gain.setValueAtTime(peak, now + durationSeconds * 0.7);
      gain.gain.exponentialRampToValueAtTime(0.001, now + durationSeconds);

      final panner = ctx.createStereoPanner();
      panner.pan.value = clampedPan;

      osc.connect(gain);
      gain.connect(panner);
      panner.connect(ctx.destination);

      osc.start(now);
      osc.stop(now + durationSeconds + 0.05);
      return 'Played WebAudio (running): ${freq.round()}Hz vol=${clampedVol.toStringAsFixed(2)} pan=${clampedPan.toStringAsFixed(2)}';
    }
    wavStatus = 'ctx=${ctx.state}, ';
  } catch (e) {
    wavStatus = 'WebAudio err, ';
  }

  try {
    final uri = _buildWavDataUri(
      frequencyHz: freq,
      durationSeconds: durationSeconds,
      volume: clampedVol,
    );
    final el = web.HTMLAudioElement()
      ..src = uri
      ..volume = clampedVol;
    // Append momentarily so Safari / WebView reliably plays the element.
    web.document.body?.appendChild(el);
    el.play();
    Future<void>.delayed(
      Duration(milliseconds: ((durationSeconds + 0.5) * 1000).round()),
      () => el.remove(),
    );
    return '${wavStatus}Played WAV 44.1kHz: ${freq.round()}Hz vol=${clampedVol.toStringAsFixed(2)}';
  } catch (e) {
    return 'Audio playback failed: $e';
  }
}
