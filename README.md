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

## ZARVAN Runtime Benchmarks (19 Dec 2026)

A fresh full run measured **138 cases across six suites** on an Apple M1 Pro (macOS 27.2.1, Dart 3.14.2, Flutter 3.50.2). The pure-Dart ECS, physics, memory, and concurrency suites use native AOT; rendering and gameplay use Flutter's headless test harness in JIT mode. The rendering suite measures Dart CPU paint work, not GPU raster time.

| Suite | Cases in fresh run | Representative workload | Median | P95 |
|---|---:|---|---:|---:|
| ECS · AOT | 56 | Dense `Position` query · 1M entities | 3.927 ms/pass | 4.062 ms |
| Physics · AOT | 29 | Dense movement + collision · 10k entities | 2.857 ms/tick | 3.915 ms |
| Memory · AOT | 7 | Entity allocation footprint · 100k entities | See raw dataset | Single-sample probe |
| Concurrency · AOT | 25 | Pathfinding batch · 32 jobs, sequential | 2.474 ms/batch | 2.612 ms |
| Rendering · Flutter test JIT CPU | 10 | Batched sprites · 10k | 1.552 ms/paint | 1.917 ms |
| Gameplay · Flutter test JIT | 11 | Top-down action · 5k entities | 1.354 ms/tick | 1.682 ms |

Across **106 shared ECS, physics, and concurrency CPU cases**, the sum of each case's median fell from **609.804 ms** in the P0 baseline to **178.543 ms** in this fresh run: **70.7% lower (3.42×)**. This sum is a benchmark aggregate, not the time for one game frame. The P0-to-fresh chart and detailed workload graphs are below; the [full benchmark report](https://meetarash.ir/zarvan/benchmarks/) includes methodology and limitations.

| Suite | Shared cases | P0 sum of medians | Fresh sum of medians | Reduction |
|---|---:|---:|---:|---:|
| ECS | 54 | 396.647 ms | 106.466 ms | 73.2% |
| Physics | 27 | 117.931 ms | 32.092 ms | 72.8% |
| Concurrency | 25 | 95.225 ms | 39.986 ms | 58.0% |
| **Total** | **106** | **609.804 ms** | **178.543 ms** | **70.7%** |

![ZARVAN P0 baseline compared with the fresh runtime capture](docs/img/runtime-suite-comparison.svg)

![Fresh gameplay and rendering benchmark medians and p95](docs/img/runtime-workload-snapshot.svg)

![ECS query and collision scaling across workload sizes](docs/img/runtime-scaling.svg)

Raw data: [138-case JSON](docs/data/zarvan_runtime_2026-12-19.json), [CSV](docs/data/zarvan_runtime_2026-12-19.csv), and [P0 baseline JSON](docs/data/p0_baseline_aot.json). The fresh JSON records per-suite timestamps, SDKs, compilation modes, sample counts, and p95/p99 values.

### Cross-engine context: CEGame-Bench

[CEGame-Bench](https://arxiv.org/abs/2610.26098) measures coding agents building games from design briefs, not engine runtime speed. Its mean completion score **F** and integration (**D1**) and gameplay (**D2–D5**) shares are:

| Engine | Mean completion score F / 100 | Integration D1 | Gameplay D2–D5 |
|---|---:|---:|---:|
| Godot | 27.6 | 88.7% | 23.4% |
| Unity | 55.2 | 97.0% | 56.9% |
| Unreal Engine | 33.7 | 94.6% | 30.4% |

ZARVAN's runtime measurements are reported separately above because CEGame-Bench did not run ZARVAN and its agent scores cannot be compared with milliseconds per operation. These engine rows are **not frame-rate or runtime-performance rankings**.

### Same 2D rendering workload

We ported all three sprite counts from Godot's official **Bunnymark Sprite2D** workload to ZARVAN: moving hue-tinted sprites, gravity, side bounds and floor bounce, measured for five seconds after warmup.

<!-- BUNNYMARK_RESULTS_START -->
| Sprite count | Godot render CPU · AMD / Intel / NVIDIA (ms) | ZARVAN desktop CPU paint · mean / median / P95 (ms) |
|---:|---|---|
| 5,000 | 0.354 / 0.372 / 4.512 | 0.790 / 0.743 / 1.008 |
| 10,000 | 0.738 / 0.824 / 8.773 | 1.437 / 1.375 / 1.729 |
| 20,000 | 1.859 / 2.540 / 16.410 | 5.163 / 5.034 / 6.065 |
<!-- BUNNYMARK_RESULTS_END -->

Unity's Performance Testing package and Unreal's `stat unit` provide official measurement methods, but we found no published result for this exact scene from either engine.

![Godot official Bunnymark CPU render results and ZARVAN CPU paint timings](docs/img/bunnymark-engine-comparison.svg)

Godot publishes separate GPU render timings; ZARVAN's desktop test measures CPU-side `CustomPainter.paint` only and excludes GPU rasterization. A selected phone run uses profile-mode `FrameTiming` and records GPU raster separately. The scene uses a generated silhouette instead of Godot's source texture. Hardware, build mode, renderer, and harness differ; do not infer relative engine speed from these numbers. [Godot's benchmark definition](https://github.com/godotengine/godot-benchmarks/blob/main/benchmarks/rendering/bunnymark.gd) · [Godot's latest published run](https://github.com/godotengine/godot-benchmarks-results/blob/main/2026-11-10_e6e2a8742.md) · [ZARVAN raw result](docs/data/zarvan_godot_bunnymark.json) · [ZARVAN desktop reproduction](packages/zarvan_flutter/benchmark/bunnymark_benchmark_test.dart).

Full methodology, GPU timings, and limitations are in the [benchmark documentation](docs/benchmarks.md#official-2d-bunnymark-reproduction).
To repeat the desktop run and optionally add a selected Android/iOS phone profile run, use `make rebenchmark`. It refreshes the data, graph, README, and bilingual docs, prints the results, then asks whether to commit and push them.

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
