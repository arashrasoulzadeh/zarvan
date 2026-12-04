---
title: Packages
description: All 19 ZARVAN Dart and Flutter packages on a strict one-way dependency graph.
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">MODULAR ECOSYSTEM · 19 PACKAGES · ONE-WAY DAG</p>

# Packages

ZARVAN is a set of focused Dart and Flutter packages on a **directed acyclic dependency graph**: packages depend only on upstream packages, keeping simulation pure Dart while Flutter stays at the edge.
</div>

## Explore by category

<div class="zv-filter-bar" data-zv-pkg-filter="zv-en-pkg-grid" role="tablist" aria-label="Filter packages by category">
<button type="button" class="is-active" data-cat="all">All (19)</button>
<button type="button" data-cat="core">Core &amp; Data (5)</button>
<button type="button" data-cat="shell">Shell &amp; UI (2)</button>
<button type="button" data-cat="genres">Genres (4)</button>
<button type="button" data-cat="tooling">Agent &amp; Build (3)</button>
<button type="button" data-cat="studio">Studio (3)</button>
<button type="button" data-cat="services">Services (2)</button>
</div>

<div class="zv-pkg-grid" id="zv-en-pkg-grid">
<a class="zv-pkg-card" data-cat="core" href="zarvan_core/"><div class="zv-pkg-card__top"><code>zarvan_core</code><span class="zv-rt zv-rt--dart">Pure Dart</span></div><p>ECS, physics primitives, TileMap, content DSL, WorldView/Behavior agent API, turn/idle/quiz rules &amp; operation registry.</p></a>
<a class="zv-pkg-card" data-cat="core" href="zarvan_schema/"><div class="zv-pkg-card__top"><code>zarvan_schema</code><span class="zv-rt zv-rt--dart">Pure Dart</span></div><p>Hand-written component schemas and JSON validation used by the CLI and Studio.</p></a>
<a class="zv-pkg-card" data-cat="core" href="zarvan_database/"><div class="zv-pkg-card__top"><code>zarvan_database</code><span class="zv-rt zv-rt--dart">Pure Dart</span></div><p>Portable JSON document store with indexes, transactions, migrations &amp; AES-GCM encryption (no SQLite).</p></a>
<a class="zv-pkg-card" data-cat="core" href="zarvan_assets/"><div class="zv-pkg-card__top"><code>zarvan_assets</code><span class="zv-rt zv-rt--dart">Pure Dart</span></div><p>Versioned .zarvanasset archives, scene/shared manifests, deterministic packs &amp; remote range caches.</p></a>
<a class="zv-pkg-card" data-cat="core" href="zarvan_achievements/"><div class="zv-pkg-card__top"><code>zarvan_achievements</code><span class="zv-rt zv-rt--dart">Pure Dart</span></div><p>Validated JSON achievement catalogs, progress counters, unlock events &amp; portable save state.</p></a>
<a class="zv-pkg-card" data-cat="shell" href="zarvan_flutter/"><div class="zv-pkg-card__top"><code>zarvan_flutter</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>Flutter rendering shell, grouped atlases, lighting, post-FX, camera, input, audio &amp; scene UI helpers.</p></a>
<a class="zv-pkg-card" data-cat="shell" href="zarvan_ui/"><div class="zv-pkg-card__top"><code>zarvan_ui</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>Theme-neutral desktop UI component contracts plus ZARVAN desktop widgets and light/dark themes.</p></a>
<a class="zv-pkg-card" data-cat="genres" href="zarvan_platformer/"><div class="zv-pkg-card__top"><code>zarvan_platformer</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>Gravity, jump, tile/platform collision, combat helpers, patrol/follow AI &amp; movement animation.</p></a>
<a class="zv-pkg-card" data-cat="genres" href="zarvan_strategy/"><div class="zv-pkg-card__top"><code>zarvan_strategy</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>One-call wiring for turn-based strategy and unit spawning over core rules and fog of war.</p></a>
<a class="zv-pkg-card" data-cat="genres" href="zarvan_idle/"><div class="zv-pkg-card__top"><code>zarvan_idle</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>Idle and incremental game widgets, controller, offline earnings, prestige &amp; session persistence.</p></a>
<a class="zv-pkg-card" data-cat="genres" href="zarvan_quiz/"><div class="zv-pkg-card__top"><code>zarvan_quiz</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>Quiz and fill-in-the-blank sessions, race clock, progress tracking &amp; engine-drawn scenes.</p></a>
<a class="zv-pkg-card" data-cat="tooling" href="zarvan_api/"><div class="zv-pkg-card__top"><code>zarvan_api</code><span class="zv-rt zv-rt--dart">Pure Dart</span></div><p>MCP server, HTTP REST &amp; JSON-RPC transports exposing the 115+ operation registry.</p></a>
<a class="zv-pkg-card" data-cat="tooling" href="zarvan_cli/"><div class="zv-pkg-card__top"><code>zarvan_cli</code><span class="zv-rt zv-rt--dart">Pure Dart</span></div><p>The zarvan command: create, upgrade, lint, db, pack-assets, build, and every operation 1:1.</p></a>
<a class="zv-pkg-card" data-cat="tooling" href="zarvan_build/"><div class="zv-pkg-card__top"><code>zarvan_build</code><span class="zv-rt zv-rt--dart">Pure Dart</span></div><p>Configurable build-pipeline graphs, bounded parallel execution, caching &amp; JSONL run events.</p></a>
<a class="zv-pkg-card" data-cat="studio" href="zarvan_studio/"><div class="zv-pkg-card__top"><code>zarvan_studio</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>Desktop workspace for project editing, level/graph/clip editors, Database Editor &amp; Asset Viewer.</p></a>
<a class="zv-pkg-card" data-cat="studio" href="zarvan_studio_api/"><div class="zv-pkg-card__top"><code>zarvan_studio_api</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>Public extension contract for package-owned Studio pages, schemas, graph nodes &amp; Preview setup.</p></a>
<a class="zv-pkg-card" data-cat="studio" href="zarvan_ads_studio/"><div class="zv-pkg-card__top"><code>zarvan_ads_studio</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>Package-owned Ads settings page integrated into Studio hosts for zarvan_ads projects.</p></a>
<a class="zv-pkg-card" data-cat="services" href="zarvan_eye/"><div class="zv-pkg-card__top"><code>zarvan_eye</code><span class="zv-rt zv-rt--dart">Pure Dart</span></div><p>Dart client for Eye analytics: launch sessions, installation identity, offline queues &amp; errors.</p></a>
<a class="zv-pkg-card" data-cat="services" href="zarvan_ads/"><div class="zv-pkg-card__top"><code>zarvan_ads</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>Banner, interstitial and rewarded mobile ads behind one AdService with consent and pacing.</p></a>
</div>

## Dependency graph

The diagram shows primary dependency paths, not every direct manifest edge. Check each package's `pubspec.yaml` for exact dependencies.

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

## Full reference table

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
| [`zarvan_studio`](packages/zarvan_studio.md) | Game makers | Desktop workspace for project editing, database snapshots, and `.zarvanasset` packs. | Flutter desktop app |

## Desktop apps

See [Desktop apps](desktop-apps.md) for the ZARVAN Studio workspace and its integrated project editor, Database Editor, and Asset Viewer.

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
