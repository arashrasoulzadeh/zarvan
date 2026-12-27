import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  group('AudioBusGraph', () {
    test('propagates nested gains, mute, and solo', () {
      final graph = AudioBusGraph();
      graph.addBus('sfx_world', parentName: 'effects', volume: 0.5);
      graph.setVolume('effects', 0.8);
      graph.setVolume('master', 0.5);

      expect(graph.effectiveGain('sfx_world'), closeTo(0.2, 1e-6));

      graph.setMuted('effects', true);
      expect(graph.effectiveGain('sfx_world'), 0.0);
      graph.setMuted('effects', false);

      graph.setSolo('voice', true);
      expect(graph.effectiveGain('sfx_world'), 0.0);
      expect(graph.effectiveGain('voice'), closeTo(0.5, 1e-6));
    });

    test('protects against parent cycles and master removal', () {
      final graph = AudioBusGraph();
      expect(graph.removeBus('master'), isFalse);
      graph.addBus('a', parentName: 'b');
      graph.addBus('b', parentName: 'a');
      expect(graph.effectiveGain('a'), closeTo(1.0, 1e-6));
    });
  });

  group('DSP Effects', () {
    test('LowPassFilterEffect attenuates high frequencies', () {
      const sr = 16000;
      final samples = Float32List.fromList(
        List.generate(256, (i) => math.sin(2 * math.pi * 6000 * i / sr)),
      );
      final beforeRms = _rms(samples);
      LowPassFilterEffect(cutoffHz: 400).process(samples, sampleRate: sr);
      expect(_rms(samples), lessThan(beforeRms * 0.35));
    });

    test('EqEffect, CompressorEffect, LimiterEffect process in place', () {
      const sr = 8000;
      final samples = Float32List.fromList(List.filled(64, 1.5));
      LimiterEffect(ceilingDb: -6.0).process(samples, sampleRate: sr);
      expect(samples.every((s) => s.abs() <= 0.502), isTrue);

      final loud = Float32List.fromList(List.filled(128, 0.9));
      CompressorEffect(thresholdDb: -12, ratio: 4).process(loud, sampleRate: sr);
      expect(loud.last, lessThan(0.9));

      final eqSamples = Float32List.fromList(List.filled(64, 0.5));
      EqEffect(lowGain: 2.0, midGain: 1.0, highGain: 0.5)
          .process(eqSamples, sampleRate: sr);
      expect(eqSamples.last, greaterThan(0.5));
    });

    test('DelayEffect, PitchShiftEffect, and ReverbEffect produce wet tails', () {
      const sr = 1000;
      final impulse = Float32List(100);
      impulse[0] = 1.0;
      DelayEffect(delayMs: 20, feedback: 0.5, wetMix: 0.5)
          .process(impulse, sampleRate: sr);
      expect(impulse[20].abs(), greaterThan(0.2));

      final wave = Float32List.fromList(
        List.generate(64, (i) => math.sin(2 * math.pi * i / 16)),
      );
      final orig = Float32List.fromList(wave);
      PitchShiftEffect(pitchFactor: 2.0).process(wave, sampleRate: sr);
      expect(wave[4], isNot(closeTo(orig[4], 1e-3)));

      final reverbImpulse = Float32List(128);
      reverbImpulse[0] = 1.0;
      final params = ReverbParameters(
        decayTime: 2.0,
        preDelay: 0,
        wetLevel: 0.8,
        damping: 0.3,
        roomSize: 0.5,
      );
      ReverbEffect.fromParameters(params).process(reverbImpulse, sampleRate: sr);
      final tailEnergy = reverbImpulse.sublist(20).fold<double>(0, (a, b) => a + b.abs());
      expect(tailEnergy, greaterThan(0.05));
    });
  });

  group('SpatialAudioConfig.customAttenuation', () {
    test('uses custom callback for AttenuationModel.custom', () {
      final params = calculateSpatialAudioParams(
        sourceX: 400,
        sourceY: 0,
        listenerX: 0,
        listenerY: 0,
        config: SpatialAudioConfig(
          maxDistance: 800,
          attenuation: AttenuationModel.custom,
          customAttenuation: (distance, maxDistance) =>
              1.0 - (distance / maxDistance) * 0.5,
        ),
      );
      expect(params.volume, closeTo(0.75, 1e-6));
    });
  });
}

double _rms(Float32List samples) {
  var sum = 0.0;
  for (final s in samples) {
    sum += s * s;
  }
  return math.sqrt(sum / samples.length);
}
