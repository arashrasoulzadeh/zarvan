import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

class _StepRigidBodySystem implements System {
  _StepRigidBodySystem(this.rigidWorld);
  final RigidBodyWorld2D rigidWorld;

  @override
  String get name => 'rigid_body_step';

  @override
  void update(World world, double dt) {
    rigidWorld.step(dt);
  }
}

void main() {
  test('RollbackSession rewinds and replays RigidBodyWorld2D identically', () {
    (World, RigidBodyWorld2D, RollbackSession) makeSim() {
      final world = World(width: 400, height: 400);
      registerCoreComponents(world);
      final entity = world.spawn();
      world.componentsOf<Position>().set(entity, Position(0, 0));

      final rigidWorld = RigidBodyWorld2D(leftBound: -500, rightBound: 500);
      rigidWorld.add(RigidBody2D(x: 0, y: 0, vx: 10, radius: 12));

      world.addSystem(_StepRigidBodySystem(rigidWorld));
      final session = RollbackSession(
        world: world,
        fixedDt: 1 / 60,
        extensions: [RigidBodyWorldSnapshotExtension(rigidWorld)],
        applyInputs: (w, inputs) {
          final p1 = inputs[1] ?? const {};
          final impulse = (p1['impulse'] as num?)?.toDouble() ?? 0.0;
          if (impulse != 0) {
            rigidWorld.bodies.first.applyImpulse(impulse, 0);
          }
        },
      );
      return (world, rigidWorld, session);
    }

    // Ground-truth run with known input at tick 2.
    final (_, truthRigid, truthSession) = makeSim();
    for (var t = 0; t < 6; t++) {
      truthSession.addInput(1, t, {'impulse': t == 2 ? 120.0 : 0.0});
      truthSession.advance([1]);
    }

    // Predicted run that misses the tick-2 impulse and reconciles later.
    final (predWorld, predRigid, predSession) = makeSim();
    for (var t = 0; t < 6; t++) {
      if (t != 2) predSession.addInput(1, t, {'impulse': 0.0});
      predSession.advance([1]);
    }
    expect(predRigid.bodies.first.x, isNot(closeTo(truthRigid.bodies.first.x, 1e-3)));

    predSession.addInput(1, 2, {'impulse': 120.0});
    final replayed = predSession.reconcile([1]);
    expect(replayed, 4);
    expect(predWorld.tick, 6);
    expect(predRigid.bodies.first.x, closeTo(truthRigid.bodies.first.x, 1e-9));
    expect(predRigid.bodies.first.vx, closeTo(truthRigid.bodies.first.vx, 1e-9));
  });

  test('WorldSnapshot JSON round-trips registered SnapshotExtensions', () {
    final world = World(width: 200, height: 200);
    registerCoreComponents(world);
    final rigid = RigidBodyWorld2D(leftBound: -100, rightBound: 100);
    rigid.add(RigidBody2D(x: 25, y: 10, vx: -40, radius: 8, friction: 0.4));
    final ext = RigidBodyWorldSnapshotExtension(rigid);

    final snap = WorldSnapshot.capture(world, extensions: [ext]);
    final restoredSnap = WorldSnapshot.fromJson(snap.toJson());

    rigid.bodies.first.x = -90;
    restoredSnap.restoreInto(world, extensions: [ext]);
    expect(rigid.bodies.first.x, closeTo(25, 1e-6));
    expect(rigid.bodies.first.vx, closeTo(-40, 1e-6));
    expect(rigid.bodies.first.friction, closeTo(0.4, 1e-6));
  });
}
