---
title: "Faster sparse conveyor and teleporter zones"
description: "ZARVAN filters large zone scans spatially while preserving deterministic processing order."
date: "2026-03-19"
---

# Faster sparse conveyor and teleporter zones

Large levels can contain many bodies and widely separated conveyor or
teleporter zones. ZARVAN now indexes body positions during the zone update
and checks nearby candidates in the original component order. Moved bodies
are indexed again for later zones. Small or clustered workloads retain the
scan path.

In a macOS arm64 AOT microbenchmark with 20,000 bodies and 200 sparse zones,
median conveyor update time fell from 9.29 ms to 2.51 ms. Teleporter time fell
from 30.53 ms to 2.86 ms. Tail timings vary, and the conveyor P95 increased
slightly in this run. These figures measure CPU system updates.

See the [benchmark report](../../docs/performance-baseline.md#level-zones-spatial-filtering)
for the methodology, clustered results and reproduction commands.
