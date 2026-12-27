---
title: "Focused observations for game agents"
description: "Agents can request component and region projections, while trusted clients can opt into adaptive entity synchronization."
date: "2026-12-27"
---

# Focused observations for game agents

The `world.snapshot` operation now accepts component names and a world-space
region. A request can return positions inside a rectangle without sending every
component in the world. The result is marked `partial` and is intended for
inspection. Games must enforce their own visibility and authorization rules.

Trusted Dart clients can use `AdaptiveWorldExporter` to alternate between
entity deltas and full baselines according to a configured dirty fraction and
interval. A full result replaces the receiver's entity baseline.

The engine also provides opt-in ticker activity counters and a VM allocation
profiler for investigating physics workloads. See the [benchmark results](../../docs/benchmarks.md#observation-and-allocation-diagnostics)
for measurements and limitations.
