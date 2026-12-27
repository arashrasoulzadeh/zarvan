import 'dart:math' as math;
import 'dart:typed_data';

import 'reverb_zone.dart';

/// Real-time sample-buffer processor attachable to an [AudioBusNode].
abstract interface class AudioEffect {
  /// Whether this effect currently processes samples.
  bool get enabled;
  set enabled(bool value);

  /// Processes mono PCM [samples] in-place at [sampleRate] Hz.
  void process(Float32List samples, {required int sampleRate});

  /// Clears any internal filter/delay state.
  void reset();
}

/// One-pole RC low-pass filter for occlusion and muffled environments.
class LowPassFilterEffect implements AudioEffect {
  LowPassFilterEffect({this.cutoffHz = 1000.0, this.enabled = true});

  double cutoffHz;

  @override
  bool enabled;

  double _prev = 0.0;

  @override
  void process(Float32List samples, {required int sampleRate}) {
    if (!enabled || cutoffHz <= 0 || sampleRate <= 0) return;
    final dt = 1.0 / sampleRate;
    final rc = 1.0 / (2.0 * math.pi * cutoffHz);
    final alpha = (dt / (rc + dt)).clamp(0.0, 1.0);
    var y = _prev;
    for (var i = 0; i < samples.length; i++) {
      y += alpha * (samples[i] - y);
      samples[i] = y;
    }
    _prev = y;
  }

  @override
  void reset() => _prev = 0.0;
}

/// 3-band tilt/shelf equalizer (low, mid, high gain multipliers).
class EqEffect implements AudioEffect {
  EqEffect({
    this.lowGain = 1.0,
    this.midGain = 1.0,
    this.highGain = 1.0,
    this.enabled = true,
  });

  double lowGain;
  double midGain;
  double highGain;

  @override
  bool enabled;

  double _low = 0.0;
  double _mid = 0.0;

  @override
  void process(Float32List samples, {required int sampleRate}) {
    if (!enabled || sampleRate <= 0) return;
    final lowAlpha = (1.0 - math.exp(-2.0 * math.pi * 250.0 / sampleRate)).clamp(0.0, 1.0);
    final midAlpha = (1.0 - math.exp(-2.0 * math.pi * 2500.0 / sampleRate)).clamp(0.0, 1.0);
    var low = _low;
    var mid = _mid;
    for (var i = 0; i < samples.length; i++) {
      final x = samples[i];
      low += lowAlpha * (x - low);
      mid += midAlpha * (x - mid);
      final bandMid = mid - low;
      final high = x - mid;
      samples[i] = low * lowGain + bandMid * midGain + high * highGain;
    }
    _low = low;
    _mid = mid;
  }

  @override
  void reset() {
    _low = 0.0;
    _mid = 0.0;
  }
}

/// Dynamic range compressor with threshold (dBFS), ratio, and attack/release.
class CompressorEffect implements AudioEffect {
  CompressorEffect({
    this.thresholdDb = -12.0,
    this.ratio = 4.0,
    this.attackMs = 10.0,
    this.releaseMs = 100.0,
    this.makeupGain = 1.0,
    this.enabled = true,
  });

  double thresholdDb;
  double ratio;
  double attackMs;
  double releaseMs;
  double makeupGain;

  @override
  bool enabled;

  double _env = 0.0;

  @override
  void process(Float32List samples, {required int sampleRate}) {
    if (!enabled || sampleRate <= 0 || ratio <= 1.0) return;
    final threshold = math.pow(10.0, thresholdDb / 20.0).toDouble();
    final attackCoeff = math.exp(-1.0 / math.max(1.0, sampleRate * attackMs * 0.001));
    final releaseCoeff = math.exp(-1.0 / math.max(1.0, sampleRate * releaseMs * 0.001));
    var env = _env;
    for (var i = 0; i < samples.length; i++) {
      final x = samples[i];
      final absX = x.abs();
      env = absX > env
          ? attackCoeff * env + (1.0 - attackCoeff) * absX
          : releaseCoeff * env + (1.0 - releaseCoeff) * absX;
      var gain = 1.0;
      if (env > threshold && env > 1e-9) {
        final compressed = threshold + (env - threshold) / ratio;
        gain = compressed / env;
      }
      samples[i] = x * gain * makeupGain;
    }
    _env = env;
  }

  @override
  void reset() => _env = 0.0;
}

/// Peak ceiling limiter in dBFS.
class LimiterEffect implements AudioEffect {
  LimiterEffect({this.ceilingDb = -0.5, this.enabled = true});

  double ceilingDb;

  @override
  bool enabled;

  @override
  void process(Float32List samples, {required int sampleRate}) {
    if (!enabled) return;
    final ceiling = math.pow(10.0, ceilingDb / 20.0).toDouble();
    for (var i = 0; i < samples.length; i++) {
      samples[i] = samples[i].clamp(-ceiling, ceiling);
    }
  }

  @override
  void reset() {}
}

/// Feedback delay line with configurable delay time, feedback, and wet mix.
class DelayEffect implements AudioEffect {
  DelayEffect({
    this.delayMs = 250.0,
    this.feedback = 0.35,
    this.wetMix = 0.3,
    this.enabled = true,
  });

  double delayMs;
  double feedback;
  double wetMix;

  @override
  bool enabled;

  Float32List _buffer = Float32List(0);
  int _writeIndex = 0;

  @override
  void process(Float32List samples, {required int sampleRate}) {
    if (!enabled || sampleRate <= 0 || delayMs <= 0) return;
    final delaySamples = math.max(1, (sampleRate * delayMs * 0.001).round());
    if (_buffer.length != delaySamples) {
      _buffer = Float32List(delaySamples);
      _writeIndex = 0;
    }
    final fb = feedback.clamp(0.0, 0.95);
    final wet = wetMix.clamp(0.0, 1.0);
    final dry = 1.0 - wet;
    for (var i = 0; i < samples.length; i++) {
      final delayed = _buffer[_writeIndex];
      final input = samples[i];
      _buffer[_writeIndex] = input + delayed * fb;
      _writeIndex = (_writeIndex + 1) % delaySamples;
      samples[i] = input * dry + delayed * wet;
    }
  }

  @override
  void reset() {
    _buffer.fillRange(0, _buffer.length, 0.0);
    _writeIndex = 0;
  }
}

/// Deterministic linear-interpolated pitch shifter (buffer-length preserving).
class PitchShiftEffect implements AudioEffect {
  PitchShiftEffect({this.pitchFactor = 1.0, this.enabled = true});

  double pitchFactor;

  @override
  bool enabled;

  @override
  void process(Float32List samples, {required int sampleRate}) {
    if (!enabled || (pitchFactor - 1.0).abs() < 1e-6 || samples.isEmpty) return;
    final copy = Float32List.fromList(samples);
    final n = copy.length;
    final rate = pitchFactor.clamp(0.25, 4.0);
    for (var i = 0; i < n; i++) {
      final pos = (i * rate) % n;
      final idx = pos.floor();
      final frac = pos - idx;
      final next = (idx + 1) % n;
      samples[i] = copy[idx] * (1.0 - frac) + copy[next] * frac;
    }
  }

  @override
  void reset() {}
}

/// Lightweight Schroeder feedback-comb reverb driven by [ReverbParameters].
class ReverbEffect implements AudioEffect {
  ReverbEffect({
    this.decayTime = 1.5,
    this.wetLevel = 0.25,
    this.damping = 0.5,
    this.roomSize = 0.5,
    this.enabled = true,
  });

  /// Constructs a reverb processor directly from [ReverbZoneManager] output.
  factory ReverbEffect.fromParameters(ReverbParameters params) => ReverbEffect(
    decayTime: params.decayTime,
    wetLevel: params.wetLevel,
    damping: params.damping,
    roomSize: params.roomSize,
  );

  double decayTime;
  double wetLevel;
  double damping;
  double roomSize;

  @override
  bool enabled;

  final List<Float32List> _combs = [];
  final List<int> _indices = [];
  final List<double> _lpState = [];
  int _lastSampleRate = 0;

  /// Updates parameters from a live [ReverbZoneManager] lookup.
  void applyParameters(ReverbParameters params) {
    decayTime = params.decayTime;
    wetLevel = params.wetLevel;
    damping = params.damping;
    roomSize = params.roomSize;
  }

  void _ensureBuffers(int sampleRate) {
    if (_combs.isNotEmpty && _lastSampleRate == sampleRate) return;
    _combs.clear();
    _indices.clear();
    _lpState.clear();
    _lastSampleRate = sampleRate;
    const baseMs = [29.7, 37.1, 41.1, 43.7];
    final scale = (0.5 + roomSize.clamp(0.0, 1.0)).clamp(0.5, 1.5);
    for (final ms in baseMs) {
      final len = math.max(1, (sampleRate * ms * 0.001 * scale).round());
      _combs.add(Float32List(len));
      _indices.add(0);
      _lpState.add(0.0);
    }
  }

  @override
  void process(Float32List samples, {required int sampleRate}) {
    if (!enabled || sampleRate <= 0 || wetLevel <= 0.0) return;
    _ensureBuffers(sampleRate);
    final wet = wetLevel.clamp(0.0, 1.0);
    final dry = 1.0 - wet;
    final damp = damping.clamp(0.0, 0.99);
    final feedback = (0.35 + 0.55 * (decayTime / (decayTime + 1.5))).clamp(0.0, 0.92);
    for (var i = 0; i < samples.length; i++) {
      final input = samples[i];
      var sum = 0.0;
      for (var c = 0; c < _combs.length; c++) {
        final buf = _combs[c];
        final idx = _indices[c];
        final out = buf[idx];
        final lp = out * (1.0 - damp) + _lpState[c] * damp;
        _lpState[c] = lp;
        buf[idx] = input + lp * feedback;
        _indices[c] = (idx + 1) % buf.length;
        sum += out;
      }
      final wetSample = sum * (1.0 / _combs.length);
      samples[i] = input * dry + wetSample * wet;
    }
  }

  @override
  void reset() {
    for (final buf in _combs) {
      buf.fillRange(0, buf.length, 0.0);
    }
    for (var i = 0; i < _indices.length; i++) {
      _indices[i] = 0;
      _lpState[i] = 0.0;
    }
  }
}

/// One node in a hierarchical [AudioBusGraph].
class AudioBusNode {
  AudioBusNode({
    required this.name,
    this.parentName,
    this.volume = 1.0,
    this.muted = false,
    this.solo = false,
    List<AudioEffect>? effects,
  }) : effects = effects ?? [];

  final String name;
  String? parentName;
  double volume;
  bool muted;
  bool solo;
  final List<AudioEffect> effects;
}

/// Configurable nested audio bus mixer graph with real in-place DSP chains.
class AudioBusGraph {
  /// Creates a graph pre-populated with `master` and default child buses
  /// (`effects`, `ui`, `voice`, `music`).
  AudioBusGraph() {
    _buses['master'] = AudioBusNode(name: 'master');
    _buses['effects'] = AudioBusNode(name: 'effects', parentName: 'master');
    _buses['ui'] = AudioBusNode(name: 'ui', parentName: 'master');
    _buses['voice'] = AudioBusNode(name: 'voice', parentName: 'master');
    _buses['music'] = AudioBusNode(name: 'music', parentName: 'master');
  }

  final Map<String, AudioBusNode> _buses = {};

  /// All registered bus names.
  Iterable<String> get busNames => _buses.keys;

  /// Returns the bus named [name], or `null` if unknown.
  AudioBusNode? operator [](String name) => _buses[name];

  /// Registers or replaces a bus node in the hierarchy.
  AudioBusNode addBus(
    String name, {
    String? parentName = 'master',
    double volume = 1.0,
    bool muted = false,
    bool solo = false,
    List<AudioEffect>? effects,
  }) {
    final node = AudioBusNode(
      name: name,
      parentName: name == 'master' ? null : parentName,
      volume: volume.clamp(0.0, 2.0),
      muted: muted,
      solo: solo,
      effects: effects,
    );
    _buses[name] = node;
    return node;
  }

  /// Removes a non-master bus. Returns `true` if removed.
  bool removeBus(String name) {
    if (name == 'master') return false;
    return _buses.remove(name) != null;
  }

  /// Sets [name]'s linear volume multiplier (`[0.0, 2.0]`).
  void setVolume(String name, double volume) {
    final node = _buses[name];
    if (node != null) node.volume = volume.clamp(0.0, 2.0);
  }

  /// Sets [name]'s mute flag.
  void setMuted(String name, bool muted) {
    final node = _buses[name];
    if (node != null) node.muted = muted;
  }

  /// Sets [name]'s solo flag.
  void setSolo(String name, bool solo) {
    final node = _buses[name];
    if (node != null) node.solo = solo;
  }

  /// Attaches a DSP [effect] to [busName].
  void addEffect(String busName, AudioEffect effect) {
    _buses[busName]?.effects.add(effect);
  }

  /// Computes the effective linear gain for [busName] walking up its parent
  /// chain, honoring mute and solo flags with cycle protection.
  double effectiveGain(String busName) {
    final hasAnySolo = _buses.values.any((b) => b.solo);
    final visited = <String>{};
    var gain = 1.0;
    var currentName = busName;
    var inSoloSubtree = false;

    while (true) {
      if (!visited.add(currentName)) break;
      final node = _buses[currentName];
      if (node == null) return 0.0;
      if (node.muted) return 0.0;
      if (node.solo) inSoloSubtree = true;
      gain *= node.volume.clamp(0.0, 2.0);
      final parent = node.parentName;
      if (parent == null) break;
      currentName = parent;
    }

    if (hasAnySolo && !inSoloSubtree) return 0.0;
    return gain;
  }

  /// Processes [samples] in-place through [busName]'s DSP chain and every
  /// ancestor bus up to `master`, applying effective gains at each stage.
  void processBus(
    String busName,
    Float32List samples, {
    required int sampleRate,
  }) {
    final visited = <String>{};
    final gain = effectiveGain(busName);
    if (gain <= 0.0) {
      samples.fillRange(0, samples.length, 0.0);
      return;
    }

    var currentName = busName;
    while (true) {
      if (!visited.add(currentName)) break;
      final node = _buses[currentName];
      if (node == null) break;
      for (final effect in node.effects) {
        if (effect.enabled) {
          effect.process(samples, sampleRate: sampleRate);
        }
      }
      final parent = node.parentName;
      if (parent == null) break;
      currentName = parent;
    }

    if ((gain - 1.0).abs() > 1e-6) {
      for (var i = 0; i < samples.length; i++) {
        samples[i] *= gain;
      }
    }
  }
}

/// Optional live DSP backend hook for forwarding per-sound filter, reverb,
/// and zone parameters to a native or WebAudio DSP engine.
abstract interface class AudioDspBackend {
  /// Invoked when a sound is played with spatial DSP metadata.
  void applySoundDsp({
    required String assetPath,
    required String busName,
    required double lowPassFrequency,
    required double reverbSend,
    required ReverbParameters? reverbZone,
  });
}
