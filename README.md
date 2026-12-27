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

Working on this repository with an AI coding agent? Start with [mandatory agent rules](AGENTS.md), the [task map](FOR_AGENTS.MD), the [engine mechanics and systems map](ENGINE_SYSTEMS.md), and the [complete tracked-file inventory](agent-index/README.md).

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

## ZARVAN Runtime Benchmarks (28 Dec 2026)

Latest **141-case fullscreen benchmark** measured on a physical **Samsung SM S731B** (Exynos 2400e, Android 17 / API 37, Flutter Profile AOT, Impeller Vulkan, `384×832` logical viewport) — raw data: [Android SM S731B 2026-12-28 JSON](docs/data/android_sm_s731b_2026-12-28.json). All charts and tables report the **latest run only**; the [full benchmark report](https://meetarash.ir/zarvan/benchmarks/) includes methodology and cross-engine comparisons.

> **How to read comparisons:** For **timings (`ms`, `µs`, `P95`)**, **↓ lower is better**. For **FPS lock counts and completion scores**, **↑ higher is better**.

| Category | Workload | Median ↓ | P95 ↓ |
|---|---|---:|---:|
| ECS · AOT | `MovementSystem` · 1,000,000 entities | 4.574 ms/tick | 5.404 ms |
| ECS · AOT | Contiguous iteration · 500,000 entities | 1.162 ms/pass | 1.245 ms |
| ECS · AOT | `FixedStepper` integrate · 100,000 entities | 0.414 ms/tick | 0.474 ms |
| ECS · AOT | Binary snapshot+delta · 20,000 entities | 36.476 ms/cycle | 68.709 ms |
| ECS · AOT | Typed `EventBus` dispatch · 100,000 events | 5.275 ms/100k | 6.194 ms |
| Physics · AOT | `RigidBodyWorld2D` · 2,000 bodies | 1.235 ms/tick | 1.326 ms |
| Physics · AOT | `RigidBodyWorld2D` stack · 500 bodies (4 iters) | 0.259 ms/tick | 0.275 ms |
| Physics · AOT | Broadphase spatial hash · 100,000 entities | 15.570 ms | 15.942 ms |
| Physics · AOT | Dense collision · 5,000 entities | 0.889 ms/tick | 0.936 ms |
| Physics · AOT | Mixed-radius collision · 2,000 entities | 0.958 ms/tick | 0.981 ms |
| Physics · AOT | CCD swept raycasts · 2,000 bullets vs 10k | 2.308 ms | 7.437 ms |
| Physics · AOT | Verlet chains · 50×48 (2,400 nodes) | 2.000 ms/tick | 2.241 ms |
| Pathfinding · AOT | A* spiral maze · 128×128 | 0.067 ms/path | 0.070 ms |
| Concurrency · AOT | `JobSystem` pathfinding batch · 64 (4 workers) | 2.554 ms/batch | 3.651 ms |

### Latest GPU & UI Highlights (83 Render Scenes · P95 + dRSS Gated · ↑ Higher FPS tiers are better)

**42** `144 FPS Lock` (50.6%) · **9** `120 FPS Lock` (10.8%) · **16** `60 FPS Lock` (19.3%) · **13** `Over 60 Jank` (15.7%) · **3** `Critical Drop` (3.6%: `unity2d.sprites_250k_static`, `unity2d.sprites_250k_moving`, `mobile.ultra.shapes_150k_mixed`).

- **144 FPS Lock (≤ 6.9 ms, 0 jank):** `sprites.batched (n=10k)` **1.63 / 0.74 ms** (UI/GPU) · `sprite_animation.10k` **4.00 / 1.32 ms** · `parallax.5_layers` **0.97 / 1.94 ms** · `nineslice_storm.1k_panels` **3.45 / 2.12 ms** · `lighting_night_city.128_lights` **3.20 / 1.14 ms** · `rts_army.20k_units_selection` **5.78 / 3.39 ms** · `ribbon_bullet_trails.2500_x16` **4.87 / 2.22 ms**.
- **120 FPS Lock (≤ 8.3 ms, 0 jank):** `lighting_64_halfres (0.5x)` **4.25 / 5.11 ms** (**0/60 jank**) · `shape_hell.45k_mixed` **7.50 / 4.14 ms** · `tilemap_cache_zoom.512x512` **2.49 / 1.02 ms** · `frame_pacing_soak.180f` (**0/240 jank**) **4.76 / 1.09 ms**.
- **60 FPS Lock (≤ 16.7 ms, 0 jank):** `platformer.huge_level_1024` **1.88 / 2.48 ms** (**0/54 jank**) · `frustum_cull.50k_98pct` **7.57 / 1.31 ms**.
- **Extreme Ceilings:** `sprites_250k_static` UI **34.86 ms** / GPU **9.28 ms** (**0/36 jank GPU**) · `sprites_250k_moving` UI **36.60 ms** / GPU **7.08 ms** (**0/36 jank GPU**) · `grand_finale.all_systems_60k` UI **20.25 ms** / GPU **4.77 ms** · `shapes_100k_mixed` UI **18.98 ms** / GPU **11.83 ms** · `shapes_150k_mixed` UI **38.67 ms** / GPU **108.26 ms**.

![ZARVAN Latest Android GPU Grades (83 Render Scenes) — More in green is better](docs/img/runtime-suite-comparison.svg)

![Latest GPU Raster Time — Median and P95 (Lower is better)](docs/img/runtime-workload-snapshot.svg)

![Fastest 12 On-Device CPU and Physics Benchmarks — Median and P95 (Lower is better)](docs/img/runtime-scaling.svg)

### Bunnymark engine comparison (↓ Lower is better)

Both **Godot 4.5.1 (Mobile/Vulkan)** and **ZARVAN (Flutter Profile AOT/Impeller)** ran on the same **Samsung SM S731B** (30 warm-up frames, 5-second capture).

<!-- BUNNYMARK_RESULTS_START -->
| Sprite count | Godot CPU render ↓ · median / P95 (ms) · SM S731B · 2026-12-19 | ZARVAN CPU paint ↓ · median / P95 (ms) · SM S731B · 2026-12-19 | Godot GPU render ↓ · median / P95 (ms) · SM S731B · 2026-12-19 | ZARVAN GPU raster ↓ · median / P95 (ms) · SM S731B · 2026-12-19 |
|---:|---:|---:|---:|---:|
| 5,000 | 1.049 / 1.211 | 0.909 / 2.386 | 3.748 / 4.631 | 0.908 / 2.174 |
| 10,000 | 1.371 / 1.546 | 2.870 / 5.559 | 5.112 / 5.860 | 1.437 / 8.967 |
| 20,000 | 2.485 / 2.824 | 3.530 / 5.048 | 7.164 / 8.485 | 9.947 / 13.574 |
<!-- BUNNYMARK_RESULTS_END -->

![Bunnymark comparison: Godot 4.5.1 vs ZARVAN on Samsung SM S731B (Lower is better)](docs/img/bunnymark-engine-comparison.svg)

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
