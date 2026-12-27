---
title: "Benchmark methodology"
description: "Reproducible measurement methodology, hardware environment, and runner commands for ZARVAN's latest runtime benchmarks."
---

# Benchmark methodology

This page documents how ZARVAN's runtime benchmarks are measured and reproduced. For the **latest measured numbers**, see [Performance and benchmarks](benchmarks.md) and the raw dataset [android_sm_s731b_2026-12-27.json](data/android_sm_s731b_2026-12-27.json).

## 1. Environments & harnesses

| Target | Harness | What it measures |
|---|---|---|
| Android (Profile AOT, Impeller Vulkan) | `packages/zarvan_flutter/benchmark/mobile_profile_benchmark.dart` | Real UI build, `CustomPainter.paint`, lighting, GPU raster `FrameTiming`, P95, jank count, and RSS delta across 130 fullscreen cases |
| Native Desktop AOT (macOS arm64 / Linux) | `python3 tool/run_benchmarks.py --mode=full --aot` | Pure-Dart ECS, physics, memory, and concurrency throughput with no JIT tier-up jitter |
| Headless Flutter Test (CPU paint) | `flutter test --no-pub benchmark/rendering_stress_benchmark_test.dart` | Dart-side CPU paint cost only (not GPU rasterization) |
| Web (CanvasKit / Wasm) | `package:zarvan_core/benchmark.dart` | Browser simulation and post-FX frame timing |

## 2. Measurement rules

- **Fixed seed:** Every benchmark uses `seed = 42` for reproducible spawning and queries.
- **Warm-up separation:** Initialization (`initMs`) and warm-up frames run outside the timed region.
- **Distribution reporting:** Every case reports `mean`, `median`, `min`, `max`, `p95`, `p99`, `stdDev`, and `ops/s`.
- **Strict frame-budget grading (device):** Render scenes are graded against 30 FPS (`33.33 ms`), 60 FPS (`16.67 ms`), 90 FPS (`11.11 ms`), 120 FPS (`8.33 ms`), and 144 FPS (`6.94 ms`) using **P95**, zero jank frames, and bounded RSS growth (`dRSS < 25 MB`).
- **Latest-only reporting:** Public docs (`README.md`, `docs/benchmarks.md`, `docs/fa/benchmarks.md`) and runtime SVG charts always display the latest measured run only.

## 3. Subsystem benchmark notes

### Level zone spatial filtering { #level-zones-spatial-filtering }

Conveyor and teleporter zone systems use a tick-local spatial index for large sparse layouts while preserving deterministic dense component ordering. Run locally with:

```bash
cd packages/zarvan_physics
dart compile exe benchmark/level_zones_benchmark.dart -o /tmp/level_zones_bench && /tmp/level_zones_bench
```

### Variable store

```bash
cd packages/zarvan_core
dart run benchmark/variable_store_benchmark.dart
```

### Render order & sprite culling

```bash
cd packages/zarvan_flutter
flutter test --no-pub benchmark/rendering_stress_benchmark_test.dart --reporter expanded
```

## 4. Reproduce full suites

```bash
# Desktop AOT suites
python3 tool/run_benchmarks.py --mode=full --aot --suites=ecs,physics,memory,concurrency,rendering --out-dir=build/benchmarks/YYYY-MM-DD
python3 tool/run_benchmarks.py --mode=full --suites=gameplay --out-dir=build/benchmarks/YYYY-MM-DD

# Physical Android device (Profile AOT)
cd packages/zarvan_flutter
flutter run --profile -d <device-id> -t benchmark/mobile_profile_benchmark.dart
```

## Related docs

- [Performance and benchmarks](benchmarks.md)
- [Performance concepts](concepts/performance.md)
- [Rendering pipeline](concepts/rendering.md)
