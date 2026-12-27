import 'dart:math' as math;

import 'package:zarvan_core/zarvan_core.dart';

import 'raycast.dart';

/// Describes a 2D directional field-of-view cone for AI perception.
class VisionCone {
  VisionCone({
    this.range = 200,
    this.fovRadians = math.pi / 2,
    this.facingRadians = 0,
    this.blockOneWay = false,
  });

  /// Maximum sight distance in world units.
  double range;

  /// Full angular width of the cone in radians (e.g. `pi / 2` = 90°).
  double fovRadians;

  /// Forward direction angle in radians (`0` = +X, increasing clockwise).
  double facingRadians;

  /// Whether one-way platforms block line-of-sight inside this cone.
  bool blockOneWay;

  Map<String, dynamic> toJson() => {
    'range': range,
    'fovRadians': fovRadians,
    'facingRadians': facingRadians,
    'blockOneWay': blockOneWay,
  };

  factory VisionCone.fromJson(Map<String, dynamic> json) => VisionCone(
    range: (json['range'] as num?)?.toDouble() ?? 200,
    fovRadians: (json['fovRadians'] as num?)?.toDouble() ?? math.pi / 2,
    facingRadians: (json['facingRadians'] as num?)?.toDouble() ?? 0,
    blockOneWay: json['blockOneWay'] as bool? ?? false,
  );
}

/// Returns `true` when (`targetX`, `targetY`) falls inside [cone] originating
/// at (`originX`, `originY`) and (when [checkOcclusion] is `true`) is not
/// occluded by solid `TileMap` tiles via [tileLineOfSight].
bool isInVisionCone(
  World world, {
  required VisionCone cone,
  required double originX,
  required double originY,
  required double targetX,
  required double targetY,
  bool checkOcclusion = true,
}) {
  final dx = targetX - originX;
  final dy = targetY - originY;
  final distSq = dx * dx + dy * dy;
  if (cone.range <= 0 || distSq > cone.range * cone.range) return false;
  if (distSq > 1e-12 && cone.fovRadians < math.pi * 2) {
    final dist = math.sqrt(distSq);
    final dirX = math.cos(cone.facingRadians);
    final dirY = math.sin(cone.facingRadians);
    final dot = (dx * dirX + dy * dirY) / dist;
    if (dot < math.cos(cone.fovRadians * 0.5)) return false;
  }
  if (!checkOcclusion) return true;
  return tileLineOfSight(
    world,
    originX,
    originY,
    targetX,
    targetY,
    blockOneWay: cone.blockOneWay,
  );
}

/// Checks whether solid tiles in any world `TileMap` block the given line.
///
/// Pass this function to `WorldView`, `AISystem`, `SystemPresets.core`, or
/// `GameBuilder.create` when AI decisions should respect tile occlusion.
bool tileLineOfSight(
  World world,
  double fromX,
  double fromY,
  double toX,
  double toY, {
  required bool blockOneWay,
}) {
  final maps = world.componentsOf<TileMap>();
  final positions = world.componentsOf<Position>();
  for (var i = 0; i < maps.length; i++) {
    final entity = maps.entityAt(i);
    final map = maps.denseAt(i);
    final origin = positions.get(entity) ?? Position(0, 0);
    if (raycastTileMap(
          map,
          origin,
          fromX,
          fromY,
          toX,
          toY,
          blockOneWay: blockOneWay,
        ) !=
        null) {
      return false;
    }
  }
  return true;
}
