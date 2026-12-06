---
title: "zarvan_tools"
description: "The pure-Dart zarvan CLI for scaffolding games, linting levels, packing atlases and .zarvanasset packs, managing encrypted databases, running build pipelines, and executing every registry operation 1:1."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">PURE DART · ZERO FLUTTER · 1:1 OPERATION CLI</p>

# Command line tools

The `zarvan` command-line tool. Beyond project scaffolding (`create`, `upgrade`), level linting (`lint`), sprite-sheet packing (`pack-assets`), and declarative build pipelines (`build`, `build-release`), `zarvan_tools` exposes every non-Flutter operation in `zarvan_core`'s registry 1:1 — so anything an AI agent can call over MCP, REST, or JSON-RPC, you can run directly in a shell.

**Runtime:** Pure Dart (`sdk: ^3.9.0`) · **Audience:** game makers, CI pipelines, AI agents · **Depends on:** `zarvan_core`, `zarvan_physics`
</div>

## Install

Install the `zarvan` executable globally from Git:

```bash
dart pub global activate --source git https://github.com/arashrasoulzadeh/zarvan.git --git-path packages/zarvan_tools
```

Or add it to a Flutter project's `pubspec.yaml` when wiring build-time asset transformation (see [Build-time assets](../concepts/build-time-assets.md)):

```yaml
dependencies:
  zarvan_tools:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_tools
      ref: main
```

Global flags available across registry commands:

| Global flag | Meaning |
|---|---|
| `--project <dir>` | Target game project folder (defaults to nearest ancestor containing `pubspec.yaml` plus `assets/levels`, `idle_game.json`, or `game_config.json`). |
| `--read-only` | Refuse every operation that would mutate project files. |

## Quick start: scaffold, validate, and build

```bash
# 1. Create a new game project from a starter template
zarvan create my_game --template default_game --org com.example
cd my_game

# 2. Validate a level JSON file and render a structural map preview
zarvan lint assets/levels/main.level.json --render level_preview.png --playable

# 3. Validate all project levels against `zarvan_core/schemas.dart`
zarvan studio validate .

# 4. Run the project's zarvan.build.yaml pipeline with JSONL output
zarvan build --json
```

## Command summary

| Command | What it does |
|---|---|
| `zarvan create <name>` | Scaffolds a new Flutter game (`--template default_game \| topdown_game \| strategy_game \| idle_game`, `--org`, `--output-dir`, `--engine-repo`, `--ref`). |
| `zarvan upgrade --ref <ref>` | Updates engine Git dependency `ref:` values in `pubspec.yaml` and runs `flutter pub upgrade`. |
| `zarvan lint <file>` | Validates a level against `Level.validate`; `--render <png>` rasterizes the `TileMap` and entities; `--playable` runs tile-connectivity reachability from spawn. |
| `zarvan pack-assets` | MaxRects sprite-sheet packer (`--input/-i`, `--output-image/-o`, `--output-manifest/-m`, `--scales`, `--format png\|webp`, `--quality`, `--group-by-directory`). |
| `zarvan pack-configured-assets` | Runs the `packedAtlasGroups` config from `assets/game_config.json` with MD5 fingerprinting and caching. |
| `zarvan assets migrate` | Inventories loose files under `assets/` and proposes `zarvan.assets.yaml` (dry-run by default; `--write` writes the file). |
| `zarvan build` | Executes `zarvan.build.yaml` via `zarvan_tools` (`--project-dir/-d`, `--config/-c`, `--json`). Persists events to `.zarvan/build/runs.jsonl`. |
| `zarvan build-release` | Runs tracked release pipeline steps for signed Android AAB (`--android`) and/or iOS IPA (`--ios`). |
| `zarvan db <verb>` | Manages the project's AES-256 key (`keygen`, `key-status`) and encrypted JSON collections (`create`, `insert`, `find`, `get`, `list`, `upsert`, `delete`, `import`, `export`, `drop`). |
| `zarvan idle validate \| simulate` | Validates `idle_game.json` or runs a deterministic greedy balance simulation (`--days`, `--prestige-at`, `--[no-]play-challenges`). |
| `zarvan quiz ...` | Quiz bank validation, generation, and simulation operations from the registry. |
| `zarvan studio ...` | Headless level editing (`validate`, `add-entity`, `remove-entity`, `move-entity`, `set-field`, `set-layer`, `paint-tile`, `fill-region`, `import-tmx`, `export-tmx`, `save-prefab`, `place-prefab`, `diff`, `lock`, `unlock`, `merge`, `export-levels`, `project-manifest`). |
| `zarvan <group> <verb>` | Every non-Flutter registry operation (`project`, `level`, `world`, `graph`, `animation`, `i18n`, `engine`, `undo`, etc.). |

## Concrete workflows

### 1. Registry operations & safe file edits

Operation commands share `--args <json>`, `--stdin`, and `--json`, while write/destructive commands support `--dry-run`, `--apply`, `--yes`, and `--confirmation <token>`:

```bash
# Inspect an operation schema
zarvan engine operation level.lint --json

# Preview a UTF-8 file write, then confirm using the emitted token
zarvan project write-file --path assets/notes.txt --args '{"content":"hello"}' --dry-run --json
```

Confirmation keys are stored locally under `.studio/cli-confirmation-key`, so preview tokens remain valid across separate `zarvan` invocations.

### 2. Encrypted project database (`zarvan db`)

```bash
zarvan db keygen
zarvan db key-status --json
zarvan db create
zarvan db insert --collection questions --args '{"document":{"_id":"space.earth","categoryId":"space","answer":"Earth"}}'
zarvan db find --collection questions --field categoryId --value space
zarvan db export --collection questions
```

`keygen` generates a 256-bit key in the project's `.gitignore`-listed `.env` (with `0600` permissions on macOS/Linux) and never prints the secret.

### 3. Grouped sprite atlases in `assets/game_config.json`

Configure automatic grouped atlas packing for `zarvan pack-configured-assets` and `zarvan build-release`:

```json
{
  "autoPackAssets": true,
  "packedAtlasGroups": [
    {"source": "assets/images/collections", "depth": 1, "idPrefix": "collections"},
    {"source": "assets/images/football/world-top-10", "depth": 1, "idPrefix": "football/world-top-10"}
  ],
  "packedAtlasGroupsDirectory": "assets/packed/images",
  "packedAtlasGroupsCatalog": "assets/packed/images/catalog.json",
  "packedAtlasGroupsCacheDirectory": ".zarvan/cache/atlas-packs",
  "packedAtlasGroupsQuality": 95,
  "packedAtlasGroupsMaxSize": 2048,
  "packedAtlasGroupsScales": "1.0",
  "packedAtlasGroupsFormat": "webp",
  "packedAtlasGroupsExclude": ["home", "logo"]
}
```

### 4. Streaming build pipeline (`zarvan build --json`)

`zarvan build` registers `command`, `zarvan.assets.validate`, `zarvan.assets.pack`, and `zarvan.assets.remote-manifest`, and prints interactive progress in a TTY or structured JSON Lines with `--json`:

```json
{"runId":"local-1733356800","kind":"pipelineStarted","stepId":null,"timestamp":"2026-12-05T00:00:00.000Z","overallProgress":0.0}
{"runId":"local-1733356800","kind":"stepSucceeded","stepId":"validate_assets","timestamp":"2026-12-05T00:00:00.045Z","overallProgress":0.5}
{"runId":"local-1733356800","kind":"pipelineSucceeded","stepId":null,"timestamp":"2026-12-05T00:00:00.090Z","overallProgress":1.0}
```

!!! warning "Playability check is tile connectivity, not physics"
    `zarvan lint --playable` checks tile-grid reachability from a positioned entity whose name contains `"player"` or `"spawn"`. It catches sealed-off rooms or items, but cannot verify jump widths or custom movement mechanics.

## Next steps

- [CLI reference](../reference/cli.md) — complete option tables for `create`, `build`, `lint`, `pack-assets`, `build-release`, `idle`, and `studio` (including Git 3-way level merging)
- [Operations reference](../reference/operations.md) — every operation exposed 1:1 across CLI, MCP, REST, and JSON-RPC
- [`zarvan_tools`](../packages/zarvan_tools.md) and [`zarvan_core/assets.dart`](../core/assets.md) — pipeline YAML and `.zarvanasset` pack building
- [Releasing to the stores](../releasing.md) — Android keystore and iOS signing setup for `build-release`
- [Source and README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_tools) · [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_tools/CHANGELOG.md) · [All packages](../packages.md)
