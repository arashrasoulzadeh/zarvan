---
title: "Extensible builds with profiles, hooks and quality gates"
description: "Compose ZARVAN build steps, check results and package artifacts with a versioned pipeline."
date: "2026-03-19"
---

# Extensible builds with profiles, hooks and quality gates

A project can now select a build profile, expand a step across a matrix, and
run cleanup after a failed or cancelled build. Versioned plugin aliases reuse
registered handlers and their default options across steps.

```yaml
version: 1
pipeline:
  plugins:
    analyze@1: {uses: zarvan.quality, with: {tool: dart, check: analyze}}
  hooks:
    before: [start]
    finally: [finish]
  steps:
    start: {uses: zarvan.notify, with: {message: Build starting}}
    analyze: {uses: analyze@1}
    finish: {uses: zarvan.notify, with: {message: Build finished}}
profiles:
  ci: {maxParallel: 2}
```

Run `zarvan build --build-profile ci --json` for a configured pipeline.
Quality, coverage and benchmark checks can precede archive and checksum
manifest creation. Delivery handlers require explicit host opt-in and support
secret aliases for trusted deployment tools or HTTPS endpoints.

See the [build guide](../../docs/tools/build.md#profiles-plugins-and-lifecycle-hooks)
for conditions, matrix expansion and delivery restrictions.
