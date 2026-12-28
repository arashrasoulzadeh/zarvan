---
title: "Focused observations for game agents with partial snapshots and adaptive deltas"
description: "Query only the components and world-space region an agent needs via world.snapshot, switch automatically between deltas and full baselines with AdaptiveWorldExporter, and profile allocations."
date: "2026-12-27"
---

# Focused observations for game agents with partial snapshots and adaptive deltas

Dumping an entire game world as JSON on every agent step breaks down quickly once a level holds thousands of entities. Most of the payload is irrelevant to the decision being made — decorative props, distant enemies, or unused components — yet the engine still spends CPU time serializing it and the agent spends tokens reading it.

ZARVAN now supports focused, bounded observations alongside adaptive synchronization for trusted clients.

## Partial snapshots with component and region filters

The `world.snapshot` operation accepts both a list of **component names** and a **world-space rectangle**. Instead of receiving every component of every entity in the world, an agent can request, for example, only `position` and `health` for entities inside the active camera viewport or around a player character.

Two details matter for callers:

- The response is explicitly marked **`partial`** so downstream consumers never mistake a filtered projection for an authoritative full-world state.
- Region and component filters are **inspection aids, not a security boundary**. Multiplayer or untrusted-player games must still enforce their own server-side visibility and authorization rules.

On a native macOS arm64 AOT probe, a sparse ID-filtered snapshot reading **10 of 100,000 entities** (without JSON encoding) measured **7.4 µs median**, and a 5% spatial region projection of 10,000 entities measured **557 µs median**.

## Adaptive delta vs. full-baseline sync

For trusted Dart clients and local inspectors, `AdaptiveWorldExporter` monitors how much of the world changed since the previous frame and chooses between emitting a **delta** or a **full baseline** based on two settings:

- **Dirty fraction threshold:** when too large a percentage of entities changed, sending a full baseline is simpler and often smaller than a massive patch.
- **Full-baseline interval:** periodically refreshes the baseline so receivers never drift indefinitely.

Whenever `AdaptiveWorldExporter` emits a full payload, the receiver **must replace its existing entity baseline** rather than patching on top of the old map.

## Built-in diagnostics for allocation hunting

Alongside focused observations, the engine ships two opt-in diagnostics for tracking down stalls:

- **Ticker activity counters** to verify idle views are genuinely sleeping rather than redrawing every vsync.
- **VM allocation profiler helpers** for pinpointing unexpected heap churn inside physics or ECS loops.

For full measurements, raw JSON profiles, and reproduction caveats, see [observation and allocation diagnostics](../../docs/benchmarks.md#observation-and-allocation-diagnostics) and the [operations reference](../../docs/reference/operations.md).

## Quick guide: which mode to choose

| Need | Recommended tool | Receiver behavior |
|---|---|---|
| Agent decision within camera view | `world.snapshot` with components + region | Treat payload as `partial` projection |
| Low-churn live inspector or local sync | `AdaptiveWorldExporter` (delta mode) | Patch tracked baseline incrementally |
| High-churn frame or periodic reset | `AdaptiveWorldExporter` (full baseline) | Replace the entire existing baseline |
