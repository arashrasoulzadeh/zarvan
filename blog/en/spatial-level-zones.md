---
title: "Faster sparse conveyor and teleporter zones with spatial filtering"
description: "Spatial indexing cuts 20k-body conveyor updates from 9.29 ms to 2.51 ms and teleporters from 30.53 ms to 2.86 ms while preserving deterministic processing order."
date: "2026-03-19"
---

# Faster sparse conveyor and teleporter zones with spatial filtering

Level mechanics like conveyors and teleporters look trivial until a map grows to thousands of physics bodies and hundreds of active zones. A naive `zones × bodies` nested loop degrades rapidly into quadratic work, even when each zone only covers a tiny corner of the level.

ZARVAN now filters large sparse zone updates spatially while keeping simulation order strictly deterministic.

## How the spatial filter preserves determinism

During a zone update, the engine indexes current body positions into a spatial grid and queries only candidate bodies near each zone's bounds. Two guarantees keep replays identical across runs and platforms:

1. **Original component order:** candidates returned from nearby grid cells are processed in their exact original component order, not hash-bucket order.
2. **Immediate re-indexing after moves:** when a teleporter or conveyor moves a body, that body is re-indexed right away so later zones in the same tick see its updated position.

Small maps or heavily clustered zone layouts automatically keep the plain linear scan path, avoiding index-building overhead when it would not pay off.

## Measured results (macOS arm64 AOT)

| Workload | Before (median) | After (median) | Speedup |
|---|---:|---:|---:|
| Conveyor · 20,000 bodies / 200 sparse zones | `9.29 ms` | **`2.51 ms`** | **3.7×** |
| Teleporter · 20,000 bodies / 200 sparse zones | `30.53 ms` | **`2.86 ms`** | **10.7×** |

These numbers measure pure CPU system update cost under Dart AOT on macOS arm64. As with any spatial structure, tail timings (`P95`) can fluctuate with memory layout and GC timing — in the initial capture, conveyor `P95` ticked slightly higher even though the median dropped by 73%.

## When the fast path activates

- **Best fit:** large maps with many bodies and sparse, non-overlapping conveyors or teleporters.
- **Automatic fallback:** small entity counts or heavily clustered zones stay on the linear scan so grid setup never costs more than the scan itself.
- **Determinism check:** re-running the same seed and input sequence produces identical body positions regardless of grid bucket layout.

For full clustered-zone results, allocation profiles, and exact reproduction commands, see [level zone spatial filtering](../../docs/benchmarks.md#level-zone-spatial-filtering) and [performance baseline notes](../../docs/performance-baseline.md#level-zones-spatial-filtering).
