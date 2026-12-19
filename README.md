<p align="center"><img src="assets/branding/header.png" alt="ZARVAN — Where Worlds Begin" width="100%"></p>

# ZARVAN — Where Worlds Begin

**An agent-friendly, simulation-first 2D game engine built with Dart.**

[![zarvan_core](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_core.yml/badge.svg)](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_core.yml)
[![zarvan_flutter](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_flutter.yml/badge.svg)](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_flutter.yml)
[![zarvan_tools](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_tools.yml/badge.svg)](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_tools.yml)
[![zarvan_gameplay](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_gameplay.yml/badge.svg)](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_gameplay.yml)
[![zarvan_studio](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_studio.yml/badge.svg)](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/zarvan_studio.yml)
[![docs](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/docs.yml/badge.svg)](https://github.com/arashrasoulzadeh/zarvan/actions/workflows/docs.yml)
[![license](https://img.shields.io/badge/license-MIT-green)](LICENSE)

[Documentation](https://meetarash.ir/zarvan/) · [Getting started](docs/getting-started.md) · [Package map](docs/packages.md) · [فارسی](docs/fa/index.md)

Working on this repository with an AI coding agent? Start with the [agent repository map](FOR_AGENTS.MD) and [contributor guide](AGENTS.md).

ZARVAN keeps game rules in a **pure-Dart simulation** and uses Flutter as the cross-platform shell for app lifecycle, input, audio, and packaging. Rendering and physics are separate engine packages. Fixed-step updates and seeded randomness make worlds reproducible. ECS state is serializable and can be inspected or changed through validated operations shared by the CLI and agent APIs.

The engine is designed for trusted game code and cooperative agents. `WorldView` and `Behavior` provide a structured runtime-agent interface; they are not a security sandbox for arbitrary Dart code.

## Build and run a game

**Requirements:** Flutter (Dart `^3.9.0`) and Git. ZARVAN packages are pre-1.0 and currently installed from this repository rather than pub.dev.

Install the CLI:

```bash
dart pub global activate --source git \
  https://github.com/arashrasoulzadeh/zarvan.git \
  --git-path packages/zarvan_tools
```

Create a starter and run it:

```bash
zarvan create my_game                         # platformer starter
# or: zarvan create my_topdown --template topdown_game
# or: zarvan create my_war --template strategy_game
# or: zarvan create my_idle_game --template idle_game
cd my_game
flutter run                                   # use `flutter run -d chrome` for web
```

The generated Flutter app extends `Game`, supplies a starting `Scene`, then calls `runGame`. The scene owns its world, assets, and rendering; reusable simulation and genre rules stay in engine packages. Follow the [getting-started guide](docs/getting-started.md) for the other templates and the [tutorials](docs/tutorials/README.md) to build from there.

## Why ZARVAN

- **Reproducible simulation:** fixed timestep, seeded random stream, serializable world state, and headless simulation tools.
- **Data-authored content:** levels, game definitions, achievement catalogs, and database documents use validated data formats.
- **Agent-accessible tools:** the operation registry exposes consistent schemas and errors across MCP, HTTP, JSON-RPC, and CLI transports.
- **Modular engine:** use the pure-Dart core alone, add Flutter rendering, or choose focused packages for a genre or service.

## Benchmarks

The latest checked-in ZARVAN runtime baseline (14 Dec 2026) reports a **68.0% reduction in total CPU time (3.12× speedup)** across 106 shared desktop AOT cases on Apple M1 Pro. The available Android Profile AOT run reports **82.6% (5.76×)** across 13 CPU cases on Samsung SM-S731B; this is P2-A because the phone was unavailable for the later P2-B run. These are ZARVAN before/after measurements, not comparisons against other engines.

### Cross-engine comparison: CEGame-Bench

[CEGame-Bench](https://arxiv.org/abs/2610.26098) evaluates coding agents building games from design briefs. The table reports mean completion score **F** and the study's integration (**D1**) and gameplay (**D2–D5**) score shares across seven model-and-tool configurations per engine:

| Engine | Mean completion score F / 100 | Integration D1 | Gameplay D2–D5 |
|---|---:|---:|---:|
| Godot | 27.6 | 88.7% | 23.4% |
| Unity | 55.2 | 97.0% | 56.9% |
| Unreal Engine | 33.7 | 94.6% | 30.4% |
| ZARVAN | Not evaluated | — | — |

These are **agent game-creation scores, not engine frame-rate or runtime-performance scores**. ZARVAN was not included in the study, so it has no comparable score. See the [full benchmark report](https://meetarash.ir/zarvan/benchmarks/) for methodology, datasets, caveats, and the same-scene comparison reference.

A small simulation looks like this:

```dart
final game = GameBuilder.create(width: 320, height: 240, fixedStep: 1 / 60);
game.spawn([Position(10, 10), Velocity(60, 0)]);
game.update(1 / 60);

final snapshot = game.world.save(); // JSON world state, including RNG state
```

See [authoring with less code](docs/concepts/authoring.md) for systems, queries, timers, commands, and headless testing.

## Packages

| Package | Purpose |
|---|---|
| [`zarvan_core`](packages/zarvan_core/README.md) | Pure-Dart ECS, simulation, content, schemas, database, and asset formats. |
| [`zarvan_physics`](packages/zarvan_physics/README.md) | Reusable collision, movement, navigation, and spatial queries. |
| [`zarvan_rendering`](packages/zarvan_rendering/README.md) | Renderer, cameras, effects, lighting, render components, and shaders. |
| [`zarvan_flutter`](packages/zarvan_flutter/README.md) | Flutter game shell, scenes, input, audio, and platform services. |
| [`zarvan_gameplay`](packages/zarvan_gameplay/README.md) | Platformer, strategy, idle, quiz, factory-puzzle, and achievement features. |
| [`zarvan_tools`](packages/zarvan_tools/README.md) | CLI, agent/API transports, scaffolding, and build pipelines. |
| [`zarvan_studio`](docs/packages/zarvan_studio.md) | Desktop authoring app, shared UI, and extension APIs. |
| [`zarvan_ads`](packages/zarvan_ads/README.md) | Optional mobile advertising integrations. |
| [`zarvan_analytics`](packages/zarvan_analytics/README.md) | Optional analytics and error reporting client. |

See [the package guide](docs/packages.md) for package boundaries and dependency direction.

## Game database

ZARVAN includes a small JSON document database for structured game data. It supports stable document IDs, exact-value indexes, serialized transactions, schema migrations, and optional AES-GCM encryption. The database is not SQL and does not use SQLite.

The `zarvan db` CLI can create, inspect, import, export, and edit a game's database. Generate a per-project key before creating an encrypted snapshot:

```bash
zarvan db keygen
zarvan db key-status
zarvan db create
zarvan db collection-names
zarvan db list --collection questions
```

The CLI keeps the development key in the project's ignored `.env`; shipped games should use the platform's secure key storage. See the [Core database guide](docs/core/database.md) and [database CLI guide](packages/zarvan_tools/README.md#work-with-the-game-database) for formats, options, and encryption details.

## Agents and authoring tools

The same operation registry is available through the CLI and agent transports. Agents can use structured domain operations or reviewable file operations to create, patch and delete custom project code and configuration. Discover capabilities and inspect an operation's schema before calling it:

```bash
zarvan engine capabilities --json
zarvan engine operations --json
zarvan engine operation level.list --json
```

Start with the [agent hub](docs/agents.md), then see the [MCP/API guide](docs/tutorials/06-agent-api.md) and [operation reference](docs/reference/operations.md). ZARVAN Studio provides a desktop interface for authoring game content; its current scope is described in the [Studio guide](docs/packages/zarvan_studio.md).

## Development and stability

This repository contains the engine packages and tools, not a standalone consumer game. Use `zarvan create` for a runnable app; see [CONTRIBUTING.md](CONTRIBUTING.md) to work on the engine.

All packages are currently **0.1.0, pre-1.0**. Public APIs may change before the first stable release. See [CHANGELOG.md](CHANGELOG.md) for shipped work and [TODO.md](TODO.md) for current plans.

## License

MIT. See [LICENSE](LICENSE).
