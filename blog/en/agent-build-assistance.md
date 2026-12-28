---
title: "Faster game builds with agent-readable plans, preflight checks, and safe resume"
description: "Inspect build graphs without running handlers, catch missing tools with preflight, diagnose failures by run ID, and safely resume from verified content-aware caches."
date: "2026-12-26"
---

# Faster game builds with agent-readable plans, preflight checks, and safe resume

Before an engineer or coding agent kicks off a multi-minute game build, it helps to know three things up front: **what steps will run**, **whether the machine has everything needed**, and **what cached work can be skipped safely**.

ZARVAN exposes all three directly through structured JSON reports in `zarvan build`.

## Plan, preflight, diagnose, and resume

```bash
zarvan build web --plan --json
zarvan build web --preflight --json
zarvan build --diagnose=RUN_ID --json
zarvan build --resume=FAILED_RUN_ID --json
```

Each flag serves a distinct stage of the loop:

| Command | Runs build handlers? | What it gives you |
|---|---|---|
| `--plan --json` | No | Full dependency graph, step order, and predicted cache hits |
| `--preflight --json` | No | Checks local SDKs/tools and returns concrete fix actions if something is missing |
| `--diagnose=RUN_ID --json` | No | Summarizes the failed step, logs, timings, and likely cause from history |
| `--resume=FAILED_RUN_ID --json` | Only uncached/failed steps | Reuses **verified** cache entries for steps that already succeeded |

## Content-aware caching that stays honest

Caching is only useful if it does not serve stale outputs. ZARVAN lets pipeline authors declare exact invalidation inputs:

- **`cacheTools`:** includes relevant tool versions in the cache key.
- **`cacheEnv`:** hashes declared environment variable names that affect output.
- **Asset pack verification:** unchanged, verified archives are reused instead of repacked.
- **Concurrency/capacity limits:** prevents multiple memory-heavy steps from competing for RAM at the same time.

Trusted CI workers can also share a filesystem cache directory via `--cache-dir`. Because shared caches execute or ship derived artifacts, restrict them to trusted build environments only.

## Measuring cache effectiveness

To verify caching on your own machine, run the built-in benchmark from `packages/zarvan_tools`:

```bash
dart run tool/build_pipeline_benchmark.dart 100
```

It compares **cold**, **unchanged**, and **single-input** rebuilds and reports exactly how many steps actually executed. See the [build guide](../../docs/tools/build.md) for full configuration details and cache trust rules.

## Recommended agent loop

1. Run `--preflight --json` once per environment to catch missing SDKs before touching the build cache.
2. Run `--plan --json` to confirm step ordering and expected cache hits.
3. Execute the build with `--json`, and if a step fails, pass the run ID to `--diagnose=RUN_ID --json` before retrying with `--resume=FAILED_RUN_ID --json`.
