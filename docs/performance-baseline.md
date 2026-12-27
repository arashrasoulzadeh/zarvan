---
title: "P0 Performance Baseline & Optimization Roadmap"
description: "Reproducible P0 benchmark baseline for ZARVAN across ECS, physics, rendering, gameplay workloads, memory, and concurrency, plus evidence-backed P1/P2 recommendations."
---

# ZARVAN P0 Performance Baseline & Optimization Roadmap

This report establishes ZARVAN's reproducible P0 performance baseline and prioritizes P1/P2 architectural improvements using measured data rather than assumptions. It is a historical benchmark/design record; the single live list of unfinished work is [TODO.md](../TODO.md), not the historical recommendations below.

- **Machine-readable datasets**:
  - **P0 (Before)**: [`p0_baseline_aot.json`](data/p0_baseline_aot.json), [`p0_baseline_aot.csv`](data/p0_baseline_aot.csv), [`p0_baseline_jit.json`](data/p0_baseline_jit.json), [`p0_baseline_android_sm_s731b.json`](data/p0_baseline_android_sm_s731b.json)
  - **P1 (After P1)**: [`p1_baseline_aot.json`](data/p1_baseline_aot.json), [`p1_baseline_aot.csv`](data/p1_baseline_aot.csv), [`p1_baseline_android_sm_s731b.json`](data/p1_baseline_android_sm_s731b.json)
  - **P2 (After P2-A + P2-B safe batches)**: [`p2_baseline_aot.json`](data/p2_baseline_aot.json), [`p2_baseline_aot.csv`](data/p2_baseline_aot.csv), [`p2_baseline_android_sm_s731b.json`](data/p2_baseline_android_sm_s731b.json) — cumulative P0 → P2 CPU improvement: **-68.0% (3.12× faster)** on Apple M1 Pro AOT (106 common cases) and **-82.6% (5.76× faster)** on Samsung SM-S731B Android 17 Profile AOT (P2-A; phone disconnected during P2-B run).
- **Unified runner**: `python3 tool/run_benchmarks.py --mode=smoke|full [--aot] [--compare=<baseline.json>]`
- **CI workflow**: `.github/workflows/benchmarks.yml`

## 1. Environment & Methodology

### Measured Host Environment

| Property | Value |
|---|---|
| Host CPU | Apple M1 Pro (8 cores) |
| RAM | 16.0 GiB (17,179,869,184 bytes) |
| OS | macOS 27.2.1 (Build 26B131, `macos_arm64`) |
| Dart SDK | 3.14.2 (stable) |
| Flutter SDK | 3.50.2 (stable) · DevTools 2.61.0 |
| Commit | `3c9f01b8` |
| Modes Measured | Native ARM64 AOT (`dart compile exe`), Dart VM JIT (`dart run`), Flutter test CPU paint (`flutter test --no-pub`) |

### Cross-Platform Coverage Matrix

| Target | Harness Support | Measured in this P0 Run | Notes |
|---|---|---|---|
| Native AOT (macOS arm64) | Supported (`--aot`) | **Yes** | Primary CPU simulation baseline (no JIT tier-up jitter) |
| Headless Dart VM (JIT) | Supported | **Yes** | Includes all 4 pure-Dart suites |
| Flutter Test Canvas (CPU paint) | Supported | **Yes** | Measures Dart-side `CustomPainter.paint` CPU time only; **not GPU rasterization** |
| Android (Impeller Vulkan, ARM64 Profile) | Supported (`mobile_profile_benchmark.dart`) | **Yes — Samsung SM-S731B** | Real Exynos 2400e (`s5e9945`), Android 17 (API 37), 1080×2340 @ 450 dpi, real UI + GPU `FrameTiming` |
| iOS (Impeller Metal) | Supported via `FrameTimingMonitor` + `mobile_profile_benchmark.dart` | **Not available on this host** | No iOS device attached |
| Windows / Linux Desktop | Supported (`tool/run_benchmarks.py`, `.github/workflows/benchmarks.yml`) | **Not available on this host** | CI runs Linux `ubuntu-24.04` smoke suite |
| Web (JS / Wasm) | `package:zarvan_core/benchmark.dart` is `dart:io`-free | **Not measured in this run** | `JobSystem` isolates are unavailable on Web; asset worker uses Web Workers |

### Methodology

- Fixed deterministic seed (`seed = 42`) across all comparable runs.
- Initialization time (`initMs`) is measured separately from steady-state warm-up and measurement loops.
- Every case reports `mean`, `median`, `min`, `max`, `p95`, `p99`, `stdDev`, `ops/s`, and frame-budget compliance against 30 FPS (33.33 ms), 60 FPS (16.67 ms), 90 FPS (11.11 ms), 120 FPS (8.33 ms), and 144 FPS (6.94 ms) at P95.

---

## 2. Measured Baseline Results

### P0-A: ECS Benchmarks (Native ARM64 AOT)

| Benchmark | Entities | Median (ms) | P95 (ms) | P99 (ms) | Budget (P95) |
|---|---:|---:|---:|---:|---|
| Entity spawn+destroy (full core registry, 3 comps) | 1,000 | 2.409 | 2.581 | 2.640 | — |
| Entity spawn+destroy (3-comp minimal registry) | 1,000 | 1.135 | 1.305 | 1.333 | — |
| Entity spawn+destroy (full core registry, 3 comps) | 10,000 | 24.369 | 25.918 | 26.244 | — |
| Entity spawn+destroy (3-comp minimal registry) | 10,000 | 11.868 | 13.473 | 13.699 | — |
| Entity spawn+destroy (full core registry, 3 comps) | 50,000 | 134.515 | 145.780 | 148.657 | — |
| `ComponentStore.get` + mutate | 100,000 | 0.316 | 0.474 | 0.634 | — |
| `World.getComponent` + mutate (`Map<Type>` lookup) | 100,000 | 1.544 | 1.975 | 2.299 | — |
| `query<Position>` (100% dense) | 10,000 | 0.038 | 0.060 | 0.065 | 144 FPS |
| `query<Position>` (100% dense) | 100,000 | 0.414 | 3.441 | 3.587 | 144 FPS |
| `query<Position>` (100% dense) | 1,000,000 | 4.746 | 5.386 | 5.389 | 144 FPS |
| `query2<Position, Velocity>` (50% density) | 1,000,000 | 6.277 | 20.184 | 22.614 | 30 FPS |
| `query3<Position, Velocity, Collider>` (10% density) | 100,000 | 0.149 | 0.283 | 0.331 | 144 FPS |
| `WorldView.entitiesWith<Position>` (`sync*`) | 10,000 | 0.363 | 0.479 | 0.892 | 144 FPS |
| `FixedStepper` + `World.step` (integrate) | 100,000 | 0.245 | 0.292 | 0.293 | 144 FPS |
| `World.step` with 1,000 deferred spawn+destroy/tick | 4,000 | 1.825 | 2.121 | 2.463 | 144 FPS |
| `World.toJson` + `jsonEncode` | 10,000 | 32.194 | 32.582 | 32.616 | — |
| `jsonDecode` + `World.load` | 10,000 | 94.995 | 95.578 | 95.630 | — |
| `WorldSnapshot.capture` | 5,000 | 19.423 | 22.376 | 22.638 | — |
| `WorldSnapshot.restoreInto` (10% dirty) | 5,000 | 28.763 | 29.302 | 29.350 | — |

### P0-B: Physics Benchmarks (Native ARM64 AOT)

| Benchmark | Entities | Median (ms) | P95 (ms) | P99 (ms) | Budget (P95) |
|---|---:|---:|---:|---:|---|
| Movement + Collision (dense spacing=8) | 1,000 | 0.345 | 0.420 | 0.489 | 144 FPS |
| Movement + Collision (dense spacing=8) | 5,000 | 1.762 | 2.049 | 2.480 | 144 FPS |
| Movement + Collision (dense spacing=8) | 10,000 | 3.456 | 3.733 | 3.755 | 144 FPS |
| Movement + Collision (sparse spacing=64) | 10,000 | 2.417 | 2.478 | 2.479 | 144 FPS |
| **Collision mixed-radius (`1x r=200 + 500x r=4`)** | 501 | 2.692 | 3.067 | 3.073 | 144 FPS |
| **Collision mixed-radius (`1x r=200 + 2000x r=4`)** | 2,001 | **42.434** | **44.279** | **44.532** | **<30 FPS** |
| `SpatialHash` clear+insert+pairs | 50,000 | 17.605 | 18.986 | 19.036 | 30 FPS |
| `WorldSpatial.findNear` (20 queries) | 10,000 | 0.849 | 0.957 | 0.995 | 144 FPS |
| `raycastEntities` (50 rays) | 10,000 | 3.423 | 3.704 | 3.743 | 144 FPS |
| `raycastTileMap` (200 rays, 128×128 grid) | 16,384 | 0.026 | 0.027 | 0.027 | 144 FPS |
| A* `findPath` corner-to-corner (128×128) | 16,384 | 0.919 | 1.116 | 1.162 | 144 FPS |
| **A* `PathfindingJob` linear frontier (128×128)** | 16,384 | **31.103** | **31.341** | **31.363** | **30 FPS** |
| `PushableSystem` (50 pushables × 2,000 colliders) | 2,000 | 1.003 | 1.936 | 2.709 | 144 FPS |

### P0-C: Rendering Benchmarks (CPU Paint Time + Static Shader Cost)

> [!IMPORTANT]
> The table below measures **Dart-side CPU `CustomPainter.paint` recording time** inside `flutter test`, **not GPU rasterization time**. Do not infer GPU frame times from these numbers.

| Scene (CPU Paint Time) | Entities | Median (ms) | P95 (ms) | Notes |
|---|---:|---:|---:|---|
| Visible sprites (`drawRawAtlas` batched) | 100 | 0.286 | 0.913 | Single `Float32List` batch |
| Visible sprites (`drawRawAtlas` batched) | 1,000 | 0.211 | 0.319 | Batching amortizes draw call |
| Visible sprites (`drawRawAtlas` batched) | 10,000 | 2.279 | 5.409 | Per-frame `Float32List` allocation |
| Camera pan+zoom + viewport culling (90% off-screen) | 5,000 | 1.030 | 1.909 | `spriteOnScreen` conservative cull |
| TileMap 128×128 (uncached) | 16,384 | 0.327 | 0.927 | Per-tile `drawImageRect` |
| TileMap 128×128 (`StaticTileMapCache`) | 16,384 | 0.160 | 0.302 | **2.0×–3.1× faster** CPU paint |
| Particles (50 emitters, ~500 live) | 350 | 0.342 | 0.984 | Uses `drawAtlas` + per-frame list allocs |
| Dynamic lighting (8 lights, unshadowed) | 8 | 0.252 | 0.570 | Calls `_collectLightRenderInfo` twice |
| Dynamic lighting (8 lights, CPU shadows 48 rays) | 8 | 0.546 | 1.060 | 2.2× cost; double light collection |
| UI overlays (50 HudBars + 50 Text + FPS) | 50 | 0.272 | 0.702 | `TextPainterCache` active |

**Static GLSL Shader Cost (`tool/shader_cost.dart ../zarvan_rendering/shaders`) — Top 5 heaviest of 28 shaders:**

1. `portal.frag` — score **219** (2 nested loops, 48 weighted texture reads, 27 weighted transcendentals)
2. `blossom.frag` — score **124** (10 loops, 124 weighted transcendentals)
3. `glow.frag` — score **92** (18 weighted texture reads, 20 weighted transcendentals)
4. `lanterns.frag` — score **45** (2 nested loops, 41 weighted transcendentals)
5. `post_fx.frag` — score **38** (2 nested loops, 34 weighted transcendentals)

Additionally, Flutter 3.50.2's shader compiler emits Windows compilation warnings (`flutter/issues/190809` — texture samplers alongside multiple `return` statements in `main()`) for `orb.frag`, `normal_mapping.frag`, `normal_mapping_combined.frag`, and `post_fx.frag`.

### P0-G: Real Android Device Profile Results (Samsung SM-S731B, Android 17, Impeller Vulkan)

Measured in **Flutter Profile AOT** mode on a physical **Samsung SM-S731B** (Exynos 2400e / `s5e9945`, 10 cores, 7.0 GiB RAM, 1080×2340 @ 450 dpi, Flutter 3.50.2). Dataset: [`docs/data/p0_baseline_android_sm_s731b.json`](data/p0_baseline_android_sm_s731b.json).

**On-Device CPU (ARM64 AOT):**

| Benchmark | Entities | Median (ms) | P95 (ms) | Budget (P95) |
|---|---:|---:|---:|---|
| `FixedStepper + World.step` (integrate) | 100,000 | 0.624 | 0.683 | 144 FPS |
| `Entity spawn+destroy` (core vs minimal) | 10,000 | 30.239 vs 16.271 | 30.635 vs 16.560 | — |
| `WorldSnapshot.capture` / `restoreInto` (10% dirty) | 5,000 | 18.629 / 27.459 | 23.497 / 28.172 | — |
| Movement + Collision (dense spacing=8) | 5,000 | 2.924 | 3.271 | 144 FPS |
| **Collision mixed-radius (`1x r=200 + 2000x r=4`)** | 2,001 | **44.456** | **44.552** | **<30 FPS** |
| A* `findPath` vs `PathfindingJob` (128×128) | 16,384 | 1.095 vs **29.020** | 1.139 vs **30.038** | 144 / 30 FPS |
| `PathfindingJob` batch=32 (1 vs 4 workers) | 32 | 18.727 → **7.888** | 19.802 → **7.982** | **2.37× speedup** |

**On-Device Real UI & GPU `FrameTiming` (90 measured frames after 20 warm-up frames, 0/90 jank frames > 16.67 ms across all 10 scenes):**

| Scene | UI Med / P95 (ms) | GPU Raster Med / P95 (ms) | GPU Max (ms) | CPU Paint Avg (ms) |
|---|---:|---:|---:|---:|
| Visible sprites (`drawRawAtlas`, n=1,000) | 1.08 / 1.65 | 1.24 / 1.86 | 1.95 | 0.62 |
| Visible sprites (`drawRawAtlas`, n=10,000) | **2.96 / 9.92** | **1.27 / 3.53** | 4.39 | 3.16 |
| Camera pan+zoom + 90% culling (5k sprites) | 1.66 / 2.47 | 0.73 / 2.41 | 4.73 | 1.33 |
| TileMap 128×128 (uncached) | 0.98 / 1.76 | **1.34 / 2.30** | 4.29 | 0.66 |
| TileMap 128×128 (`StaticTileMapCache`) | 0.65 / 1.14 | **3.08 / 5.51** | 5.66 | 0.29 |
| Particles (50 emitters) | 1.40 / 2.10 | 1.71 / 2.64 | 4.09 | 0.61 |
| Dynamic lighting (8 lights, legacy multi-pass) | 1.32 / 2.16 | 2.31 / 3.20 | 4.96 | 0.69 |
| Dynamic lighting (8 lights, `singlePassLighting`) | **1.08 / 1.43** | **2.08 / 2.70** | **2.92** | 0.50 |
| Dynamic lighting (8 lights, CPU shadows 48 rays) | 2.32 / 2.78 | 4.46 / 6.01 | 7.67 | 1.88 |
| UI overlays (50 HudBars + 50 Text + FPS) | 2.52 / 2.97 | 2.88 / 3.47 | 4.26 | 0.96 |

> [!NOTE]
> **CPU vs. GPU surprise on real mobile hardware:** On `TileMap 128×128`, `StaticTileMapCache` reduced CPU paint time by 2.3× (0.66 ms → 0.29 ms) **but increased GPU raster time by 2.3×** (1.34 ms → 3.08 ms median; 2.30 ms → 5.51 ms P95) due to large full-DPR offscreen chunk blits on mobile tile-based GPUs. Conversely, `10,000` batched sprites remained GPU-light (1.27 ms median) while UI-thread P95 reached 9.92 ms (CPU-bound by per-frame buffer allocation/sorting).

### P0-D: Real-World Headless Gameplay Workloads

| Workload | Entities | Median (ms) | P95 (ms) | P99 (ms) | Budget (P95) |
|---|---:|---:|---:|---:|---|
| Platformer full pipeline (250×20 map, 100 enemies) | 102 | 0.429 | 0.942 | 0.948 | 144 FPS |
| Platformer full pipeline (250×20 map, 500 enemies) | 502 | 0.499 | 1.228 | 2.570 | 144 FPS |
| Top-down action (movement + collision + 10 raycasts) | 1,000 | 0.355 | 0.709 | 1.115 | 144 FPS |
| Top-down action (movement + collision + 10 raycasts) | 5,000 | 1.808 | 2.143 | 2.590 | 144 FPS |
| RTS simulation (32×32 grid, 40 units, fog + AI) | 40 | 0.151 | 0.299 | 0.393 | 144 FPS |
| RTS simulation (32×32 grid, 160 units, fog + AI) | 160 | 0.519 | 0.736 | 0.828 | 144 FPS |
| Idle economy (1,000 generators + 30d offline catch-up) | 1,000 | 1.069 | 2.170 | 2.348 | 144 FPS |
| Factory simulation (60 nodes, 200 active parts) | 260 | 0.057 | 2.138 | 3.267 | 144 FPS |
| Factory simulation (60 nodes, 1,000 active parts) | 1,060 | 0.128 | 0.287 | 4.462 | 144 FPS |
| Agent-controlled sim (500 AI agents + JSON/10 ticks) | 500 | 0.053 | 4.051 | 10.955 | 144 FPS |
| Agent-controlled sim (2,000 AI agents + JSON/10 ticks) | 2,000 | 0.187 | **7.714** | **9.195** | 120 FPS |

### P0-E: Memory & Data Layout Findings

- **Per-entity RSS footprint (3 components: `Position`, `Velocity`, `Collider`)**: ~149 bytes/entity at `n = 100,000` (14.89 MB RSS delta in JIT; 32 bytes/entity for raw 4×`Float64List` SoA).
- **AoS vs SoA layout probe (`n = 50,000`, AOT)**: `ComponentStore` sparse-set loop = **0.216 ms** vs `Float64List` SoA = **0.191 ms** (**13% difference**). Conclusion: ZARVAN's existing dense sparse-set `ComponentStore` already achieves strong cache locality in Dart AOT; a wholesale SoA/archetype ECS rewrite is **not justified in P1**.
- **Scene transition retention (50 sequential scene create→step→dispose cycles × 1,000 entities)**: RSS grew by only **163 KB** total across 50 transitions (no world-level memory leak). However, `EngineView._combinedTextureCache` in `zarvan_rendering` is never disposed in `dispose()` (real GPU texture leak when using normal-mapped sprites across scene transitions).
- **Non-shrinking sparse arrays**: `ComponentStore._sparse` and `EntityManager._generation` grow to max `EntityId` and never shrink.

### P0-F: Concurrency & Isolate Crossover Findings (Native ARM64 AOT)

| Workload | Main Thread (ms) | `JobSystem` 2 Workers (ms) | `JobSystem` 4 Workers (ms) | Speedup / Verdict |
|---|---:|---:|---:|---|
| `Isolate.run` (short-lived) vs `JobSystem` (noop) | 0.028 (`Isolate.run`) | 0.003 (`JobSystem`) | — | Long-lived pool is **9.3× faster** |
| Message transfer 64 KB (`List<double>` vs `TransferableTypedData`) | — | 0.021 vs 0.029 | — | Plain list faster below ~256 KB |
| Message transfer 1.0 MB (`List<double>` vs `TransferableTypedData`) | — | 0.638 vs 0.414 | — | `TransferableTypedData` **1.54× faster** at ≥1 MB |
| `PathfindingJob` batch = 4 (32×32) | 2.418 | 1.344 | **0.741** | **3.26× faster** (worth offloading) |
| `PathfindingJob` batch = 16 (32×32) | 9.861 | 5.091 | **2.789** | **3.54× faster** |
| `PathfindingJob` batch = 32 (32×32) | 20.050 | 10.072 | **5.614** | **3.57× faster** (deterministic order preserved) |
| `CollisionBroadphaseJob` (n = 500) | **0.277** | 0.480 | — | **1.73× slower** off-thread (copy dominates) |
| `CollisionBroadphaseJob` (n = 2,000) | **1.228** | 3.562 | — | **2.90× slower** off-thread |
| `CollisionBroadphaseJob` (n = 10,000) | **7.963** | 17.604 | — | **2.21× slower** off-thread |

---

## 3. Architectural Strengths Confirmed by Data

1. **Sparse-set `ComponentStore` & hand-written `WorldQuery` iterators**: 100,000-entity fixed-step integration completes in **0.245 ms** AOT; 1,000,000-entity single-component query completes in **4.746 ms** AOT.
2. **Deterministic simulation contract**: `FixedStepper`, `WorldRandom` (mulberry32), explicit `SystemPhase` ordering, and `WorldSnapshot` pass all P0-I determinism regression tests (including parallel `JobSystem` pathfinding batches).
3. **`StaticTileMapCache` and `drawRawAtlas` sprite batching**: TileMap caching cuts CPU paint cost by **2×–3×** on 128×128 maps; uniform sprites batch cleanly at 10,000 sprites in 2.28 ms CPU.
4. **Zero-cost opt-in `WorldProfiler`**: Untimed fast path when `world.profiler == null`; P0 eliminated per-step `Stopwatch` allocations even when active.

---

## 4. P1 Verified Before vs. After Results (Shipped)

All 6 P1 bottlenecks (`P1-1` through `P1-6`) have been implemented and verified on both **Apple M1 Pro (Native ARM64 AOT)** and **Samsung SM-S731B (Android 17 Profile AOT + Impeller Vulkan)**:

### Aggregate Before vs. After Improvement

| Platform & Scope | Before (Sum of Medians) | After (Sum of Medians) | Total Improvement | Speedup |
|---|---:|---:|---:|---:|
| **Desktop (M1 Pro AOT) — All 106 CPU benchmarks** | 609.804 ms | **211.659 ms** | **-65.3%** | **2.88×** |
| **Desktop (M1 Pro AOT) — All 32 targeted P1 cases** | 477.265 ms | **85.299 ms** | **-82.1%** | **5.60×** |
| **Mobile (Android SM-S731B AOT) — All 13 CPU benchmarks** | 201.001 ms | **33.074 ms** | **-83.5%** | **6.08×** |
| **Mobile (Android SM-S731B AOT) — All 9 targeted P1 cases** | 195.704 ms | **27.629 ms** | **-85.9%** | **7.08×** |
| **Mobile (Android SM-S731B) — All 10 UI / GPU medians** | 15.97 / 21.08 ms | **15.32 / 19.92 ms** | **-4.0% / -5.5%** | 0/90 jank |

### Per-Bottleneck Before vs. After

| Fix | Benchmark | Desktop AOT (Before → After) | Android SM-S731B (Before → After) |
|---|---|---|---|
| **P1-1** | Collision mixed-radius (`1x r=200 + 2,000x r=4`) | 42.434 → **1.635 ms** (-96.1%, **26.0×**) | 44.456 → **1.874 ms** (-95.8%, **23.7×**) |
| **P1-2** | `PathfindingJob` (128×128 grid) | 31.103 → **1.643 ms** (-94.7%, **18.9×**) | 29.020 → **1.677 ms** (-94.2%, **17.3×**) |
| **P1-2** | `PathfindingJob` batch=32 (4 workers) | 5.614 → **1.323 ms** (-76.4%, **4.2×**) | 7.888 → **1.531 ms** (-80.6%, **5.2×**) |
| **P1-3** | Entity spawn+destroy (full core registry, 10k) | 24.369 → **3.512 ms** (-85.6%, **6.9×**) | 30.239 → **3.700 ms** (-87.8%, **8.2×**) |
| **P1-4** | `WorldSnapshot.restoreInto` (10% dirty, 5k) | 28.763 → **4.300 ms** (-85.0%, **6.7×**) | 27.459 → **3.825 ms** (-86.1%, **7.2×**) |
| **P1-4** | `WorldSnapshot.capture` (5k) | 19.423 → **3.489 ms** (-82.0%, **5.6×**) | 18.629 → **9.277 ms** (-50.2%, **2.0×**) |
| **P1-5** | 8-light 48-ray CPU shadows (Android UI / paint) | 0 Windows shader warnings (4 → 0) | UI **2.32 → 1.32 ms (-43%)**, paint **1.88 → 1.06 ms (-44%)** |
| **P1-6** | `WorldView.entitiesWith<Position>` (10k) | 0.363 → **0.009 ms** (-97.5%, **40.3×**) | — |

### P2-A & P2-B Verified Before vs. After Results (Shipped)

| Batch | Optimization | Benchmark | Before → After (Desktop AOT / CPU Paint) | Improvement |
|---|---|---|---|---|
| **P2-A** | `SpatialHash` active-bucket iteration + `_invCellSize` | `SpatialHash` 10k / Android dense 5k | 0.562 → **0.380 ms** (AOT) · 4.05 → **2.67 ms** (Android) | **-32.3% / -34.1%** |
| **P2-A** | `raycastEntities` deferred `sqrt` + single hit alloc | `raycastEntities` (50 rays, 10k) | 3.423 → **2.789 ms** | **-18.5%** |
| **P2-A** | `JobSystem` persistent `ReceivePort` | `PathfindingJob` batch=32 (4 workers) | 1.323 → **0.833 ms** | **-37.1%** |
| **P2-A** | `_SpriteBatchPool` + particle `drawRawAtlas` | 10k sprites (Android paint) / 5k culled (CPU) | 3.05 → **2.10 ms** (Android) · 1.18 → **0.66 ms** (CPU) | **-31.1% / -43.8%** |
| **P2-B** | `TileMap` atlas batching (`drawRawAtlas` via `_SpriteBatchPool`) | `TileMap 128×128 (uncached)` CPU paint | 0.282 → **0.102 ms** (faster than `StaticTileMapCache` 0.161 ms) | **-63.8% (2.76×)** |
| **P2-B** | `PushableSystem` / `TeleporterSystem` / `JointSystem` / `FactoryPartRoutingSystem` | `PushableSystem` (50×2,000) / Factory 1k parts | 0.707 → **0.599 ms** (1.003 ms at P0) · Factory **0.070 ms/tick** | **-15.3% (-40.3% vs P0)** |
| **P2-B** | Opt-in `WorldDeltaExporter` (`zarvan_core`) | 10k entities (5% dirty) + `jsonEncode` | 24.203 ms (1.39 MB) → **1.200 ms (70 KB)** | **-95.0% (20.2×)** |
| **P2-B** | `PackedBroadphaseJob` (`TransferableTypedData`, `zarvan_physics`) | Isolate broadphase (`n=5,000`, 76,835 pairs) | 10.863 ms (`CollisionBroadphaseJob`) → **2.081 ms** | **-80.8% (5.22×)** |

## 5. Prioritized P1 (Completed) & P2 Optimization Roadmap

### P1 (Critical & High Impact — Immediate Next Phase)

| Priority | Severity | Finding & Evidence | Affected Packages | Expected Benefit | Complexity | Risks & Determinism | Acceptance Criteria |
|---|---|---|---|---|---|---|---|
| **P1-1** | **Critical** | **Mixed-radius `CollisionSystem` cell-size blowup**: `1x r=200 + 2000x r=4` takes **42.43 ms** AOT (<30 FPS) vs 1.76 ms for 5,000 uniform colliders because auto-sizing uses `maxRadius * 2`. | `zarvan_physics` (`CollisionSystem`, `SpatialHash`) | **10×–25× faster** mixed-radius scenes | Medium | Separate large-collider tier (or median/capped cell size + oversized list). Preserve deterministic pair visitation order. | `physics.collision.mixed_radius.n2000` P95 < 4 ms AOT; determinism tests pass. |
| **P1-2** | **Critical** | **`PathfindingJob` O(V²) linear frontier scan**: 128×128 grid takes **31.10 ms** AOT vs **0.92 ms** for `findPath` (**33.8× slower**). | `zarvan_physics` (`collision_job.dart`) | **20×–35× faster** off-thread pathfinding | Low | Replace linear scan + `removeAt` with binary min-heap preserving `(f, key)` tie-breaking for bit-identical paths. | `physics.pathfinding.job_linear.128x128` P95 < 1.5 ms AOT; `physics_determinism_regression_test.dart` passes unchanged. |
| **P1-3** | **High** | **Remove dead/broken `ArchetypeManager` overhead & O(R) `World.destroy` scan**: Full core registry spawn+destroy is **2.05× slower** than minimal registry (24.37 ms vs 11.87 ms at 10k) and invokes broken `ArchetypeManager.refreshEntity` O(C×R) per destroy. | `zarvan_core` (`world.dart`, `component_registry.dart`, `archetype.dart`) | **2×–4× faster** entity destroy/churn, zero wasted `Set<Type>` allocations | Medium | Audit/remove broken `ArchetypeManager` hook; track per-entity component bitmask or active-store list if needed. Zero determinism impact. | `ecs.spawn_destroy.core_registry.n10000` within 1.2× of minimal registry; all core tests pass. |
| **P1-4** | **High** | **`WorldSnapshot` double `jsonDecode(jsonEncode)` + recursive key-sort**: `capture` = **19.42 ms**, `restoreInto` = **28.76 ms** at 5,000 entities AOT. | `zarvan_core` (`world_snapshot.dart`) | **4×–8× faster** rollback/snapshot capture & restore | Medium | Replace `jsonDecode(jsonEncode)` with direct structural deep-copy and direct recursive value equality (no key-sorted JSON stringify). Preserve canonical snapshot semantics. | `ecs.snapshot.capture.n5000` < 5 ms and `restore.n5000` < 6 ms AOT; `restore_determinism_test.dart` passes. |
| **P1-5** | **High** | **`EngineView` double `_collectLightRenderInfo` + `_combinedTextureCache` leak + 4 Windows shader warnings**: Lighting collection runs twice per frame; normal-map combined textures leak on dispose; 4 shaders warn on Windows. | `zarvan_rendering` (`engine_view.dart`, 4 `.frag` shaders) | **~40% less CPU lighting time**, zero texture leak, clean Windows shader compilation | Low | Reuse collected light info between `paint()` and `_drawLighting()`; dispose `_combinedTextureCache` and `Picture`; refactor multi-return `main()` in 4 shaders. | Zero Flutter shader warnings; `render.lighting.8lights.shadows` improves ≥30%; disposal test passes. |
| **P1-6** | **High** | **`WorldView` `sync*` overhead**: `WorldView.entitiesWith` is **9.5× slower** than `world.query` (0.363 ms vs 0.038 ms at 10k AOT). | `zarvan_core` (`world_view.dart`) | **5×–9× faster** AI/behavior observation loops | Low | Back `WorldView` queries with `WorldQuery` iterators instead of `sync*` generators. Preserves exact iteration order. | `ecs.world_view.entities_with.n10000` < 0.08 ms AOT. |

### P2 (Medium Impact — Scaling & Polish)

| Priority | Severity | Finding & Evidence | Affected Packages | Expected Benefit | Complexity | Risks & Determinism | Acceptance Criteria |
|---|---|---|---|---|---|---|---|
| **P2-1** | **Medium** | **`CollisionSystem` & `SpatialHash` inner-loop lookups & map churn**: 4× `ComponentStore.get` per candidate pair + `_cells.entries` `MapEntry` allocations + `%`/`~/` neighbor key math. | `zarvan_physics` (`collision_system.dart`, `spatial_hash.dart`) | **30%–50% faster** dense collision & broadphase | Medium | Hoist outer entity lookups, iterate parallel `_activeKeys`/`_activeBuckets`, use `invCellSize` and constant neighbor offsets. Preserve pair order. | `physics.spatial_hash.broadphase.n50000` P95 < 10 ms AOT. |
| **P2-2** | **Medium** | **Incremental/dirty JSON export for agent loops**: 2,000-agent sim P95 spikes from 0.187 ms to **7.714 ms** on JSON export ticks. | `zarvan_core` (`world.dart`) | Eliminates periodic frame hitches during agent observation | Medium | Add optional dirty-entity delta export (`toDeltaJson`) alongside full `toJson()`. | `gameplay.agent_sim.agents2000` P95 < 2 ms with delta export. |
| **P2-3** | **Medium** | **Pool `_SpriteBatch` / `_MirrorBatch` typed buffers & switch particles to `drawRawAtlas`**: Eliminates per-frame `Float32List` and `List<RSTransform>` allocations. | `zarvan_rendering` (`engine_view.dart`) | Lower GC pressure on 5k–10k sprite/particle scenes | Low | Reuse frame-scoped scratch buffers on `_EngineViewState`. No determinism impact. | Reduced P99 variance on `render.sprites.batched.n10000`. |
| **P2-4** | **Medium** | **`JobSystem` persistent `ReceivePort` + typed-data `CollisionBroadphaseJob`**: Avoids per-dispatch `ReceivePort` creation and eliminates `Map<int, CollisionEntity>` copying. | `zarvan_core`, `zarvan_physics` | Lower isolate latency; enables viable off-thread broadphase at high N | Medium | Multiplex worker responses over one `ReceivePort` per worker with request IDs; pack broadphase input into `Float64List`/`Int32List` via `TransferableTypedData`. | `concurrency.broadphase.isolate.n10000` beats main thread. |
| **P2-5** | **Low** | **Spatialize `PushableSystem` / `ConveyorZoneSystem` / `TeleporterSystem` & eliminate per-tick allocations** (`_cooling.keys.toList()`, `broken` list in `JointSystem`, `FactoryTrackNode` map rebuilds). | `zarvan_physics`, `zarvan_gameplay` | Prevents O(N²) scaling in large levels; cleaner GC profile | Low | Cache node lookup maps by topology revision; lazy-allocate lists. | Zero per-tick allocations in idle systems. |

---

## 5. Local Reproduction

```bash
# Quick PR smoke suite (all 6 suites)
python3 tool/run_benchmarks.py --mode=smoke

# Full native AOT baseline (ECS, physics, memory, concurrency)
python3 tool/run_benchmarks.py --mode=full --aot --suites=ecs,physics,memory,concurrency

# Compare against checked-in baseline with 20% threshold
python3 tool/run_benchmarks.py --mode=full --aot \
  --suites=ecs,physics,memory,concurrency \
  --compare=docs/data/p0_baseline_aot.json --threshold=20

# Run P0-I determinism regression tests
(cd packages/zarvan_core && dart test test/determinism_regression_test.dart)
(cd packages/zarvan_physics && dart test test/physics_determinism_regression_test.dart)
```


## Level zones spatial filtering

A native AOT microbenchmark on macOS arm64, Dart 3.14.2, compared the
previous ordered scan with the spatial implementation. The benchmark uses
seed 42, five warm-up updates and 15 measured updates per process. Values below
are the median of each metric across five alternating before/after processes.
[Raw run metrics](data/level_zones_aot.json) are included. Times are milliseconds
per system update. Event flushing and world creation
are outside the timed region.

| Workload | Median before | Median after | P95 before | P95 after |
|---|---:|---:|---:|---:|
| Conveyor, 1,000 bodies / 10 sparse zones | 0.028 | 0.028 | 0.042 | 0.029 |
| Teleporter, 1,000 bodies / 10 sparse zones | 0.082 | 0.087 | 0.091 | 0.129 |
| Conveyor, 20,000 bodies / 200 sparse zones | 9.320 | 2.621 | 9.505 | 10.322 |
| Teleporter, 20,000 bodies / 200 sparse zones | 30.694 | 2.882 | 31.074 | 12.282 |
| Conveyor, 4,000 bodies / 80 clustered zones | 0.854 | 0.855 | 0.911 | 0.922 |
| Teleporter, 4,000 bodies / 80 clustered zones | 2.589 | 2.546 | 2.702 | 2.701 |

The large sparse medians improved approximately 3.6× and 10.6×. Large conveyor and small teleporter P95 increased. Index construction can
still cause allocation/GC spikes, and short samples are sensitive to noise. Clustered and small workloads use the scan path.
These are host CPU microbenchmarks, not device frame-time measurements.

To reproduce, from `packages/zarvan_physics` run:

```bash
dart compile exe benchmark/level_zones_benchmark.dart -o /tmp/zarvan-zones
/tmp/zarvan-zones
```

For a before/after comparison, copy the same benchmark into a separate
checkout of the preceding revision and compile it there. Alternate runs on
the same host and compare both median and P95. The differential tests in
`test/level_zone_spatial_test.dart` compare positions and event order with
the original scans, including moving zones, shared positions and nonfinite
coordinates.

## Performance tuning

The [raw measurements](data/performance_tuning.json) contain three alternating
before/after processes on macOS arm64 with Dart 3.14.2. The tables report the
median of the process metrics. The agent benchmark measures JSON encoding and
export only, with 30 observations at intervals of 1, 10 or 60 ticks. It tests
5% and 100% dirty entities at 2,000 and 10,000 entities. The RSS values are
whole-process resident memory after each case and cannot identify retained
objects or per-operation allocations.

Stable entity membership lets `WorldDeltaExporter` skip its live-entity scan.
At 10,000 entities, 5% dirty and one observation every 10 ticks, median export
time changed from 762 to 588 µs. With all entities dirty, the median changed
from 12,366 to 12,363 µs. Dirty sets must include every changed entity.

Mirrored sprite buffers are reused across frames. At 10,000 sprites, CPU paint
median changed from 1.974 to 1.429 ms in Flutter test. Each process used five
warm-up and 30 measured frames. P95 changed from 5.565 to 1.980 ms, with
substantial run-to-run variation. This harness does not measure GPU raster
time. Android and iOS device profiling remains outstanding.

A candidate-buffer and bucket-reuse experiment for level zones showed no
consistent improvement and was reverted. Its results are retained under
`zoneExperiment` in the raw data. The existing spatial implementation remains
unchanged.

## Reproduce and check regressions

```bash
(cd packages/zarvan_core && dart compile exe benchmark/agent_export_benchmark.dart -o /tmp/zarvan-agent-export && /tmp/zarvan-agent-export)
(cd packages/zarvan_flutter && flutter test --no-pub benchmark/rendering_stress_benchmark_test.dart --plain-name 'mirrored sprites')
python3 tool/check_performance_tuning.py --runs 3
python3 -m unittest discover -s tool -p 'test_check_performance_tuning.py'
```

The comparison tool checks zone, agent and rendering CPU process medians and tail metrics
against the recorded host baselines. It uses absolute noise floors and a
30% relative threshold by default. CI reports results on shared runners.
Use `--fail-on-regression` on a comparable, controlled host to enforce the
thresholds. A missing case is reported as a regression. Device GPU profiling
remains a separate measurement.

## Sparse ID snapshots

The [raw results](data/filtered_snapshots.json) are medians of three macOS
arm64 Dart 3.14.2 AOT processes. Each process alternates 20 batches of 20
snapshots after three warm-up batches. The reference scans live IDs and
serializes the position component. The new path uses the public snapshot API.
Both outputs are checked for equality. JSON encoding is excluded.

| Live entities | Selected IDs | Scan median | Direct median |
|---:|---:|---:|---:|
| 10,000 | 1 | 104.75 µs | 2.7 µs |
| 10,000 | 10 | 105.35 µs | 6.3 µs |
| 10,000 | 100 | 124.85 µs | 52.35 µs |
| 100,000 | 1 | 1,018.05 µs | 2.5 µs |
| 100,000 | 10 | 930.25 µs | 7.4 µs |
| 100,000 | 100 | 1,025 µs | 52.15 µs |

The entity manager stores an insertion ordinal per ID slot to preserve
existing ordering after recycling. Region-only queries still scan live IDs.
These microbenchmarks do not measure spawn overhead or whole-game speed.
The three-run agent regression sweep also reported P99 warnings for adaptive
and region-only projection cases. Those paths do not use sparse ID selection.
Repeat on a controlled host before attributing the tail changes to this update.

```bash
(cd packages/zarvan_core && dart compile exe benchmark/filtered_snapshot_benchmark.dart -o /tmp/zarvan-filtered && /tmp/zarvan-filtered)
```

## Observation and allocation diagnostics

The [diagnostic data](data/observation_profiles.json) records three AOT
agent runs and one JIT VM-service physics profile. Agent cases use 30
observations at intervals of 1, 10 and 60 ticks. The projection selects the
first 5% of the initial world-space positions. Export modes have different
payloads and synchronization semantics.

The physics profiler reports cumulative allocated bytes by class, process RSS
and GC notifications delivered during the profile read. Service activity can
contribute to these numbers. Each case forces a GC before measurement and
runs 50 updates. These measurements do not establish AOT allocation costs or
device battery consumption.

```bash
(cd packages/zarvan_physics && dart --enable-vm-service=0 benchmark/zone_allocation_profile.dart)
(cd packages/zarvan_core && dart run benchmark/agent_export_benchmark.dart)
python3 tool/check_performance_tuning.py --runs 3
```

The regression tool also compares adaptive and projected agent cases against
the recorded host results. Enforce it only on comparable hardware.

The three-run local regression sweep reported one warning for clustered
conveyor P95 (0.922 → 1.610 ms) and one for the 10k-entity projection P95
(702 → 1,420 µs). Rendering CPU reported no warnings. These are comparisons
with the recorded baselines and warrant a repeat on a controlled host before
enforcement. The default sweep is advisory.

## Render order and culling experiment

The [render order benchmark](benchmarks.md#render-order-and-sprite-culling)
compares the current renderer with the preceding implementation. Three
processes were measured per variant on macOS arm64, using five warmup frames
and 30 measured frames per case. The shape experiment alternated variants;
the broader rendering suite ran in groups. The baseline included existing local
renderer changes. See [per-run data](data/render_order_tuning.json) for medians
and P95 values. Measurements cover CPU paint under Flutter test and exclude
GPU raster timing. Repeat on a target device with `FrameTimingMonitor` to
assess frame rate effects.
