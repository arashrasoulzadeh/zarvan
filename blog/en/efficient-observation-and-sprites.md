---
title: "Less work for agent observations and mirrored sprites"
description: "How entity membership revisions cut 10k-entity delta exports to 588 µs and reusable quad buffers cut mirrored sprite CPU paint by 27.6% on macOS arm64."
date: "2026-12-27"
---

# Less work for agent observations and mirrored sprites

Game engine performance often comes from noticing work that produces the exact same answer frame after frame. Two small changes in `zarvan_core` and `zarvan_rendering` removed repeated scans and allocations from common agent and 2D rendering workloads — with zero changes to public behavior.

## Skipping full membership scans in `WorldDeltaExporter`

When an external agent or remote inspector asks for a world delta, `WorldDeltaExporter` needs to know which entities disappeared since the previous export. Previously, that check scanned the tracked baseline on every call, even during ticks where no entity was spawned or destroyed.

`EntityManager` now maintains a runtime membership revision counter. When that revision has not changed since the last export, `WorldDeltaExporter` skips the live-entity membership scan completely. Pairing that with an explicit `dirtyEntities` list means unchanged entities are never serialized at all.

**Important contract:** when you pass `dirtyEntities`, you are responsible for including every entity whose component data changed since the last export. Missing an ID skips emitting that update.

## Reusing mirrored sprite buffers across frames

`Canvas.drawRawAtlas` handles rotated and uniformly scaled sprites efficiently, but horizontally mirrored (`scaleX < 0`) or non-uniformly scaled sprites cannot use `RSTransform`. ZARVAN batches those through `Canvas.drawVertices` inside `_MirrorBatch`.

Previously, those typed buffers were reallocated frequently across frames. Pooling `_MirrorBatch` instances per frame keeps the `Float32List`, `Int32List`, and index arrays warm across frames, reducing GC pressure during busy platformer or action scenes where dozens or hundreds of characters flip facing every tick.

## Measured results (macOS arm64)

| Workload | Before (median) | After (median) | Change |
|---|---:|---:|---:|
| Agent delta export · 10,000 entities · 5% dirty | `762 µs` | **`588 µs`** | **−22.8%** |
| Mirrored sprites · 10,000 · CPU paint | `1.974 ms` | **`1.429 ms`** | **−27.6%** |

These measurements come from controlled macOS arm64 runs and isolate **CPU export and CPU paint cost**. Mobile GPU raster timing depends on device drivers, overdraw, and thermal state and should always be profiled separately on target hardware.

## What to check when adopting both

- When calling `WorldDeltaExporter` with `dirtyEntities`, track mutations centrally so every changed component ID is included before export.
- For sprite-heavy scenes where many entities flip horizontally (`scaleX < 0`), confirm your sprite atlas still batches cleanly alongside `_MirrorBatch` on target devices.

For methodology, P95 timings, and raw JSON data, see the [benchmark results](../../docs/benchmarks.md#performance-tuning) and the [two-day Android sprint report](two-day-performance-sprint.md).
