import 'package:zarvan_core/zarvan_core.dart' show EntityId;

import 'particle_emitter.dart';

/// One spawned particle: a fixed lifetime plus a scale/alpha ramp over
/// that lifetime, computed generically here so `zarvan_flutter`'s
/// renderer doesn't need particle-specific logic beyond reading
/// `scale`/`alpha`. `colorArgb` is a plain int (not a Flutter `Color`)
/// so this stays usable from pure-Dart code — `zarvan_core` has no
/// Flutter dependency. Spawned and aged by `ParticleSystem`; a game
/// doesn't normally construct these directly (see `ParticleEmitter`).
///
/// Can optionally follow its parent emitter (see [ParticleEmitter.followEmitter])
/// and be affected by force fields (see [ParticleForces]).
class Particle {
  double age;
  final double lifetime;
  final double startScale;
  final double endScale;
  final double startAlpha;
  final double endAlpha;
  final int colorArgb;

  /// Draw order relative to every other renderable (`Sprite`,
  /// `ParallaxLayer`, `TileMap`, another `Particle`) — see
  /// `zarvan_flutter`'s `Sprite.zIndex` for the full rule. Copied from
  /// the spawning `ParticleEmitter.zIndex` by `ParticleSystem`.
  final int zIndex;

  /// Accumulated force to apply this frame (from attractors/repellers/wind).
  /// Applied by [ParticleSystem] before velocity integration.
  double forceX = 0;
  double forceY = 0;

  /// If true, this particle will follow its emitter entity's position.
  /// Set by [ParticleEmitter.followEmitter] when the particle is spawned.
  bool followEmitter = false;

  /// The entity ID of the emitter this particle follows (if [followEmitter]).
  EntityId? emitterEntityId;

  /// Optional lifetime ARGB color ramp interpolated by [progress].
  final List<int>? colorRamp;

  /// Optional sprite/atlas asset id and region for textured particles.
  final String? textureAssetId;
  final String? textureRegion;

  /// Optional breadcrumb trail recording recent world positions.
  final bool trailEnabled;
  final int trailLength;
  final List<(double x, double y)>? trailPoints;

  /// Next ring-buffer write index when [trailPoints] reaches [trailLength].
  int trailWriteIndex = 0;

  /// Optional sub-emitter burst triggered at this particle's position on death.
  final ParticleEmitter? subEmitterOnDeath;

  Particle({
    this.age = 0,
    required this.lifetime,
    this.startScale = 1,
    this.endScale = 1,
    this.startAlpha = 1,
    this.endAlpha = 0,
    this.colorArgb = 0xFFFFFFFF,
    this.zIndex = 0,
    this.colorRamp,
    this.textureAssetId,
    this.textureRegion,
    this.trailEnabled = false,
    this.trailLength = 0,
    this.trailPoints,
    this.subEmitterOnDeath,
  });

  double get progress => lifetime <= 0 ? 1 : (age / lifetime).clamp(0.0, 1.0);
  double get scale => startScale + (endScale - startScale) * progress;
  double get alpha => startAlpha + (endAlpha - startAlpha) * progress;
  bool get isExpired => age >= lifetime;

  /// Resolved ARGB color at the current [progress], interpolating [colorRamp]
  /// when provided or returning [colorArgb].
  int get resolvedColorArgb {
    final ramp = colorRamp;
    if (ramp == null || ramp.isEmpty) return colorArgb;
    if (ramp.length == 1) return ramp[0];
    final scaled = progress * (ramp.length - 1);
    final i0 = scaled.floor().clamp(0, ramp.length - 1);
    final i1 = (i0 + 1).clamp(0, ramp.length - 1);
    final t = scaled - i0;
    final c0 = ramp[i0];
    final c1 = ramp[i1];
    int lerpCh(int shift) {
      final a = (c0 >> shift) & 0xFF;
      final b = (c1 >> shift) & 0xFF;
      return (a + ((b - a) * t)).round().clamp(0, 255);
    }

    return (lerpCh(24) << 24) |
        (lerpCh(16) << 16) |
        (lerpCh(8) << 8) |
        lerpCh(0);
  }

  void applyForce(double dt) {
    // Apply accumulated force to velocity (handled by ParticleSystem)
  }

  void clearForce() {
    forceX = 0;
    forceY = 0;
  }

  Map<String, dynamic> toJson() => {
    'age': age,
    'lifetime': lifetime,
    'startScale': startScale,
    'endScale': endScale,
    'startAlpha': startAlpha,
    'endAlpha': endAlpha,
    'colorArgb': colorArgb,
    'zIndex': zIndex,
    'followEmitter': followEmitter,
    'emitterEntityId': emitterEntityId,
  };

  factory Particle.fromJson(Map<String, dynamic> json) =>
      Particle(
          age: (json['age'] as num?)?.toDouble() ?? 0,
          lifetime: (json['lifetime'] as num).toDouble(),
          startScale: (json['startScale'] as num?)?.toDouble() ?? 1,
          endScale: (json['endScale'] as num?)?.toDouble() ?? 1,
          startAlpha: (json['startAlpha'] as num?)?.toDouble() ?? 1,
          endAlpha: (json['endAlpha'] as num?)?.toDouble() ?? 0,
          colorArgb: (json['colorArgb'] as num?)?.toInt() ?? 0xFFFFFFFF,
          zIndex: (json['zIndex'] as num?)?.toInt() ?? 0,
        )
        ..followEmitter = json['followEmitter'] as bool? ?? false
        ..emitterEntityId = json['emitterEntityId'] != null
            ? (json['emitterEntityId'] as int)
            : null;
}
