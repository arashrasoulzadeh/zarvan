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

### On-device Android profile (27 Dec 2026 · Samsung SM S731B · Impeller Vulkan)

A fresh Flutter Profile AOT capture on a physical **Samsung SM S731B** (Exynos 2400e, Android 17 / API 37, Impeller Vulkan) measured **25 cases** (13 CPU + 12 real `FrameTiming` GPU raster scenes, including Post-FX Bloom and CRT). Compared against the checked-in P0 baseline on the same device:

- **CPU (13 shared cases):** **201.002 ms → 27.517 ms** (**86.3% lower · 7.30× faster**)
- **GPU raster (10 shared scenes):** **21.080 ms → 18.288 ms** (**13.2% lower · 1.15× faster**), **0/90 jank frames (>16.67 ms)** across all 12 scenes, and **12/12 scenes pass 144 FPS at P95** (including `shadows_48rays` at P95 **6.858 ms**, `postfx.bloom` at **0.773 / 1.053 ms**, and `postfx.crt` at **0.838 / 1.093 ms**).

Highlights (P0 → 27 Dec 2026): `WorldSnapshot.capture (n=5k)` **18.629 → 8.208 ms (P95 14.284 ms · 2.27×)**, `sprites batched (n=1000)` GPU **1.242 → 0.626 ms (1.98×)**, `sprites batched (n=10000)` GPU **1.268 → 0.899 ms (1.41×)**, `Collision mixed-radius (n=2000)` **44.456 → 1.427 ms**, and `PathfindingJob inline (128×128)` **29.020 → 1.354 ms**.

Raw data: [Android SM S731B 2026-12-27 JSON](docs/data/android_sm_s731b_2026-12-27.json) (78 fullscreen cases: baseline, Post-FX, GPU/CPU shadows, Parallax, NineSlice, DayNight/HitFlash/ClipShape, RigidBody2D, VerletRope, extreme, ultra, and titan combined suites on `384×832` logical viewport) · [P0 Android baseline JSON](docs/data/p0_baseline_android_sm_s731b.json). Latest verified safe optimizations (`_MirrorBatch` generalized for non-uniform/negative scales, `TextPainterCache` default `512 → 2048`, batched `ParallaxLayer` via `drawVertices`, `_ShapeBatch` `drawVertices` batching for small shapes, dense flat `CollisionSystem` typed arrays, and positive-space fullscreen benchmark bounds matching `MovementSystem`):

- `ultra.bullet_hell.45k_physics` (45k live colliding bullets, fullscreen): UI **`23.57 ms → 22.86 ms`** (down from **`2,181.31 ms`** when negative coords piled into one quadrant), GPU **`4.96 ms`** (**0/15 jank at 60/120/144 FPS**).
- `ultra.ui_overload.3000hud_1500text`: UI **`55.53 → 10.41–11.21 ms` (−80%+)**, paint **`54.79 → 9.81 ms` (−82%)**.
- `titan.mixed_sprites_25k_fx` (25k mixed sprites + 20 z-layers + 16 lights + Bloom): UI **`28.94 → 7.16 ms` (−75.3%)**, GPU **`17.62 → 4.11 ms` (−76.7%)**, **0/20 jank at 60/120/144 FPS**.
- `render.sprites.nonuniform.n2000`: GPU **`5.68 → 1.94 ms` (−65.8%)**, **0/90 jank at 144 FPS**.
- `render.parallax.5_layers`: UI **`6.08 → 2.27 ms` (−62.7%)**, GPU **`8.89 → 1.98 ms` (−77.7%)**, **0/45 jank at 144 FPS**.
- `render.shapes.n2000` / `rounded_rect` / `diamond`: GPU **`4.98 → 1.81 ms` (−63.7%)** / **`4.92 → 2.00 ms` (−59.3%)** / **`6.17 → 1.98 ms` (−67.9%)**, all **0/90 jank at 144 FPS**.
- `ultra.shape_hell.45k_mixed`: GPU **`76.22 → 51.19 ms` (−32.8%)**.
- `titan.full_engine_kitchen_sink` (all engine systems fullscreen): UI **`45.38 → 17.27 ms` (−61.9%)**, GPU **`30.85 → 14.79 ms` (−52.1%)**.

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
