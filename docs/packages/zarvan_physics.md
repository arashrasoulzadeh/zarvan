# zarvan_physics

**Runtime:** pure Dart, no Flutter · **Audience:** developers and game makers · **Depends on:** `zarvan_core`

`zarvan_physics` owns reusable deterministic 2D physics behavior. `zarvan_core`
keeps the shared ECS and serializable world data (`Position`, `Velocity`,
`Collider`, and `TileMap`); this package owns collision and movement systems,
pathfinding, raycasting, spatial queries, joints, and physics-specific world
helpers.

## Install and use

Add the package next to core:

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
  zarvan_physics:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_physics
      ref: main
```

Register shared data in core, then install physics components and systems where
the game needs them:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

final world = World(width: 800, height: 480);
registerCoreComponents(world);
registerPhysicsComponents(world); // Joint, conveyor and teleporter data
installPhysicsSystems(world); // movement -> collision -> pushable -> tile animation
world.addSystem(CountdownTimerSystem());
world.spawnWith([Position(100, 80), Velocity(60, 0), Collider(12)]);
world.step(1 / 60);
```

When also installing `SystemPresets.core`, install physics systems first so
movement and collision run before tween and particle systems. Genre-specific
systems, such as platformer gravity and tile resolution, stay with their
gameplay package.

## Verlet ropes, force fields, and 2D rigid bodies

In addition to ECS movement and tile collisions, `zarvan_physics` exports pure-Dart,
zero-allocation typed-array helpers for dynamic simulations:

- `VerletRope` (`Float64List` SoA): substepped distance and 2-neighbor bend
  constraints, Kelvin-Voigt tension pullback, `applyRadialImpulse`,
  `findLatestLoop`, and `isPointInLoop`.
- `PhysicsForce` fields shared by ropes and rigid bodies: `GravityForce`,
  `FluidDragForce`, `WindForce`, and `VortexForce`.
- `RigidBody2D` and `RigidBodyWorld2D`: linear/angular velocity, restitution,
  tangential friction spin transfer, horizontal wall rebounds, and
  `applyRadialExplosion`.
- `segmentIntersection2D` and `pointInClosedTrail2D`: zero-allocation 2D loop
  and trail intersection utilities for lasso, tether, and selection mechanics.

```dart
final vortex = VortexForce(centerX: 200, centerY: 160, radius: 120);
final rope = VerletRope(nodeCount: 36, segmentLength: 14, forces: [vortex])
  ..reset(200, 420, 200, 140);
final bodies = RigidBodyWorld2D(leftBound: 0, rightBound: 400, forces: [vortex]);
bodies.add(RigidBody2D(x: 180, y: 160, radius: 14));
rope.step(1 / 60, anchorX: 200, anchorY: 420, headX: 200, headY: 140);
bodies.step(1 / 60);
```

## Line of sight

`WorldView` and `AISystem` accept an optional `LineOfSightCheck`. Pass
`tileLineOfSight` when AI hearing or behavior decisions should account for
solid tiles:

```dart
world.addSystem(AISystem(behaviors, lineOfSight: tileLineOfSight));
```

This keeps the core agent API independent of physics while letting a game opt
into tile occlusion explicitly.

## Ownership and boundaries

- Physics behavior depends on core ECS and world data. Core does not depend on
  this package.
- Physics is deterministic and pure Dart; it contains no Flutter or renderer
  dependency.
- `TileMap` and TMX document conversion remain core content contracts. Generic
  movement, collision resolution, raycasting, and pathfinding live here.
- Platformer policy (gravity tuning, jumps, ladders, character controls) stays
  in `zarvan_gameplay`.

## Links

- [Source and README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_physics)
- [API reference](../api-reference.md)
- [All packages](../packages.md)
