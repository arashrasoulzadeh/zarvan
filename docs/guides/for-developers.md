---
title: "For developers"
description: "Mental model, one-way package boundaries, complete headless simulation and test example with GameBuilder, and engine validation commands."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">DART DEVELOPERS · PURE-DART SIMULATION · ONE-WAY DAG</p>

# For developers

You write Dart gameplay systems on top of ZARVAN or contribute directly to the engine packages. This guide covers the ECS mental model, package boundaries, a complete headless simulation + test example, and the monorepo validation loop.
</div>

## Mental model in one minute

- A **`World`** holds entities (integer `EntityId`s), **components** (plain mutable data classes in sparse-set `ComponentStore<T>`s), and **systems** (small rules run in deterministic phase and insertion order).
- Systems talk through components and the **`EventBus`**, never by calling each other directly.
- Simulation is separate from presentation: `zarvan_core` and `zarvan_physics` are pure Dart; `zarvan_rendering` draws the world, while `zarvan_flutter` provides game lifecycle, input, audio, and platform services.
- Every simulation runs with an explicit `dt`, seeded `world.random` (`WorldRandom`), and ordered `world.systemOrder` — no wall-clock reads inside rules.

Read: [Concept](../concepts/concept.md) → [Architecture](../concepts/architecture.md) → [The ECS](../concepts/ecs.md) → [Writing games with less code](../concepts/authoring.md).

## Package boundary guide

Dependencies flow through an acyclic graph; arrows point from a dependency to its consumer. See the [package map](../packages.md) and `pubspec.yaml` files for details.

```mermaid
flowchart LR
    core[zarvan_core] --> physics[zarvan_physics]
    core --> rendering[zarvan_rendering]
    physics --> rendering
    core --> flutter[zarvan_flutter]
    physics --> flutter
    rendering --> flutter
    core --> gameplay[zarvan_gameplay]
    physics --> gameplay
    rendering --> gameplay
    flutter --> gameplay
    core --> tools[zarvan_tools]
    physics --> tools
    core --> studio[zarvan_studio]
    flutter --> studio
    gameplay --> studio
    ads[zarvan_ads]
    analytics[zarvan_analytics]
```

| Layer | Packages | Responsibility |
|---|---|---|
| Engine data and physics | `zarvan_core`, `zarvan_physics` | Deterministic simulation, world data, and reusable collision/movement; no Flutter dependency. |
| Rendering and shell | `zarvan_rendering`, `zarvan_flutter` | Shared drawing in Rendering; scene lifecycle, input, and audio in the Flutter shell. |
| Game features | `zarvan_gameplay` | Focused platformer, strategy, idle, quiz, factory-puzzle, and achievement libraries, including feature-specific systems, screens, and adapters. |
| Tools and Studio | `zarvan_tools`, `zarvan_studio` | CLI/agent tools reuse shared operations; Studio composes the layers for authoring. |
| Optional services | `zarvan_ads`, `zarvan_analytics` | Ads and analytics integrations stay optional. |

!!! warning
    Import documented public libraries. Anything under `lib/src/` is implementation detail.

## Complete headless simulation and test example

The example below uses `GameBuilder.create` (from `package:zarvan_core/zarvan_core.dart`) and `GameTester` (from `package:zarvan_core/zarvan_core_testing.dart`) to define a custom serializable `Energy` component, update it in a deterministic `System`, step with a fixed timestep, inspect `World.toJson()`, and assert behavior in `dart test` with zero Flutter dependency:

```dart
import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/zarvan_core_testing.dart';

/// Custom component: plain data with JSON serialization for saves and patches.
class Energy {
  double amount;
  Energy(this.amount);

  Map<String, dynamic> toJson() => {'amount': amount};

  factory Energy.fromJson(Map<String, dynamic> json) {
    final amount = (json['amount'] as num).toDouble();
    if (!amount.isFinite || amount < 0) {
      throw FormatException('Energy must be finite and non-negative.');
    }
    return Energy(amount);
  }
}

/// Optional schema so Studio and `zarvan lint` can inspect and validate Energy.
const energySchema = ComponentSchema('energy', [
  FieldSchema('amount', FieldType.double, min: 0, required: true),
]);

void registerEnergy(World world) {
  world.components.register<Energy>(
    'energy',
    (energy) => energy.toJson(),
    Energy.fromJson,
    schema: energySchema,
  );
}

/// Custom system: drains Energy over simulated time using `world.query2`.
class EnergyDrainSystem implements System {
  @override
  String get name => 'energyDrain';

  @override
  void update(World world, double dt) {
    for (final (id, _, energy) in world.query2<Position, Energy>()) {
      final next = energy.amount - dt * 2.0;
      energy.amount = next < 0 ? 0 : next;
      if (energy.amount == 0) {
        // Queue structural changes via world.commands rather than mutating
        // component membership mid-query.
        world.commands.remove<Velocity>(id);
      }
    }
  }
}

void main() {
  test('GameBuilder steps custom system and serializes World.toJson()', () {
    // 1. One-call headless simulation setup with fixed 60 Hz timestep.
    final game = GameBuilder.create(
      width: 320,
      height: 240,
      seed: 42,
      fixedStep: 1 / 60,
      register: [registerEnergy],
    );
    game.world.addSystem(EnergyDrainSystem(), phase: SystemPhase.postPhysics);

    // 2. Spawn an entity (Position and Velocity are non-const).
    final runner = game.spawn([
      Position(10, 20),
      Velocity(60, 0),
      Energy(1.0),
    ]);

    // 3. Step 0.5 seconds (30 fixed steps of 1/60s).
    final steps = game.update(0.5);
    expect(steps, 30);

    // Position moved by 60 * 0.5 = 30 units; Energy drained to 0 and Velocity removed.
    expect(game.world.getComponent<Position>(runner)!.x, closeTo(40, 1e-6));
    expect(game.world.getComponent<Energy>(runner)!.amount, closeTo(0, 1e-6));
    expect(game.world.hasComponent<Velocity>(runner), isFalse);

    // 4. Snapshot the full world as plain JSON.
    final snapshot = game.world.toJson();
    expect(snapshot['tick'], 30);
    final entities = snapshot['entities'] as List;
    expect(entities.single['components']['energy'], {'amount': 0.0});

    game.stop();
  });

  test('GameTester drives the same world deterministically', () {
    final tester = GameTester(
      width: 320,
      height: 240,
      seed: 42,
      register: [registerEnergy],
    );
    tester.world.addSystem(EnergyDrainSystem(), phase: SystemPhase.postPhysics);

    final runner = tester.world.spawnWith([
      Position(10, 20),
      Velocity(60, 0),
      Energy(1.0),
    ]);

    tester.advance(0.25);
    expect(tester.component<Energy>(runner).amount, closeTo(0.5, 1e-6));
    tester.expectHas<Velocity>(runner);

    tester.tickUntil(() => tester.component<Energy>(runner).amount == 0);
    tester.expectMissing<Velocity>(runner);
  });
}
```

!!! tip
    If you build a `World(...)` directly instead of calling `GameBuilder.create(...)`, call `registerCoreComponents(world)` before spawning built-in components or loading levels.

## Everyday recipes

| I want to… | Read |
|---|---|
| Add a kind of data to entities | [Custom component and system](../examples/custom-component-system.md), [The ECS](../concepts/ecs.md) |
| Add a rule that runs every tick | [The ECS](../concepts/ecs.md) (system order and `SystemPhase`) |
| React to something that happened | [Events](../reference/events.md) |
| Make an NPC decide things | [AI trees and state machines](../concepts/ai.md), [Custom Behavior](../examples/custom-behavior.md) |
| Save and load | [Save / load](../examples/save-load.md) |
| Test headless | `GameTester` in [Writing games with less code](../concepts/authoring.md) |
| Network a game | [Networking](../concepts/networking.md) |
| Tune performance | [Performance](../concepts/performance.md) |
| Diagnose nondeterminism | [Debug a deterministic replay](../examples/debug-deterministic-replay.md) |
| Add an agent-accessible engine operation | [Extend the operation registry](extending-operations.md) |

## Working on the engine

There is no root `pubspec.yaml` — always run Dart and Flutter tools inside each affected package directory and its downstream dependents:

```bash
git clone https://github.com/arashrasoulzadeh/zarvan.git && cd zarvan

# Pure-Dart packages (Dart ^3.9.0)
for pkg in zarvan_core zarvan_physics zarvan_tools zarvan_analytics; do
  (cd packages/$pkg && dart analyze --fatal-infos && dart test) || exit 1
done

# Flutter packages with tests (Dart ^3.9.0, plus ^3.10.8 for zarvan_studio)
for pkg in zarvan_rendering zarvan_flutter zarvan_gameplay zarvan_ads zarvan_studio; do
  (cd packages/$pkg && flutter analyze --fatal-infos && flutter test) || exit 1
done

# Flutter packages without a test/ directory (analyze only)
```

For the complete validation rules, `pubspec_overrides.yaml` monorepo wiring, and benchmark checks, read [CONTRIBUTING](../../CONTRIBUTING.md). Use public library exports, not internal `lib/src/` imports, when writing a game.

Rules that bite:

- A new component must be registered via `world.components.register<T>(...)` (and given a `ComponentSchema` where applicable) or it will not serialize in `World.toJson()` or validate in `zarvan lint` / Studio.
- Shared logic goes in one shared file (never duplicate physics math or serialization helpers across packages).
- Every public symbol gets a doc comment explaining *why*, and every behavior gets a test.
- Preserve deterministic simulation: fixed timestep, `world.random` (never `dart:math`'s unseeded `Random`), and explicit system ordering (`World.validateSystemOrder()`).

See [CONTRIBUTING](https://github.com/arashrasoulzadeh/zarvan/blob/main/CONTRIBUTING.md) and [Working on the docs](../contributing-docs.md). Design decisions are recorded as [ADRs](../adr/0001-hand-written-component-schemas.md).

## Next steps

- Deepen your ECS mastery with [The ECS](../concepts/ecs.md) and [Custom component and system](../examples/custom-component-system.md).
- Explore 9 packages and their public import URIs in the [API reference](../api-reference.md).
- Migrating older code? See [Migrating from `World.storeOf`](../migrating-from-storeof.md).
