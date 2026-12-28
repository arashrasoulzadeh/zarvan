---
title: "7.3x faster mobile CPU and 12/12 scenes at 144 FPS"
description: "Safe rendering, physics, snapshot, and JobSystem optimizations push ZARVAN's Samsung SM S731B profile to 27.5 ms total CPU and 0/90 jank across all 12 GPU scenes, including Post-FX Bloom and CRT."
date: "2026-12-27"
---

# 7.3x faster mobile CPU and 12/12 scenes at 144 FPS

A fresh Flutter Profile AOT run on a physical **Samsung SM S731B** (Exynos 2400e, Android 17 / API 37, Impeller Vulkan) measured **25 cases**: 13 CPU workloads and 12 live `FrameTiming` GPU raster scenes, including new **Post-FX Bloom** and **CRT** stages.

Compared against the checked-in P0 baseline on the same device:

- **CPU aggregate (13 shared cases):** `201.002 ms → 27.517 ms` (**−86.3% · 7.30× faster**)
- **GPU raster aggregate (10 shared scenes):** `21.080 ms → 18.288 ms` (**−13.2% · 1.15× faster**)
- **Frame stability:** **0/90 jank frames (>16.67 ms)** across all 12 rendering scenes, and **12/12 pass 144 FPS at P95**.

## What changed

- **Rendering (`zarvan_rendering`):** removed per-frame `setState` rebuilds in `EngineView` via a repaint listenable, double-buffered fixed-timestep position snapshots, pooled sprite batch/index maps, batched `HudBar` draws per `zIndex`, eliminated duplicate `positions.get` lookups, computed particle alpha with integer bit-ops, hoisted wind trigonometry in `ParticleSystem`, cached GPU light segment lists per light per frame, batched `Scanlines` into one `Path`, added off-screen early-outs for `TileMap`/`Text`/`HudBar`, and closed `codec`/`picture`/`Expando` leaks.
- **Physics (`zarvan_physics`):** added `expectedCapacity` and avoided premature rehashing in `SpatialHash`, prevented minor `avgRadius` drift rebuilds in `CollisionSystem`, switched `raycastEntities` to incremental edge-only cell stepping, and reused per-isolate scratch buffers in `PackedBroadphaseJob`.
- **Core (`zarvan_core`):** switched `JobSystem.dispatchBatch` to chunked per-worker messages (dropping `pathfinding.par4` on the phone from 5.82 ms to 1.98 ms), used `activeRegistrations()` + `serializeEntityWith` and in-place patching in `WorldSnapshot` (bringing `capture` at 5k entities from 18.63 ms to **8.21 ms**, P95 **14.28 ms**), and fixed `world.query` and `world.snapshot(entities:)` to avoid full-world serialization.
- **Post-FX on device:** `ShaderPostProcessed` now supports `maxFps`, `paused`, and `shouldContinueTicking`. With 400 moving sprites under Impeller Vulkan, `postfx.bloom` measured **0.773 ms** median GPU (**1.053 ms** P95) and `postfx.crt` measured **0.838 ms** (**1.093 ms** P95).

## Summary table (Samsung SM S731B, Impeller Vulkan)

| Suite / Metric | Baseline (P0) | Current (Profile AOT) | Change |
|---|---:|---:|---:|
| CPU aggregate (13 shared cases) | `201.002 ms` | `27.517 ms` | **−86.3% (7.30×)** |
| GPU raster aggregate (10 shared scenes) | `21.080 ms` | `18.288 ms` | **−13.2% (1.15×)** |
| Jank frames (>16.67 ms) | — | **0 / 90** across 12 scenes | **12/12 at 144 FPS (P95)** |
| `postfx.bloom` (400 moving sprites) | — | `0.773 ms` median / `1.053 ms` P95 | Live GPU measured |
| `postfx.crt` (400 moving sprites) | — | `0.838 ms` median / `1.093 ms` P95 | Live GPU measured |

## How to use the Post-FX controls

When targeting constrained mobile GPUs, `ShaderPostProcessed` lets you cap shader refresh rate with `maxFps`, freeze transitions with `paused`, and stop unnecessary ticker wakeups via `shouldContinueTicking`. Combine those with your own device profiling before assuming a preset fits a 120/144 Hz budget.

See the [full benchmark report](../../docs/benchmarks.md#android-device-profile--27-dec-2026) and [raw Android dataset](../../docs/data/android_sm_s731b_2026-12-27.json). iOS Metal, Web, and Windows/Linux desktop baselines remain open in the roadmap.
