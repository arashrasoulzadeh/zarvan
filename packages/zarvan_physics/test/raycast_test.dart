import 'dart:typed_data';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:test/test.dart';

import 'package:zarvan_physics/zarvan_physics.dart';
TileMap _buildMap() {
  // 5x3 grid, tile=40. Row 1 (y=40..80) has a solid wall at col 2
  // (x=80..120) and a one-way tile at col 4 (x=160..200).
  return TileMap(
    cols: 5,
    rows: 3,
    tileWidth: 40,
    tileHeight: 40,
    tiles: [0, 0, 0, 0, 0, 0, 0, 1, 0, 2, 0, 0, 0, 0, 0],
    solidTileIds: {1},
    oneWayTileIds: {2},
  );
}

void main() {
  group('raycastTileMap', () {
    test('returns null when the ray never enters a solid tile', () {
      final map = _buildMap();
      final hit = raycastTileMap(
        map,
        Position(0, 0),
        0,
        20,
        200,
        20,
      ); // row 0, above the wall
      expect(hit, isNull);
    });

    test('hits the first solid tile the ray crosses', () {
      final map = _buildMap();
      // Straight horizontal ray through row 1 (y=60), left to right --
      // should stop at the solid tile spanning x=80..120.
      final hit = raycastTileMap(map, Position(0, 0), 0, 60, 200, 60);

      expect(hit, isNotNull);
      expect(hit!.x, closeTo(80, 1e-9));
      expect(hit.y, closeTo(60, 1e-9));
    });

    test(
      'a diagonal ray still finds the solid tile (no tunneling through the grid)',
      () {
        final map = _buildMap();
        // From top-left corner of the grid to bottom-right -- passes
        // through the solid tile at col 2, row 1 along the way.
        final hit = raycastTileMap(map, Position(0, 0), 0, 0, 200, 120);

        expect(hit, isNotNull);
        // Somewhere within the solid tile's bounds (x in [80,120], y in [40,80]).
        expect(hit!.x, inInclusiveRange(80, 120));
        expect(hit.y, inInclusiveRange(40, 80));
      },
    );

    test('one-way tiles do not block by default', () {
      final map = _buildMap();
      final hit = raycastTileMap(
        map,
        Position(0, 0),
        140,
        60,
        220,
        60,
      ); // through col 4's one-way tile
      expect(hit, isNull);
    });

    test('blockOneWay: true makes a one-way tile stop the ray', () {
      final map = _buildMap();
      final hit = raycastTileMap(
        map,
        Position(0, 0),
        140,
        60,
        220,
        60,
        blockOneWay: true,
      );

      expect(hit, isNotNull);
      expect(hit!.x, closeTo(160, 1e-9));
    });

    test('the TileMap entity\'s own Position (origin) offsets the grid', () {
      final map = _buildMap();
      // Grid now starts at world (1000, 1000) instead of (0, 0) -- the
      // same relative ray (through what would be the solid tile) should
      // still hit it, offset accordingly.
      final origin = Position(1000, 1000);
      final hit = raycastTileMap(map, origin, 1000, 1060, 1200, 1060);

      expect(hit, isNotNull);
      expect(hit!.x, closeTo(1080, 1e-9));
    });

    test('a purely vertical ray is handled (dx == 0)', () {
      final map = TileMap(
        cols: 1,
        rows: 3,
        tileWidth: 40,
        tileHeight: 40,
        tiles: [0, 1, 0],
        solidTileIds: {1},
      );
      final hit = raycastTileMap(map, Position(0, 0), 20, 0, 20, 120);

      expect(hit, isNotNull);
      expect(hit!.y, closeTo(40, 1e-9));
    });

    test(
      'a ray passing exactly through a grid corner gives the same result across tiny '
      'origin perturbations (regression: a moving ray used to flicker between two '
      'different traversal orders right at a corner tie, changing whether a '
      'corner-adjacent solid tile blocked it)',
      tags: ['regression'],
      () {
        // 2x2 grid: only (col: 0, row: 1) is solid -- directly adjacent
        // (by one axis each) to the tile the ray starts in, but not on
        // the diagonal path itself.
        final map = TileMap(
          cols: 2,
          rows: 2,
          tileWidth: 10,
          tileHeight: 10,
          tiles: [0, 0, 1, 0],
          solidTileIds: {1},
        );

        // A ray from (0, 0) toward (20, 20) passes exactly through the
        // shared corner at (10, 10) -- tMaxX and tMaxY tie exactly.
        // Perturbing the origin by a handful of sub-pixel amounts (the
        // kind of movement a Light2D following a walking entity makes
        // frame to frame) simulates the floating-point noise that used
        // to flip which axis a strict `<` comparison preferred.
        final perturbations = [0.0, 1e-7, -1e-7, 3e-8, -5e-8];
        final results = perturbations
            .map(
              (e) => raycastTileMap(map, Position(0, 0), e, e, 20 + e, 20 + e),
            )
            .toList();

        // Every perturbation must agree: either all hit the diagonal
        // tile at the same distance, or all pass through -- not some
        // hitting the corner-adjacent solid tile and others not,
        // depending on which way the tie happened to lean.
        final firstDistance = results.first?.distance;
        for (final result in results) {
          expect(result?.distance, firstDistance);
        }
      },
    );
  });

  group('raycastEntities', () {
    World buildWorld() {
      final world = World(width: 1000, height: 1000);
      registerCoreComponents(world);
  registerPhysicsComponents(world);
      return world;
    }

    test('returns null when the ray misses every entity', () {
      final world = buildWorld();
      final id = world.spawn();
      world.componentsOf<Position>().set(id, Position(500, 500));
      world.componentsOf<Collider>().set(id, Collider(10));

      final hit = raycastEntities(world, fromX: 0, fromY: 0, toX: 100, toY: 0);
      expect(hit, isNull);
    });

    test('hits an entity the ray passes through', () {
      final world = buildWorld();
      final id = world.spawn();
      world.componentsOf<Position>().set(id, Position(100, 0));
      world.componentsOf<Collider>().set(id, Collider(10));

      final hit = raycastEntities(world, fromX: 0, fromY: 0, toX: 200, toY: 0);

      expect(hit, isNotNull);
      expect(hit!.entity, id);
      expect(hit.x, closeTo(90, 1e-6)); // enters the circle's near edge
    });

    test('returns the nearest of several entities along the ray', () {
      final world = buildWorld();
      final near = world.spawn();
      world.componentsOf<Position>().set(near, Position(100, 0));
      world.componentsOf<Collider>().set(near, Collider(10));
      final far = world.spawn();
      world.componentsOf<Position>().set(far, Position(300, 0));
      world.componentsOf<Collider>().set(far, Collider(10));

      final hit = raycastEntities(world, fromX: 0, fromY: 0, toX: 400, toY: 0);

      expect(hit!.entity, near);
    });

    test('excludes the given entity even if the ray passes through it', () {
      final world = buildWorld();
      final caster = world.spawn();
      world.componentsOf<Position>().set(caster, Position(0, 0));
      world.componentsOf<Collider>().set(caster, Collider(5));
      final target = world.spawn();
      world.componentsOf<Position>().set(target, Position(100, 0));
      world.componentsOf<Collider>().set(target, Collider(10));

      final hit = raycastEntities(
        world,
        fromX: 0,
        fromY: 0,
        toX: 200,
        toY: 0,
        exclude: caster,
      );

      expect(hit!.entity, target);
    });

    test('a ray that ends before reaching an entity misses it', () {
      final world = buildWorld();
      final id = world.spawn();
      world.componentsOf<Position>().set(id, Position(300, 0));
      world.componentsOf<Collider>().set(id, Collider(10));

      final hit = raycastEntities(world, fromX: 0, fromY: 0, toX: 100, toY: 0);
      expect(hit, isNull);
    });

    test('hits circle when ray starts inside it (exit intersection)', () {
      final world = buildWorld();
      final id = world.spawn();
      world.componentsOf<Position>().set(id, Position(0, 0));
      world.componentsOf<Collider>().set(id, Collider(25));

      final hit = raycastEntities(world, fromX: 0, fromY: 0, toX: 100, toY: 0);
      expect(hit, isNotNull);
      expect(hit!.entity, id);
      expect(hit.x, closeTo(25, 1e-6));
      expect(hit.y, closeTo(0, 1e-6));
    });

    test('handles reverse-direction rays (toX < fromX, toY < fromY)', () {
      final world = buildWorld();
      final id = world.spawn();
      world.componentsOf<Position>().set(id, Position(-50, -50));
      world.componentsOf<Collider>().set(id, Collider(10));

      final hit = raycastEntities(
        world,
        fromX: 0,
        fromY: 0,
        toX: -100,
        toY: -100,
      );
      expect(hit, isNotNull);
      expect(hit!.entity, id);
      expect(hit.distance, closeTo(50 * 1.4142135623730951 - 10, 1e-6));
    });

    test('spatialHash path matches linear scan across nearest and adjacent-cell hits', () {
      final world = buildWorld();
      final hash = SpatialHash(cellSize: 32, worldWidth: world.width);
      void addCollider(double x, double y, double r) {
        final id = world.spawn();
        world.componentsOf<Position>().set(id, Position(x, y));
        world.componentsOf<Collider>().set(id, Collider(r));
        hash.insert(id, x, y);
      }

      // Near hit on the ray.
      addCollider(80, 16, 10);
      // Far hit behind the near hit.
      addCollider(200, 16, 10);
      // Collider centered in an adjacent cell whose radius reaches across y=16.
      addCollider(40, 35, 22);

      final linear = raycastEntities(
        world,
        fromX: 0,
        fromY: 16,
        toX: 300,
        toY: 16,
      );
      final spatial = raycastEntities(
        world,
        fromX: 0,
        fromY: 16,
        toX: 300,
        toY: 16,
        spatialHash: hash,
        maxColliderRadius: 22,
      );
      expect(spatial, isNotNull);
      expect(linear, isNotNull);
      expect(spatial!.entity, linear!.entity);
      expect(spatial.distance, closeTo(linear.distance, 1e-9));

      // Also verify miss when ray passes far from all colliders.
      expect(
        raycastEntities(
          world,
          fromX: 0,
          fromY: 500,
          toX: 300,
          toY: 500,
          spatialHash: hash,
          maxColliderRadius: 22,
        ),
        isNull,
      );
    });

    test('reports hit normals on tilemap and entities and supports raycastEntitiesAll', () {
      final map = TileMap(
        cols: 5,
        rows: 1,
        tileWidth: 10,
        tileHeight: 10,
        tiles: [0, 0, 1, 0, 0],
        solidTileIds: {1},
      );
      final tileHit = raycastTileMap(map, Position(0, 0), 5, 5, 45, 5);
      expect(tileHit, isNotNull);
      expect(tileHit!.normalX, closeTo(-1.0, 1e-6));
      expect(tileHit.normalY, closeTo(0.0, 1e-6));

      final world = buildWorld();
      final near = world.spawn();
      world.componentsOf<Position>().set(near, Position(50, 0));
      world.componentsOf<Collider>().set(near, Collider(10));
      final far = world.spawn();
      world.componentsOf<Position>().set(far, Position(120, 0));
      world.componentsOf<Collider>().set(far, Collider(10));

      final first = raycastEntities(
        world,
        fromX: 0,
        fromY: 0,
        toX: 200,
        toY: 0,
      );
      expect(first, isNotNull);
      expect(first!.normalX, closeTo(-1.0, 1e-6));
      expect(first.normalY, closeTo(0.0, 1e-6));

      final all = raycastEntitiesAll(
        world,
        fromX: 0,
        fromY: 0,
        toX: 200,
        toY: 0,
      );
      expect(all.length, 2);
      expect(all[0].entity, near);
      expect(all[1].entity, far);
      expect(all[0].distance, lessThan(all[1].distance));
    });

    test('raycastAabb returns hit point and surface normal, and queryCircle finds overlaps', () {
      final hit = raycastAabb(
        fromX: 0,
        fromY: 5,
        toX: 20,
        toY: 5,
        minX: 8,
        minY: 0,
        maxX: 12,
        maxY: 10,
      );
      expect(hit, isNotNull);
      expect(hit!.x, closeTo(8, 1e-6));
      expect(hit.normalX, closeTo(-1, 1e-6));
      expect(hit.normalY, closeTo(0, 1e-6));

      expect(
        raycastAabb(
          fromX: 0,
          fromY: 20,
          toX: 20,
          toY: 20,
          minX: 8,
          minY: 0,
          maxX: 12,
          maxY: 10,
        ),
        isNull,
      );

      final world = buildWorld();
      final close = world.spawn();
      world.componentsOf<Position>().set(close, Position(10, 0));
      world.componentsOf<Collider>().set(close, Collider(5));
      final far = world.spawn();
      world.componentsOf<Position>().set(far, Position(100, 0));
      world.componentsOf<Collider>().set(far, Collider(5));

      final overlaps = queryCircle(world, cx: 0, cy: 0, radius: 10);
      expect(overlaps, [close]);

      final aabbOverlaps = queryAabb(
        world,
        minX: 0,
        minY: -5,
        maxX: 20,
        maxY: 5,
      );
      expect(aabbOverlaps, [close]);
      expect(
        queryAabb(world, minX: -50, minY: -50, maxX: -20, maxY: -20),
        isEmpty,
      );

      final cone = VisionCone(range: 100, fovRadians: 1.5707963267948966, facingRadians: 0);
      expect(
        isInVisionCone(world, cone: cone, originX: 0, originY: 0, targetX: 60, targetY: 10),
        isTrue,
      );
      expect(
        isInVisionCone(world, cone: cone, originX: 0, originY: 0, targetX: -40, targetY: 0),
        isFalse,
      );
      expect(
        isInVisionCone(world, cone: cone, originX: 0, originY: 0, targetX: 150, targetY: 0),
        isFalse,
      );
      final roundTrip = VisionCone.fromJson(cone.toJson());
      expect(roundTrip.range, cone.range);
      expect(roundTrip.fovRadians, closeTo(cone.fovRadians, 1e-9));

      final polyHits = queryPolygon(
        world,
        xs: Float64List.fromList([0, 20, 20, 0]),
        ys: Float64List.fromList([-10, -10, 10, 10]),
      );
      expect(polyHits, [close]);

      final sweep = circleCast(
        world,
        fromX: -20,
        fromY: 0,
        toX: 40,
        toY: 0,
        radius: 5,
      );
      expect(sweep, isNotNull);
      expect(sweep!.entity, close);
      expect(sweep.distance, closeTo(20, 1e-6));
      expect(sweep.normalX, closeTo(-1, 1e-6));
      expect(sweep.normalY, closeTo(0, 1e-6));

      final boxHit = boxCast(
        world,
        fromX: -20,
        fromY: 0,
        toX: 40,
        toY: 0,
        halfWidth: 5,
        halfHeight: 5,
      );
      expect(boxHit, isNotNull);
      expect(boxHit!.entity, close);
      expect(boxHit.normalX, closeTo(-1, 1e-6));

      final capHit = capsuleCast(
        world,
        fromX: -20,
        fromY: 0,
        toX: 40,
        toY: 0,
        radius: 3,
        halfHeight: 6,
      );
      expect(capHit, isNotNull);
      expect(capHit!.entity, close);

      final rbWorld = RigidBodyWorld2D(leftBound: -200, rightBound: 200);
      final circleBody = RigidBody2D(x: 50, y: 0, radius: 10);
      final boxBody = RigidBody2D(x: 100, y: 0, shape: Collider.aabb(10, 10));
      rbWorld.add(circleBody);
      rbWorld.add(boxBody);
      final rbHit = raycastRigidBodies(
        rbWorld,
        fromX: 0,
        fromY: 0,
        toX: 150,
        toY: 0,
      );
      expect(rbHit, isNotNull);
      expect(rbHit!.body, same(circleBody));
      expect(rbHit.normalX, closeTo(-1, 1e-6));

      final rbBoxHit = raycastRigidBodies(
        rbWorld,
        fromX: 0,
        fromY: 0,
        toX: 150,
        toY: 0,
        exclude: circleBody,
      );
      expect(rbBoxHit, isNotNull);
      expect(rbBoxHit!.body, same(boxBody));
      expect(rbBoxHit.x, closeTo(90, 1e-6));
    });
  });
}
