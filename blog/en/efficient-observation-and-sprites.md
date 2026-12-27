---
title: "Less work for agent observations and mirrored sprites"
description: "Stable entity membership and reusable sprite buffers reduce repeated work in measured CPU workloads."
date: "2026-12-27"
---

# Less work for agent observations and mirrored sprites

The delta exporter now skips its live-entity membership scan when the world
has not added or removed entities. Supply every changed ID through
`dirtyEntities` to avoid serializing unchanged entities.

The renderer also reuses mirrored-sprite buffers across frames. In a macOS
arm64 benchmark, a 10,000-entity export with 5% dirty entities fell from
762 to 588 µs at the median. CPU paint for 10,000 mirrored sprites fell from
1.974 to 1.429 ms. GPU raster time requires separate device profiling.

See the [benchmark results](../../docs/benchmarks.md#performance-tuning) for
measurement details and limitations.
