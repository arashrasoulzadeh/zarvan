---
title: "Build ZARVAN games for any platform from one command"
description: "Run asset pipelines and Flutter compilation together with zarvan build <platform>, configure a project default target, and automate CI or agents with --json."
date: "2026-12-26"
---

# Build ZARVAN games for any platform from one command

Previously, preparing game assets and compiling the Flutter app were easy to run out of order — someone updated a sprite atlas, forgot to rerun the preparation pipeline, and compiled stale data. The unified `zarvan build <platform>` command runs your project pipeline and Flutter compilation together under one run ID.

## Common platform builds

```bash
zarvan build web --project-dir my_game --release
zarvan build android --project-dir my_game --release
zarvan build apk --project-dir my_game --release
```

On Android, `android` produces an **App Bundle (AAB)** for store uploads, while `apk` produces a direct-install APK. Other supported targets include `ios`, `ipa`, `macos`, `windows`, and `linux` (subject to the host OS and installed Flutter toolchains).

## Setting a default target in your project

To avoid typing the platform on every local build, set `gameBuild.defaultTarget` in the project's pipeline config:

```yaml
version: 1
gameBuild:
  defaultTarget: web
pipeline:
  steps: {}
```

Running `zarvan build` inside the project directory then defaults to `web`. Replace the empty `steps` mapping with your own asset checks, packing, or conversion steps. Passing an explicit platform on the command line always overrides the default.

## Automation and agent flags

- **`--json`:** emits structured JSON Lines events for CI parsers and coding agents.
- **`--dart-define=KEY=VALUE`:** repeatable flag for compile-time configuration.
- **`--entrypoint=lib/main_staging.dart`:** targets an alternate Dart entrypoint.
- **`--dry-run`:** inspects the pipeline without compiling.

## Target output quick reference

| Target | Output | Typical use |
|---|---|---|
| `web` | Static web bundle | Browser hosting and quick QA links |
| `android` | App Bundle (`.aab`) | Play Store upload |
| `apk` | Direct-install `.apk` | Local device testing and sideloading |
| `ios` / `ipa` | iOS app / archive | Simulator/device builds on macOS |
| `macos` / `windows` / `linux` | Desktop app bundle | Native desktop distribution |

Specialized commands like `build-flutter`, `build-install`, and `build-release` remain available when you need fine-grained control (such as signed releases). See the [CLI reference](../../docs/reference/cli.md) and [build guide](../../docs/tools/build.md) for every flag and prerequisite.
