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
| [zarvan_core](packages/zarvan_core/README.md) | ECS, world data, schemas, content, storage, assets, and operation contracts | Pure Dart |
| [zarvan_physics](packages/zarvan_physics/README.md) | Reusable collision, movement, navigation, raycast, and spatial systems | `zarvan_core` |
| [zarvan_rendering](packages/zarvan_rendering/README.md) | Shared renderer, cameras, render systems, lighting, effects, shaders, and render assets | `zarvan_core`, `zarvan_physics`, Flutter SDK |
| [zarvan_flutter](packages/zarvan_flutter/README.md) | Scene lifecycle, input, audio, persistence, and platform services | `zarvan_core`, `zarvan_physics`, `zarvan_rendering` |
| [zarvan_gameplay](packages/zarvan_gameplay/README.md) | Platformer, strategy, idle, quiz, match-3, factory-puzzle, and achievement feature libraries | `zarvan_core`, `zarvan_physics`, `zarvan_rendering`, `zarvan_flutter` |
| [zarvan_tools](packages/zarvan_tools/README.md) | CLI, MCP/HTTP API, shared operations, and build pipelines | `zarvan_core`, `zarvan_physics` |
| [zarvan_studio](docs/packages/zarvan_studio.md) | Desktop authoring app, shared UI, extensions, database and asset tools | `zarvan_core`, `zarvan_flutter`, `zarvan_gameplay` |
| [zarvan_ads](packages/zarvan_ads/README.md) | Optional mobile ads integrations | none |
| [zarvan_analytics](packages/zarvan_analytics/README.md) | Optional analytics client | none |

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

`zarvan_gameplay` groups focused feature libraries. Games provide trusted
metric updates and save its JSON state alongside their own progression; its
catalog format never evaluates executable content. Online rewards still need
server-side validation because client-held save data is not an authority.

## Documentation

The full site is published at <https://meetarash.ir/zarvan/> (source in `docs/`; diagrams in
[docs/concepts/architecture.md](docs/concepts/architecture.md)).

## Status and further reading

All package manifests currently declare version `0.1.0`. Follow
[TODO.md](TODO.md) as the single active backlog, including remaining
performance and device validation. See [the benchmark report](docs/performance-baseline.md)
for historical performance evidence and [CHANGELOG.md](CHANGELOG.md) for completed changes.

[CONTRIBUTING.md](CONTRIBUTING.md) covers setup and verification.
[AGENTS.md](AGENTS.md) and [CLAUDE.md](CLAUDE.md) cover repository working
conventions. See [ENGINE_SYSTEMS.md](ENGINE_SYSTEMS.md) for mechanics and
system ownership, and [agent-index/README.md](agent-index/README.md) for all
tracked source, tests, documentation and supporting files. Local `test_game/` content is ignored and is not part of the
distributed engine.
