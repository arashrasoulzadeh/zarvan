---
title: "Reading ZARVAN's latest benchmark results in context"
description: "Our latest checked-in runtime data and what an independent Unity, Godot, and Unreal game-building benchmark does—and does not—compare."
date: "2026-12-19"
---
Benchmark numbers are useful only when the measurement answers a clear question. We updated ZARVAN's benchmark page to separate two different questions: how ZARVAN changed against its own earlier baseline, and how coding agents completed game-building tasks across several engines.

## ZARVAN before and after

The latest checked-in baseline was captured on 14 December 2026. Across 106 shared desktop AOT CPU cases on an Apple M1 Pro, the P0-to-P2 change reduced the summed median time by **68.0% (3.12× faster)**. The available Android Profile AOT run on a Samsung SM-S731B reduced the combined time across 13 CPU cases by **82.6% (5.76×)**. That mobile run is P2-A: the phone was unavailable for the later P2-B run.

These are reproducible before-and-after measurements inside ZARVAN. They do not compare a ZARVAN game with the same game running in another engine. The [full report and raw datasets](https://meetarash.ir/zarvan/benchmarks/) include host details and measurement scope.

## A different kind of engine comparison

[CEGame-Bench](https://arxiv.org/abs/2610.26098) asks coding agents to build complete games from design briefs and scores the resulting projects. Its reported mean completion scores are **27.6 for Godot**, **55.2 for Unity**, and **33.7 for Unreal Engine**. Those scores measure how well agents completed this study's game-building tasks; they are not frame times, rendering benchmarks, or general engine-quality ratings. ZARVAN was not included.

We also link a recent same-village scene comparison across Godot, Unity, and Unreal for visual and tuning context. Its description does not publish a machine-readable dataset, so we do not turn it into numerical claims.

## Why keep the results separate?

An engine speed comparison needs equivalent scenes, settings, hardware, and published measurements. An agent game-building benchmark measures a different workflow. Putting both on one page is useful when each result clearly states its scope; combining them into one leaderboard would imply a comparison the data cannot support.

| Benchmark type | What it answers | What it does NOT answer |
|---|---|---|
| ZARVAN P0 → P2 runtime baseline | How much faster ZARVAN became on the same host and workloads | How ZARVAN compares to Unity, Godot, or Unreal frame times |
| CEGame-Bench | How reliably coding agents finished design-brief games in Godot, Unity, or Unreal | Rendering speed, memory usage, or general engine quality |
| Same-village visual comparison | Side-by-side visual tuning context across engines | Reproducible numerical performance rankings |

## Reading future updates

Whenever ZARVAN publishes a new performance figure, look for three fields alongside the headline number: the **target device/OS**, the **build mode** (such as Flutter Profile AOT vs. Dart AOT), and the **common-case window** used for the before/after delta.
