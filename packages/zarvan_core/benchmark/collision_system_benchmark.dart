import 'package:benchmark_harness/benchmark_harness.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

/// `CollisionSystem`'s cost scales with both entity count and density
/// (entities per spatial-hash cell) — this benchmark packs entities
/// into a fixed-size world so density goes up with `entityCount`,
/// exercising the pair-finding broad-phase under real crowding instead
/// of the sparse case `WorldStepBenchmark` implicitly tests.
///
/// The world is sized to the layout on purpose: `MovementSystem` clamps
/// entities into the world, so a world narrower than the grid piled thousands
/// of them onto one edge column and measured a pathological stack (5,000
/// entities took ~270x longer than 1,000) instead of a dense but spread-out
/// crowd.
class CollisionSystemBenchmark extends BenchmarkBase {
  final int entityCount;
  late World world;

  CollisionSystemBenchmark(this.entityCount)
    : super('CollisionSystem(n=$entityCount, packed)');

  @override
  void setup() {
    final perRow = (entityCount > 0) ? (entityCount / 10).ceil() : 1;
    world = World(width: perRow * 8.0 + 8, height: 1000);
    registerCoreComponents(world);
    world.addSystem(MovementSystem());
    world.addSystem(CollisionSystem());

    for (var i = 0; i < entityCount; i++) {
      final id = world.spawn();
      final x = (i % perRow) * 8.0;
      final y = (i ~/ perRow) * 8.0;
      world.componentsOf<Position>().set(id, Position(x, y));
      world.componentsOf<Velocity>().set(
        id,
        Velocity((i.isEven ? 1 : -1) * 5.0, 0),
      );
      world.componentsOf<Collider>().set(id, Collider(4));
    }
  }

  // One run() per measurement, so the reported RunTime is per call, not
  // per the harness default of ten.
  @override
  void exercise() => run();

  @override
  void run() => world.step(0.016);
}

void main() {
  for (final n in [100, 1000, 5000]) {
    CollisionSystemBenchmark(n).report();
  }
}
