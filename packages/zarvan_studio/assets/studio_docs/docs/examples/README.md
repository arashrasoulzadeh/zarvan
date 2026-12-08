---
title: "Examples"
description: "Focused, copy-pasteable ZARVAN recipes across gameplay, turn-based strategy and AI, ECS extensions, and save/replay."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">COPYABLE RECIPES · VERIFIED SIGNATURES</p>

# Examples

Focused, copy-pasteable recipes. Each solves one concrete problem, states what to watch out for, and maps directly to public ZARVAN package exports.
</div>

**How these are verified:** the *turn-based* recipes are executed by
`packages/zarvan_gameplay/test/doc_examples_test.dart`; the custom-component recipe has `packages/zarvan_core/test/custom_component_docs_test.dart`; core pickups/doors/waves and NPC dialogue have `packages/zarvan_core/test/doc_examples_pickups_test.dart` and `packages/zarvan_core/test/doc_examples_talk_to_npc_test.dart`; and the quiz app tutorial has `packages/zarvan_gameplay/test/tutorial_app_docs_test.dart`. Other examples are checked against current signatures by hand. This repo ships no runnable sample app on purpose (see [CLAUDE.md](https://github.com/arashrasoulzadeh/zarvan/blob/main/CLAUDE.md)) — drop snippets into a `Scene.populate` in a project made by `zarvan create`.

## Gameplay &amp; Action

| Recipe | Key APIs | Verification | You learn |
|---|---|---|---|
| [Spawn an enemy with patrol AI](spawn-enemy-with-patrol-ai.md) | `spawnEnemy`, `PatrolBehavior`, `BehaviorRegistry` | Signature-checked | Wiring a patrol enemy into a platformer scene |
| [Add a health bar](health-bar.md) | `spawnHealthHudBar`, `Health` | Signature-checked | World-space vs screen-space HUD bars |
| [Pickups, doors, patrols and waves](pickups-doors-waves.md) | `world.findNear`, `EntityTags`, `world.commands`, `EventBus` | `doc_examples_pickups_test.dart` | Tag-based coin pickups, key/door events, patrols, and enemy waves |
| [Animation frame events](animation-events.md) | `AnimationClip`, `AnimationSystem`, `AnimationFrameEvent` | Signature-checked | Triggering SFX, hitboxes, screen shake, and particles on specific frames |
| [Talk to an NPC](talk-to-npc.md) | `DialogueRunner`, `world.find`, proximity, choice events | `doc_examples_talk_to_npc_test.dart` | Connecting data-driven dialogue graphs to gameplay triggers |

## Strategy &amp; AI

| Recipe | Key APIs | Verification | You learn |
|---|---|---|---|
| [Write your own turn-based AI](custom-turn-ai.md) | `TurnAI`, `submitOrder`, `canSee` | `doc_examples_test.dart` | Fog-aware targeting, action-point limits, and how turns end |
| [Fog of war with walls](fog-of-war.md) | `FogOfWar`, `blocksSight`, `canSee`, `VisionSystem` | `doc_examples_test.dart` | Line-of-sight blockers and per-team visibility filtering |
| [Show where a unit can move](move-range-overlay.md) | `GridNavigator.reachable`, `GridPosition` | `doc_examples_test.dart` | Computing movement budgets around blockers and painting overlays |
| [Custom Behavior](custom-behavior.md) | `Behavior`, `WorldView`, `Action` | Signature-checked | The `WorldView` → `Action` contract for bosses, bots, and scripted actors |

## Extending ECS

| Recipe | Key APIs | Verification | You learn |
|---|---|---|---|
| [Custom component and system](custom-component-system.md) | `ComponentSchema`, `world.components.register`, `world.checkPatch` | `custom_component_docs_test.dart` | JSON registration, schema validation, strict patching, and headless Dart testing |

## Save / Replay

| Recipe | Key APIs | Verification | You learn |
|---|---|---|---|
| [Save / load](save-load.md) | `SaveGame.save`, `SaveGame.load`, `SaveGame.restoreStep` | Signature-checked | Named save slots, `GameState` envelopes, versioning, and migration |
| [Save and restore a turn-based game](save-restore-turn-game.md) | `World.toJson`, `World.applyPatch` | `doc_examples_test.dart` | Full-world JSON snapshots and the `applyPatch` ordering catch |
| [Debug a deterministic replay](debug-deterministic-replay.md) | `World.step`, `World.toJson`, input capture | Signature-checked | Locating the first divergent tick, input capture, and snapshot limits |

## Starter simulation loop

A minimal pure-Dart ECS loop you can run in a `dart test` or adapt inside `Scene.populate` (without Flutter dependencies):

```dart
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  final world = World(width: 800, height: 480);
  registerCoreComponents(world);
  world.addSystem(MovementSystem());

  final player = world.spawnWith([
    Position(100, 120),
    Velocity(60, 0),
  ]);

  // Step 10 fixed 60 Hz ticks (simulation stays independent of Flutter).
  for (var i = 0; i < 10; i++) {
    world.step(1 / 60);
  }

  final pos = world.getComponent<Position>(player)!;
  print('Player at (${pos.x.toStringAsFixed(1)}, ${pos.y.toStringAsFixed(1)})');
}
```

In a Flutter game created with `zarvan create`, `GameRunner` already registers core and Flutter components before calling `Scene.populate(world, scenes, state)`, so you only add systems and spawn entities there.

!!! tip "Watch out for non-const components"
    Never prefix `Position`, `Velocity`, or `Collider` with `const` — their constructors are not `const` because components hold mutable simulation state.

## Next steps

- [Getting started](../getting-started.md) — install `zarvan_tools` and generate a starter project
- [Tutorials](README.md) — end-to-end walkthroughs if you want a full game rather than a single snippet
- [ECS concept](../concepts/ecs.md) — understand entity IDs, component stores, and deterministic system ordering
- [Cheat sheet](../reference/cheatsheet.md) — the most common ZARVAN calls on one page
