---
title: "Tweens and particles"
description: "Use ZARVAN's pure-Dart Tween and TweenSystem plus renderer-owned ParticleEmitter, ParticleSystem, ParticleForces, and ParticlePresets for deterministic, serializable effects."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_RENDERING · DETERMINISTIC · SERIALIZABLE · ECS</p>

# Tweens and particles

Tweens are generic Core ECS values. Particles are rendering components driven by deterministic systems; their state serializes with the world. The samples below are verified by `packages/zarvan_rendering/test/doc_examples_effects_test.dart`.
</div>

## Tweens

Import `zarvan_core` for `Tween` and `TweenSystem`; particle examples use `zarvan_rendering`.

A `Tween` interpolates a single `double` from `from` to `to` over `duration`
seconds using an `EasingType`. By design, `Tween` is purely a value holder — it
does not write into another component itself. Read `tween.value` in a `System`
(or UI binding) to drive alpha, scale, offset, or camera shake while
`TweenSystem` advances `elapsed` on each step.

```dart
world.addSystem(TweenSystem());

final fade = world.spawn();
world.componentsOf<Tween>().set(
  fade,
  Tween(from: 1, to: 0, duration: 2, easing: EasingType.easeOutQuad),
);

world.events.on<TweenCompleteEvent>((e) => print('${e.entity} finished'));
```

### Applying a tween value in a system

Pair a `Tween` with any target component — for example, bobbing an entity's
`Position` with a `pingPong` tween:

```dart
class BobbingSystem implements System {
  BobbingSystem(this.target, this.tweenEntity);
  final EntityId target;
  final EntityId tweenEntity;

  @override
  String get name => 'bobbing';

  @override
  void update(World world, double dt) {
    final tween = world.componentsOf<Tween>().get(tweenEntity);
    final pos = world.componentsOf<Position>().get(target);
    if (tween == null || pos == null) return;
    world.componentsOf<Position>().set(target, Position(pos.x, tween.value));
  }
}

world.addSystem(TweenSystem());
final bob = world.spawn();
world.componentsOf<Tween>().set(
  bob,
  Tween(
    from: 100,
    to: 112,
    duration: 0.8,
    pingPong: true,
    easing: EasingType.easeInOutQuad,
  ),
);
world.addSystem(BobbingSystem(coinId, bob));
```

- A plain tween stops at `to`, sets `isComplete` to `true`, and emits `TweenCompleteEvent` **once**.
- `loop: true` wraps `elapsed` back to `0` (`from` → `to`, repeat).
- `pingPong: true` toggles `reversed` at each end (`from` ↔ `to`). If both `loop` and `pingPong` are `true`, `pingPong` wins. Neither ever completes (`isComplete` stays `false`).
- Both `elapsed` and `reversed` serialize to JSON, so saved worlds resume mid-animation.

### Easing and timing reference

`EasingType` is a plain enum (not a Dart closure) so `Tween` stays JSON-serializable. You can also evaluate any curve directly with `easing.apply(t)`:

| `EasingType` | Formula ($t \in [0, 1]$) | Motion profile | Best used for |
|---|---|---|---|
| `EasingType.linear` | $t$ | Constant velocity | Progress bars, rotating gears, steady scrolling |
| `EasingType.easeInQuad` | $t^2$ | Starts slow, accelerates | Falling objects, UI leaving the screen |
| `EasingType.easeOutQuad` | $t(2 - t)$ | Starts fast, decelerates | Damage popups, menu entrances, fade-outs |
| `EasingType.easeInOutQuad` | $2t^2$ ($t < 0.5$), $-1 + (4 - 2t)t$ ($t \ge 0.5$) | Smooth acceleration and deceleration | Camera pans, floating platforms, bobbing props |

## Particles

A `ParticleEmitter` attached to an entity with a `Position` spawns `Particle`
entities (each carrying `Position`, `Velocity`, and `Particle`); `ParticleSystem`
emits, applies forces, follows emitters, ages, and destroys expired particles.
Register `MovementSystem()` alongside `ParticleSystem` so spawned particles
actually move by their assigned `Velocity`.

```dart
world.addSystem(ParticleSystem(random: Random(1)));   // seed it for reproducible effects
world.addSystem(MovementSystem());                    // integrates Particle Velocity

final fire = world.spawn();
world.componentsOf<Position>().set(fire, Position(100, 100));
world.componentsOf<ParticleEmitter>().set(
  fire,
  ParticleEmitter(burstCount: 20, lifetimeMin: 0.5, lifetimeMax: 0.5),
);
```

### Emission modes, shapes, and presets

- **`burstCount`** spawns that many particles on the next step and resets to `0` — set it again to fire another burst.
- **`rate`** spawns continuously per second (fractional remainder accumulates in `accumulator`, so `30/s` at 60 fps emits cleanly every other frame).
- **Ramps:** each particle gets a random speed (`speedMin..speedMax`), angle (`angleMin..angleMax` radians), and lifetime (`lifetimeMin..lifetimeMax`), ramping linearly between `startScale`/`endScale` and `startAlpha`/`endAlpha`.
- **`followEmitter: true`** pulls spawned particles toward the emitter entity's `Position` each tick.

| `EmissionShape` | Required fields | Spawn distribution |
|---|---|---|
| `EmissionShape.point` | *(none)* | Exact emitter `Position` (default). |
| `EmissionShape.circle` | `emissionRadius` | Uniform angle $0..2\pi$ and radius $0..\text{emissionRadius}$. |
| `EmissionShape.rect` | `emissionHalfWidth`, `emissionHalfHeight` | Rectangle centered at emitter `Position`. |
| `EmissionShape.edge` | `edgeStartX/Y`, `edgeEndX/Y` | Line segment relative to emitter `Position`. |

For common effects without filling in twenty fields, use `ParticlePresets`:

```dart
final hit = world.spawn();
world.componentsOf<Position>().set(hit, Position(240, 120));
world.componentsOf<ParticleEmitter>().set(hit, ParticlePresets.sparks());
```

| Preset | `burstCount` / `rate` | Default `colorArgb` | Use case |
|---|---|---|---|
| `ParticlePresets.explosion()` | `burstCount: 40` | `0xFFFFA030` | Radial blast fading rapidly |
| `ParticlePresets.sparks()` | `burstCount: 12` | `0xFFFFE070` | Upward impact or ricochet spray |
| `ParticlePresets.smoke()` | `rate: 12` | `0xFF8A8A8A` | Continuous rising plume that grows and fades |
| `ParticlePresets.dust()` | `burstCount: 8` | `0xFFC8B89A` | Small landing or footstep puff |

### Force fields (`ParticleForces`)

Attach `ParticleForces` to any entity with a `Position` to bend nearby particles
via wind, attractors (`strength > 0`), or repellers (`strength < 0`):

```dart
final wind = world.spawn();
world.componentsOf<Position>().set(wind, Position(0, 0));
world.componentsOf<ParticleForces>().set(
  wind,
  ParticleForces(isWind: true, windDirection: 0, strength: 120),
);
```

### Reproducibility and rendering

- `ParticleSystem()` defaults to `Random(0)` so replays, snapshots, and headless tests produce identical particles. Pass `ParticleSystem(random: Random(seed))` for distinct seeds or `Random()` when visuals should vary across runs.
- `zarvan_flutter` draws particles inside `EngineView` (honoring `Particle.scale`, `Particle.alpha`, `Particle.colorArgb`, `Particle.zIndex`, and optional `Sprite`). The simulation itself stays pure Dart.

## Performance tips

- **Cap `rate * lifetimeMax`:** every live particle is a full entity in `world.toJson()`, `MovementSystem`, and `ParticleSystem`. Keep steady-state emitters bounded (for example, `rate: 20` with `lifetimeMax: 0.8` averages ~16 entities).
- **Share `zIndex` values:** particles using a `Sprite` batch together cleanly when they share an atlas and `zIndex`.
- **Clean up spent one-shot emitters:** if an entity only existed to fire a `ParticlePresets.explosion()` burst, destroy the emitter entity once `burstCount` has reset to `0` (or reuse it).
- **Avoid unnecessary force fields:** `ParticleSystem` skips force calculations entirely when `world.componentsOf<ParticleForces>().length == 0`.
- **Measure with the built-in benchmark:** run `dart run benchmark/particle_system_benchmark.dart` inside `packages/zarvan_rendering` to profile emission and aging throughput.

## Next steps

- [Cinematics and scene transitions](cinematics.md)
- [Rendering](rendering.md)
- [Performance](performance.md)
- [`zarvan_core` README](../../packages/zarvan_core/README.md)
