---
title: "Performance and benchmarks"
description: "Latest measured ZARVAN runtime benchmarks on Android and desktop, plus scoped cross-engine comparisons."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">LATEST MEASURED DATA · REPRODUCIBLE PROFILES</p>

# Performance and benchmarks

This page reports the **latest measured runtime snapshot** of ZARVAN — strictly current measurements with no historical series or before/after tuning tables. Cross-engine benchmarks are kept in a dedicated section with clear scope notes so game-creation scores and runtime frame timings are never conflated.
</div>

<div class="zv-metrics">
<div class="zv-metric-card"><strong>42 / 83</strong><span>Android scenes · 144 FPS Lock (P95 + dRSS gated)</span></div>
<div class="zv-metric-card"><strong>1.88 / 2.48 ms</strong><span>Platformer 1M map · UI / GPU · 0/54 jank</span></div>
<div class="zv-metric-card"><strong>3.14 ms</strong><span>Web avg · 400 sprites · Post-FX off</span></div>
</div>

!!! tip "How to read these charts & tables"
    - **Timings (`ms`, `µs`, `P95`):** **↓ Lower is better** — less time per operation leaves more headroom inside the `16.7 ms` (60 FPS), `8.3 ms` (120 FPS), and `6.9 ms` (144 FPS) frame budgets.
    - **FPS lock counts & completion scores (`F / 100`, `%`):** **↑ Higher is better**.

## 1. Android device profile · 28 Dec 2026 { #android-profile-2026-12-28 }

Measured in **Flutter Profile AOT** on a physical **Samsung SM S731B** (Exynos 2400e, Android 17 / API 37, Impeller Vulkan, `384×832` logical viewport, DPR `2.8125`) across **141 fullscreen cases** (extended warmup ≥ 30 frames, 1.5× sample frames). Raw dataset: [android_sm_s731b_2026-12-28.json](data/android_sm_s731b_2026-12-28.json).

**GPU grade summary (83 render scenes, gated on P95 + zero jank + `dRSS < 25 MB` · ↑ more in green is better):**
**42** `144 FPS Lock` (50.6%) · **9** `120 FPS Lock` (10.8%) · **16** `60 FPS Lock` (19.3%) · **13** `Over 60 Jank` (15.7%) · **3** `Critical Drop` (3.6%: `unity2d.sprites_250k_static`, `unity2d.sprites_250k_moving`, `mobile.ultra.shapes_150k_mixed`).

![ZARVAN Latest Android GPU Grades (81 Render Scenes) — More in green is better](img/runtime-suite-comparison.svg)

### Rendering & tilemap workloads (↓ Lower times are better)

| Scene | UI Median ↓ | GPU Median ↓ | GPU P95 ↓ | Jank (60 FPS) ↓ | Grade ↑ |
|---|---:|---:|---:|---:|---|
| `mobile.render.sprites.batched.n10000` | 1.59 ms | 0.68 ms | 0.89 ms | 0/90 | `144 FPS Lock` |
| `mobile.render.parallax.5_layers` | 0.42 ms | 0.78 ms | 1.02 ms | 0/75 | `144 FPS Lock` |
| `mobile.render.tilemap.128x128.cached` | 1.04 ms | 2.09 ms | 2.48 ms | 0/90 | `144 FPS Lock` |
| `mobile.stress.tilemap_cache_zoom.512x512` | 2.56 ms | 0.96 ms | 2.70 ms | 0/45 | `144 FPS Lock` |
| `algo.render.frame_pacing_soak.180f` | 4.69 ms | 0.64 ms | 1.13 ms | 0/180 | `144 FPS Lock` |
| `unity2d.sprite_animation.10k_animated` | 3.18 ms | 1.29 ms | 2.91 ms | 0/36 | `144 FPS Lock` |
| `unity2d.lighting_night_city.128_lights` | 3.05 ms | 1.08 ms | 1.98 ms | 0/36 | `144 FPS Lock` |
| `mobile.brutal.nineslice_storm.1k_panels` | 2.73 ms | 1.72 ms | 2.52 ms | 0/36 | `144 FPS Lock` |
| `algo.render.fillrate_overdraw.16x` | 1.24 ms | 2.09 ms | 2.83 ms | 0/45 | `144 FPS Lock` |
| `unity2d.ribbon_bullet_trails.2500_x16` | 4.73 ms | 2.38 ms | 2.86 ms | 0/36 | `144 FPS Lock` |
| `mobile.ultra.shape_hell.45k_mixed` | 7.50 ms | 4.14 ms | 4.26 ms | 0/54 | `120 FPS Lock` |
| `mobile.stress.lighting_64_halfres` | 4.25 ms | 5.11 ms | 8.11 ms | 0/60 | `120 FPS Lock` |
| `mobile.brutal.lighting_64_gpu_shadows` | 3.88 ms | 23.86 ms | 24.76 ms | 53/54 | `Over 60 Jank` |
| `algo.render.frustum_cull.50k_98pct` | 6.89 ms | 1.17 ms | 1.81 ms | 0/45 | `60 FPS Lock` |
| `unity2d.rts_army.20k_units_selection` | 5.69 ms | 2.93 ms | 3.96 ms | 0/36 | `60 FPS Lock` |
| `unity2d.platformer.huge_level_1024` | 1.12 ms | 4.53 ms | 9.95 ms | 0/36 | `60 FPS Lock` |

![Latest GPU Raster Time — Median and P95 (Lower is better)](img/runtime-workload-snapshot.svg)

### Extreme ceilings (↓ Lower times are better)

| Scene | UI Median ↓ | GPU Median ↓ | GPU P95 ↓ | Grade ↑ |
|---|---:|---:|---:|---|
| `unity2d.grand_finale.all_systems_60k` | 20.12 ms | 5.72 ms | 10.84 ms | `Over 60 Jank` |
| `unity2d.shapes_100k_mixed` | 18.65 ms | 11.58 ms | 12.80 ms | `Over 60 Jank` |
| `unity2d.sprites_250k_static` | 33.60 ms | 11.51 ms | 13.94 ms | `Critical Drop` |
| `unity2d.sprites_250k_moving` | 36.09 ms | 13.57 ms | 15.76 ms | `Critical Drop` |

### ECS, physics & concurrency (on-device AOT · ↓ Lower times are better)

| Category | Workload | Median ↓ | P95 ↓ |
|---|---|---:|---:|
| ECS | `MovementSystem` · 1,000,000 entities | 4.412 ms/tick | 9.046 ms |
| ECS | Contiguous iteration · 500,000 entities | 1.160 ms/pass | 1.198 ms |
| ECS | `FixedStepper` integrate · 100,000 entities | 0.359 ms/tick | 0.401 ms |
| ECS | Structural add/remove churn · 20,000 entities | 0.805 ms/pass | 6.389 ms |
| ECS | Typed `EventBus` dispatch · 100,000 events | 5.483 ms/100k | 5.997 ms |
| Physics | `RigidBodyWorld2D` · 2,000 bodies | 1.306 ms/tick | 1.460 ms |
| Physics | `RigidBodyWorld2D` stack · 500 bodies (4 iters) | 0.286 ms/tick | 0.314 ms |
| Physics | Dense collision · 5,000 entities | 0.826 ms/tick | 0.851 ms |
| Physics | Mixed-radius collision · 2,000 entities | 0.931 ms/tick | 0.957 ms |
| ECS | Binary snapshot+delta · 20,000 entities | 36.476 ms/cycle | 68.709 ms |
| ECS | JSON save+load · 20,000 entities | 208.676 ms/cycle | 224.074 ms |
| Physics | Broadphase spatial hash · 100,000 entities | 15.570 ms | 15.942 ms |
| Physics | CCD swept raycasts · 2,000 bullets vs 10k | 2.297 ms | 6.121 ms |
| Physics | Verlet chains · 50×48 (2,400 nodes) | 2.280 ms/tick | 2.419 ms |
| Pathfinding | A* spiral maze · 128×128 | 0.070 ms/path | 0.076 ms |
| Concurrency | `JobSystem` pathfinding batch · 64 (4 workers) | 2.248 ms/batch | 2.636 ms |

![Fastest 12 On-Device CPU and Physics Benchmarks — Median and P95 (Lower is better)](img/runtime-scaling.svg)

Single-run mobile GPU medians vary with thermal state and clock scaling.

## 2. Cross-engine comparison

### Official 2D Bunnymark (same physical phone · ↓ Lower is better)

Godot 4.5.1 Mobile and ZARVAN (Flutter Profile AOT / Impeller) ran the official Sprite2D Bunnymark workload on the same **Samsung SM S731B** (Vulkan, portrait aspect, 30 warm-up frames, 5-second capture). Raw dataset: [zarvan_godot_bunnymark.json](data/zarvan_godot_bunnymark.json).

![Same-phone Godot and ZARVAN Bunnymark CPU and GPU median timings with P95 whiskers (Lower is better)](img/bunnymark-engine-comparison.svg)

<!-- BUNNYMARK_RESULTS_START -->
| Sprite count | Godot CPU render ↓ · median / P95 (ms) · SM S731B · 2026-12-19 | ZARVAN CPU paint ↓ · median / P95 (ms) · SM S731B · 2026-12-19 | Godot GPU render ↓ · median / P95 (ms) · SM S731B · 2026-12-19 | ZARVAN GPU raster ↓ · median / P95 (ms) · SM S731B · 2026-12-19 |
|---:|---:|---:|---:|---:|
| 5,000 | 1.049 / 1.211 | 0.909 / 2.386 | 3.748 / 4.631 | 0.908 / 2.174 |
| 10,000 | 1.371 / 1.546 | 2.870 / 5.559 | 5.112 / 5.860 | 1.437 / 8.967 |
| 20,000 | 2.485 / 2.824 | 3.530 / 5.048 | 7.164 / 8.485 | 9.947 / 13.574 |
<!-- BUNNYMARK_RESULTS_END -->

Read CPU and GPU columns independently: Godot's renderer CPU/GPU timers and Flutter's paint/raster frame timings cover slightly different scopes, and the sprite graphic in ZARVAN is a same-bounds `26×37` silhouette. Source workload: [Godot Bunnymark (`ff8e67a`)](https://github.com/godotengine/godot-benchmarks/blob/ff8e67af1eac6054f011ee7137163b64bd0bf7fb/benchmarks/rendering/bunnymark.gd).

### AI game-creation scores (CEGame-Bench · ↑ Higher is better)

[CEGame-Bench (arXiv, 19 Oct 2026)](https://arxiv.org/abs/2610.26098) measures how well coding agents build complete playable games — **not frame rate or runtime performance**. ZARVAN is not included in that study; the table is shown solely as industry context.

| Engine | Mean completion score F / 100 ↑ | Integration D1 ↑ | Gameplay D2–D5 ↑ |
|---|---:|---:|---:|
| Godot | 27.6 | 88.7% | 23.4% |
| Unity | 55.2 | 97.0% | 56.9% |
| Unreal Engine | 33.7 | 94.6% | 30.4% |

## 3. Post-processing cost (↓ Lower is better)

Measured with 400 seeded procedural sprites via `FrameTiming` after warm-up (`ms/frame`, **↓ lower is better**). Raw dataset: [`docs/data/postfx-benchmark.json`](https://github.com/arashrasoulzadeh/zarvan/blob/main/docs/data/postfx-benchmark.json).

| Preset | Web avg ↓ · capped 1.6 MP | Android avg ↓ |
|---|---:|---:|
| Off | 3.14 ms | 4.55 ms |
| Bloom | 13.83 ms | 25.38 ms |
| CRT | 13.84 ms | 11.36 ms |
| Everything | 14.53 ms | 24.22 ms |

![Post-processing presets](img/postfx-presets.jpg)

![Post-FX frame time on Web — before vs after 1.6 MP cap (Lower is better)](img/postfx-frame-time.svg)

![Post-FX frame time on Android phone with 120/60 FPS budgets (Lower is better)](img/postfx-phone-frame-time.svg)

![Snapshot cost by megapixels (Lower is better)](img/postfx-cost-vs-pixels.svg)

## 4. Subsystem microbenchmarks (latest · ↓ Lower is better)

### Observation & export { #observation-and-allocation-diagnostics }

Latest native macOS arm64 AOT probes ([observation_profiles.json](data/observation_profiles.json), [filtered_snapshots.json](data/filtered_snapshots.json)):

| Workload | Median |
|---|---:|
| Sparse ID-filtered snapshot · 10 of 100k entities (no JSON encode) | 7.4 µs |
| Trusted delta export · 10k entities, 5% dirty | 586 µs |
| Adaptive export · 10k entities, 5% dirty | 608 µs |
| Spatial projection · 5% region of 10k entities | 557 µs |

### Delta export & mirrored sprites { #performance-tuning }

Latest macOS arm64 medians ([performance_tuning.json](data/performance_tuning.json)):

| Workload | Median | P95 |
|---|---:|---:|
| Agent export · 10k entities · 5% dirty | 588 µs | 743 µs |
| Agent export · 10k entities · 100% dirty | 12,363 µs | 13,953 µs |
| Mirrored sprites · 10k · CPU paint | 1.429 ms | 1.980 ms |

### Level zone spatial filtering { #level-zone-spatial-filtering }

Latest macOS arm64 Dart AOT medians ([level_zones_aot.json](data/level_zones_aot.json), ms per update):

| Workload | Median | P95 |
|---|---:|---:|
| Conveyor · 1,000 bodies / 10 sparse zones | 0.028 ms | 0.029 ms |
| Teleporter · 1,000 bodies / 10 sparse zones | 0.087 ms | 0.129 ms |
| Conveyor · 20,000 bodies / 200 sparse zones | 2.621 ms | 10.322 ms |
| Teleporter · 20,000 bodies / 200 sparse zones | 2.882 ms | 12.282 ms |
| Conveyor · 4,000 bodies / 80 clustered zones | 0.855 ms | 0.922 ms |
| Teleporter · 4,000 bodies / 80 clustered zones | 2.546 ms | 2.701 ms |

### Render order & sprite culling { #render-order-and-sprite-culling }

Latest macOS arm64 Flutter test CPU-paint medians ([render_order_tuning.json](data/render_order_tuning.json)):

| Workload | Median | P95 |
|---|---:|---:|
| 10k shapes, same depth | 8.690 ms | 13.938 ms |
| 10k shapes, mixed depth | 12.210 ms | 17.795 ms |
| 10k batched sprites | 1.142 ms | 2.171 ms |
| 10k mirrored sprites | 2.030 ms | 2.476 ms |
| 5k sprites, 90% off screen | 0.383 ms | 0.923 ms |

### Variable store microbenchmarks

Local macOS arm64 JIT run ([variable_store_benchmark.dart](../packages/zarvan_core/benchmark/variable_store_benchmark.dart), Dart 3.14.2):

| Workload | Median µs | P95 µs |
|---|---:|---:|
| 10,000 store reads | 413 | 480 |
| 10,000 plain map reads | 270 | 513 |
| 1,000 writes with 1,000 indexed triggers | 1,145 | 3,941 |
| 1,000 writes to one of 1,000 trigger dependencies | 672 | 974 |
| 10,000 entity binds and releases | 4,204 | 5,378 |
| 1,000 authored rule activations | 2,146 | 3,383 |
| 100 chained writes | 94 | 97 |

## 5. Reproduce locally & on device

```bash
# Desktop full suites (AOT)
python3 tool/run_benchmarks.py --mode=full --aot --suites=ecs,physics,memory,concurrency,rendering --out-dir=build/benchmarks/YYYY-MM-DD
python3 tool/run_benchmarks.py --mode=full --suites=gameplay --out-dir=build/benchmarks/YYYY-MM-DD
python3 tool/gen_runtime_benchmark_charts.py --input-dir=build/benchmarks/YYYY-MM-DD --date=YYYY-MM-DD

# Physical Android device (Profile AOT)
cd packages/zarvan_flutter
flutter run --profile -d <device-id> -t benchmark/mobile_profile_benchmark.dart

# Studio desktop canvas guard
cd packages/zarvan_studio
flutter test test/level_canvas_performance_test.dart --reporter expanded
```

!!! warning "Interpret results in context"
    Frame time depends on resolution, refresh rate, backend, thermal state, and scene composition. Always report P95 alongside the median for user-visible workloads.

## Related docs

- [Rendering pipeline](concepts/rendering.md)
- [Performance concepts](concepts/performance.md)
- [Post-processing and screen effects](concepts/post-processing.md)
- [Baseline methodology](performance-baseline.md)
