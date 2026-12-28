---
title: "Extensible ZARVAN builds with profiles, plugin aliases, hooks, and quality gates"
description: "Configure versioned YAML pipelines with build profiles, matrix expansion, lifecycle hooks, reusable plugin aliases, quality checks, and opt-in delivery steps."
date: "2026-03-19"
---

# Extensible ZARVAN builds with profiles, plugin aliases, hooks, and quality gates

Most game build scripts start as ten lines of shell and end up as an unreadable pile of flags. When CI, local development, and release packaging all drift apart, failures happen right before shipping.

ZARVAN's versioned YAML pipeline replaces ad-hoc shell glue with explicit **profiles**, **reusable plugin aliases**, **matrix expansion**, and **lifecycle hooks** — all traceable under a single run ID.

## A minimal versioned pipeline

Define reusable handlers under `plugins`, wrap execution with `before` and `finally` hooks (so cleanup runs even after a failed or cancelled build), and tune concurrency with named profiles:

```yaml
version: 1
pipeline:
  plugins:
    analyze@1:
      uses: zarvan.quality
      with: { tool: dart, check: analyze }
  hooks:
    before: [start]
    finally: [finish]
  steps:
    start: { uses: zarvan.notify, with: { message: Build starting } }
    analyze: { uses: analyze@1 }
    finish: { uses: zarvan.notify, with: { message: Build finished } }
profiles:
  ci:
    maxParallel: 2
```

Run it with:

```bash
zarvan build --build-profile ci --json
```

## Why hooks and plugin aliases matter

- **Predictable cleanup:** `finally` hooks run regardless of whether a step succeeded, failed, or was cancelled, which keeps temporary files and notifications consistent.
- **Versioned reuse:** aliasing `analyze@1` keeps default options in one place instead of copying flags across five steps.
- **Profiles without duplication:** a local profile can stay conservative while `ci` raises `maxParallel` or turns on stricter quality gates.

## Quality gates before packaging

In release pipelines, quality, coverage, and benchmark steps can run before archive creation and checksum manifest generation. That guarantees broken code never produces a packaged artifact with a clean-looking manifest.

Delivery handlers (deploying or uploading artifacts) require **explicit host opt-in** and support secret aliases so credentials stay out of committed YAML files and logs.

See the [profiles, plugins, and lifecycle hooks documentation](../../docs/tools/build.md#profiles-plugins-and-lifecycle-hooks) for conditions, matrix syntax, and delivery restrictions.

## Where each feature shines

- **Small indie repos:** start with one `plugins` alias for `zarvan.quality` and a single `ci` profile.
- **Multi-platform teams:** layer `before`/`finally` hooks around matrix builds so logs, notifications, and cleanup stay uniform across every target.
