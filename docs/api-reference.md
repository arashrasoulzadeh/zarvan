---
title: "API reference"
description: "Complete public import URIs, runtime environments, and key entrypoints for all 9 ZARVAN packages, plus HTML docs and reference tables."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">API REFERENCE · ALL 9 PACKAGES · PUBLIC ENTRYPOINTS</p>

# API reference

The authoritative reference is the **doc comments in the source** — every public class, field, and function explains *why*, not just *what*. Use this page to find the exact public `package:` import URI, runtime target, and primary entrypoints for all 9 ZARVAN packages.
</div>

## 1. All 9 packages and public import URIs

Only symbols exported from documented public libraries are public API; anything under `lib/src/` is internal implementation detail.

### Core & Data (Pure Dart)

| Package | Public import URI | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_core` | `package:zarvan_core/zarvan_core.dart` | Pure Dart (`^3.9.0`) | `World`, `GameBuilder`, `GameLoop`, `WorldQuery`, `WorldCommands`, `EventBus`, `Position`, `Velocity`, `Collider`, `TileMap`, `Level`, `WorldView`, `Behavior`, `BehaviorRegistry`, `registerCoreComponents` | [Package](packages/zarvan_core.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_core/) |
| `zarvan_core` | `package:zarvan_core/schemas.dart` | Pure Dart (`^3.9.0`) | `FieldSchema`, `FieldType`, `ComponentSchema`, `allComponentSchemas` | [Module](core/schemas.md) |
| `zarvan_core` | `package:zarvan_core/database.dart` | Pure Dart (`^3.9.0`) | `Database`, `DatabaseStorage`, `DatabaseSchema`, `DatabaseCipher` | [Module](core/database.md) |
| `zarvan_core` | `package:zarvan_core/assets.dart` | Pure Dart (`^3.9.0`) | `.zarvanasset` archives, builders, remote packs | [Module](core/assets.md) |
| `zarvan_physics` | `package:zarvan_physics/zarvan_physics.dart` | Pure Dart (`^3.9.0`) | `CollisionSystem`, `MovementSystem`, `findPath`, `raycastTileMap`, `SpatialHash`, collision event helpers, `registerPhysicsComponents`, `installPhysicsSystems`, `tileLineOfSight` | [Package](packages/zarvan_physics.md) |
| `zarvan_rendering` | `package:zarvan_rendering/zarvan_rendering.dart` | Flutter | `EngineView`, `Camera`, `Sprite`, `Light2D`, `ParticleSystem`, `registerRenderingComponents`, `installRenderingSystems` | [Package](packages/zarvan_rendering.md) |

### Shell, UI & Genres (Flutter)

| Package | Public import URI | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_flutter` | `package:zarvan_flutter/zarvan_flutter.dart` | Flutter (`^3.9.0`) | `Game`, `Scene`, `EngineView`, `Camera`, `CameraRig`, `InputController`, `AudioManager`, `SaveGame`, `SpriteAtlas`, `SpriteAtlasCatalog`, `Light2D`, `ShaderPostFx`, `registerFlutterComponents` | [Package](packages/zarvan_flutter.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_flutter/) |
| `zarvan_gameplay` | `package:zarvan_gameplay/platformer.dart` | Flutter (`^3.9.0`) | `installPlatformerSystems`, `registerPlatformerComponents`, `Gravity`, `PlatformBody`, `PlatformerController`, `Health`, `Weapon`, `TileCollisionSystem`, `PatrolBehavior`, `FollowBehavior` | [Package](packages/zarvan_gameplay.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_gameplay/) |
| `zarvan_gameplay` | `package:zarvan_gameplay/strategy.dart` | Flutter (`^3.9.0`) | `installStrategySystems`, `spawnStrategyUnit`, `TurnGame`, `MoveRangeHighlightSystem`, `FogShadeSystem` | [Package](packages/zarvan_gameplay.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_gameplay/) |
| `zarvan_gameplay` | `package:zarvan_gameplay/idle.dart` | Flutter (`^3.9.0`) | `IdleController`, `IdleSession`, idle screens/widgets, plus re-exports of `zarvan_core_idle.dart` via `idle_logic.dart` | [Package](packages/zarvan_gameplay.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_gameplay/) |
| `zarvan_gameplay` | `package:zarvan_gameplay/quiz.dart` | Flutter (`^3.9.0`) | `QuizSession`, `QuizEvent`, `QuizContentRepository`, `QuizContentDatabase`, engine-drawn quiz screens, plus `zarvan_core_quiz.dart` | [Package](packages/zarvan_gameplay.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_gameplay/) |
| `zarvan_gameplay` | `package:zarvan_gameplay/factory_puzzle.dart` | Flutter (`^3.13.0`) | Track routing, part spawning, switch controls, glitch and surge directors, robot assembly, wave scoring, typed events | [Package](packages/zarvan_gameplay.md) · [Factory puzzle guide](gameplay/factory-puzzle.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_gameplay/) |
| `zarvan_gameplay` | `package:zarvan_gameplay/achievements.dart` | Flutter (`^3.9.0`) | `Achievement`, `AchievementCatalog`, `AchievementTracker`, `AchievementUnlocked` | [Package](packages/zarvan_gameplay.md) |

### Agent Tooling, Build & CLI (Pure Dart)

| Package | Public import URI / entrypoint | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_tools` | `package:zarvan_tools/api.dart` | Pure Dart (`^3.9.0`) | MCP stdio/session server, HTTP REST & JSON-RPC server, OpenAPI generator, `buildServerParser` | [Package](packages/zarvan_tools.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_tools/) |
| `zarvan_tools` | CLI executable `zarvan` (`bin/zarvan.dart`) | Pure Dart (`^3.9.0`) | Not an imported library — provides `zarvan create`, `upgrade`, `lint`, `pack-assets`, `pack-configured-assets`, `build`, `build-release`, `idle`, `db`, `studio`, and 1:1 operation commands | [Package](packages/zarvan_tools.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_tools/) |
| `zarvan_tools` | `package:zarvan_tools/build.dart` | Pure Dart (`^3.9.0`) | `PipelineRunner`, `PipelineStepHandler`, `PipelineStepContext`, `PipelineConfig`, `PipelineCache`, `PipelineEvent` | [Package](packages/zarvan_tools.md) |

### Studio & Extensions (Flutter Desktop)

| Package | Public import URI | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_studio` | `package:zarvan_studio/zarvan_studio.dart` | Flutter desktop app (`^3.10.8`) | `ZarvanStudioApp`, `registerZarvanAdsStudio`; companion libraries: `studio_ui.dart`, `studio_extensions.dart` | [Package](packages/zarvan_studio.md) · [Desktop apps](desktop-apps.md) |

### Services (Analytics & Ads)

| Package | Public import URI | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_analytics` | `package:zarvan_analytics/zarvan_analytics.dart` | Pure Dart (`^3.9.0`) | `EyeClient`, `EyeInstallationStore`, `EyeQueueStore`, `EyeRequestException`, `GameActivity` | [Package](packages/zarvan_analytics.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_analytics/) |
| `zarvan_ads` | `package:zarvan_ads/zarvan_ads.dart` | Flutter (`^3.10.8`) | `AdService`, `AdMobAdService`, `TapsellAdService`, `FakeAdService`, `NoAdsService`, `FallbackAdService`, `InterstitialPacing` | [Package](packages/zarvan_ads.md) |

## 2. Specialized companion entrypoints

Several packages split optional, genre-specific, or platform-specific APIs into focused libraries so your main imports stay clean and web-compilable:

| Package | Companion import URI | Purpose |
|---|---|---|
| `zarvan_core` | `package:zarvan_core/zarvan_core_essentials.dart` | Compact everyday subset (`World`, `GameBuilder`, `WorldQuery`, `Level`, `Position`, `Velocity`, `Collider`, `Behavior`) |
| `zarvan_core` | `package:zarvan_core/zarvan_core_idle.dart` | Flutter-free idle/incremental simulation rules, `BigNumber`, and balance simulator |
| `zarvan_core` | `package:zarvan_core/zarvan_core_quiz.dart` | Flutter-free quiz bank, question factory, rounds, scoring, and simulation |
| `zarvan_core` | `package:zarvan_core/zarvan_core_ops.dart` | `dart:io`-backed operation registry (`buildRegistry()`), undo log, and project safety helpers |
| `zarvan_core` | `package:zarvan_core/zarvan_core_io.dart` | `dart:io` networking (`WebSocketEndpoint`, `WebSocketListener`), UDP transport, atomic saves, and file locks |
| `zarvan_core` | `package:zarvan_core/zarvan_core_web.dart` | Browser `NetEndpoint` (`BrowserWebSocketEndpoint`, `connectBrowserWebSocket`) |
| `zarvan_core` | `package:zarvan_core/zarvan_core_testing.dart` | Headless test helpers (`GameTester`, golden helpers; uses `dart:io`) |
| `zarvan_gameplay` | `package:zarvan_gameplay/idle_logic.dart` | Re-exports `package:zarvan_core/zarvan_core_idle.dart` for simulation-only consumers |
| `zarvan_studio` | `package:zarvan_studio/studio_ui.dart` | Shared Studio components, desktop app shell, and light/dark themes |
| `zarvan_studio` | `package:zarvan_studio/studio_extensions.dart` | Studio plugin, project-page, field-editor, graph-node, and preview extension contracts |

## 3. Generated API docs (HTML)

Hosted HTML API docs are rebuilt from `main` by the docs workflow. To generate HTML docs locally for any package:

```bash
cd packages/zarvan_flutter      # or any package
flutter pub get                 # or: dart pub get (for pure-Dart packages)
dart doc .                      # -> doc/api/index.html
```

## 4. Package READMEs

Use the [package overview](packages.md) to inspect dependencies and pick the right package. Studio is a desktop workspace application that includes its shared UI and extension API, integrating the project editor, Database Editor, and Asset Viewer; see [Desktop apps](desktop-apps.md) for the overview. Selected GitHub READMEs:
[zarvan_core](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_core/README.md) ·
[zarvan_flutter](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_flutter/README.md) ·
[zarvan_gameplay](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_gameplay/README.md) ·
[zarvan_tools](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_tools/README.md)

## 5. Lookup tables in this site

- [Component reference](reference/components.md) — every component's JSON shape (generated from `zarvan_core/schemas.dart`).
- [Operations reference](reference/operations.md) & [Transports](reference/transports.md) — generated schemas for CLI, MCP, REST, and JSON-RPC.
- [Events](reference/events.md) · [Cheat sheet](reference/cheatsheet.md) · [CLI](reference/cli.md) · [Glossary](reference/glossary.md)

## Stability

All packages are `0.x`: breaking changes happen. Once a package reaches `1.0`, only what its top-level library exports (`zarvan_core.dart`, …) is covered by semver; anything under `lib/src/` is internal. See the project README's "API stability" section.

## Next steps

- Check the one-way dependency graph in [Packages](packages.md).
- Build a headless simulation test in [For developers](guides/for-developers.md).
- Inspect machine-readable engine operations in [Operations reference](reference/operations.md).
