import 'dart:math' as math;

/// Supported 2D collider primitive shapes.
enum ColliderShape {
  /// Uniform circle defined by [Collider.radius].
  circle,

  /// Axis-aligned bounding box defined by [Collider.halfWidth] and
  /// [Collider.halfHeight].
  aabb,

  /// Oriented bounding box defined by [Collider.halfWidth],
  /// [Collider.halfHeight], and [Collider.angle].
  obb,

  /// Vertical capsule centered on `Position` with [Collider.radius] and
  /// [Collider.halfHeight] (half the straight segment length), rotated by
  /// [Collider.angle].
  capsule,

  /// Closed polygon (convex or concave) with local vertices in
  /// [Collider.vertices].
  polygon,

  /// Open polyline / chain of segments with local vertices in
  /// [Collider.vertices].
  segment,

  /// Composite shape aggregating [Collider.children].
  compound,
}

/// 2D collider component for entity-vs-entity overlap checks and optional shadow casting.
///
/// Defaults to [ColliderShape.circle] for full backward compatibility with
/// existing circle-only callers.
class Collider {
  double radius;

  /// Geometric shape primitive used for narrow-phase collision tests.
  ColliderShape shape;

  /// Half-width in world units for [ColliderShape.aabb] and [ColliderShape.obb].
  double halfWidth;

  /// Half-height in world units for [ColliderShape.aabb], [ColliderShape.obb],
  /// and [ColliderShape.capsule] (straight segment half-length).
  double halfHeight;

  /// Orientation in radians for [ColliderShape.obb], [ColliderShape.capsule],
  /// [ColliderShape.polygon], and [ColliderShape.segment].
  double angle;

  /// Local-space vertices `(x, y)` for [ColliderShape.polygon] and
  /// [ColliderShape.segment] chains.
  List<(double, double)>? vertices;

  /// Child shapes for [ColliderShape.compound].
  List<Collider>? children;

  /// Whether a `Light2D` with `castsShadows` on treats this entity as
  /// solid for shadow-casting purposes, the same way `TileMap` solid
  /// tiles already are — `false` (default, unchanged behavior) for
  /// most colliders (a coin, an enemy's hurtbox) that shouldn't block
  /// light just because they physically collide with something. Set
  /// this on props meant to look solid (a crate, a pillar, a closed
  /// door) that aren't baked into a level's tile grid.
  bool blocksLight;

  /// Whether `CollisionSystem` applies its elastic velocity-swap
  /// response when this collider overlaps another one. `true`
  /// (default, unchanged behavior) — the original "two moving bodies
  /// bounce off each other" behavior. `false` opts *out* of the push
  /// response while still emitting `CollisionEvent` as normal (a
  /// `CollisionSystem` swap only ever requires the *other* side to
  /// also be `pushable`, so `false` here is enough on its own to
  /// disable it for every pair this entity is part of) — for a body
  /// with its own hand-written `Velocity` logic (an AI-driven enemy
  /// deciding its own patrol/chase speed every tick, say) that
  /// shouldn't have that `Velocity` silently overwritten by whatever
  /// the other side of a touch happened to be moving at. Found live:
  /// a patrolling enemy in constant contact with the player swapped
  /// velocities with it every single tick, handing the player the
  /// enemy's `vel.y` (always 0, that enemy has no gravity) and
  /// erasing several ticks' worth of accumulated fall speed at once —
  /// read by `GravitySystem`/`TileCollisionSystem` the very next tick
  /// as "just landed", which visibly popped the player like a small
  /// jump on every approach.
  bool pushable;

  /// Collision group this entity belongs to (bitmask). Default `1`.
  /// Entities only collide if `(this.collisionGroup & other.collisionMask) != 0`
  /// AND `(other.collisionGroup & this.collisionMask) != 0`.
  int collisionGroup;

  /// Collision mask determining which groups this entity can collide with (bitmask).
  /// Default `-1` (all bits set, collides with all groups).
  int collisionMask;

  Collider(
    this.radius, {
    this.shape = ColliderShape.circle,
    this.halfWidth = 0,
    this.halfHeight = 0,
    this.angle = 0,
    this.vertices,
    this.children,
    this.blocksLight = false,
    this.pushable = true,
    this.collisionGroup = 1,
    this.collisionMask = -1,
  });

  /// Convenience constructor for an axis-aligned box collider.
  factory Collider.aabb(
    double halfWidth,
    double halfHeight, {
    bool blocksLight = false,
    bool pushable = true,
    int collisionGroup = 1,
    int collisionMask = -1,
  }) => Collider(
    math.sqrt(halfWidth * halfWidth + halfHeight * halfHeight),
    shape: ColliderShape.aabb,
    halfWidth: halfWidth,
    halfHeight: halfHeight,
    blocksLight: blocksLight,
    pushable: pushable,
    collisionGroup: collisionGroup,
    collisionMask: collisionMask,
  );

  /// Convenience constructor for an oriented box collider.
  factory Collider.obb(
    double halfWidth,
    double halfHeight, {
    double angle = 0,
    bool blocksLight = false,
    bool pushable = true,
    int collisionGroup = 1,
    int collisionMask = -1,
  }) => Collider(
    math.sqrt(halfWidth * halfWidth + halfHeight * halfHeight),
    shape: ColliderShape.obb,
    halfWidth: halfWidth,
    halfHeight: halfHeight,
    angle: angle,
    blocksLight: blocksLight,
    pushable: pushable,
    collisionGroup: collisionGroup,
    collisionMask: collisionMask,
  );

  /// Convenience constructor for a capsule collider.
  factory Collider.capsule(
    double radius,
    double halfHeight, {
    double angle = 0,
    bool blocksLight = false,
    bool pushable = true,
    int collisionGroup = 1,
    int collisionMask = -1,
  }) => Collider(
    radius,
    shape: ColliderShape.capsule,
    halfHeight: halfHeight,
    angle: angle,
    blocksLight: blocksLight,
    pushable: pushable,
    collisionGroup: collisionGroup,
    collisionMask: collisionMask,
  );

  /// Convenience constructor for a polygon collider from local vertices.
  factory Collider.polygon(
    List<(double, double)> vertices, {
    double angle = 0,
    bool blocksLight = false,
    bool pushable = true,
    int collisionGroup = 1,
    int collisionMask = -1,
  }) {
    var maxR = 0.0;
    for (final (vx, vy) in vertices) {
      final r = math.sqrt(vx * vx + vy * vy);
      if (r > maxR) maxR = r;
    }
    return Collider(
      maxR,
      shape: ColliderShape.polygon,
      angle: angle,
      vertices: vertices,
      blocksLight: blocksLight,
      pushable: pushable,
      collisionGroup: collisionGroup,
      collisionMask: collisionMask,
    );
  }

  /// Convenience constructor for an open segment/chain collider.
  factory Collider.segment(
    List<(double, double)> vertices, {
    double thickness = 0,
    double angle = 0,
    bool blocksLight = false,
    bool pushable = true,
    int collisionGroup = 1,
    int collisionMask = -1,
  }) {
    var maxR = 0.0;
    for (final (vx, vy) in vertices) {
      final r = math.sqrt(vx * vx + vy * vy) + thickness;
      if (r > maxR) maxR = r;
    }
    return Collider(
      maxR,
      shape: ColliderShape.segment,
      halfWidth: thickness,
      angle: angle,
      vertices: vertices,
      blocksLight: blocksLight,
      pushable: pushable,
      collisionGroup: collisionGroup,
      collisionMask: collisionMask,
    );
  }

  /// Convenience constructor for a compound collider combining [children].
  factory Collider.compound(
    List<Collider> children, {
    bool blocksLight = false,
    bool pushable = true,
    int collisionGroup = 1,
    int collisionMask = -1,
  }) {
    var maxR = 0.0;
    for (final c in children) {
      if (c.boundingRadius > maxR) maxR = c.boundingRadius;
    }
    return Collider(
      maxR,
      shape: ColliderShape.compound,
      children: children,
      blocksLight: blocksLight,
      pushable: pushable,
      collisionGroup: collisionGroup,
      collisionMask: collisionMask,
    );
  }

  /// Conservative bounding circle radius used by broad-phase spatial hashes.
  double get boundingRadius {
    switch (shape) {
      case ColliderShape.circle:
        return radius;
      case ColliderShape.aabb:
      case ColliderShape.obb:
        final boxR = math.sqrt(halfWidth * halfWidth + halfHeight * halfHeight);
        return boxR > radius ? boxR : radius;
      case ColliderShape.capsule:
        final capR = radius + halfHeight;
        return capR > radius ? capR : radius;
      case ColliderShape.polygon:
      case ColliderShape.segment:
        return radius;
      case ColliderShape.compound:
        var maxR = radius;
        final kids = children;
        if (kids != null) {
          for (final c in kids) {
            if (c.boundingRadius > maxR) maxR = c.boundingRadius;
          }
        }
        return maxR;
    }
  }

  Map<String, dynamic> toJson() => {
    'radius': radius,
    if (shape != ColliderShape.circle) 'shape': shape.name,
    if (halfWidth != 0) 'halfWidth': halfWidth,
    if (halfHeight != 0) 'halfHeight': halfHeight,
    if (angle != 0) 'angle': angle,
    if (vertices != null)
      'vertices': [
        for (final (x, y) in vertices!) [x, y],
      ],
    if (children != null)
      'children': [for (final c in children!) c.toJson()],
    'blocksLight': blocksLight,
    'pushable': pushable,
    'collisionGroup': collisionGroup,
    'collisionMask': collisionMask,
  };

  factory Collider.fromJson(Map<String, dynamic> json) {
    final shapeName = json['shape'] as String?;
    final shape = shapeName == null
        ? ColliderShape.circle
        : ColliderShape.values.firstWhere(
            (s) => s.name == shapeName,
            orElse: () => ColliderShape.circle,
          );
    final rawVerts = json['vertices'] as List?;
    final verts = rawVerts == null
        ? null
        : [
            for (final v in rawVerts)
              ((v as List)[0] as num).toDouble() == 0
                  ? (0.0, (v[1] as num).toDouble())
                  : ((v[0] as num).toDouble(), (v[1] as num).toDouble()),
          ];
    final rawChildren = json['children'] as List?;
    final kids = rawChildren == null
        ? null
        : [
            for (final c in rawChildren)
              Collider.fromJson(c as Map<String, dynamic>),
          ];
    return Collider(
      (json['radius'] as num).toDouble(),
      shape: shape,
      halfWidth: (json['halfWidth'] as num?)?.toDouble() ?? 0,
      halfHeight: (json['halfHeight'] as num?)?.toDouble() ?? 0,
      angle: (json['angle'] as num?)?.toDouble() ?? 0,
      vertices: verts,
      children: kids,
      blocksLight: json['blocksLight'] as bool? ?? false,
      pushable: json['pushable'] as bool? ?? true,
      collisionGroup: json['collisionGroup'] as int? ?? 1,
      collisionMask: json['collisionMask'] as int? ?? -1,
    );
  }
}
