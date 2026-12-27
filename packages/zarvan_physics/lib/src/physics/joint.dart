import 'dart:math' as math;

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/schemas.dart' show jointSchema;


/// How a [Joint] ties two points together.
enum JointKind {
  /// A spring pulling toward [Joint.length] both ways, with damping.
  spring,

  /// A rope: only pulls when stretched past [Joint.length]; slack otherwise.
  rope,

  /// A rigid rod: holds exactly [Joint.length] apart.
  rod,

  /// Revolute/hinge constraint keeping a pivot at [Joint.length] with optional
  /// angular limits ([Joint.minAngle]..[Joint.maxAngle]) and motor speed.
  hinge,

  /// Slider/prismatic constraint restricting relative motion along
  /// (`axisX`, `axisY`) between [Joint.minTranslation] and [Joint.maxTranslation].
  prismatic,

  /// Rigid weld locking both relative offset and distance.
  weld,

  /// Wheel/suspension constraint combining axis spring + rotational motor.
  wheel,

  /// Couples linear/angular velocity between two entities by [Joint.gearRatio].
  gear,

  /// Maintains constant sum of distances to two fixed anchors.
  pulley,
}

/// Ties the entity that carries it to another entity ([other]) or to a fixed
/// world point ([anchorX], [anchorY]): pendulums, hanging lanterns, tethers,
/// hinges, sliders, welds, wheels, gears, and pulleys. Solved by [JointSystem].
///
/// Entities need a `Position`; a `Velocity` lets springs, ropes, motors, and
/// gears push them (without one, an end is only moved by positional correction).
class Joint {
  Joint({
    this.kind = JointKind.spring,
    this.other,
    this.anchorX = 0,
    this.anchorY = 0,
    this.length = 50,
    this.stiffness = 40,
    this.damping = 4,
    this.breakDistance = 0,
    this.axisX = 1,
    this.axisY = 0,
    this.minAngle,
    this.maxAngle,
    this.minTranslation,
    this.maxTranslation,
    this.motorSpeed = 0,
    this.maxMotorForce = 0,
    this.gearRatio = 1,
    this.pulleyAnchorAX = 0,
    this.pulleyAnchorAY = 0,
    this.pulleyTotalLength = 100,
  });

  JointKind kind;

  /// The entity at the other end, or null for a fixed point at
  /// ([anchorX], [anchorY]).
  EntityId? other;
  double anchorX;
  double anchorY;

  /// Rest length in world units.
  double length;

  /// Spring and rope strength: acceleration per unit of stretch (per second
  /// squared). Higher is stiffer; too high for the step size becomes unstable.
  double stiffness;

  /// How strongly motion along the joint is damped (per second).
  double damping;

  /// The joint snaps when the ends get farther apart than this (0 = never).
  double breakDistance;

  /// Unit slide/suspension axis for [JointKind.prismatic] and [JointKind.wheel].
  double axisX;
  double axisY;

  /// Optional angular limits in radians for [JointKind.hinge].
  double? minAngle;
  double? maxAngle;

  /// Optional linear limits along (`axisX`, `axisY`) for [JointKind.prismatic].
  double? minTranslation;
  double? maxTranslation;

  /// Target motor speed (rad/s for hinge/wheel, units/s for prismatic).
  double motorSpeed;

  /// Maximum motor acceleration magnitude (0 = motor disabled).
  double maxMotorForce;

  /// Coupling ratio for [JointKind.gear] and [JointKind.pulley].
  double gearRatio;

  /// First fixed pulley anchor (used with `anchorX`/`anchorY` as second).
  double pulleyAnchorAX;
  double pulleyAnchorAY;

  /// Constant combined cable length for [JointKind.pulley].
  double pulleyTotalLength;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'other': other,
    'anchorX': anchorX,
    'anchorY': anchorY,
    'length': length,
    'stiffness': stiffness,
    'damping': damping,
    'breakDistance': breakDistance,
    if (axisX != 1) 'axisX': axisX,
    if (axisY != 0) 'axisY': axisY,
    if (minAngle != null) 'minAngle': minAngle,
    if (maxAngle != null) 'maxAngle': maxAngle,
    if (minTranslation != null) 'minTranslation': minTranslation,
    if (maxTranslation != null) 'maxTranslation': maxTranslation,
    if (motorSpeed != 0) 'motorSpeed': motorSpeed,
    if (maxMotorForce != 0) 'maxMotorForce': maxMotorForce,
    if (gearRatio != 1) 'gearRatio': gearRatio,
    if (pulleyAnchorAX != 0) 'pulleyAnchorAX': pulleyAnchorAX,
    if (pulleyAnchorAY != 0) 'pulleyAnchorAY': pulleyAnchorAY,
    if (pulleyTotalLength != 100) 'pulleyTotalLength': pulleyTotalLength,
  };

  factory Joint.fromJson(Map<String, dynamic> json) => Joint(
    kind: JointKind.values.firstWhere(
      (k) => k.name == json['kind'],
      orElse: () => JointKind.spring,
    ),
    other: json['other'] as int?,
    anchorX: (json['anchorX'] as num?)?.toDouble() ?? 0,
    anchorY: (json['anchorY'] as num?)?.toDouble() ?? 0,
    length: (json['length'] as num?)?.toDouble() ?? 50,
    stiffness: (json['stiffness'] as num?)?.toDouble() ?? 40,
    damping: (json['damping'] as num?)?.toDouble() ?? 4,
    breakDistance: (json['breakDistance'] as num?)?.toDouble() ?? 0,
    axisX: (json['axisX'] as num?)?.toDouble() ?? 1,
    axisY: (json['axisY'] as num?)?.toDouble() ?? 0,
    minAngle: (json['minAngle'] as num?)?.toDouble(),
    maxAngle: (json['maxAngle'] as num?)?.toDouble(),
    minTranslation: (json['minTranslation'] as num?)?.toDouble(),
    maxTranslation: (json['maxTranslation'] as num?)?.toDouble(),
    motorSpeed: (json['motorSpeed'] as num?)?.toDouble() ?? 0,
    maxMotorForce: (json['maxMotorForce'] as num?)?.toDouble() ?? 0,
    gearRatio: (json['gearRatio'] as num?)?.toDouble() ?? 1,
    pulleyAnchorAX: (json['pulleyAnchorAX'] as num?)?.toDouble() ?? 0,
    pulleyAnchorAY: (json['pulleyAnchorAY'] as num?)?.toDouble() ?? 0,
    pulleyTotalLength: (json['pulleyTotalLength'] as num?)?.toDouble() ?? 100,
  );
}

/// Emitted when a [Joint] snaps past its `breakDistance` (the component is
/// removed).
class JointBroken {
  JointBroken({required this.entity, required this.other});

  final EntityId entity;
  final EntityId? other;
}

/// Solves every [Joint] each step. Register it **before** `MovementSystem`, so
/// the velocity changes it makes are integrated in the same step.
class JointSystem extends System {
  @override
  String get name => 'joint';

  @override
  void update(World world, double dt) {
    final joints = world.componentsOf<Joint>();
    if (joints.length == 0 || dt <= 0) return;
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    List<EntityId>? broken;
    for (var i = 0; i < joints.length; i++) {
      final aId = joints.entityAt(i);
      final j = joints.denseAt(i);
      final a = positions.get(aId);
      if (a == null) continue;
      final bId = j.other;
      final b = bId == null ? null : positions.get(bId);
      if (bId != null && b == null) continue; // the other end is gone
      final bx = b?.x ?? j.anchorX;
      final by = b?.y ?? j.anchorY;
      final dx = bx - a.x;
      final dy = by - a.y;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (j.breakDistance > 0 && dist > j.breakDistance) {
        (broken ??= <EntityId>[]).add(aId);
        continue;
      }
      if (dist < 1e-9) continue;
      final nx = dx / dist;
      final ny = dy / dist;
      final stretch = dist - j.length;
      final va = velocities.get(aId);
      final vb = bId == null ? null : velocities.get(bId);
      // An anchored joint moves only its own entity; between two entities the
      // work is shared equally.
      final share = bId == null ? 1.0 : 0.5;

      if (j.kind == JointKind.rod || j.kind == JointKind.weld) {
        a.x += nx * stretch * share;
        a.y += ny * stretch * share;
        if (b != null) {
          b.x -= nx * stretch * share;
          b.y -= ny * stretch * share;
        }
        // Remove the speed that would stretch or compress the rod/weld.
        final rel =
            ((vb?.x ?? 0) - (va?.x ?? 0)) * nx +
            ((vb?.y ?? 0) - (va?.y ?? 0)) * ny;
        if (va != null) {
          va.x += nx * rel * share;
          va.y += ny * rel * share;
        }
        if (vb != null) {
          vb.x -= nx * rel * share;
          vb.y -= ny * rel * share;
        }
        if (j.kind == JointKind.weld && va != null && vb != null) {
          final avgVx = (va.x + vb.x) * 0.5;
          final avgVy = (va.y + vb.y) * 0.5;
          va.x = avgVx;
          va.y = avgVy;
          vb.x = avgVx;
          vb.y = avgVy;
        }
        continue;
      }

      if (j.kind == JointKind.hinge) {
        // Keep pivot distance exact, clamp angle if limits are given, and
        // apply tangential motor drive.
        a.x += nx * stretch * share;
        a.y += ny * stretch * share;
        if (b != null) {
          b.x -= nx * stretch * share;
          b.y -= ny * stretch * share;
        }
        final angle = math.atan2(a.y - by, a.x - bx);
        if (j.minAngle != null && angle < j.minAngle!) {
          final clamped = j.minAngle!;
          a.x = bx + math.cos(clamped) * j.length;
          a.y = by + math.sin(clamped) * j.length;
        } else if (j.maxAngle != null && angle > j.maxAngle!) {
          final clamped = j.maxAngle!;
          a.x = bx + math.cos(clamped) * j.length;
          a.y = by + math.sin(clamped) * j.length;
        }
        if (va != null && j.maxMotorForce > 0) {
          final tx = -ny;
          final ty = nx;
          final currentTan = va.x * tx + va.y * ty;
          final desired = j.motorSpeed * j.length;
          final delta = (desired - currentTan).clamp(
            -j.maxMotorForce * dt,
            j.maxMotorForce * dt,
          );
          va.x += tx * delta;
          va.y += ty * delta;
        }
        continue;
      }

      if (j.kind == JointKind.prismatic || j.kind == JointKind.wheel) {
        final axLen = math.sqrt(j.axisX * j.axisX + j.axisY * j.axisY);
        final uax = axLen > 1e-9 ? j.axisX / axLen : 1.0;
        final uay = axLen > 1e-9 ? j.axisY / axLen : 0.0;
        final relX = a.x - bx;
        final relY = a.y - by;
        final along = relX * uax + relY * uay;
        final perpX = relX - uax * along;
        final perpY = relY - uay * along;
        if (j.kind == JointKind.prismatic) {
          a.x -= perpX * share;
          a.y -= perpY * share;
          if (b != null) {
            b.x += perpX * share;
            b.y += perpY * share;
          }
        } else if (va != null) {
          // Wheel suspension spring orthogonal to travel axis.
          va.x -= perpX * j.stiffness * dt * share;
          va.y -= perpY * j.stiffness * dt * share;
        }
        if (j.minTranslation != null && along < j.minTranslation!) {
          final fix = j.minTranslation! - along;
          a.x += uax * fix * share;
          a.y += uay * fix * share;
        } else if (j.maxTranslation != null && along > j.maxTranslation!) {
          final fix = j.maxTranslation! - along;
          a.x += uax * fix * share;
          a.y += uay * fix * share;
        }
        if (va != null && j.maxMotorForce > 0) {
          final cur = va.x * uax + va.y * uay;
          final delta = (j.motorSpeed - cur).clamp(
            -j.maxMotorForce * dt,
            j.maxMotorForce * dt,
          );
          va.x += uax * delta;
          va.y += uay * delta;
        }
        continue;
      }

      if (j.kind == JointKind.gear) {
        if (va != null && vb != null) {
          vb.x = va.x * j.gearRatio;
          vb.y = va.y * j.gearRatio;
        }
        continue;
      }

      if (j.kind == JointKind.pulley) {
        if (b == null) continue;
        final dax = a.x - j.pulleyAnchorAX;
        final day = a.y - j.pulleyAnchorAY;
        final distA = math.sqrt(dax * dax + day * day);
        final dbx = b.x - j.anchorX;
        final dby = b.y - j.anchorY;
        final distB = math.sqrt(dbx * dbx + dby * dby);
        final err = (distA + distB) - j.pulleyTotalLength;
        if (err > 0 && distA > 1e-6 && distB > 1e-6) {
          a.x -= (dax / distA) * err * 0.5;
          a.y -= (day / distA) * err * 0.5;
          b.x -= (dbx / distB) * err * 0.5;
          b.y -= (dby / distB) * err * 0.5;
        }
        continue;
      }

      if (j.kind == JointKind.rope && stretch <= 0) continue;
      final rel =
          ((vb?.x ?? 0) - (va?.x ?? 0)) * nx +
          ((vb?.y ?? 0) - (va?.y ?? 0)) * ny;
      final accel = j.stiffness * stretch + j.damping * rel;
      if (va != null) {
        va.x += nx * accel * dt * share;
        va.y += ny * accel * dt * share;
      }
      if (vb != null) {
        vb.x -= nx * accel * dt * share;
        vb.y -= ny * accel * dt * share;
      }
    }
    if (broken != null) {
      for (final id in broken) {
        final other = joints.get(id)?.other;
        joints.remove(id);
        world.events.emit(JointBroken(entity: id, other: other));
      }
    }
  }
}

/// Registers [Joint] so it serializes.
void registerJointComponents(World world) {
  if (world.components.isRegistered('joint')) return;
  world.components.register<Joint>(
    'joint',
    (j) => j.toJson(),
    Joint.fromJson,
    schema: jointSchema,
  );
}
