import 'dart:collection';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/schemas.dart'
    show conveyorZoneSchema, teleporterSchema;

/// A rectangle (centred on the carrying entity's `Position`) that drags every
/// other body with a `Velocity` inside it along at ([speedX], [speedY]) units
/// per second: a conveyor belt, a current, a wind tunnel.
///
/// Tile conveyors (`TileMap.conveyorSpeedByTileId`) only exist on the grid;
/// this is the free-placed, any-direction version a level author drops as an
/// entity. Moves `Position` directly (not `Velocity`), so it never fights a
/// body's own movement logic.
class ConveyorZone {
  ConveyorZone({
    this.width = 64,
    this.height = 16,
    this.speedX = 60,
    this.speedY = 0,
  });

  double width;
  double height;
  double speedX;
  double speedY;

  Map<String, dynamic> toJson() => {
    'width': width,
    'height': height,
    'speedX': speedX,
    'speedY': speedY,
  };

  factory ConveyorZone.fromJson(Map<String, dynamic> json) => ConveyorZone(
    width: (json['width'] as num?)?.toDouble() ?? 64,
    height: (json['height'] as num?)?.toDouble() ?? 16,
    speedX: (json['speedX'] as num?)?.toDouble() ?? 60,
    speedY: (json['speedY'] as num?)?.toDouble() ?? 0,
  );
}

/// A rectangle (centred on its `Position`) that moves any body with a
/// `Velocity` entering it to ([targetX], [targetY]), or to another entity's
/// position when [targetEntity] is set. A per-body [cooldown] (seconds) stops
/// a pair of linked teleporters bouncing the body back and forth.
class Teleporter {
  Teleporter({
    this.width = 32,
    this.height = 32,
    this.targetX = 0,
    this.targetY = 0,
    this.targetEntity,
    this.cooldown = 0.5,
  });

  double width;
  double height;
  double targetX;
  double targetY;

  /// If set and alive, the destination is that entity's position instead.
  EntityId? targetEntity;

  /// Seconds before the same body can be teleported again by any teleporter.
  double cooldown;

  Map<String, dynamic> toJson() => {
    'width': width,
    'height': height,
    'targetX': targetX,
    'targetY': targetY,
    'targetEntity': targetEntity,
    'cooldown': cooldown,
  };

  factory Teleporter.fromJson(Map<String, dynamic> json) => Teleporter(
    width: (json['width'] as num?)?.toDouble() ?? 32,
    height: (json['height'] as num?)?.toDouble() ?? 32,
    targetX: (json['targetX'] as num?)?.toDouble() ?? 0,
    targetY: (json['targetY'] as num?)?.toDouble() ?? 0,
    targetEntity: json['targetEntity'] as int?,
    cooldown: (json['cooldown'] as num?)?.toDouble() ?? 0.5,
  );
}

/// Emitted when a [Teleporter] moves a body.
class Teleported {
  Teleported({required this.entity, required this.teleporter});

  final EntityId entity;
  final EntityId teleporter;
}

// A tick-local point index. Dense component indices preserve the original
// visitation order, including when a body moves into a later zone.
class _ZoneBodyIndex {
  static const _cellSize = 128.0;
  // Pack signed cell coordinates into a 50-bit integer, also safe on web.
  static const _bias = 1 << 24;
  static const _stride = 1 << 25;
  final _buckets = <int, List<int>>{};
  final _cells = <int?>[];
  bool _invalid = false;
  final _seen = HashSet<Position>.identity();
  final _spareBuckets = <List<int>>[];

  List<int> _bucket(int cell) => _buckets.putIfAbsent(
    cell,
    () => _spareBuckets.isEmpty ? <int>[] : _spareBuckets.removeLast(),
  );

  void _reset() {
    for (final bucket in _buckets.values) {
      bucket.clear();
      if (_spareBuckets.length < 4096) _spareBuckets.add(bucket);
    }
    _buckets.clear();
    _cells.clear();
    _seen.clear();
    _invalid = false;
  }

  static int? _coordinate(double value) {
    if (!value.isFinite ||
        value < -_bias * _cellSize ||
        value >= _bias * _cellSize) {
      return null;
    }
    return (value / _cellSize).floor();
  }

  static int _key(int x, int y) => (x + _bias) * _stride + y + _bias;

  static int? _cell(double x, double y) {
    final cx = _coordinate(x), cy = _coordinate(y);
    return cx == null || cy == null ? null : _key(cx, cy);
  }

  _ZoneBodyIndex? build(
    ComponentStore<Position> positions,
    ComponentStore<Velocity> velocities,
    int zoneCount,
  ) {
    _reset();
    final count = velocities.length;
    if (count < 64 || zoneCount * count < 32768) return null;
    // A compact cluster usually makes a grid more expensive than a scan.
    final sampleCells = <int>{};
    final samples = count < 64 ? count : 64;
    for (var i = 0; i < samples; i++) {
      final p = positions.get(velocities.entityAt(i * count ~/ samples));
      if (p == null) continue;
      final cell = _cell(p.x, p.y);
      if (cell == null) return null;
      sampleCells.add(cell);
    }
    if (sampleCells.length <= 4) return null;
    try {
      for (var i = 0; i < count; i++) {
        final p = positions.get(velocities.entityAt(i));
        if (p == null) {
          _cells.add(null);
          continue;
        }
        // Shared mutable Position instances cannot be tracked independently.
        if (!_seen.add(p)) return null;
        final cell = _cell(p.x, p.y);
        if (cell == null) return null;
        _cells.add(cell);
        _bucket(cell).add(i);
      }
      return this;
    } finally {
      _seen.clear();
    }
  }

  // Null means the caller should scan the full dense store.
  List<int>? candidates(double x, double y, double halfW, double halfH) {
    if (!halfW.isFinite || !halfH.isFinite || halfW < 0 || halfH < 0)
      return null;
    final lowX = _coordinate(x - halfW), lowY = _coordinate(y - halfH);
    final highX = _coordinate(x + halfW), highY = _coordinate(y + halfH);
    if (lowX == null || lowY == null || highX == null || highY == null)
      return null;
    // Padding protects boundary matches from floating-point rounding.
    final x0 = lowX - 1, x1 = highX + 1;
    final y0 = lowY - 1, y1 = highY + 1;
    if (x0 < -_bias || y0 < -_bias || x1 >= _bias || y1 >= _bias) return null;
    final width = x1 - x0 + 1, height = y1 - y0 + 1;
    if (width > 256 || height > 256 || width * height > 256) return null;
    final result = <int>[];
    for (var cy = y0; cy <= y1; cy++) {
      for (var cx = x0; cx <= x1; cx++) {
        final bucket = _buckets[_key(cx, cy)];
        if (bucket == null) continue;
        if (result.length + bucket.length > _cells.length ~/ 2) return null;
        result.addAll(bucket);
      }
    }
    result.sort();
    return result;
  }

  void moved(int index, Position position) {
    final cell = _cell(position.x, position.y);
    if (cell == null) _invalid = true;
    // Nonfinite destinations are handled by falling back on subsequent queries.
    if (cell == _cells[index]) return;
    final old = _cells[index];
    if (old != null) {
      final bucket = _buckets[old]!..remove(index);
      if (bucket.isEmpty) _buckets.remove(old);
    }
    _cells[index] = cell;
    if (cell != null) {
      _bucket(cell).add(index);
    }
  }

  bool get hasUnindexedBodies => _invalid;
}

/// Applies every [ConveyorZone]. Register it before `MovementSystem` /
/// collision so the drift is resolved against walls in the same step.
class ConveyorZoneSystem extends System {
  final _bodyIndex = _ZoneBodyIndex();
  @override
  String get name => 'conveyor-zone';

  @override
  void update(World world, double dt) {
    final zones = world.componentsOf<ConveyorZone>();
    if (zones.length == 0 || dt <= 0) return;
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    var index = _bodyIndex.build(positions, velocities, zones.length);
    for (var i = 0; i < zones.length; i++) {
      final zid = zones.entityAt(i);
      final z = zones.denseAt(i);
      final c = positions.get(zid);
      if (c == null) continue;
      final halfW = z.width * 0.5;
      final halfH = z.height * 0.5;
      final cx = c.x;
      final cy = c.y;
      final dx = z.speedX * dt;
      final dy = z.speedY * dt;
      if (index == null) {
        for (var k = 0; k < velocities.length; k++) {
          final id = velocities.entityAt(k);
          if (id == zid) continue;
          final p = positions.get(id);
          if (p == null || (p.x - cx).abs() > halfW || (p.y - cy).abs() > halfH)
            continue;
          p.x += dx;
          p.y += dy;
        }
        continue;
      }
      final candidates = index.candidates(cx, cy, halfW, halfH);
      final count = candidates?.length ?? velocities.length;
      for (var n = 0; n < count; n++) {
        final k = candidates == null ? n : candidates[n];
        final id = velocities.entityAt(k);
        if (id == zid) continue;
        final p = positions.get(id);
        if (p == null || (p.x - cx).abs() > halfW || (p.y - cy).abs() > halfH) {
          continue;
        }
        p.x += dx;
        p.y += dy;
        index.moved(k, p);
      }
      if (index.hasUnindexedBodies) index = null;
    }
  }
}

/// Applies every [Teleporter]; emits [Teleported].
class TeleporterSystem extends System {
  final _bodyIndex = _ZoneBodyIndex();
  final Map<EntityId, double> _cooling = {};

  @override
  String get name => 'teleporter';

  @override
  void update(World world, double dt) {
    final tele = world.componentsOf<Teleporter>();
    if (_cooling.isNotEmpty) {
      _cooling.removeWhere((_, left) => left - dt <= 0);
      if (_cooling.isNotEmpty) {
        _cooling.updateAll((_, left) => left - dt);
      }
    }
    if (tele.length == 0) return;
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    var index = _bodyIndex.build(positions, velocities, tele.length);
    for (var i = 0; i < tele.length; i++) {
      final tid = tele.entityAt(i);
      final t = tele.denseAt(i);
      final c = positions.get(tid);
      if (c == null) continue;
      var tx = t.targetX;
      var ty = t.targetY;
      final to = t.targetEntity;
      if (to != null) {
        final dest = positions.get(to);
        if (dest == null) continue;
        tx = dest.x;
        ty = dest.y;
      }
      final halfW = t.width * 0.5;
      final halfH = t.height * 0.5;
      final cx = c.x;
      final cy = c.y;
      if (index == null) {
        for (var k = 0; k < velocities.length; k++) {
          final id = velocities.entityAt(k);
          if (id == tid || _cooling.containsKey(id)) continue;
          final p = positions.get(id);
          if (p == null || (p.x - cx).abs() > halfW || (p.y - cy).abs() > halfH)
            continue;
          p.x = tx;
          p.y = ty;
          if (t.cooldown > 0) _cooling[id] = t.cooldown;
          world.events.emit(Teleported(entity: id, teleporter: tid));
        }
        continue;
      }
      final candidates = index.candidates(cx, cy, halfW, halfH);
      final count = candidates?.length ?? velocities.length;
      for (var n = 0; n < count; n++) {
        final k = candidates == null ? n : candidates[n];
        final id = velocities.entityAt(k);
        if (id == tid || _cooling.containsKey(id)) continue;
        final p = positions.get(id);
        if (p == null || (p.x - cx).abs() > halfW || (p.y - cy).abs() > halfH) {
          continue;
        }
        p.x = tx;
        p.y = ty;
        index.moved(k, p);
        if (t.cooldown > 0) _cooling[id] = t.cooldown;
        world.events.emit(Teleported(entity: id, teleporter: tid));
      }
      if (index.hasUnindexedBodies) index = null;
    }
  }
}

/// How a tile id breaks: after [hits] strikes it becomes [becomes] (0 = air).
class DestructibleTile {
  const DestructibleTile({this.hits = 1, this.becomes = 0});

  final int hits;
  final int becomes;
}

/// Tracks damage to breakable tiles of a [TileMap] and swaps them out.
///
/// Call [hit] from whatever strikes the tile (an explosion, a pickaxe, a
/// stomp). Damage is kept per cell here, not in the map, so the map's saved
/// JSON stays the plain grid and a reload starts with fresh tiles' health.
class DestructibleTiles {
  DestructibleTiles(this.map, this.specs);

  final TileMap map;

  /// Breakable tile ids and how they break.
  final Map<int, DestructibleTile> specs;

  final Map<int, int> _damage = {};

  /// Strikes the tile at ([col], [row]). Returns true if it broke (and was
  /// replaced); false if it survived or is not breakable.
  bool hit(int col, int row, {int power = 1}) {
    if (col < 0 || row < 0 || col >= map.cols || row >= map.rows) return false;
    final spec = specs[map.tileAt(col, row)];
    if (spec == null) return false;
    final key = row * map.cols + col;
    final dmg = (_damage[key] ?? 0) + power;
    if (dmg < spec.hits) {
      _damage[key] = dmg;
      return false;
    }
    _damage.remove(key);
    map.tiles[key] = spec.becomes;
    return true;
  }

  /// Hits every breakable tile whose cell centre is within [radius] of
  /// ([x], [y]) (an explosion). Returns the number that broke.
  int blast(double x, double y, double radius, {int power = 1}) {
    var broken = 0;
    final c0 = map.colAtX(x - radius), c1 = map.colAtX(x + radius);
    final r0 = map.rowAtY(y - radius), r1 = map.rowAtY(y + radius);
    for (var r = r0; r <= r1; r++) {
      for (var c = c0; c <= c1; c++) {
        final dx = (c + 0.5) * map.tileWidth - x;
        final dy = (r + 0.5) * map.tileHeight - y;
        if (dx * dx + dy * dy > radius * radius) continue;
        if (hit(c, r, power: power)) broken++;
      }
    }
    return broken;
  }
}

/// Registers [ConveyorZone] and [Teleporter] for serialization and the studio.
void registerLevelMechanicsComponents(World world) {
  if (!world.components.isRegistered('conveyorZone')) {
    world.components.register<ConveyorZone>(
      'conveyorZone',
      (c) => c.toJson(),
      ConveyorZone.fromJson,
      schema: conveyorZoneSchema,
    );
  }
  if (!world.components.isRegistered('teleporter')) {
    world.components.register<Teleporter>(
      'teleporter',
      (c) => c.toJson(),
      Teleporter.fromJson,
      schema: teleporterSchema,
    );
  }
}
