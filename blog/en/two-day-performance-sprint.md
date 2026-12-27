---
title: "47/83 scenes at 144 FPS: inside ZARVAN's two-day performance sprint"
description: "How targeted rendering, lighting, snapshot, and broadphase optimizations cut UI time up to 40.6%, CPU time up to 45.5%, peak RAM by 156 MB, and +dRSS allocation spikes by 46.5% on Samsung SM S731B."
date: "2026-12-28"
---

# 47/83 scenes at 144 FPS: inside ZARVAN's two-day performance sprint

Over the past two days (`2026-12-27` to `2026-12-28`), we ran repeated **Flutter Profile AOT** benchmarks on a physical **Samsung SM S731B** (Exynos 2400e, Android 17 / API 37, Impeller Vulkan, `384×832` logical viewport), profiled the worst bottlenecks, and shipped small, safe optimizations one batch at a time — re-measuring on the phone after every wave.

The result: **47 of 83 rendering scenes now lock at 144 FPS with zero jank** (up from 36/81), with **51 of 83 (61.4%) running smoothly at 120–144 FPS**, peak memory down **156 MB**, and allocation spikes cut nearly in half.

![ZARVAN 2-Day Performance Sprint on Samsung SM S731B](../../docs/img/two-day-perf-gains.svg)

---

## At a glance: what changed overall

All numbers below compare identical scenes on the same physical phone:

| Metric | Early 2-day run (`ae9cef8c` / 90 common) | First 130-case run (`268e2010` / 130 common) | Latest (`3212b356` / 141 cases) | Change |
|---|---:|---:|---:|---:|
| **UI thread total median** | `441.2 ms` | `522.8 ms` | `262.1 ms` / `443.6 ms` | **−40.6%** *(90 common)* / **−15.2%** *(130 common)* |
| **CPU total median (ECS, physics, save)** | `1,148.8 ms` | `883.4 ms` | `626.3 ms` / `743.6 ms` | **−45.5%** *(90 common)* / **−15.8%** *(130 common)* |
| **Peak RAM (`peak RSS`)** | `614 MB` | `902 MB` | `545 MB` / `746 MB` | **−11.3%** / **−17.2% (−156 MB)** |
| **Sum of positive `+dRSS` spikes** | — | `1,131 MB` | `605 MB` | **−46.5%** |
| **`144 FPS Lock` scenes** | `31 / 63` | `36 / 81` | **`47 / 83`** | **+11 scenes (56.6%)** |

> **Why we show both windows:** the benchmark suite grew from 78 → 100 → 130 → 141 cases as we added harder stress tests (including 250k sprites and 150k mixed shapes). Comparing only common scene IDs keeps every delta honest and apples-to-apples.

![ZARVAN Latest Android GPU Grades (83 Render Scenes)](../../docs/img/runtime-suite-comparison.svg)

---

## The biggest wins by subsystem

### 1. Vector shapes: indexed batching & zero per-frame records
In the earlier profiler capture, `unity2d.shapes_100k_mixed` was our only `Critical Drop` — allocating **100,000 Dart Records** and **200,000 `Offset`s** every frame and emitting unindexed triangle lists.

**What we fixed:**
- Pooled flat `_ShapeBucket` arrays in `EngineView._collectShapeItems` (no per-shape record or `Offset` churn).
- Unified indexed vertex buffer in `_ShapeBatch` preserving exact painter's order (circles `36 → 7/9/13` verts, rings `72 → 12/16/24`, outlined quads/diamonds `24 → 8`).
- Tightened LOD thresholds (`6` segments for `r ≤ 4.5`, `8` segments up to `6.5`).

**Measured impact:**
- `mobile.ultra.shape_hell.45k_mixed`: **UI `64.14 → 7.55 ms` (8.5× faster)** · **GPU `51.19 → 5.37 ms` (9.5× faster)**
- `unity2d.shapes_100k_mixed`: **UI `39.38 → 18.55 ms` (2.1× faster)** · moved from **`0 FPS` → `30 FPS`**
- `mobile.ultra.shapes_150k_mixed` *(new harder ceiling)*: **GPU `108.26 → 88.41 ms` (−18.3%)**

---

### 2. Sprites: single-pass z-bucketed batching
Even with `Canvas.drawRawAtlas`, high sprite counts were spending more than half their frame time in **two full passes** over the sprite store, building intermediate `indicesByZ` and `positionsByZ` lists every frame.

**What we fixed:**
- Streamed sprites directly into per-`zIndex` `_ZSpriteBatchGroup` buckets in **one pass**.
- Guarded `_prevPositions` hash lookups when interpolation is inactive and skipped `_effectiveSpriteRenderScale` at default scale/LOD.

**Measured impact (SM S731B, single wave):**
- `mobile.ultra.sprites.75k`: **`30 → 144 FPS Lock`** · **UI `11.96 → 5.89 ms` (−50.8%)**
- `algo.render.frustum_cull.50k_98pct`: **`60 → 144 FPS Lock`** · **UI `7.57 → 3.98 ms` (−47.4%)**
- `mobile.ultra.sprites.150k_mixed_z`: **UI `29.58 → 16.30 ms` (−44.9%)**
- `unity2d.sprites_250k_static`: **`0 → 30 FPS`** · **UI `34.86 → 20.64 ms` (−40.8%)**
- `unity2d.sprites_250k_moving`: **`0 → 30 FPS`** · **UI `36.60 → 23.43 ms` (−36.0%)**

---

### 3. Lighting & GPU shadows: half-res masks & cleaner draw calls
Multi-light scenes with 32–64 shadowed lights were completely fillrate-bound on mobile because the darkness-mask `saveLayer` ran at full physical resolution (`1080×2340`).

**What we fixed:**
- Added opt-in **`EngineView.lightingResolutionScale`** (default `1.0` for exact pixel parity; `0.5` renders **4× fewer pixels**) and **`autoHalfResLighting`** (automatically switches to `0.5×` when more than 8 lights are active).
- Switched `_drawGpuLight` from `drawRect` to **`drawCircle`** (−27% wasted corner fragments).
- Skipped redundant zero-uniform uploads above `_lastGpuSegmentCount` and fast-pathed unoccluded (`segmentCount == 0`) GPU lights to a radial gradient.
- Pooled `_gpuCellScratch` and inlined scalar projection inside `_gpuLightSegmentsFor`.

**Measured impact:**
- `mobile.stress.lighting_64_halfres` (`0.5×` res): **`144 FPS Lock`** · **GPU `2.20 ms`** (P95 `3.96 ms`, `0/60` jank) vs **`23.86 ms`** / `53/54` jank at full resolution (**10.8× faster GPU**)
- `mobile.brutal.lighting_64_single_pass`: **GPU `9.04 → 2.00 ms` (4.5× faster)**
- `mobile.brutal.lighting_64_gpu_shadows` *(full res)*: **UI `9.41 → 3.88 ms` (−58.8%)**

![Latest GPU Raster Time — Median and P95](../../docs/img/runtime-workload-snapshot.svg)

---

### 4. Physics broadphase: flat `Int32List` `SpatialHash`
At 50k–150k bodies, per-cell `List<EntityId>` buckets created tens of thousands of heap objects for the GC to trace.

**What we fixed:**
- Replaced `List<List<EntityId>>` with flat intrusive linked lists backed by `Int32List` (`_cellHead`, `_entityIds`, `_entityNext`).
- `clear()` is now **O(1)** (advancing the generation stamp with zero bucket iteration).

**Measured impact:**
- `mobile.physics.rigid_body_2d.500`: **`1.77 → 0.24 ms` (7.3× faster)**
- `mobile.stress.physics_isolate_broadphase.50k`: **`20.93 → 9.75 ms` (2.15× faster)**
- `algo.physics.broadphase_hash.100k`: **`25.07 → 15.02 ms` (1.67× faster)**
- `mobile.ultra.physics_cpu.150k_bodies`: **`233.18 → 195.61 ms` (−16.1%)**

---

### 5. Snapshots & saves: binary codecs with interned string tables
JSON `World.save()` / `World.load()` at 20,000 entities was the single slowest CPU workload in the engine.

**What we fixed:**
- Removed redundant outer-map cloning in `WorldSnapshot.capture` via `_copyNestedValuesInPlace`.
- Avoided intermediate `WorldSnapshot.capture` in `World.save()`, record allocations in `World.load()`, and full-entity re-serialization via `reg.store.has(id)`.
- Added compact binary codecs with interned string tables: **`WorldSnapshot.toBytes()/fromBytes()`**, **`WorldDelta.toBytes()/fromBytes()`**, and **`World.saveBytes()/loadBytes()`**.

**Measured impact:**
- `mobile.ecs.world_load.5k`: **`35.91 → 12.98 ms` (2.8× faster)**
- `mobile.titan.save_load_20k` (JSON): **`538.53 → 213.19 ms` (2.5× faster)**
- `mobile.ecs.binary_snapshot_delta.20k` *(binary API)*: **`36.48 ms`** (**5.7× faster than JSON!**)

![Fastest On-Device CPU and Physics Benchmarks](../../docs/img/runtime-scaling.svg)

---

## Transparency & what's next

Single-run mobile GPU timings still vary with thermal state and DVFS clock scaling — that's why we increased warmup (`≥ 30` frames) and sample counts (`1.5×`) across the new **141-case** suite. Every measurement above comes directly from committed datasets without cherry-picking.

Three safe, high-ROI opportunities remain open:
1. **SoA particle pool** for visual-only emitters (eliminating ECS spawn/destroy churn in `particles_galaxy.5k_emitters`).
2. **Texture-atlas/SDF circle fast path** to bring `shapes_150k_mixed` GPU time down from `88 ms`.
3. **Time-sliced A\*** or flow-field reuse for `tower_defense.64_astar_200_rays`.

Explore the [full benchmark report](../../docs/benchmarks.md#android-profile-2026-12-28) and [raw 141-case Android dataset](../../docs/data/android_sm_s731b_2026-12-28.json).
