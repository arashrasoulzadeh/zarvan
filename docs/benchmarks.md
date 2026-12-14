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

- **Total P0 → P1 CPU improvement**:
  - **Desktop (Apple M1 Pro AOT)**: **-65.3% (2.88× faster)** across all 106 CPU benchmarks (**-82.1% / 5.60× faster** on targeted P1 cases).
  - **Mobile (Samsung SM-S731B Android 17 Profile AOT)**: **-83.5% (6.08× faster)** across all 13 CPU benchmarks (**-85.9% / 7.08× faster** on targeted P1 cases).
- **100,000-entity fixed-step simulation**: **0.236 ms** median (macOS M1 Pro AOT) / **0.757 ms** median (Android SM-S731B AOT) — comfortably inside 144 FPS.
- **Mixed-radius collision (`1x r=200 + 2,000x r=4`)**: **42.43 ms → 1.64 ms** (M1 Pro, **26.0× faster**) and **44.46 ms → 1.87 ms** (Android, **23.7× faster**).
- **10,000 visible batched sprites on Android**: **1.31 ms** GPU raster median, **3.12 ms** UI median, **0 / 90 dropped frames** at 60 FPS.
- **8-light 48-ray CPU shadows on Android**: UI median **2.32 ms → 1.32 ms (-43%)**, GPU median **4.14 ms**, **0 / 90 dropped frames**.
- **Reproduce all suites**: `python3 tool/run_benchmarks.py --mode=full --aot` (desktop) or `packages/zarvan_flutter/benchmark/mobile_profile_benchmark.dart` (on-device `--profile`).

See the full Before/After report, datasets, and P2 roadmap in [P0/P1 Performance Baseline & Optimization Roadmap](performance-baseline.md).

## More measurements

- [P0 Performance Baseline & Optimization Roadmap](performance-baseline.md)
- [Rendering pipeline](concepts/rendering.md)
- [Performance concepts](concepts/performance.md)
- [Post-processing and screen effects](concepts/post-processing.md)
