import 'package:zarvan_core/zarvan_core.dart';

import 'raycast.dart';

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
