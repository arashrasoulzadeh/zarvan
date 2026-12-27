import 'dart:math' as math;

import 'package:zarvan_core/zarvan_core.dart';

import 'verlet_rope.dart';

/// Binds a [VerletRope] to fixed or entity-driven anchor/head positions for
/// stepping inside [VerletRopeSystem].
class VerletRopeBinding {
  VerletRopeBinding({
    required this.rope,
    this.anchorX = 0,
    this.anchorY = 0,
    this.headX = 0,
    this.headY = 0,
  });

  final VerletRope rope;
  double anchorX;
  double anchorY;
  double headX;
  double headY;
}

/// ECS system wrapper that steps registered [VerletRopeBinding] instances
/// inside the deterministic fixed-timestep simulation loop.
class VerletRopeSystem extends System {
  VerletRopeSystem({List<VerletRopeBinding>? ropes, this.floorY})
    : ropes = ropes ?? [];

  /// Rope bindings stepped each tick.
  final List<VerletRopeBinding> ropes;

  /// Optional global floor coordinate resolved via [VerletRope.resolveFloor].
  double? floorY;

  @override
  String get name => 'verlet_rope';

  @override
  void update(World world, double dt) {
    if (dt <= 0 || ropes.isEmpty) return;
    final t = world.tick * dt;
    for (var i = 0; i < ropes.length; i++) {
      final b = ropes[i];
      b.rope.step(
        dt,
        anchorX: b.anchorX,
        anchorY: b.anchorY,
        headX: b.headX,
        headY: b.headY,
        time: t,
      );
      final floor = floorY;
      if (floor != null) {
        b.rope.resolveFloor(floor);
      }
    }
  }
}

/// Optional radial or directional force field component applied to entities
/// with `Position` and `Velocity` by [ForceFieldSystem].
class ForceFieldComponent {
  ForceFieldComponent({
    this.radius = 200,
    this.strength = 120,
    this.dirX = 0,
    this.dirY = 0,
    this.isRadial = true,
  });

  /// Effective radius around the field's `Position` (0 = global).
  double radius;

  /// Acceleration strength (positive attracts/pushes along direction;
  /// negative repels).
  double strength;

  /// Direction X when [isRadial] is false.
  double dirX;

  /// Direction Y when [isRadial] is false.
  double dirY;

  /// When true, applies force toward/away from the field center.
  bool isRadial;

  Map<String, dynamic> toJson() => {
    'radius': radius,
    'strength': strength,
    'dirX': dirX,
    'dirY': dirY,
    'isRadial': isRadial,
  };

  factory ForceFieldComponent.fromJson(Map<String, dynamic> json) =>
      ForceFieldComponent(
        radius: (json['radius'] as num?)?.toDouble() ?? 200,
        strength: (json['strength'] as num?)?.toDouble() ?? 120,
        dirX: (json['dirX'] as num?)?.toDouble() ?? 0,
        dirY: (json['dirY'] as num?)?.toDouble() ?? 0,
        isRadial: json['isRadial'] as bool? ?? true,
      );
}

/// Applies every [ForceFieldComponent] to nearby `Position`/`Velocity`
/// entities. Register before `MovementSystem`.
class ForceFieldSystem extends System {
  @override
  String get name => 'force_field';

  @override
  void update(World world, double dt) {
    final fields = world.componentsOf<ForceFieldComponent>();
    if (fields.length == 0 || dt <= 0) return;
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();

    for (var f = 0; f < fields.length; f++) {
      final fieldEntity = fields.entityAt(f);
      final field = fields.denseAt(f);
      final fPos = positions.get(fieldEntity);
      if (fPos == null) continue;
      final hasRadius = field.radius > 0;
      final rSq = field.radius * field.radius;

      for (var i = 0; i < velocities.length; i++) {
        final target = velocities.entityAt(i);
        if (target == fieldEntity) continue;
        final pos = positions.get(target);
        if (pos == null) continue;
        final vel = velocities.denseAt(i);

        final dx = fPos.x - pos.x;
        final dy = fPos.y - pos.y;
        final dSq = dx * dx + dy * dy;
        if (hasRadius && dSq > rSq) continue;

        final falloff = hasRadius && dSq > 0
            ? (1.0 - math.sqrt(dSq) / field.radius).clamp(0.0, 1.0)
            : 1.0;

        if (field.isRadial) {
          if (dSq < 1e-6) continue;
          final dist = math.sqrt(dSq);
          final accel = field.strength * falloff * dt;
          vel.x += (dx / dist) * accel;
          vel.y += (dy / dist) * accel;
        } else {
          final len = math.sqrt(field.dirX * field.dirX + field.dirY * field.dirY);
          if (len < 1e-9) continue;
          final accel = field.strength * falloff * dt;
          vel.x += (field.dirX / len) * accel;
          vel.y += (field.dirY / len) * accel;
        }
      }
    }
  }
}

/// Registers [ForceFieldComponent] for serialization/snapshots.
void registerForceFieldComponent(World world) {
  if (world.components.isRegistered('force_field')) return;
  world.components.register<ForceFieldComponent>(
    'force_field',
    (f) => f.toJson(),
    ForceFieldComponent.fromJson,
  );
}
