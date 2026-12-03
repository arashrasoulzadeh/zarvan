# Packages

ZARVAN is a set of small Dart/Flutter packages on a **directed acyclic dependency graph**: packages may depend only on upstream packages. The diagram shows primary paths, not every direct manifest edge.

```mermaid
flowchart LR
    schema[zarvan_schema] --> core[zarvan_core]
    database[zarvan_database] --> core[zarvan_core]
    core --> flutter[zarvan_flutter]
    flutter --> platformer[zarvan_platformer]
    flutter --> strategy[zarvan_strategy]
    flutter --> idle[zarvan_idle]
    core --> cli[zarvan_cli]
    build[zarvan_build]
    build --> cli
    assets[zarvan_assets]
    assets --> cli
    assets --> flutter
    ui[zarvan_ui desktop UI]
    core --> api[zarvan_api]
    flutter --> quiz[zarvan_quiz]
    ads[zarvan_ads]
    eye[zarvan_eye]
    achievements[zarvan_achievements]
    platformer --> studio[zarvan_studio]
    studioApi[zarvan_studio_api] --> studio
    studio --> adsStudio[zarvan_ads_studio]
    studioApi --> adsStudio
    ads --> adsStudio
    studio --> dbEditor[Database Editor tool]
    studio --> assetViewer[Asset Viewer tool]
    assets --> studio
    ui --> studio
```

| Package | Audience | What it gives you | Runtime |
|---|---|---|---|
| [`zarvan_core`](packages/zarvan_core.md) | Developers, agents | The engine: ECS, physics primitives, `TileMap`, content DSL, the `WorldView`/`Behavior` agent API, the turn-based rules (turn clock, orders, navigation, combat, fog of war), idle-game rules, and the operation registry. | Pure Dart, no Flutter |
| [`zarvan_database`](packages/zarvan_database.md) | Developers, game makers, agents | Portable JSON document collections, stable IDs, indexed exact-value queries, serialized transactions, schema migrations, injected storage adapters, and optional AES-GCM encryption. It does not use SQLite. | Pure Dart, no Flutter |
| [`zarvan_schema`](packages/zarvan_schema.md) | Tool builders, agents | Hand-written component schemas used by the CLI and Studio to validate content. | Pure Dart |
| [`zarvan_flutter`](packages/zarvan_flutter.md) | Developers | The Flutter shell plus reusable scene UI helpers for masked image cards, responsive world layout, smooth scrolling, tab transitions, and independent image carousels. No gameplay logic. | Flutter |
| [`zarvan_ui`](packages/zarvan_ui.md) | Desktop app developers | Theme-neutral component contracts plus ZARVAN desktop components and light/dark themes. | Flutter desktop UI |
| [`zarvan_platformer`](packages/zarvan_platformer.md) | Developers | Gravity, jump, tile/platform collision, combat, patrol/follow AI, animation. | Flutter |
| [`zarvan_strategy`](packages/zarvan_strategy.md) | Developers | One-call wiring for turn-based strategy and unit spawning. | Flutter |
| [`zarvan_idle`](packages/zarvan_idle.md) | Developers, game makers | Idle/incremental games: widgets, controller, session, saving. | Flutter |
| [`zarvan_achievements`](packages/zarvan_achievements.md) | Developers, game makers | Validated JSON achievement catalogs, progress counters, all/any goals, unlock events, live catalog updates, and stable unlocked-first progress ordering. | Pure Dart |
| [`zarvan_api`](packages/zarvan_api.md) | Agents, operators | MCP server and HTTP / JSON-RPC API over the operation registry. | Pure Dart |
| [`zarvan_eye`](packages/zarvan_eye.md) | Game makers | Dart client for Eye analytics: launch sessions, installation identity, offline queues, lifecycle/game helpers, metadata and error reporting. | Pure Dart |
| [`zarvan_quiz`](packages/zarvan_quiz.md) | Developers, game makers | Quiz / fill-in-the-blank games: session, progress, race clock and engine-drawn scenes. Rules live in `zarvan_core`. | Flutter |
| [`zarvan_ads`](packages/zarvan_ads.md) | Game makers | Banner, interstitial and rewarded ads behind one `AdService`, with consent and pacing. | Flutter |
| [`zarvan_ads_studio`](packages/zarvan_ads_studio.md) | Studio hosts | Package-owned Ads settings page for `zarvan_ads` projects. | Flutter desktop tooling |
| [`zarvan_studio_api`](packages/zarvan_studio_api.md) | Studio hosts and companion packages | Public extension contract for package-owned Studio pages, schemas, graph nodes, and Preview setup. | Flutter |
| [`zarvan_cli`](packages/zarvan_cli.md) | Game makers, agents | The `zarvan` command: `create`, `upgrade`, `lint`, and every operation as a command. | Pure Dart |
| [`zarvan_build`](packages/zarvan_build.md) | Tool builders | Configurable build-pipeline graphs, bounded parallel execution, command steps, content caching, artifact hashes, and JSONL run events. | Pure Dart |
| [`zarvan_assets`](packages/zarvan_assets.md) | Game makers, build tools | Versioned `.zarvanasset` archives, scene/shared manifests, deterministic packs, and integrity-checked remote ranges. | Pure Dart |
| [`zarvan_studio`](packages/zarvan_studio.md) | Game makers | Desktop workspace for project editing, database snapshots, and `.zarvanasset` packs. | Flutter desktop app, `desktop_multi_window`, `zarvan_ui`, `zarvan_assets`, `zarvan_studio_api`, `zarvan_ads_studio` |

## Desktop apps

See [Desktop apps](desktop-apps.md) for the ZARVAN Studio workspace and its integrated project editor, Database Editor, and Asset Viewer.

Every package has its own page: click its name in the table.

## Which one do I need?

| I am building… | Depend on |
|---|---|
| A headless simulation or test harness | `zarvan_core` |
| Game catalogs, save documents, or local structured data | `zarvan_database` |
| A platformer | `zarvan_platformer` (brings core and flutter) |
| A turn-based strategy game | `zarvan_strategy` |
| An idle game | `zarvan_idle` |
| Data-driven achievements for any game | `zarvan_achievements` |
| A quiz game | `zarvan_quiz` |
| Ads or analytics in a shipped game | `zarvan_ads`, `zarvan_eye` |
| A tool or agent that drives worlds | `zarvan_api` or the `zarvan` CLI |
| A build service or custom pipeline host | `zarvan_build` |

Not published to pub.dev yet (pre-1.0): generated projects depend on the
packages through a self-referencing git dependency. See
[Getting started](getting-started.md#why-a-git-dependency).
