---
title: Performance and benchmarks
description: Reproducible performance notes for ZARVAN's rendering and simulation paths.
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">MEASURED DATA · REPRODUCIBLE PROFILES</p>

# Performance and benchmarks

ZARVAN keeps performance notes close to the feature they measure. The checked-in post-processing benchmark below is a representative profile, not a promise for every device or scene.
</div>

<div class="zv-metrics">
<div class="zv-metric-card"><strong>3.14 ms</strong><span>Web avg · 400 seeded sprites · Post-FX off</span></div>
<div class="zv-metric-card"><strong>4.55 ms</strong><span>Android avg · 400 sprites · real device FrameTiming</span></div>
<div class="zv-metric-card"><strong>2.5× faster</strong><span>Web <code>everything</code> preset cut from 36.03 ms → 14.53 ms at 1.6 MP cap</span></div>
</div>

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

## More measurements

- [Rendering pipeline](concepts/rendering.md)
- [Performance concepts](concepts/performance.md)
- [Post-processing and screen effects](concepts/post-processing.md)

## Render order and sprite culling

Three macOS arm64 Flutter test runs measured 10k ordered shapes at 10.174 ms
before and 8.690 ms after the draw order change. Mixed depth shapes measured
11.557 ms before and 12.210 ms after. These are CPU paint medians and exclude
GPU raster work. See the [performance concepts](concepts/performance.md#draw-order-and-culling).
