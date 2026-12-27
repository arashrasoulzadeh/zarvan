import '../world/position.dart';
import 'entity.dart';
import 'world.dart';
import 'world_delta_exporter.dart';

Object? _copyJson(Object? value) {
  if (value is Map) {
    return <String, dynamic>{
      for (final entry in value.entries)
        entry.key as String: _copyJson(entry.value),
    };
  }
  if (value is List) return [for (final item in value) _copyJson(item)];
  if (value == null || value is num || value is String || value is bool)
    return value;
  throw FormatException(
    'Component serializer returned a non-JSON value: ${value.runtimeType}',
  );
}

/// Inclusive world-space rectangle for a read-only observation of positions.
class ObservationRegion {
  ObservationRegion(this.x, this.y, this.width, this.height) {
    if (![
          x,
          y,
          width,
          height,
          x + width,
          y + height,
        ].every((v) => v.isFinite) ||
        width < 0 ||
        height < 0) {
      throw ArgumentError(
        'Region coordinates must be finite and sizes nonnegative.',
      );
    }
  }

  final double x;
  final double y;
  final double width;
  final double height;

  bool contains(Position p) =>
      p.x >= x && p.y >= y && p.x <= x + width && p.y <= y + height;
}

/// Read-only entity projections for agents. These are independent snapshots,
/// not patches or synchronization baselines. World variables are omitted.
class WorldObservation {
  const WorldObservation._();

  /// Selects live entities by ID and/or position and serializes only the
  /// requested registered component names. Null selectors include all.
  static Map<String, dynamic> snapshot(
    World world, {
    Iterable<EntityId>? entities,
    Set<String>? components,
    ObservationRegion? region,
  }) {
    final registrations = world.components.activeRegistrations();
    if (components != null) {
      final known = {for (final r in world.components.all) r.name};
      final unknown = components.difference(known);
      if (unknown.isNotEmpty)
        throw ArgumentError('Unknown components: ${unknown.join(', ')}');
    }
    final selected = components == null
        ? registrations
        : registrations.where((r) => components.contains(r.name)).toList();
    final ids = entities?.toSet();
    // Dense selections are cheaper to filter in insertion order than to sort.
    final candidates = ids != null && ids.length * 4 < world.entities.count
        ? world.entities.selectAlive(ids)
        : world.entities.all;
    final positions =
        region == null || world.components.getRegistration(Position) == null
        ? null
        : world.componentsOf<Position>();
    final result = <Map<String, dynamic>>[];
    for (final id in candidates) {
      if (ids != null && !ids.contains(id)) continue;
      if (region != null) {
        final p = positions?.get(id);
        if (p == null || !region.contains(p)) continue;
      }
      result.add({
        'id': id,
        'components': _copyJson(
          world.components.serializeEntityWith(id, selected),
        ),
      });
    }
    return {
      'tick': world.tick,
      'width': world.width,
      'height': world.height,
      'partial': true,
      'entities': result,
    };
  }
}

/// Opt-in entity synchronization. A full result replaces the receiver's entity
/// baseline. Trusted dirty IDs must include every changed entity.
class AdaptiveWorldExporter {
  AdaptiveWorldExporter({this.fullThreshold = 0.75, this.fullInterval = 60}) {
    if (!fullThreshold.isFinite ||
        fullThreshold <= 0 ||
        fullThreshold > 1 ||
        fullInterval < 1) {
      throw ArgumentError(
        'Threshold must be in (0, 1] and interval must be positive.',
      );
    }
  }

  /// Fraction of live entities at which a full baseline is sent.
  final double fullThreshold;

  /// Maximum number of exports between full baselines.
  final int fullInterval;
  final _delta = WorldDeltaExporter();
  World? _world;
  bool? _trusted;
  int _sinceFull = 0;

  /// Discards the baseline. The next export is full.
  void reset() {
    _delta.reset();
    _world = null;
    _trusted = null;
    _sinceFull = 0;
  }

  /// Returns the same entity envelope as [WorldDeltaExporter]. Switching
  /// worlds or dirty tracking modes starts a new full baseline.
  Map<String, dynamic> export(
    World world, {
    Iterable<EntityId>? dirtyEntities,
  }) {
    final dirty = dirtyEntities?.where(world.entities.isAlive).toSet();
    final trusted = dirty != null;
    final full =
        !identical(_world, world) ||
        _trusted != trusted ||
        _sinceFull >= fullInterval - 1 ||
        (dirty != null &&
            world.entities.count > 0 &&
            dirty.length / world.entities.count >= fullThreshold);
    if (full) _delta.reset();
    final result = _delta.export(
      world,
      dirtyEntities: dirty,
      compareValues: !trusted,
    );
    _world = world;
    _trusted = trusted;
    _sinceFull = full ? 0 : _sinceFull + 1;
    return result;
  }
}
