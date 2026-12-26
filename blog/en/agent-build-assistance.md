---
title: "Faster builds with agent-readable plans"
description: "Inspect, diagnose and safely resume ZARVAN pipelines with structured reports and content-aware caching."
date: "2026-12-26"
---

# Faster builds with agent-readable plans

A build agent needs to know what will run, why a step failed and which work
can be reused. ZARVAN now exposes those answers through the build CLI.

```bash
zarvan build web --plan --json
zarvan build web --preflight --json
zarvan build --diagnose=RUN_ID --json
zarvan build --resume=FAILED_RUN_ID --json
```

Plans inspect the graph without running handlers. Preflight checks local
prerequisites and reports actions to take. Resume requires verified cache
entries for previously successful steps.

## Reuse work safely

Declare tool versions through `cacheTools` and relevant environment names
through `cacheEnv`. Asset packs now reuse unchanged, verified archives.
Capacity limits can keep several memory-heavy steps from running together.
Trusted CI workers can share a filesystem cache using `--cache-dir`.

## Measure the difference

Run `dart run tool/build_pipeline_benchmark.dart 100` from
`packages/zarvan_tools` to compare cold, unchanged and single-input builds.
The benchmark checks how many steps actually ran. See the
[build guide](../../docs/tools/build.md) for the full configuration and
limitations, including the trust requirements for shared caches.
