---
title: "Authoring and debugging scoped variable rules in ZARVAN Studio"
description: "How ZARVAN Studio lets designers and developers define game, scene, and entity variables, wire rule hooks, and inspect live state changes during playtest without restarting."
date: "2026-12-26"
---

# Authoring and debugging scoped variable rules in ZARVAN Studio

Most 2D games accumulate small bits of gameplay state quickly: coin counters, unlocked doors, boss phases, dialog flags, and stamina timers. When those values live inside scattered Dart fields, designers cannot tweak them without editing code, and agents cannot inspect or mutate them predictably.

ZARVAN Studio solves this by exposing the engine's scoped variable store directly in the editor. You define variables, attach rules and hooks, and watch values change in real time while a playtest session is running.

## Choosing the right scope

Picking the wrong lifetime for a variable is one of the easiest bugs to introduce in a multi-scene game. Studio organizes variables into three scopes so the lifetime is explicit from the start:

| Scope | Lifetime | Stored in | Typical examples |
|---|---|---|---|
| **Game** | Survives scene transitions and persists with save files | Global save state | Total coins, unlocked levels, player preferences, meta progression |
| **Scene** | Resets when leaving the scene, captured in world snapshots | Active `World` | Wave number, puzzle levers, alert status, room timer |
| **Entity** | Lives and dies with one entity, captured in world snapshots | Entity record inside `World` | Door locked state, enemy rage meter, chest opened flag |

Keeping room puzzles in **scene** scope avoids stale flags leaking across levels, while putting progression in **game** scope ensures saves stay consistent without manual copying between scenes.

## Writing rules and inspecting live mutations

In Studio's variable editor, rules pair a variable trigger with clear conditions and actions. For example, a coin pickup increments a counter, and a door rule unlocks when that counter reaches a threshold. Because rules are declarative data rather than hidden closures inside a widget tree, both humans and automated tools can read, diff, and validate them before running the game.

During playtest, Studio surfaces live updates as rules fire. That makes three common debugging checks straightforward:

1. **Confirming scope:** verify that reloading a scene resets scene and entity variables while leaving game-scoped values intact.
2. **Catching feedback loops:** spot rules that trigger each other unexpectedly inside a single tick.
3. **Verifying persistence:** confirm that save/restore brings back the exact expected state on `WorldSnapshot` boundaries.

## Practical tip for agent-driven projects

If you use coding agents through MCP or the CLI, keep variable names descriptive and scoped consistently (for example `door_main_locked` or `coins_collected`). Clear naming lets an agent discover the live contract quickly instead of guessing internal Dart field names.

For a step-by-step coin pickup and door example, read the [complete scoped variable store walkthrough](scoped-variable-store.md). For panel layouts, keyboard shortcuts, and editor limits, see the [Studio user guide](../../docs/studio/user-guide.md).

## Common mistakes to avoid

- **Over-promoting scene state to game scope:** room timers and puzzle levers should stay in **scene** scope so reloading a level always starts clean.
- **Ambiguous variable names:** prefer descriptive, prefixed names so both teammates and MCP agents can identify ownership at a glance.
