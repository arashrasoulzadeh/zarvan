import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  test('Shape cubicBezier and texturedPolygon serialize and paint cleanly', () async {
    final bezier = Shape(
      kind: ShapeKind.cubicBezier,
      strokeWidth: 3,
      points: const [-20, 0, -10, -20, 10, 20, 20, 0],
      colorArgb: 0xFF00FFAA,
    );
    final restoredBezier = Shape.fromJson(bezier.toJson());
    expect(restoredBezier.kind, ShapeKind.cubicBezier);
    expect(restoredBezier.points, hasLength(8));

    final texPoly = Shape(
      kind: ShapeKind.texturedPolygon,
      points: const [-10, -10, 10, -10, 10, 10, -10, 10],
      uvs: const [0, 0, 1, 0, 1, 1, 0, 1],
      textureAssetId: 'crate',
    );
    final restoredPoly = Shape.fromJson(texPoly.toJson());
    expect(restoredPoly.kind, ShapeKind.texturedPolygon);
    expect(restoredPoly.uvs, hasLength(8));
    expect(restoredPoly.textureAssetId, 'crate');

    final vp = SubViewport(width: 64, height: 64);
    final tex = await vp.render((canvas, size) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFFFFFFF),
      );
    });
    await vp.render((canvas, size) {
      paintShape(canvas, bezier, const Offset(32, 32), 1.0);
      paintShape(canvas, texPoly, const Offset(32, 32), 1.0, texture: tex);
    });
    vp.dispose();
  });

  test('Particle colorRamp interpolates ARGB stops across lifetime', () {
    final p = Particle(
      lifetime: 1.0,
      colorRamp: const [0xFFFF0000, 0xFF0000FF],
    );
    expect(p.resolvedColorArgb, 0xFFFF0000);
    p.age = 0.5;
    final mid = p.resolvedColorArgb;
    expect(((mid >> 16) & 0xFF), inInclusiveRange(125, 130));
    expect((mid & 0xFF), inInclusiveRange(125, 130));
    p.age = 1.0;
    expect(p.resolvedColorArgb, 0xFF0000FF);
  });

  test('ParticleSystem records trails and triggers subEmitterOnDeath', () {
    final world = World(width: 400, height: 400);
    registerCoreComponents(world);
    registerRenderingComponents(world);
    world.addSystem(ParticleSystem());

    final emitterEntity = world.spawn();
    world.componentsOf<Position>().set(emitterEntity, Position(10, 20));
    world.componentsOf<ParticleEmitter>().set(
      emitterEntity,
      ParticleEmitter(
        burstCount: 1,
        lifetimeMin: 0.1,
        lifetimeMax: 0.1,
        trailEnabled: true,
        trailLength: 3,
        subEmitterOnDeath: ParticleEmitter(
          burstCount: 2,
          lifetimeMin: 1.0,
          lifetimeMax: 1.0,
        ),
      ),
    );

    world.step(0.05);
    final particles = world.componentsOf<Particle>();
    expect(particles.length, 1);
    expect(particles.denseAt(0).trailPoints, hasLength(1));

    world.step(0.1);
    // Parent died and spawned 2 sub-emitter particles.
    expect(particles.length, 2);
  });

  test('Particle trail ring-buffer wraps cleanly without growing past trailLength', () {
    final world = World(width: 400, height: 400);
    registerCoreComponents(world);
    registerRenderingComponents(world);
    world.addSystem(ParticleSystem());

    final e = world.spawn();
    world.componentsOf<Position>().set(e, Position(0, 0));
    world.componentsOf<Velocity>().set(e, Velocity(10, 0));
    world.componentsOf<Particle>().set(
      e,
      Particle(
        lifetime: 10.0,
        trailEnabled: true,
        trailLength: 3,
        trailPoints: <(double, double)>[],
      ),
    );
    for (var i = 0; i < 6; i++) {
      world.componentsOf<Position>().get(e)!.x = i * 10.0;
      world.step(0.016);
    }
    final p = world.componentsOf<Particle>().get(e)!;
    expect(p.trailPoints, hasLength(3));
    expect(p.trailWriteIndex, 0);
  });
}
