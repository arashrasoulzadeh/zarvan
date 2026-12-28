import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

void main() {
  group('Joint & JointSystem', () {
    test('all JointKind variants serialize and step cleanly', () {
      final world = World(width: 400, height: 400);
      registerCoreComponents(world);
      registerPhysicsComponents(world);
      final sys = JointSystem();

      final anchor = world.spawn();
      world.componentsOf<Position>().set(anchor, Position(100, 100));
      world.componentsOf<Velocity>().set(anchor, Velocity(10, 0));

      for (final kind in JointKind.values) {
        final e = world.spawn();
        world.componentsOf<Position>().set(e, Position(180, 140));
        world.componentsOf<Velocity>().set(e, Velocity(5, -5));
        final joint = Joint(
          kind: kind,
          other: kind == JointKind.pulley ? null : anchor,
          anchorX: 200,
          anchorY: 100,
          length: 50,
          stiffness: 40,
          damping: 4,
          axisX: 1,
          axisY: 0,
          minAngle: -0.5,
          maxAngle: 0.5,
          minTranslation: -20,
          maxTranslation: 20,
          motorSpeed: 2,
          maxMotorForce: 10,
          gearRatio: 0.5,
          pulleyAnchorAX: 50,
          pulleyAnchorAY: 100,
          pulleyTotalLength: 100,
        );
        final back = Joint.fromJson(joint.toJson());
        expect(back.kind, kind);
        expect(back.gearRatio, 0.5);
        world.componentsOf<Joint>().set(e, joint);
      }

      sys.update(world, 1 / 60);
      sys.update(world, 1 / 60);

      // Breaking joint removes component
      final br = world.spawn();
      world.componentsOf<Position>().set(br, Position(300, 300));
      world.componentsOf<Joint>().set(
        br,
        Joint(kind: JointKind.spring, anchorX: 0, anchorY: 0, breakDistance: 10),
      );
      sys.update(world, 1 / 60);
      expect(world.componentsOf<Joint>().get(br), isNull);
    });
  });
}
