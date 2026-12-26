---
title: "Build operations for repeatable ZARVAN releases"
description: "Check toolchains, compare independent builds and manage trusted workers and release artifacts."
date: "2026-03-19"
---

# Build operations for repeatable ZARVAN releases

ZARVAN can lock tool versions, inspect build timings and compare independent
builds. A lockfile catches SDK drift before a configured build starts.

```bash
zarvan build-ops lock --tool dart=dart --tool flutter=flutter
zarvan build --doctor
zarvan build-ops reproduce --platform web --release --artifact build/web
zarvan build --profile-report
```

Generate a Dart dependency SBOM and an unsigned provenance record alongside
release artifacts. The provenance includes the Git revision, input hashes and
artifact hashes. Use a separate signing process when publisher authentication
is required.

Trusted CI workers can share verified cache entries over an authenticated
service. A worker step can also run a preconfigured build on another host at
a specified clean Git revision and download verified file artifacts.

```bash
zarvan release record --file build/game.zip
zarvan release promote ARTIFACT_SHA256 --env staging
zarvan release rollback --env staging
```

These commands manage local release records. Provider promotion and rollback
steps invoke explicitly authorized external tools. Signing, device testing,
plugins and remote services require trusted host configuration. See the
[build guide](../../docs/tools/build.md) for setup and limitations.
