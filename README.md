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

## ZARVAN Runtime Benchmarks (27 Dec 2026)

Latest **130-case fullscreen benchmark** measured on a physical **Samsung SM S731B** (Exynos 2400e, Android 17 / API 37, Flutter Profile AOT, Impeller Vulkan, `384×832` logical viewport) — raw data: [Android SM S731B 2026-12-27 JSON](docs/data/android_sm_s731b_2026-12-27.json). All charts and tables report the **latest run only** (no historical P0/before-after series); the [full benchmark report](https://meetarash.ir/zarvan/benchmarks/) includes methodology and cross-engine comparisons.

| Category | Workload | Median | P95 |
|---|---|---:|---:|
| ECS · AOT | `MovementSystem` · 1,000,000 entities | 4.848 ms/tick | 5.320 ms |
| ECS · AOT | Contiguous iteration · 500,000 entities | 1.072 ms/pass | 1.131 ms |
| ECS · AOT | `FixedStepper` integrate · 100,000 entities | 0.399 ms/tick | 0.911 ms |
| ECS · AOT | Structural add/remove churn · 20,000 entities | 0.840 ms/pass | 3.697 ms |
| ECS · AOT | Typed `EventBus` dispatch · 100,000 events | 5.559 ms/100k | 6.267 ms |
| Physics · AOT | `RigidBodyWorld2D` · 2,000 bodies | 1.047 ms/tick | 1.095 ms |
| Physics · AOT | `RigidBodyWorld2D` stack · 500 bodies (4 iters) | 0.404 ms/tick | 0.430 ms |
| Physics · AOT | Dense collision · 5,000 entities | 1.542 ms/tick | 8.055 ms |
| Physics · AOT | Mixed-radius collision · 2,000 entities | 1.556 ms/tick | 1.560 ms |
| Physics · AOT | CCD swept raycasts · 2,000 bullets vs 10k | 1.841 ms | 1.890 ms |
| Physics · AOT | Verlet chains · 50×48 (2,400 nodes) | 2.121 ms/tick | 2.242 ms |
| Pathfinding · AOT | A* spiral maze · 128×128 | 0.072 ms/path | 0.077 ms |
| Concurrency · AOT | `JobSystem` pathfinding batch · 64 (4 workers) | 2.074 ms/batch | 2.606 ms |

### Latest GPU & UI Highlights (81 Render Scenes · P95 + dRSS Gated)

**36** `144 FPS Lock` · **7** `120 FPS Lock` · **18** `60 FPS Lock` · **19** `Over 60 Jank` · **1** `Critical Drop` (`unity2d.shapes_100k_mixed`).

- **144 FPS Lock:** `sprites.batched (n=10k)` **1.50 / 0.72 ms** (UI/GPU) · `sprite_animation.10k` **3.05 / 1.24 ms** · `lighting_night_city.128_lights` **3.02 / 1.32 ms** · `ribbon_trails.1k_x16` **4.85 / 5.33 ms** · `nineslice_storm.1k_panels` **2.35 / 1.60 ms** · `fixed_step_interp.20k` **3.34 / 1.42 ms** · `tilemap_animated_256` **1.97 / 1.41 ms**.
- **120 FPS Lock:** `vampire_survivors.25k_swarm` **5.30 / 2.38 ms** · `rts_army.20k_units_selection` **5.65 / 4.41 ms** · `hudbar_hell.10k_anim` **4.02 / 2.03 ms** · `frustum_cull.50k_98pct` **5.26 / 1.07 ms** · `frame_pacing_soak.180f` (15k + 16L + Bloom, **0/180 jank**) **4.70 / 2.97 ms**.
- **60 FPS Lock:** `bunnymark.ramp_10k_to_30k` **4.57 / 1.46 ms** · `shape_dashed_5k` **4.13 / 4.01 ms** · `ribbon_bullet_trails.2500_x16` **5.04 / 3.29 ms** · `world_load.5k` **14.604 ms** · `snapshot_restore_100pct.10k` **15.725 ms**.
- **Extreme Ceilings:** `grand_finale.all_systems_60k` (61,886 entities) UI **20.43 ms** / GPU **4.90 ms** (**0/24 jank on GPU**) · `sprites_250k_static` UI **26.04 ms** / GPU **13.83 ms** · `sprites_250k_moving` UI **28.37 ms** / GPU **6.87 ms** · `shapes_100k_mixed` UI **38.50 ms** / GPU **22.23 ms**.

![ZARVAN Latest Android GPU Grades (81 Render Scenes)](docs/img/runtime-suite-comparison.svg)

![Latest GPU Raster Time — Median and P95](docs/img/runtime-workload-snapshot.svg)

![Latest On-Device CPU and Physics Scaling](docs/img/runtime-scaling.svg)

### Observation and allocation diagnostics

The new opt-in observation benchmark covers full, delta, adaptive and spatial
projections. At 10k entities with 5% dirty, the median trusted delta took
**586 µs** and adaptive export took **608 µs**. Results have different
synchronization semantics. The physics VM profiler and engine activity
counters help investigate allocations and idle scheduling.

See the [benchmark results](docs/benchmarks.md#observation-and-allocation-diagnostics)
and [raw diagnostic data](docs/data/observation_profiles.json).

### Performance tuning · 27 Dec 2026

On macOS arm64, a 10,000-entity agent export with 5% dirty entities fell
from **762 to 588 µs** at the median. Mirrored sprite CPU paint at 10,000
sprites fell from **1.974 to 1.429 ms**. These measure separate host CPU workloads
with GPU and whole-frame timing excluded. The spatial allocation experiment was
reverted after showing no consistent improvement.

See the [benchmark results](docs/benchmarks.md#performance-tuning),
[raw measurements](docs/data/performance_tuning.json), and
[methodology](docs/performance-baseline.md#performance-tuning).

### Level zone benchmarks · 27 Dec 2026

A separate native Dart AOT microbenchmark on macOS arm64 measured spatial
filtering against the previous ordered scan. With 20,000 bodies and 200 sparse
zones, conveyor updates fell from **9.320 to 2.621 ms (3.6× faster)** and
teleporter updates from **30.694 to 2.882 ms (10.6× faster)** at the median.
Large conveyor P95 rose from 9.505 to 10.322 ms. Small and clustered workloads
showed little median change. These measurements cover system updates on the
host CPU, with event flushing and world creation excluded.

See the [benchmark page](docs/benchmarks.md#level-zone-spatial-filtering),
[raw measurements](docs/data/level_zones_aot.json), and
[methodology and reproduction steps](docs/performance-baseline.md#level-zones-spatial-filtering).

### Bunnymark engine comparison

<!-- BUNNYMARK_RESULTS_START -->
| Sprite count | Godot CPU render · median / P95 (ms) · SM S731B · 2026-12-19 | ZARVAN CPU paint · median / P95 (ms) · SM S731B · 2026-12-19 | Godot GPU render · median / P95 (ms) · SM S731B · 2026-12-19 | ZARVAN GPU raster · median / P95 (ms) · SM S731B · 2026-12-19 |
|---:|---|---|---|---|
| 5,000 | 1.049 / 1.211 | 0.909 / 2.386 | 3.748 / 4.631 | 0.908 / 2.174 |
| 10,000 | 1.371 / 1.546 | 2.870 / 5.559 | 5.112 / 5.860 | 1.437 / 8.967 |
| 20,000 | 2.485 / 2.824 | 3.530 / 5.048 | 7.164 / 8.485 | 9.947 / 13.574 |
<!-- BUNNYMARK_RESULTS_END -->

![Bunnymark engine comparison graph](docs/img/bunnymark-engine-comparison.svg)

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

### Render ordering benchmark

The renderer skips sorting when draw items are already in order and reuses the
source radius for consecutive sprites in the same atlas region. In three host
CPU benchmark runs, the median for 10,000 ordered shapes fell from 10.174 to
8.690 ms. Mixed depth shapes rose from 11.557 to 12.210 ms. See the
[results and limitations](docs/benchmarks.md#render-order-and-sprite-culling).
