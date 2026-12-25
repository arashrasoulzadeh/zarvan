# zarvan_physics

Reusable deterministic 2D collision, movement, tile, navigation, and spatial
systems for ZARVAN. Physics behavior depends on the ECS and serializable world
data from `zarvan_core`; it has no Flutter dependency.

Import the public library:

```dart
import 'package:zarvan_physics/zarvan_physics.dart';
```

`Position`, `Velocity`, `Collider`, and `TileMap` remain shared world data
contracts in `zarvan_core`. Tiled TMX conversion also stays with core content
formats. Register the shared components with
`registerCoreComponents`; install physics systems explicitly with
`installPhysicsSystems`.

For dynamic tether/ribbon, loop geometry, and impulse-based circular
rigid-body simulations, use `VerletRope`, `PhysicsForce` (`GravityForce`,
`FluidDragForce`, `WindForce`, `VortexForce`), `segmentIntersection2D`,
`pointInClosedTrail2D`, `RigidBody2D`, and `RigidBodyWorld2D`.
