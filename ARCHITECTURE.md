# Architecture

This is a reusable 2D game engine written in Dart. Flutter supplies the
application and rendering shell for Android, iOS, and Web. Games consume
the packages or are scaffolded with the `zarvan` CLI.

“Agent-friendly” means the engine exposes serializable world data,
data-authored levels, and a behavior/action API for controlling entities.
It does not by itself imply an integrated hosted AI model or service.

## Package boundaries

| Package | Responsibility | Internal dependencies |
| --- | --- | --- |
| [zarvan_core](packages/zarvan_core/README.md) | ECS primitives, world serialization, shared world/tile data, content loading, behavior API and shared database operations | `zarvan_schema`, `zarvan_database` |
| `zarvan_physics` | Reusable collision, movement, pathfinding, raycast, and spatial systems | `zarvan_core`, `zarvan_schema` |
| `zarvan_rendering` | Render-facing components and systems, renderer, camera, passes, lighting, effects, shaders, and render assets | `zarvan_core`, `zarvan_physics`, `zarvan_schema`, Flutter SDK |
| [zarvan_schema](packages/zarvan_schema/README.md) | Component schema definitions and validation | None |
| [zarvan_database](packages/zarvan_database/README.md) | Pure-Dart JSON document storage, transactions, indexes, migrations, and optional encryption | `cryptography` |
| [zarvan_flutter](packages/zarvan_flutter/README.md) | Game/scene lifecycle, input, audio, save/load integration, and startup orchestration | `zarvan_core`, `zarvan_rendering`, `zarvan_assets` |
| [zarvan_platformer](packages/zarvan_platformer/README.md) | Gravity, jumping, platform/tile resolution, combat, character helpers and animation | `zarvan_core`, `zarvan_flutter` |
| [zarvan_achievements](packages/zarvan_achievements/README.md) | Validated, data-driven achievement catalogs, progress tracking, unlock notifications, and portable save state | None |
| [zarvan_strategy](packages/zarvan_strategy/README.md) | One-call wiring and unit spawning for turn-based strategy (rules live in `zarvan_core/lib/src/turn/`) | `zarvan_core`, `zarvan_flutter` |
| [zarvan_cli](packages/zarvan_cli/README.md) | Game scaffolding, dependency upgrades, content validation, asset packing, and build-pipeline host | `zarvan_core`, `zarvan_schema`, `zarvan_build`, `zarvan_assets` |
| [zarvan_build](packages/zarvan_build/README.md) | Pure-Dart configurable build graph, scheduler, content cache, artifact metadata, and run events for game-project builds | `crypto`, `path`, `yaml` |
| [zarvan_assets](packages/zarvan_assets/README.md) | Indexed `.zarvanasset` archives, scene/shared manifests, deterministic builder, remote range manifests and caches | `archive`, `crypto`, `path`, `yaml` |
| [zarvan_idle](packages/zarvan_idle/README.md) | Idle game widgets and session | `zarvan_core`, `zarvan_flutter` |
| [zarvan_quiz](packages/zarvan_quiz/README.md) | Quiz scenes and session | `zarvan_core`, `zarvan_flutter` |
| [zarvan_ads](packages/zarvan_ads/README.md) | Optional mobile ads integration | None |
| [zarvan_api](packages/zarvan_api/README.md) | MCP, REST and JSON-RPC over the registry | `zarvan_core`, `zarvan_schema` |
| [zarvan_studio](docs/packages/zarvan_studio.md) | Desktop workspace with game project editor, database editor, `.zarvanasset` viewer, shared UI, extension contracts, and Ads setup | `zarvan_core`, `zarvan_schema`, `zarvan_flutter`, `zarvan_platformer`, `zarvan_assets` |
| [zarvan_eye](packages/zarvan_eye/README.md) | Dart client for the Eye analytics collector | None |

Core has no Flutter dependency. The shell must not depend on platformer
gameplay. `TileMap` and other shared world data live in core; generic collision
and movement algorithms live in `zarvan_physics`. `zarvan_rendering` owns the
rendering implementation and can read core data. The Flutter shell composes
that renderer with scene lifecycle, input, and audio.

## Runtime flow

1. A game extends `Game`, supplies `GameConfig`, and returns its first
   `Scene` from `createInitialScene()`. `runGame` starts the Flutter shell.
2. `GameRunner` creates a fresh `World` for the scene and registers core,
   physics, rendering, and Flutter components. `Scene.populate` installs systems and entities;
   scene assets and camera are then prepared. Platformer content also needs
   its package's component registration.
3. The world stores component data by entity. Systems advance simulation
   in registration order. The Flutter view drives fixed simulation steps
   and interpolates rendering between them.
4. Input and AI feed gameplay. `AISystem` invokes registered `Behavior`s
   through `WorldView` and applies returned `Action`s. The API separates
   observation from action; it is not a process-isolation boundary for
   executing arbitrary untrusted Dart code.
5. `zarvan_rendering` reads world data to draw tiles, sprites, particles,
   text, and lighting through Flutter. Camera, audio, and persistence
   integrate with the application shell.
6. Scene switches create another world. `GameState` persists across scene
   changes; scene-local entities and systems belong to their own world.

Turn-based games advance by orders and `endTurn` rather than by `dt`; see
[the turn-based concept guide](docs/concepts/turn-based-strategy.md).

For platformers, `installPlatformerSystems` provides the standard system
order. Grounding and collision must be resolved in the appropriate order
relative to jumping; manual reordering can change gameplay behavior.

## Content and extension points

`Level` loads data-authored content into a world. Component registries
associate component names with JSON decoders, supporting world
serialization, patching, and level loading. New built-in components need
registration and `toJson`/`fromJson` support in their owning package.

Extend gameplay with components, systems, helpers, and behaviors. Public
library exports and package READMEs describe the supported entry points;
files under `lib/src/` contain implementation details.

`zarvan_achievements` is a standalone Dart package. Games provide trusted
metric updates and save its JSON state alongside their own progression; its
catalog format never evaluates executable content. Online rewards still need
server-side validation because client-held save data is not an authority.

## Documentation

The full site is published at <https://meetarash.ir/zarvan/> (source in `docs/`; diagrams in
[docs/concepts/architecture.md](docs/concepts/architecture.md)).

## Status and further reading

All package manifests currently declare version `0.1.0`. Follow
[TODO.md](TODO.md) for remaining work, especially rendering performance
and device validation of optional GPU shadows. See
[TODO.md](TODO.md) ("Parked decisions") for rendering design discussions and
[CHANGELOG.md](CHANGELOG.md) for completed changes.

[CONTRIBUTING.md](CONTRIBUTING.md) covers setup and verification.
[AGENTS.md](AGENTS.md) and [CLAUDE.md](CLAUDE.md) cover repository working
conventions. Local `test_game/` content is ignored and is not part of the
distributed engine.
