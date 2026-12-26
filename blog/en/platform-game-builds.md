---
title: "Build ZARVAN games from one command"
description: "Choose a platform with zarvan build and reuse your project pipeline before compiling."
date: "2026-12-26"
---

# Build ZARVAN games from one command

A game can have a preparation pipeline for assets and still need a separate
Flutter compilation step. The `zarvan build` command now accepts a platform
so both steps can run together.

```bash
zarvan build web --project-dir my_game --release
zarvan build android --project-dir my_game --release
```

Android selects an App Bundle. Choose `apk` for an APK. Other targets include
`ios`, `ipa`, `macos`, `windows` and `linux`, subject to Flutter's host and
toolchain requirements.

## Keep a default in the project

Add a default target to the existing pipeline configuration.

```yaml
version: 1
gameBuild:
  defaultTarget: web
pipeline:
  steps: {}
```

Running `zarvan build` from the project directory now selects web. Replace the
empty steps mapping with your asset validation or preparation steps. An explicit
platform overrides the default.

## Automate the build

Use `--json` for structured events in CI and agent workflows. Repeat
`--dart-define=KEY=VALUE` for compile-time settings, or pass
`--entrypoint=lib/main_staging.dart` for a different Dart entrypoint.

Pipeline inspection remains available with `zarvan build --dry-run`.
Existing `build-flutter`, `build-install` and `build-release` commands remain
available for their specialized workflows. The CLI reference covers flags,
signing and platform prerequisites.
