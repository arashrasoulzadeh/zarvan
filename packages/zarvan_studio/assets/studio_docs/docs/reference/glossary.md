---
title: "Glossary"
description: "Authoritative glossary of ZARVAN engine, ECS, simulation, turn-based strategy, asset, build, database, API, and Studio terms with exact Dart type mappings."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">REFERENCE · CORE · API · ASSETS · BUILD · STUDIO</p>

# Glossary

Terminology used across ZARVAN's pure-Dart simulation, Flutter runtime,
agent operation surface, asset/build tooling, and desktop Studio workspace,
mapped to concrete Dart types and packages.
</div>

## Core ECS and simulation

| Term | Meaning | Dart type / package | See |
|---|---|---|---|
| **ECS (Entity-Component-System)** | ZARVAN's simulation architecture separating entity IDs, plain-data components, and ordered update systems without Flutter dependencies. | `World`, `EntityId`, `ComponentStore`, `System` (`zarvan_core`) | [The ECS](../concepts/ecs.md) |
| **World** | Simulation root owning all `ComponentStore`s, `ComponentRegistry`, `EventBus`, `WorldRandom`, `System` list, and fixed-step `tick` counter. | `World` (`zarvan_core`) | [The ECS](../concepts/ecs.md) |
| **Entity** | Plain integer identifier (`typedef EntityId = int`). Owns no data or methods itself; components are keyed under it. | `EntityId`, `EntityManager` (`zarvan_core`) | [The ECS](../concepts/ecs.md) |
| **Component** | Plain, JSON-serializable data attached to an entity and registered by name for `Level.loadInto`, `World.toJson`, and patches. | `ComponentRegistry` (`zarvan_core`) | [Components](components.md) |
| **System** | One unit of simulation logic executed in phase and registration order on each `World.step(dt)`. | `System`, `SystemPhase`, `SystemGroup` (`zarvan_core`) | [The ECS](../concepts/ecs.md) |
| **Tick** | One discrete simulation step (`World.step(dt)`). Increments `world.tick` and stores `world.deltaTime`. | `World.tick`, `World.step` (`zarvan_core`) | [The ECS](../concepts/ecs.md) |
| **Fixed timestep** | Advancing simulation in equal `dt` increments regardless of display refresh rate, preserving determinism and replay fidelity. | `FixedStepper`, `EngineView(fixedTimestepSeconds: ...)` | [Performance](../concepts/performance.md) |
| **FixedStepper** | Accumulator utility that turns variable frame times into a whole number of fixed simulation steps (capped by `maxStepsPerFrame` to prevent catch-up spirals) and exposes fractional `alpha` for render interpolation. | `FixedStepper` (`zarvan_core`) | [`zarvan_core`](../packages/zarvan_core.md) |
| **Store** | Sparse-set storage backing one component type with O(1) lookup and cache-friendly dense arrays. | `ComponentStore<T>` (`zarvan_core`) | [The ECS](../concepts/ecs.md) |
| **Dense iteration** | Scanning a `ComponentStore<T>` tightly by dense index (`length`, `entityAt(i)`, `denseAt(i)`) with zero gaps. | `ComponentStore<T>` (`zarvan_core`) | [Performance](../concepts/performance.md) |
| **Archetype** | Internal grouping of entities sharing the same set of component types for optimized queries (internal optimization, not a public authoring API). | `ArchetypeManager` (`zarvan_core`) | [`zarvan_core`](../packages/zarvan_core.md) |
| **Event / EventBus** | Typed publish/subscribe message channel on `world.events` so systems decouple from one another. | `EventBus` (`zarvan_core`) | [Events](events.md) |
| **Flush** | Delivering all queued events on `world.events`; runs automatically once at the end of every `World.step`. | `EventBus.flush()` (`zarvan_core`) | [Events](events.md) |
| **Registry** | Component name ↔ JSON codec map (`world.components`) used by `Level.loadInto`, `World.toJson()`, and `World.applyPatch()`. | `ComponentRegistry` (`zarvan_core`) | [Content as data](../concepts/content-as-data.md) |
| **Schema** | Hand-written field metadata (`FieldSchema`, `FieldType`, `ComponentSchema`) driving validation, Studio inspectors, and generated component docs. | `ComponentSchema` (`zarvan_core/schemas.dart`) | [`zarvan_core/schemas.dart`](../core/schemas.md) |
| **Chronicle** | Recorded simulation history: timestamped input/action frames plus canonical `World` snapshots used for deterministic replays and golden tests. | `ReplayRecorder`, `ReplayPlayer`, `ReplayFrame` (`zarvan_core`) | [Debug deterministic replay](../examples/debug-deterministic-replay.md) |
| **TileMap** | Grid component storing `cols`, `rows`, `tileWidth`, `tileHeight`, flat `tiles` (or ASCII `legend`), collision tile-ID sets (`solidTileIds`, `oneWayTileIds`, slopes, ladders), optional `backgroundTiles`/`foregroundTiles`, and tile animations. | `TileMap`, `TileAnimationSystem` (`zarvan_core`) | [Platformer](../concepts/platformer.md) |
| **Scene** | One screen or level in a Flutter game; owns a fresh `World`, assets, and camera, while `GameState` persists across transitions. | `Scene`, `SceneController`, `GameRunner` (`zarvan_flutter`) | [`zarvan_flutter`](../packages/zarvan_flutter.md) |
| **Content as data** | Authoring levels, entities, dialogue graphs, and configs in validated JSON rather than hardcoded Dart. | `Level`, `LevelDocument`, `LevelValidator` (`zarvan_core`) | [Content as data](../concepts/content-as-data.md) |

## AI, agents, and turn-based strategy

| Term | Meaning | Dart type / package | See |
|---|---|---|---|
| **Agent** | Any decision-maker — a scripted rule, behavior tree, AI opponent, LLM, or learned policy — that observes `WorldView` or JSON snapshots and acts through `Action`s, `Order`s, or the Operation Registry. | `Behavior`, `TurnAI`, `OperationRegistry` | [Agent hub](../agents.md) |
| **WorldView** | Cooperative observation interface passed to `Behavior.decide`, exposing typed queries (`component<T>`, `entitiesWith<T>`, `entitiesWithAll<A, B>`, `nearestWithPosition`, `hasLineOfSight`). | `WorldView` (`zarvan_core`) | [Agent API](../concepts/agent-api.md) |
| **Behavior** | Runtime decision logic for one entity: inspects `WorldView` and returns a proposed `Action` for `AISystem` to apply. | `Behavior`, `FunctionBehavior`, `BehaviorRegistry` (`zarvan_core`) | [Agent API](../concepts/agent-api.md) |
| **Action** | A proposed state mutation returned by a `Behavior` and applied against the mutable `World` by `AISystem`. | `Action`, `NoOpAction`, `SetVelocityAction`, `FailureAction` (`zarvan_core`) | [Agent API](../concepts/agent-api.md) |
| **Order** | JSON-serializable turn-based or RTS unit intent (`MoveOrder`, `AttackOrder`) queued in `OrderQueue` and executed by `OrderSystem`. | `Order`, `MoveOrder`, `AttackOrder`, `OrderQueue` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Action points (AP)** | A unit's per-turn budget spent by moving and attacking, refilled when its team's turn starts. | `ActionPoints` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Cell** | One square of a strategy grid, addressed by `(col, row)`. | `GridPosition` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Chebyshev distance** | Grid distance where diagonal steps count as `1`: `max(|dc|, |dr|)`. Used for attack ranges. | `GridNavigator` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Fog of war** | Per-team visibility layer that hides enemy units and blocks attacks against unseen targets. | `FogOfWar`, `Vision`, `VisionSystem` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Explored** | Fog cells a team has seen at least once (remembered terrain). Contrast with **Visible**. | `FogOfWar` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Visible** | Fog cells currently inside at least one friendly unit's `Vision` range (recomputed per tick). | `FogOfWar`, `canSee` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Grid navigator** | Weighted 8-way A* pathfinding and reachability calculator handling grid bounds, terrain costs, and diagonal rules. | `GridNavigator` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Round** | One complete cycle through every active team's turn. | `TurnState` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Team** | String identifier grouping entities into a faction or side. | `Team` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **Terrain cost** | Action points required to enter a grid cell; `null` marks an impassable cell. | `GridNavigator` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |
| **TurnAI** | Interface for an AI controller that plays a whole team's turn by submitting `Order`s. | `TurnAI`, `AggressiveAI`, `AITurnSystem` (`zarvan_core`) | [Turn-based strategy](../concepts/turn-based-strategy.md) |

## Tooling, API, storage, assets, and Studio

| Term | Meaning | Dart type / package | See |
|---|---|---|---|
| **Operation Registry** | Single source of truth in `zarvan_core_ops` declaring all typed engine, level, graph, database, project, and release `Operation`s exposed identically via CLI, MCP, REST, and JSON-RPC. | `OperationRegistry`, `Operation`, `buildRegistry()` (`zarvan_core`) | [Operations reference](operations.md) |
| **MCP (Model Context Protocol)** | Tool protocol served by `zarvan_tools` over stdio (`dart run bin/zarvan_tools.dart`) or HTTP (`POST /mcp`), exposing `OperationRegistry` operations with schema validation, confirmation tokens, and undo IDs. | `zarvan_tools` (`McpSession`) | [Transports quick start](transports.md) · [`zarvan_tools`](../packages/zarvan_tools.md) |
| **`zarvan_core/database.dart`** | Pure-Dart JSON document database supporting named collections, stable string `_id`s, equality indexes, serialized transactions, schema migrations, and optional AES-256-GCM encryption (`AesGcmDatabaseCipher`). | `Database`, `DatabaseCollection`, `DatabaseSchema`, `DatabaseStorage` (`zarvan_core/database.dart`) | [`zarvan_core/database.dart`](../core/database.md) · [Database Editor](../studio/database-editor.md) |
| **`.zarvanasset`** | Versioned, deterministic binary asset pack generated by `zarvan_core/assets.dart` with an indexed JSON header, 16-byte-aligned payloads, per-entry zlib compression, and SHA-256 integrity hashes. Supports `shared`, per-`scenes`, and lazy `groups` packs. | `zarvan_core/assets.dart` | [ZARVAN asset packs](../concepts/zarvan-assets.md) · [`zarvan_core/assets.dart`](../core/assets.md) |
| **`zarvan_tools`** | Pure-Dart DAG build pipeline runner executing `zarvan.build.yaml` steps with bounded concurrency (`maxParallel`), content-hash caching (`.zarvan/cache/build`), and structured JSONL run events (`.zarvan/build/runs.jsonl`). | `PipelineConfig`, `PipelineRunner`, `FilePipelineCache` (`zarvan_tools`) | [`zarvan_tools`](../packages/zarvan_tools.md) · [CLI](cli.md) |
| **ZARVAN Studio** | Flutter desktop authoring workspace containing the Level Editor, live `PreviewWorld`, Dialogue/BT/FSM Graph Editor, Animation Clip Editor, Code Editor, Database Editor, and `.zarvanasset` Asset Viewer, with its extension API in the Studio package. | `ZarvanStudioApp`, `StudioPlugin`, `DatabaseEditorScreen`, `PreviewWorld` (`zarvan_studio`) | [Desktop apps](../desktop-apps.md) · [Studio user guide](../studio/user-guide.md) |
