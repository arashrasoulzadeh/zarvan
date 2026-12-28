---
title: "Repeatable release operations: toolchain locks, SBOMs, provenance, and promotion"
description: "Lock Dart and Flutter versions, compare independent builds for reproducibility, generate dependency SBOMs and provenance records, and manage local release promotions."
date: "2026-03-19"
---

# Repeatable release operations: toolchain locks, SBOMs, provenance, and promotion

Shipping a game once is hard enough; reproducing that exact build six months later to ship a hotfix is where unpinned toolchains quietly break teams. One minor SDK drift or unrecorded build flag can change output behavior or break store packaging.

ZARVAN's `build-ops` and `release` commands bring lightweight, practical reproducibility checks straight into the engine CLI.

## Locking toolchains and checking drift

```bash
zarvan build-ops lock --tool dart=dart --tool flutter=flutter
zarvan build --doctor
zarvan build-ops reproduce --platform web --release --artifact build/web
zarvan build --profile-report
```

- **`build-ops lock`** records exact local tool versions so drift is caught before a release build starts.
- **`build --doctor`** checks the workspace and environment against expected prerequisites.
- **`build-ops reproduce`** compares independent builds of an artifact to highlight non-deterministic outputs.
- **`build --profile-report`** breaks down where build time was actually spent.

## SBOMs and unsigned provenance

Alongside release artifacts, ZARVAN can emit a **Dart dependency SBOM** and an **unsigned provenance record** capturing the Git revision, input hashes, and final artifact hashes. Treat unsigned provenance as an integrity audit trail; when publisher authenticity is required, pair it with your own signing step (such as keystore/code-signing credentials managed outside the repo).

## Local release tracking and promotions

```bash
zarvan release record --file build/game.zip
zarvan release promote ARTIFACT_SHA256 --env staging
zarvan release rollback --env staging
```

These commands manage local release records by artifact SHA-256 so staging and production histories stay traceable. Any step that talks to an external store, signing tool, device lab, or remote worker requires **explicit host opt-in**.

## Recommended release checklist

1. Pin tool versions with `zarvan build-ops lock` and commit the lock metadata alongside your release tag.
2. Verify repeatability with `zarvan build-ops reproduce` before promoting an artifact to production.
3. Record the artifact SHA-256 with `zarvan release record` so rollbacks always target a verified hash.

For full configuration, worker trust boundaries, and remote artifact download rules, read the [build guide](../../docs/tools/build.md) and [releasing documentation](../../docs/releasing.md).
