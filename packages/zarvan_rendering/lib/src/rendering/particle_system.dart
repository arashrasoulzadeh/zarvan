import 'dart:math';

import 'particle.dart';
import 'particle_emitter.dart';
import 'particle_forces.dart';
import 'package:zarvan_core/zarvan_core.dart';

/// Spawns particles from every `ParticleEmitter` (continuous `rate` and
/// one-shot `burstCount`), then ages and destroys every `Particle`
/// whose lifetime has elapsed. Relies on `MovementSystem` (also
/// registered by you, same as any other system) to actually move
/// spawned particles by the `Velocity` this system gives them —
/// deliberately not duplicated here.
///
/// Handles:
/// - Multiple emission shapes (point, circle, rect, edge)
/// - Force fields (attractors/repellers, wind)
/// - Particles that follow their emitter entity
/// - TileMap collision (via zarvan_gameplay's extension)
///
/// Defaults to a fixed seed so two runs of the same world produce identical
/// particles (replays, snapshots and headless tests agree). Pass a differently
/// seeded [random] when visuals should vary between runs.
class ParticleSystem implements System {
  final Random random;
  final List<double> _windX = [];
  final List<double> _windY = [];
  final List<Position?> _forcePosList = [];
  final List<EntityId> _expiredScratch = [];

  ParticleSystem({Random? random}) : random = random ?? Random(0);

  @override
  String get name => 'particle';

  @override
  void update(World world, double dt) {
    _emit(world, dt);
    _applyForces(world, dt);
    _followEmitters(world, dt);
    _age(world, dt);
  }

  void _emit(World world, double dt) {
    final emitters = world.componentsOf<ParticleEmitter>();
    if (emitters.length == 0) return;
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    final particles = world.componentsOf<Particle>();

    for (var i = 0; i < emitters.length; i++) {
      final entity = emitters.entityAt(i);
      final emitter = emitters.denseAt(i);
      final origin = positions.get(entity);
      if (origin == null) continue;

      var toSpawn = emitter.burstCount;
      emitter.burstCount = 0;

      if (emitter.rate > 0) {
        emitter.accumulator += emitter.rate * dt;
        final whole = emitter.accumulator.floor();
        if (whole > 0) {
          toSpawn += whole;
          emitter.accumulator -= whole;
        }
      }

      for (var n = 0; n < toSpawn; n++) {
        _spawnParticle(
          world,
          positions,
          velocities,
          particles,
          emitter,
          origin,
          entity,
        );
      }
    }
  }

  void _spawnParticle(
    World world,
    ComponentStore<Position> positions,
    ComponentStore<Velocity> velocities,
    ComponentStore<Particle> particles,
    ParticleEmitter emitter,
    Position origin,
    EntityId emitterEntityId,
  ) {
    double spawnX = origin.x;
    double spawnY = origin.y;

    switch (emitter.emissionShape) {
      case EmissionShape.circle:
        if (emitter.emissionRadius > 0) {
          final angle = _randomBetween(0, 2 * pi);
          final radius = _randomBetween(0, emitter.emissionRadius);
          spawnX += cos(angle) * radius;
          spawnY += sin(angle) * radius;
        }
        break;
      case EmissionShape.rect:
        if (emitter.emissionHalfWidth > 0 || emitter.emissionHalfHeight > 0) {
          spawnX += _randomBetween(
            -emitter.emissionHalfWidth,
            emitter.emissionHalfWidth,
          );
          spawnY += _randomBetween(
            -emitter.emissionHalfHeight,
            emitter.emissionHalfHeight,
          );
        }
        break;
      case EmissionShape.edge:
        final t = _randomBetween(0, 1);
        spawnX +=
            emitter.edgeStartX + (emitter.edgeEndX - emitter.edgeStartX) * t;
        spawnY +=
            emitter.edgeStartY + (emitter.edgeEndY - emitter.edgeStartY) * t;
        break;
      case EmissionShape.point:
        break;
    }

    final angle = _randomBetween(emitter.angleMin, emitter.angleMax);
    final speed = _randomBetween(emitter.speedMin, emitter.speedMax);
    final lifetime = _randomBetween(emitter.lifetimeMin, emitter.lifetimeMax);

    final id = world.spawn();
    positions.set(id, Position(spawnX, spawnY));
    velocities.set(id, Velocity(cos(angle) * speed, sin(angle) * speed));
    particles.set(
      id,
      Particle(
          lifetime: lifetime,
          startScale: emitter.startScale,
          endScale: emitter.endScale,
          startAlpha: emitter.startAlpha,
          endAlpha: emitter.endAlpha,
          colorArgb: emitter.colorArgb,
          zIndex: emitter.zIndex,
          colorRamp: emitter.colorRamp,
          textureAssetId: emitter.textureAssetId,
          textureRegion: emitter.textureRegion,
          trailEnabled: emitter.trailEnabled,
          trailLength: emitter.trailLength,
          trailPoints: emitter.trailEnabled ? <(double, double)>[] : null,
          subEmitterOnDeath: emitter.subEmitterOnDeath,
        )
        ..followEmitter = emitter.followEmitter
        ..emitterEntityId = emitter.followEmitter ? emitterEntityId : null,
    );
  }

  void _applyForces(World world, double dt) {
    final forces = world.componentsOf<ParticleForces>();
    if (forces.length == 0) return;

    final particles = world.componentsOf<Particle>();
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();

    final forceCount = forces.length;
    while (_windX.length < forceCount) {
      _windX.add(0.0);
      _windY.add(0.0);
      _forcePosList.add(null);
    }
    final windX = _windX;
    final windY = _windY;
    final forcePosList = _forcePosList;
    for (var j = 0; j < forceCount; j++) {
      final force = forces.denseAt(j);
      final fp = positions.get(forces.entityAt(j));
      forcePosList[j] = fp;
      if (force.isWind && fp != null) {
        final accel = force.strength * dt;
        windX[j] = cos(force.windDirection) * accel;
        windY[j] = sin(force.windDirection) * accel;
      } else {
        windX[j] = 0.0;
        windY[j] = 0.0;
      }
    }

    for (var i = 0; i < particles.length; i++) {
      final entity = particles.entityAt(i);
      final pos = positions.get(entity);
      final vel = velocities.get(entity);
      if (pos == null || vel == null) continue;

      for (var j = 0; j < forceCount; j++) {
        final forcePos = forcePosList[j];
        if (forcePos == null) continue;
        final force = forces.denseAt(j);

        if (force.isWind) {
          vel.x += windX[j];
          vel.y += windY[j];
        } else {
          final dx = forcePos.x - pos.x;
          final dy = forcePos.y - pos.y;
          final distSq = dx * dx + dy * dy;
          final radiusSq = force.radius * force.radius;

          if (distSq > radiusSq) continue;

          final dist = sqrt(distSq);
          if (dist == 0) continue;

          final falloff = 1.0 - pow(dist / force.radius, force.falloffExponent);
          final fx = (dx / dist) * force.strength * falloff * dt;
          final fy = (dy / dist) * force.strength * falloff * dt;

          vel.x += fx;
          vel.y += fy;
        }
      }
    }
  }

  void _followEmitters(World world, double dt) {
    final particles = world.componentsOf<Particle>();
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();

    for (var i = 0; i < particles.length; i++) {
      final particle = particles.denseAt(i);
      if (!particle.followEmitter || particle.emitterEntityId == null) continue;

      final emitterPos = positions.get(particle.emitterEntityId!);
      if (emitterPos == null) continue;

      final entity = particles.entityAt(i);
      final particlePos = positions.get(entity);
      final velocity = velocities.get(entity);
      if (particlePos == null || velocity == null) continue;

      final dx = emitterPos.x - particlePos.x;
      final dy = emitterPos.y - particlePos.y;
      final distSq = dx * dx + dy * dy;

      if (distSq < 0.01) continue;

      const followStrength = 50.0;
      velocity.x += dx * followStrength * dt;
      velocity.y += dy * followStrength * dt;
    }
  }

  double _randomBetween(double min, double max) =>
      max <= min ? min : min + random.nextDouble() * (max - min);

  void _age(World world, double dt) {
    final particles = world.componentsOf<Particle>();
    if (particles.length == 0) return;
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    final expired = _expiredScratch..clear();
    for (var i = 0; i < particles.length; i++) {
      final entity = particles.entityAt(i);
      final particle = particles.denseAt(i);
      particle.age += dt;
      if (particle.trailEnabled && particle.trailLength > 0) {
        final pos = positions.get(entity);
        final trail = particle.trailPoints;
        if (pos != null && trail != null) {
          if (trail.length < particle.trailLength) {
            trail.add((pos.x, pos.y));
          } else {
            trail[particle.trailWriteIndex] = (pos.x, pos.y);
            particle.trailWriteIndex =
                (particle.trailWriteIndex + 1) % particle.trailLength;
          }
        }
      }
      if (particle.isExpired) expired.add(entity);
    }
    if (expired.isEmpty) return;
    for (var i = 0; i < expired.length; i++) {
      final id = expired[i];
      final particle = particles.get(id);
      final sub = particle?.subEmitterOnDeath;
      final deathPos = sub == null ? null : positions.get(id);
      if (sub != null && deathPos != null && sub.burstCount > 0) {
        final origin = Position(deathPos.x, deathPos.y);
        for (var n = 0; n < sub.burstCount; n++) {
          _spawnParticle(world, positions, velocities, particles, sub, origin, id);
        }
      }
      world.destroy(id);
    }
  }
}
