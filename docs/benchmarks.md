---
title: "Performance and benchmarks"
description: "ZARVAN runtime measurements and a clearly scoped comparison of Unity, Godot, and Unreal Engine game-creation benchmark results."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">MEASURED DATA · REPRODUCIBLE PROFILES</p>

# Performance and benchmarks

ZARVAN keeps performance notes close to the feature they measure. This page separates ZARVAN's measured runtime data from an independent cross-engine benchmark of AI-built games; those scores measure different things and must not be read as a direct speed ranking.
</div>

<div class="zv-metrics">
<div class="zv-metric-card"><strong>3.14 ms</strong><span>Web avg · 400 seeded sprites · Post-FX off</span></div>
<div class="zv-metric-card"><strong>4.55 ms</strong><span>Android avg · 400 sprites · real device FrameTiming</span></div>
<div class="zv-metric-card"><strong>3.49× faster</strong><span>Desktop AOT CPU · P0 → fresh run · 106 shared cases</span></div>
</div>

## Android device profile · 27 Dec 2026

A fresh Flutter Profile AOT run on a physical **Samsung SM S731B** (Exynos 2400e, Android 17 / API 37, Impeller Vulkan) measured **25 cases** (23 shared against the checked-in [P0 Android baseline](data/p0_baseline_android_sm_s731b.json), plus 2 new Post-FX scenes with 400 moving sprites). All **12/12** rendering scenes recorded **0/90 jank frames (>16.67 ms)** and passed the **144 FPS** budget (`6.94 ms`) at P95.

- **CPU aggregate (13 shared cases):** **201.002 ms → 27.517 ms** (**−86.3% · 7.30× faster**)
- **GPU raster aggregate (10 shared scenes):** **21.080 ms → 18.288 ms** (**−13.2% · 1.15× faster**)
- **New Post-FX scenes (400 moving sprites):** `postfx.bloom` GPU **0.773 / 1.053 ms** (median/P95) · `postfx.crt` GPU **0.838 / 1.093 ms** (median/P95).
- **`WorldSnapshot.capture (n=5k)`:** **18.629 → 8.208 ms** (P95 **14.284 ms · 2.27× faster**).
- **`sprites batched (n=1000 / n=10000)` GPU:** **0.626 ms** (P95 **0.846 ms**) / **0.899 ms** (P95 **1.103 ms**).
- **`Lighting shadows (48 rays)` GPU:** **4.456 → 3.942 ms** (P95 **6.858 ms**).

See the [raw 78-case fullscreen dataset](data/android_sm_s731b_2026-12-27.json) (measured on `384×832` logical viewport, Samsung SM S731B / Exynos 2400e / Impeller Vulkan). Latest safe optimizations include `EntityManager` `Uint8List _aliveFlags`, `TextPainterCache` hit fast-path and default capacity `512 → 2048`, trig-free `post_fx.frag` bloom, stride-4 interleaved `SpatialHash`, dense flat `CollisionSystem` typed arrays, generalized `_MirrorBatch` for non-uniform/negative scales, `ParallaxLayer` `drawVertices` batching, and `_ShapeBatch` `drawVertices` batching for small shapes:

- `ultra.bullet_hell.45k_physics` (45k colliding bullets, fullscreen): UI **`22.86 ms`** (down from **`2,181.31 ms`** when negative coords piled into one quadrant), GPU **`4.96 ms`**, **0/15 jank at 60/120/144 FPS**.
- `ultra.ui_overload.3000hud_1500text`: UI **`55.53 → 10.41–11.21 ms`**, paint **`54.79 → 9.81 ms`**.
- `titan.mixed_sprites_25k_fx` (25k mixed sprites + 20 z-layers + 16 lights + Bloom): UI **`28.94 → 7.16 ms` (−75.3%)**, GPU **`17.62 → 4.11 ms` (−76.7%)**, **0/20 jank at 60/120/144 FPS**.
- `render.sprites.nonuniform.n2000`: GPU **`5.68 → 1.94 ms` (−65.8%)**, **0/90 jank at 144 FPS**.
- `render.parallax.5_layers`: UI **`6.08 → 2.27 ms` (−62.7%)**, GPU **`8.89 → 1.98 ms` (−77.7%)**, **0/45 jank at 144 FPS**.
- `render.shapes.n2000` / `rounded_rect` / `diamond`: GPU **`4.98 → 1.81 ms` (−63.7%)** / **`4.92 → 2.00 ms` (−59.3%)** / **`6.17 → 1.98 ms` (−67.9%)**, all **0/90 jank at 144 FPS**.
- `ultra.shape_hell.45k_mixed`: GPU **`76.22 → 51.19 ms` (−32.8%)**.
- `titan.full_engine_kitchen_sink` (all engine systems fullscreen): UI **`45.38 → 17.27 ms` (−61.9%)**, GPU **`30.85 → 14.79 ms` (−52.1%)**.
- New coverage cases: `render.nineslice.200_panels` (UI **2.01 ms** / GPU **4.75 ms**), `render.day_night_flicker_tint` (UI **1.02 ms** / GPU **1.09 ms**), `physics.rigid_body_2d.500` (**1.315 ms/tick**), `physics.verlet_rope.100` (**2.885 ms/tick**). Single-run device GPU medians vary with thermal state and clock scaling.

## Observation and allocation diagnostics

Sparse ID-filtered snapshots now visit selected entities directly. In a local
macOS arm64 AOT test with 100,000 live entities, selecting 10 took 7.4 µs
versus 930.25 µs for the previous scan. These timings exclude JSON encoding.
See the [raw runs](data/filtered_snapshots.json) and
[methodology](performance-baseline.md#sparse-id-snapshots).

The [raw diagnostic results](data/observation_profiles.json) contain three
native AOT agent runs and one intrusive JIT VM-service physics profile. With
10,000 entities and 5% dirty, an observation every 10 ticks measured 586 µs
for a trusted delta and 608 µs for adaptive export. The projection measured
557 µs for a 5% spatial region. These modes return different payloads.

At 100% dirty, the adaptive policy sends a full entity baseline. The policy
uses a configurable dirty fraction, so it does not guarantee the fastest
encoding for every world. The VM profile includes service overhead and
observed GC events during the profile read. Device battery and GPU timing
remain unmeasured.

## Performance tuning

A separate macOS arm64 run compared stable-membership delta exports and
mirrored sprite buffer pooling with the previous implementation. The table
shows the median of three alternating process measurements. Agent export
times include JSON encoding and use an observation every 10 ticks. Rendering
measures CPU paint under Flutter test, with five warm-up and 30 measured
frames per process.

| Workload | Median before | Median after | P95 before | P95 after |
|---|---:|---:|---:|---:|
| Agent export · 10k entities · 5% dirty | 762 µs | 588 µs | 907 µs | 743 µs |
| Agent export · 10k entities · 100% dirty | 12,366 µs | 12,363 µs | 14,090 µs | 13,953 µs |
| Mirrored sprites · 10k · CPU paint | 1.974 ms | 1.429 ms | 5.565 ms | 1.980 ms |

The 5%-dirty median improved by **22.8%** and mirrored CPU paint by **27.6%**.
The rendering tails vary substantially across runs. GPU raster timing requires
a device profile. A zone allocation experiment showed no consistent gain and
was reverted. See the [raw measurements](data/performance_tuning.json) and
[methodology and regression checks](performance-baseline.md#performance-tuning).

## Level zone spatial filtering

A native Dart AOT microbenchmark on macOS arm64 compared the previous ordered
scan with spatial filtering. Each process used five warm-up updates and 15
measured updates. The table reports the median of each metric across five
alternating before/after runs, in milliseconds per system update. World
creation and event flushing were outside the timed region.

| Workload | Median before | Median after | P95 before | P95 after |
|---|---:|---:|---:|---:|
| Conveyor · 1,000 bodies / 10 sparse zones | 0.028 | 0.028 | 0.042 | 0.029 |
| Teleporter · 1,000 bodies / 10 sparse zones | 0.082 | 0.087 | 0.091 | 0.129 |
| Conveyor · 20,000 bodies / 200 sparse zones | 9.320 | 2.621 | 9.505 | 10.322 |
| Teleporter · 20,000 bodies / 200 sparse zones | 30.694 | 2.882 | 31.074 | 12.282 |
| Conveyor · 4,000 bodies / 80 clustered zones | 0.854 | 0.855 | 0.911 | 0.922 |
| Teleporter · 4,000 bodies / 80 clustered zones | 2.589 | 2.546 | 2.702 | 2.701 |

Large sparse median updates improved by approximately **3.6×** for conveyors
and **10.6×** for teleporters. Large conveyor and small teleporter P95 increased.
Short samples are sensitive to host load and allocation spikes. These results
do not establish device frame times.

See the [raw run metrics](data/level_zones_aot.json),
[benchmark source](../packages/zarvan_physics/benchmark/level_zones_benchmark.dart),
and [reproduction steps](performance-baseline.md#level-zones-spatial-filtering).

## Variable store microbenchmarks

The [benchmark](../packages/zarvan_core/benchmark/variable_store_benchmark.dart)
measures the core store with Dart 3.14.2 on macOS arm64. The local JIT run on
26 December 2026 used three warmups and 20 samples, or 10 for entity churn.
Times below are microseconds per workload. They are exploratory local results
and vary with host load and runtime mode.

| Workload | Median µs | P95 µs |
|---|---:|---:|
| 10,000 store reads | 413 | 480 |
| 10,000 plain map reads | 270 | 513 |
| 1,000 writes with 1,000 indexed triggers | 1,145 | 3,941 |
| 1,000 writes to one of 1,000 trigger dependencies | 672 | 974 |
| 10,000 entity binds and releases | 4,204 | 5,378 |
| 1,000 authored rule activations | 2,146 | 3,383 |
| 100 chained writes | 94 | 97 |

The process RSS was 380,944,384 bytes before binding 10,000 entities,
381,550,592 while bound and 381,583,360 after release. RSS includes the VM
and allocator and does not measure retained variable objects precisely.

The map baseline measures lookup alone. These local JIT results do not
establish a frame rate improvement or a release budget. Run
`dart run benchmark/variable_store_benchmark.dart` from
`packages/zarvan_core` to collect a local result. Other platforms and AOT
require separate measurements.

## Cross-engine benchmark comparison

**Recent same-scene test.** The newest direct three-engine scene comparison we found is [Coding Quests' same-village test (11 Nov 2026)](https://www.youtube.com/watch?v=Xl7u9tSB6FU). It uses the same village assets and recorded camera path in Godot 4.7, Unity 6.6 URP, and Unreal Engine 5.8, then compares each engine's visual setup and performance tuning. The creator describes a built-in-features-only test with no plugins. The video description does not publish a machine-readable dataset, so we link it as context rather than turn its results into scores.

**Quantitative game-creation scores.** The latest independent multi-engine dataset we found is [CEGame-Bench (arXiv, 19 Oct 2026)](https://arxiv.org/abs/2610.26098). It asks coding agents to build complete games from a design brief, then scores the resulting games by running them through real player input. The study has ten game tasks per engine. The table shows each engine's mean completion score **F** and the mean integration and gameplay score shares across seven model-and-tool configurations per engine.

| Engine | Mean completion score F / 100 | Integration D1 | Gameplay D2–D5 |
|---|---:|---:|---:|
| Godot | 27.6 | 88.7% | 23.4% |
| Unity | 55.2 | 97.0% | 56.9% |
| Unreal Engine | 33.7 | 94.6% | 30.4% |

These are **game-creation agent scores, not frame rate or runtime performance**. CEGame-Bench did not run ZARVAN; the ZARVAN runtime results below are measured separately in milliseconds per operation. The study's engine-swap experiment also found that the same game scored 10.4 points higher on Unity than Godot and 21.5 points higher on Unreal Engine than Godot; those results describe this benchmark's build, checks, and agent workflow, not a universal engine ranking. See the [paper and methodology](https://arxiv.org/abs/2610.26098) for task counts, score definitions, versions, and limitations.

## Official 2D Bunnymark reproduction

Godot's official benchmark project includes `Bunnymark Sprite 2d` scenes with 5,000, 10,000, and 20,000 sprites. We ran its official Sprite2D workload and the ZARVAN port on the same physical Samsung SM S731B, using the same portrait aspect ratio and Vulkan device. Godot 4.5.1 Mobile and ZARVAN Flutter profile AOT/Impeller each rendered the three workloads for five seconds after 30 warm-up frames. Godot reports per-frame rendering CPU and GPU timings; ZARVAN reports `CustomPainter.paint`, UI build, simulation and Flutter GPU raster timings. The ZARVAN logical viewport is 384×832 (1080×2340 physical pixels at DPR 2.8125); Godot renders to the phone's 1080×2340 surface. The bunny graphic is a generated silhouette with the same 26×37 px bounds; movement, tinting and scene bounds follow the official script. Raw samples and measurement scopes are in the [dataset](data/zarvan_godot_bunnymark.json).

![Same-phone Godot and ZARVAN Bunnymark CPU and GPU median timings with P95 whiskers](img/bunnymark-engine-comparison.svg)

<!-- BUNNYMARK_RESULTS_START -->
| Sprite count | Godot CPU render · median / P95 (ms) · SM S731B · 2026-12-19 | ZARVAN CPU paint · median / P95 (ms) · SM S731B · 2026-12-19 | Godot GPU render · median / P95 (ms) · SM S731B · 2026-12-19 | ZARVAN GPU raster · median / P95 (ms) · SM S731B · 2026-12-19 |
|---:|---|---|---|---|
| 5,000 | 1.049 / 1.211 | 0.909 / 2.386 | 3.748 / 4.631 | 0.908 / 2.174 |
| 10,000 | 1.371 / 1.546 | 2.870 / 5.559 | 5.112 / 5.860 | 1.437 / 8.967 |
| 20,000 | 2.485 / 2.824 | 3.530 / 5.048 | 7.164 / 8.485 | 9.947 / 13.574 |
<!-- BUNNYMARK_RESULTS_END -->

On-device profile captures also record visible and culled sprite counts, sprite draw-call count, and an estimated sprite-area/viewport-area ratio alongside Flutter `FrameTiming` raster duration. The ratio is a geometric fill estimate; it is not a GPU hardware overdraw counter and does not account for transparent texels.

The table and graph use the same-phone captures. Godot's separately published AMD / Intel / NVIDIA values remain in the raw dataset for context; they are not mixed into this direct comparison. Unity and Unreal have official profiling documentation, but we found no published result for this exact scene from either engine.

The Godot workload comes from the official [Bunnymark script at commit `ff8e67a`](https://github.com/godotengine/godot-benchmarks/blob/ff8e67af1eac6054f011ee7137163b64bd0bf7fb/benchmarks/rendering/bunnymark.gd). Unity's [Performance Testing package](https://docs.unity.cn/Packages/com.unity.test-framework.performance%403.2/manual/index.html) and Unreal's [`stat unit` documentation](https://dev.epicgames.com/documentation/unreal-engine/stat-commands-in-unreal-engine) describe measurement tools, but we found no published result for this exact scene from either engine.

This is a same-device workload comparison, not a fully identical renderer harness: Godot's render CPU/GPU timings and Flutter's paint/raster frame timings have different measurement scopes, and Godot uses its source texture while ZARVAN uses a same-bounds generated silhouette. Thermal state and run-to-run variance also affect the phone results. Read CPU and GPU columns independently and treat small differences cautiously; this is not a universal engine ranking. Reproduce the ZARVAN capture with `make rebenchmark`, select the physical phone, and see the [benchmark implementation](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_flutter/benchmark/bunnymark_device_benchmark.dart).

The [raw dataset](data/zarvan_godot_bunnymark.json) includes the desktop run, same-phone Godot and ZARVAN captures, sample counts and public Godot reference values. Run `make rebenchmark` to refresh ZARVAN's desktop data and optionally repeat the physical-phone profile capture. It refreshes the dataset, chart, README and bilingual benchmark pages, prints a summary, then asks whether to commit and push the generated update.

## ZARVAN's latest checked-in runtime results

### Fresh desktop capture · 22 Dec 2026

The full run measured **144 cases across six suites** on an Apple M1 Pro (macOS 27.2.1, Dart 3.14.2, Flutter 3.50.2). ECS, physics, memory, and concurrency use native Dart AOT. The rendering and gameplay suites use Flutter's headless test harness in JIT mode; rendering numbers are Dart CPU paint time, not GPU raster time. Each case records its iteration count in the raw dataset.

| Suite | Cases | Representative workload | Median | P95 |
|---|---:|---|---:|---:|
| ECS · AOT | 56 | Dense `Position` query · 1M entities | See raw dataset | See raw dataset |
| Physics · AOT | 33 | `raycastEntities` w/ `SpatialHash` · 50 rays, 10k | 0.085 ms/50rays | 0.110 ms |
| Memory · AOT | 7 | Entity allocation footprint · 100k entities | See raw dataset | Single-sample probe |
| Concurrency · AOT | 25 | Pathfinding batch · 32 jobs, sequential | 2.051 ms/batch | 2.413 ms |
| Rendering · Flutter test JIT CPU | 10 | `TileMap 128×128` (`StaticTileMapCache`) | 0.058 ms/paint | 0.171 ms |
| Gameplay · Flutter test JIT | 13 | Top-down action · 5k entities | 0.909 ms/tick | 1.104 ms |

Across **106 shared ECS, physics, and concurrency CPU cases**, the sum of case medians decreased from **609.804 ms** in the P0 capture to **174.642 ms** in the fresh run: **71.4% lower (3.49×)**. This sum aggregates separate tests; it is not one game's frame time. Memory probes are reported separately and are excluded from the 106-case aggregate.

| Suite | Shared cases | P0 sum of medians | Fresh sum of medians | Reduction |
|---|---:|---:|---:|---:|
| ECS | 54 | 396.647 ms | 103.490 ms | 73.9% |
| Physics | 27 | 117.931 ms | 23.885 ms | 79.7% |
| Concurrency | 25 | 95.225 ms | 47.267 ms | 50.4% |
| **Total** | **106** | **609.804 ms** | **174.642 ms** | **71.4%** |

![P0 baseline compared with the fresh ZARVAN runtime capture](img/runtime-suite-comparison.svg)

![Fresh gameplay and rendering benchmark medians and p95](img/runtime-workload-snapshot.svg)

![ECS query and collision scaling across workload sizes](img/runtime-scaling.svg)

The fresh [144-case JSON dataset](data/zarvan_runtime_2026-12-22.json) and [CSV](data/zarvan_runtime_2026-12-22.csv) record per-suite timestamps, SDKs, compilation modes, sample counts, and p95/p99 values. The previous [2026-12-19 capture](data/zarvan_runtime_2026-12-19.json), [P0 baseline](data/p0_baseline_aot.json), [Android P2-A dataset](data/p2_baseline_android_sm_s731b.json), and [full P0/P1/P2 report](performance-baseline.md) remain available for other comparisons.

## Post-processing cost

The benchmark uses 400 seeded procedural sprites and measures `FrameTiming`
after warm-up. Lower is better. Values are milliseconds per frame.

| Preset | Web avg · capped 1.6 MP | Android avg |
|---|---:|---:|
| Off | 3.14 ms | 4.55 ms |
| Bloom | 13.83 ms | 25.38 ms |
| CRT | 13.84 ms | 11.36 ms |
| Everything | 14.53 ms | 24.22 ms |

![Post-processing presets](img/postfx-presets.jpg)

The pixel cap reduces the web `everything` preset from **36.03 ms** at 5.2 MP
to **14.53 ms** at 1.6 MP in this run. The full dataset is versioned at
[`docs/data/postfx-benchmark.json`](https://github.com/arashrasoulzadeh/zarvan/blob/main/docs/data/postfx-benchmark.json).

![Frame time by preset](img/postfx-frame-time.svg)

![Snapshot cost by megapixels](img/postfx-cost-vs-pixels.svg)

## Reproduce locally

Run the benchmark suite from the package that owns the hot path, then compare
the output with the checked-in dataset. For rendering work, use a profile build
and record device, resolution, Flutter version, warm-up, sample count, and
whether the run is web/CanvasKit or native/Impeller.

To capture all six suites and regenerate the combined data and graphs, resolve
the package dependencies first, then run:

```bash
python3 tool/run_benchmarks.py --mode=full --aot --suites=ecs,physics,memory,concurrency,rendering --out-dir=build/benchmarks/YYYY-MM-DD
python3 tool/run_benchmarks.py --mode=full --suites=gameplay --out-dir=build/benchmarks/YYYY-MM-DD
python3 tool/gen_runtime_benchmark_charts.py --input-dir=build/benchmarks/YYYY-MM-DD --date=YYYY-MM-DD
```

The chart generator writes a dated JSON and CSV snapshot to `docs/data/` and
three SVGs to `docs/img/`. Keep the capture date and benchmark environment in
the documentation when refreshing the checked-in charts.

```bash
cd packages/zarvan_flutter
flutter pub get
flutter test
flutter test benchmark --reporter expanded
```

!!! warning "Interpret results in context"
    Frame time depends on resolution, refresh rate, backend, thermal state,
    and scene composition. Report p95 as well as average when a change is
    user-visible.

## Studio desktop CPU and memory

The Studio canvas test is a regression guard for CPU paint work, not a
measurement of application CPU, GPU frame time or temperature. Run it from
the Studio package:

```sh
cd packages/zarvan_studio
flutter pub get
flutter test test/level_canvas_performance_test.dart --reporter expanded
```

For a real macOS comparison, use the same Mac, Flutter SDK, project copy,
window size, power mode and display configuration for both revisions. Launch
Studio with `flutter run -d macos --profile` and let the scene settle for at
least 30 seconds. Close unrelated builds and record whether a Dart language
server or game subprocess is running. Do not compare a debug run with a
profile run.

Find the Studio process with `pgrep -fl zarvan_studio` (or Activity Monitor).
Record its PID and any relevant Dart language server, game, or build-process
PIDs separately. In another terminal, substitute the actual PID below and
capture a 60-second series without installing additional tools:

```sh
pid=12345
{
  printf '%s\n' 'utc,pid,cpu_percent,rss_kib,cpu_time'
  for i in $(seq 1 12); do
    printf '%s,' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    LC_ALL=C ps -p "$pid" -o pid=,pcpu=,rss=,time= | awk '
      NF == 4 {printf "%s,%s,%s,%s\n", $1,$2,$3,$4; found=1}
      END {if (!found) exit 1}' || break
    sleep 5
  done
} > studio-idle.csv
```

Repeat with separate output filenames and the relevant process IDs for each
scenario:

| Scenario | Hold constant |
| --- | --- |
| Home or idle editor | No project edits or builds |
| Large level, visible preview | Same scene and camera; preview running |
| Hidden preview | Same scene; switch to another document |
| Inactive window | Same documents; focus another application |
| Preview restart | Same atlas files and restart sequence |

Repeat each scenario at least three times per revision. Compare median and
peak sampled CPU percentage and RSS, and the change in cumulative CPU time.
RSS is resident memory, not unique memory or GPU allocation; do not sum it
across processes as if it were unique memory. The `ps` CPU percentage is an
OS-reported smoothed value (100% corresponds to one logical CPU on macOS),
not an instantaneous utilization measurement. Use cumulative CPU-time
deltas for an interval estimate. A missing process makes the final CSV row
incomplete; discard that row and repeat the run if the process exited early.
Use Activity Monitor or Instruments for system-wide CPU, memory, energy and
thermal analysis. Record the Mac model, OS, SDK, commit, scenario and
measurement method with every result. CI timings alone cannot establish
reduced Mac heating or sustained 60 FPS.

## P0/P1 Engine & Android Device Baseline

The benchmark suite covers ECS (up to 1,000,000 entities), physics, memory layout,
isolate concurrency, real-world gameplay workloads, and on-device Android Profile
AOT + Impeller Vulkan `FrameTiming` measurements on a physical **Samsung SM-S731B**
(Exynos 2400e, Android 17, 1080×2340 @ 450 dpi):

- **Total P0 → P2 CPU improvement**:
  - **Desktop (Apple M1 Pro AOT)**: **-68.0% (3.12× faster)** across all 106 shared CPU benchmarks.
  - **Mobile (Samsung SM-S731B Android 17 Profile AOT)**: **-82.6% (5.76× faster)** across all 13 CPU benchmarks, with **0 / 90 dropped frames** across all 10 GPU scenes.
- **Mixed-radius collision (`1x r=200 + 2,000x r=4`)**: **42.43 ms → 0.95 ms** (M1 Pro, **44.6× faster**) and **44.46 ms → 1.38 ms** (Android, **32.2× faster**).
- **Dense 5,000-entity collision on Android**: **2.92 ms → 1.97 ms (-32.5%)**.
- **10,000 visible batched sprites on Android**: **1.09 ms** GPU raster median, **3.46 ms** avg paint (pooled `_SpriteBatchPool`), **0 / 90 dropped frames** at 60 FPS.
- **8-light 48-ray CPU shadows on Android**: UI median **2.32 ms → 1.32 ms (-43%)**, GPU median **4.14 ms**, **0 / 90 dropped frames**.
- **Reproduce all suites**: `python3 tool/run_benchmarks.py --mode=full --aot` (desktop) or `packages/zarvan_flutter/benchmark/mobile_profile_benchmark.dart` (on-device `--profile`).

See the full Before/After report, datasets, and P2 roadmap in [P0/P1 Performance Baseline & Optimization Roadmap](performance-baseline.md).

## More measurements

- [P0 Performance Baseline & Optimization Roadmap](performance-baseline.md)
- [Rendering pipeline](concepts/rendering.md)
- [Performance concepts](concepts/performance.md)
- [Post-processing and screen effects](concepts/post-processing.md)

## Render order and sprite culling

Three runs per variant on macOS arm64 with Dart 3.14.2 measured CPU paint in
Flutter's test harness. The table shows the median of the three run medians
and the median of the three P95 values. Each run used 5 warmup and 30 measured
frames. The focused shape runs alternated baseline and optimized source.

| Workload | Median before | Median after | P95 before | P95 after |
|---|---:|---:|---:|---:|
| 10k shapes, same depth | 10.174 ms | 8.690 ms | 15.685 ms | 13.938 ms |
| 10k shapes, mixed depth | 11.557 ms | 12.210 ms | 17.656 ms | 17.795 ms |
| 10k batched sprites | 1.174 ms | 1.142 ms | 2.424 ms | 2.171 ms |
| 10k mirrored sprites | 1.971 ms | 2.030 ms | 2.481 ms | 2.476 ms |
| 5k sprites, 90% off screen | 0.423 ms | 0.383 ms | 0.842 ms | 0.923 ms |

Ordered shapes improved by 14.6% at the median. Mixed depth shapes were 5.6%
slower. Sprite results varied by workload. These timings exclude GPU raster
work and do not establish an FPS improvement. The baseline included the
preexisting local renderer changes. Full suite runs were collected before and
after in groups, so host load may affect the comparison.

[Per-run measurements](data/render_order_tuning.json) include all cases.
Run `flutter test --no-pub benchmark/rendering_stress_benchmark_test.dart --reporter expanded`
from `packages/zarvan_flutter`. Set `ZARVAN_BENCH_JSON_OUT` to an output path to
save the report. Use `--name '10k shapes'` to run the focused cases. Compare
against the same checkout with the renderer optimization reverted.
