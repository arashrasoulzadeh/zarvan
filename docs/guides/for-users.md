---
title: "For game makers"
description: "End-to-end game-maker workflow in ZARVAN: scaffold with zarvan create, edit levels and databases in Studio, lint, pack assets, run, and build a release."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">GAME MAKERS · CLI &amp; STUDIO WORKFLOW · DATA-FIRST</p>

# For game makers

You want to build and ship a 2D game with ZARVAN using the `zarvan` CLI and **ZARVAN Studio**, without having to write much Dart. This guide walks through the full workflow from scaffolding a starter to building a store release.
</div>

## Prerequisites

| Requirement | Minimum version | Check |
|---|---|---|
| Flutter SDK (includes Dart) | Dart `^3.9.0` (`^3.10.8` to build Studio from source) | `flutter --version` |
| Git | Any recent version | `git --version` |
| `zarvan` CLI | Installed globally from `packages/zarvan_tools` | `zarvan --help` |

Install (or update) the `zarvan` CLI once:

```bash
dart pub global activate --source git \
  https://github.com/arashrasoulzadeh/zarvan.git \
  --git-path packages/zarvan_tools
```

!!! note
    If `zarvan` is not found after activation, add `~/.pub-cache/bin` (or `%LOCALAPPDATA%\Pub\Cache\bin` on Windows) to your `PATH`.

## What you can make

| Kind of game | `--template` value | Main editable content | First read |
|---|---|---|---|
| Platformer | `default_game` *(default)* | `assets/levels/main.level.json` | [Tutorial 1](../tutorials/01-hello-world.md) |
| Top-down (four-direction movement, pickups) | `topdown_game` | Level JSON + core/Flutter scenes | [Tutorial 7](../tutorials/07-top-down-game.md) |
| Turn-based strategy | `strategy_game` | `assets/levels/skirmish.level.json` | [Tutorial 2](../tutorials/02-turn-based-strategy.md) |
| Idle / incremental | `idle_game` | `assets/idle_game.json` | [Tutorial 5](../tutorials/05-idle-game.md) |
| Quiz | No dedicated starter; use `zarvan_gameplay` | JSON question collections / bank | [Tutorial 8](../tutorials/08-quiz-game.md) |

## End-to-end workflow

```mermaid
flowchart LR
    A["1. zarvan create"] --> B["2. Edit in Studio\n(Levels & Database)"]
    B --> C["3. zarvan lint &\nstudio validate"]
    C --> D["4. zarvan pack-assets"]
    D --> E["5. flutter run /\nzarvan build-release"]
```

### 1. Scaffold your project (`zarvan create`)

Create a new project in `lower_snake_case` using one of the templates:

```bash
zarvan create my_game --template default_game --org com.yourcompany
```

Expected output:

```text
Running flutter create...
Wiring up zarvan_core...
Fetching packages...

Done! Your game is ready at ./my_game

  cd my_game
  flutter run

Run `zarvan upgrade` inside the project later to pull engine updates.
```

Useful creation flags:

| Option | Default | What it sets |
|---|---|---|
| `--template` | `default_game` | `default_game`, `topdown_game`, `strategy_game`, or `idle_game` |
| `--org` | `com.example` | Reverse-domain bundle ID for Android and iOS |
| `--output-dir` | `.` | Parent folder where the project directory is created |
| `--ref` | `main` | Git branch or tag to pin engine packages to |

Full starter walkthrough: [Getting started](../getting-started.md).

### 2. Edit levels and game databases in ZARVAN Studio

Launch ZARVAN Studio from a cloned engine checkout (or your desktop build):

```bash
cd packages/zarvan_studio && flutter run -d macos
```

Inside [ZARVAN Studio](../desktop-apps.md), you have three integrated tools:

- **Project & level editor**: paint `TileMap` layers, place entities with schema-checked fields, preview sprites/parallax, edit dialogue graphs and animation clips, and play-test live. See the [Studio user guide](../studio/user-guide.md) and [Build your first level](../studio/first-level.md).
- **Database Editor**: browse collections, filter documents, edit JSON entries with backup-protected writes, and save portable `zarvan_core/database.dart` snapshots or quiz content JSON. See the [Database Editor guide](../studio/database-editor.md).
- **Asset Viewer**: open `.zarvanasset` packs to inspect archived files, atlas crop rectangles, and integrity hashes. See [Asset packs](../concepts/zarvan-assets.md).

If your game uses an encrypted local database (`zarvan_core/database.dart`), generate a project key and seed collections from the CLI before editing in Studio:

```bash
cd my_game
zarvan db keygen
zarvan db create
zarvan db insert --collection questions --args '{"document":{"_id":"space.earth","categoryId":"space","answer":"Earth"}}'
zarvan db find --collection questions --field categoryId --value space
```

`zarvan db keygen` prints:

```text
Generated a unique 256-bit database key for this game.
Stored in .env (owner-only permissions).
```

!!! warning
    Never commit `.env` or ship your local `ZARVAN_DB_KEY` in plain source code. The key in `.env` is for local CLI, MCP, and Studio workflows; a shipped game must use platform secure storage for sensitive keys.

### 3. Validate content before running (`zarvan lint` & `zarvan studio validate`)

Run `zarvan lint` on a single level JSON file to catch structural errors, render a quick structural PNG of the `TileMap`, and verify tile-connectivity reachability from the player spawn:

```bash
zarvan lint assets/levels/main.level.json --render level_preview.png --playable
```

When the level is valid and reachable, expected output looks like:

```text
/path/to/my_game/assets/levels/main.level.json: OK (14 entities)
--playable: all 13 positioned entities are reachable from spawn
/path/to/my_game/level_preview.png: rendered (40x15 tiles, 14 entity markers)
```

If something is wrong (for example, an invalid component field or a sealed-off coin), `zarvan lint` exits `1` with the exact path (such as `entities[2].components["position"] must be an object` or `--playable: ... unreachable`).

To validate **every** level in the project against the component schemas at once (and fail on warnings too in CI):

```bash
zarvan studio validate --strict
```

For idle games, validate and balance-simulate your economy JSON before launching:

```bash
zarvan idle validate assets/idle_game.json
zarvan idle simulate assets/idle_game.json --days 2 --prestige-at 2
```

### 4. Pack sprite sheets and assets (`zarvan pack-assets`)

Pack loose sprites into a single texture atlas and region manifest so the renderer draws them efficiently:

```bash
zarvan pack-assets --input art/sprites --output-image assets/packed/atlas.png --scales 1.0,0.5
```

Expected output (one line per resolution tier page):

```text
assets/packed/atlas.png: 24 images in 512x512 (manifest: assets/packed/atlas.json)
assets/packed/atlas@0.5x.png: 24 images in 256x256 (manifest: assets/packed/atlas@0.5x.json)
```

For larger multi-category projects, pack by directory into WebP sheets with a v2 catalog (`catalog.json`):

```bash
zarvan pack-assets --input assets/images \
  --group-by-directory \
  --group-depth 1 --group-id-prefix collections \
  --output-directory assets/packed/images \
  --catalog assets/packed/images/catalog.json \
  --source-prefix assets/images --output-prefix assets/packed/images \
  --format webp --scales 1.0 --max-atlas-size 2048
```

If you declare `packedAtlasGroups` and `"autoPackAssets": true` in `assets/game_config.json`, run `zarvan pack-configured-assets` before `flutter run` (or let `zarvan build-release` run it automatically).

### 5. Play-test and build a release (`flutter run` & `zarvan build-release`)

Run locally on desktop, mobile, or browser:

```bash
flutter run            # or: flutter run -d chrome
```

When you are ready to build signed store artifacts, run `zarvan build-release`:

```bash
# Dry-run first to inspect the release plan without building:
zarvan build-release --no-android --ios --team-id ABCDE12345 --dry-run

# Signed Android App Bundle (.aab):
zarvan build-release --android \
  --keystore-path release.jks \
  --keystore-password "$KS_PASS" \
  --key-alias upload \
  --key-password "$KEY_PASS"
```

!!! tip
    Pass passwords via environment variables (`"$KS_PASS"`, `"$KEY_PASS"`) rather than literals so secrets do not stay in your shell history. See [Releasing to the stores](../releasing.md) for Android `key.properties` Gradle setup and iOS `ExportOptions.plist` details.

## Tools you will use

| Tool | What for | Docs |
|---|---|---|
| `zarvan create` / `upgrade` | Scaffold a game, move its engine version forward | [CLI](../reference/cli.md) |
| `zarvan lint` | Check a level file before running the game | [CLI](../reference/cli.md#lint) |
| `zarvan pack-assets` | Pack images into one atlas or grouped catalog | [CLI](../reference/cli.md#pack-assets) |
| `zarvan build` | Execute a `zarvan.build.yaml` asset and build graph | [CLI](../reference/cli.md#build) |
| `zarvan build-release` | Signed Android AAB / iOS IPA | [Releasing to the stores](../releasing.md) |
| `zarvan studio` | Headless schema validation, TMX import/export, git level merge | [CLI](../reference/cli.md#studio) |
| ZARVAN Studio | Edit levels, databases, and `.zarvanasset` packs visually | [Studio user guide](../studio/user-guide.md) · [Build your first level](../studio/first-level.md) |

## Content is data

Levels, idle-game definitions, dialogue graphs, and localized string tables are JSON files you edit, not code you compile. See [Content as data](../concepts/content-as-data.md), [Dialogue](../concepts/dialogue.md), [Localization](../concepts/localization.md), and [Settings and accessibility](../concepts/settings.md).

## When something breaks

Check [FAQ & troubleshooting](../faq.md), then the [Glossary](../reference/glossary.md) if a word is unfamiliar. From inside your game project, inspect every content and wiring issue in one command:

```bash
zarvan project problems --json
zarvan project doctor --json
```

`zarvan project problems --json` returns a JSON envelope with `ok` and a flat `problems` list (`file`, `severity`, `message`) combining level schema validation, dialogue/behavior graphs, and idle game definitions. For a stateful MCP/HTTP session, use `project.open` as needed (see [For AI agents](for-ai-agents.md)).

## Next steps

- Follow [Getting started](../getting-started.md) or jump into [Tutorial 1](../tutorials/01-hello-world.md) for your first playable level.
- Learn the visual workflow in [Build your first level](../studio/first-level.md).
- Prepare your store submission with [Releasing to the stores](../releasing.md).
