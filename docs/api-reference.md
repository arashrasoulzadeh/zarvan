---
title: "API reference"
description: "Complete public import URIs, runtime environments, and key entrypoints for all 19 ZARVAN packages, plus HTML docs and reference tables."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">API REFERENCE · ALL 19 PACKAGES · PUBLIC ENTRYPOINTS</p>

# API reference

The authoritative reference is the **doc comments in the source** — every public class, field, and function explains *why*, not just *what*. Use this page to find the exact public `package:` import URI, runtime target, and primary entrypoints for all 19 ZARVAN packages.
</div>

## 1. All 19 packages and public import URIs

Only symbols exported from each package's top-level `lib/<package>.dart` library (and explicitly documented companion barrels) are public API; anything under `lib/src/` is internal implementation detail.

### Core & Data (Pure Dart)

| Package | Public import URI | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_core` | `package:zarvan_core/zarvan_core.dart` | Pure Dart (`^3.9.0`) | `World`, `GameBuilder`, `GameLoop`, `WorldQuery`, `WorldCommands`, `EventBus`, `Position`, `Velocity`, `Collider`, `TileMap`, `Level`, `WorldView`, `Behavior`, `BehaviorRegistry`, `registerCoreComponents` | [Package](packages/zarvan_core.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_core/) |
| `zarvan_schema` | `package:zarvan_schema/zarvan_schema.dart` | Pure Dart (`^3.9.0`) | `FieldSchema`, `FieldType`, `ComponentSchema`, `allComponentSchemas`, `didYouMean` | [Package](packages/zarvan_schema.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_schema/) |
| `zarvan_database` | `package:zarvan_database/zarvan_database.dart` | Pure Dart (`^3.9.0`) | `Database`, `DatabaseStorage`, `DatabaseSchema`, `DatabaseCipher`, `DatabaseMigration` | [Package](packages/zarvan_database.md) |
| `zarvan_assets` | `package:zarvan_assets/zarvan_assets.dart` | Pure Dart (`^3.9.0`) | `ZarvanAssetArchive`, `ZarvanAssetArchiveFile`, `ZarvanAssetPackBuilder`, `ZarvanAssetManifest`, `RemotePackClient` | [Package](packages/zarvan_assets.md) |
| `zarvan_achievements` | `package:zarvan_achievements/zarvan_achievements.dart` | Pure Dart (`^3.9.0`) | `Achievement`, `AchievementCatalog`, `AchievementTracker`, `AchievementUnlocked` | [Package](packages/zarvan_achievements.md) |

### Shell, UI & Genres (Flutter)

| Package | Public import URI | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_flutter` | `package:zarvan_flutter/zarvan_flutter.dart` | Flutter (`^3.9.0`) | `Game`, `Scene`, `EngineView`, `Camera`, `CameraRig`, `InputController`, `AudioManager`, `SaveGame`, `SpriteAtlas`, `SpriteAtlasCatalog`, `Light2D`, `ShaderPostFx`, `registerFlutterComponents` | [Package](packages/zarvan_flutter.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_flutter/) |
| `zarvan_ui` | `package:zarvan_ui/zarvan_ui.dart` | Flutter desktop UI (`^3.9.0`) | `ZarvanUiComponents`, `ZarvanUiScope`, `ZarvanDesktopComponents`, `ZarvanDesktopApp`, `ZarvanDesktopThemeData`, `ZarvanDesktopPalette` | [Package](packages/zarvan_ui.md) |
| `zarvan_platformer` | `package:zarvan_platformer/zarvan_platformer.dart` | Flutter (`^3.9.0`) | `installPlatformerSystems`, `registerPlatformerComponents`, `Gravity`, `PlatformBody`, `PlatformerController`, `Health`, `Weapon`, `TileCollisionSystem`, `PatrolBehavior`, `FollowBehavior` | [Package](packages/zarvan_platformer.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_platformer/) |
| `zarvan_strategy` | `package:zarvan_strategy/zarvan_strategy.dart` | Flutter (`^3.9.0`) | `installStrategySystems`, `spawnStrategyUnit`, `TurnGame`, `MoveRangeHighlightSystem`, `FogShadeSystem` | [Package](packages/zarvan_strategy.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_strategy/) |
| `zarvan_idle` | `package:zarvan_idle/zarvan_idle.dart` | Flutter (`^3.9.0`) | `IdleController`, `IdleSession`, idle screens/widgets, plus re-exports of `zarvan_core_idle.dart` via `zarvan_idle_logic.dart` | [Package](packages/zarvan_idle.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_idle/) |
| `zarvan_quiz` | `package:zarvan_quiz/zarvan_quiz.dart` | Flutter (`^3.9.0`) | `QuizSession`, `QuizEvent`, `QuizContentRepository`, `QuizContentDatabase`, engine-drawn quiz screens, plus `zarvan_core_quiz.dart` | [Package](packages/zarvan_quiz.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_quiz/) |

### Agent Tooling, Build & CLI (Pure Dart)

| Package | Public import URI / entrypoint | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_api` | `package:zarvan_api/zarvan_api.dart` | Pure Dart (`^3.9.0`) | MCP stdio/session server, HTTP REST & JSON-RPC server, OpenAPI generator, `buildServerParser` | [Package](packages/zarvan_api.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_api/) |
| `zarvan_cli` | CLI executable `zarvan` (`bin/zarvan.dart`) | Pure Dart (`^3.9.0`) | Not an imported library — provides `zarvan create`, `upgrade`, `lint`, `pack-assets`, `pack-configured-assets`, `build`, `build-release`, `idle`, `db`, `studio`, and 1:1 operation commands | [Package](packages/zarvan_cli.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_cli/) |
| `zarvan_build` | `package:zarvan_build/zarvan_build.dart` | Pure Dart (`^3.9.0`) | `PipelineRunner`, `PipelineStepHandler`, `PipelineStepContext`, `PipelineConfig`, `PipelineCache`, `PipelineEvent` | [Package](packages/zarvan_build.md) |

### Studio & Extensions (Flutter Desktop)

| Package | Public import URI | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_studio` | `package:zarvan_studio/zarvan_studio.dart` | Flutter desktop app (`^3.10.8`) | `ZarvanStudioApp`, plus extension re-exports (`studio_extensions.dart`) and desktop `main.dart` | [Package](packages/zarvan_studio.md) · [Desktop apps](desktop-apps.md) |
| `zarvan_studio_api` | `package:zarvan_studio_api/zarvan_studio_api.dart` | Flutter (`^3.10.8`) | `FieldEditorContext`, `FieldEditorBuilder`, `StudioProjectPageContext`, `PreviewSetup`, Studio plugin extension contract | [Package](packages/zarvan_studio_api.md) |
| `zarvan_ads_studio` | `package:zarvan_ads_studio/zarvan_ads_studio.dart` | Flutter desktop tooling (`^3.10.8`) | `registerZarvanAdsStudio` (package-owned Ads configuration page for Studio hosts) | [Package](packages/zarvan_ads_studio.md) |

### Services (Analytics & Ads)

| Package | Public import URI | Runtime | Key public entrypoints | Docs |
|---|---|---|---|---|
| `zarvan_eye` | `package:zarvan_eye/zarvan_eye.dart` | Pure Dart (`^3.9.0`) | `EyeClient`, `EyeInstallationStore`, `EyeQueueStore`, `EyeRequestException`, `GameActivity` | [Package](packages/zarvan_eye.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_eye/) |
| `zarvan_ads` | `package:zarvan_ads/zarvan_ads.dart` | Flutter (`^3.9.0`) | `AdService`, `AdMobAdService`, `TapsellAdService`, `FakeAdService`, `NoAdsService`, `FallbackAdService`, `InterstitialPacing` | [Package](packages/zarvan_ads.md) |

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
| `zarvan_assets` | `package:zarvan_assets/zarvan_assets_runtime.dart` | Web-safe runtime asset archive, remote manifest/pack client, and worker helpers |
| `zarvan_assets` | `package:zarvan_assets/zarvan_assets_cache.dart` | Platform-selected directory pack cache (`dart:io` on native, stub on web) |
| `zarvan_idle` | `package:zarvan_idle/zarvan_idle_logic.dart` | Re-exports `package:zarvan_core/zarvan_core_idle.dart` without Flutter widgets |
| `zarvan_ui` | `package:zarvan_ui/zarvan_ui_base.dart` | Theme-neutral desktop UI contracts (`ZarvanUiComponents`, `ZarvanUiScope`) |
| `zarvan_ui` | `package:zarvan_ui/zarvan_ui_desktop.dart` | ZARVAN desktop widget implementations and light/dark themes (`ZarvanDesktopApp`) |
| `zarvan_studio` | `package:zarvan_studio/studio_extensions.dart` | Re-exports `package:zarvan_studio_api/zarvan_studio_api.dart` for Studio hosts |

## 3. Generated API docs (HTML)

Hosted HTML API docs are rebuilt from `main` by the docs workflow. To generate HTML docs locally for any package:

```bash
cd packages/zarvan_flutter      # or any package
flutter pub get                 # or: dart pub get (for pure-Dart packages)
dart doc .                      # -> doc/api/index.html
```

## 4. Package READMEs

Use the [package overview](packages.md) to inspect dependencies and pick the right package. Studio is a desktop workspace application (with an optional host extension API in `zarvan_studio_api`), integrating the project editor, Database Editor, and Asset Viewer; see [Desktop apps](desktop-apps.md) for the overview. Selected GitHub READMEs:
[zarvan_core](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_core/README.md) ·
[zarvan_flutter](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_flutter/README.md) ·
[zarvan_platformer](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_platformer/README.md) ·
[zarvan_strategy](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_strategy/README.md) ·
[zarvan_cli](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_cli/README.md)

## 5. Lookup tables in this site

- [Component reference](reference/components.md) — every component's JSON shape (generated from `zarvan_schema`).
- [Operations reference](reference/operations.md) & [Transports](reference/transports.md) — generated schemas for CLI, MCP, REST, and JSON-RPC.
- [Events](reference/events.md) · [Cheat sheet](reference/cheatsheet.md) · [CLI](reference/cli.md) · [Glossary](reference/glossary.md)

## Stability

All packages are `0.x`: breaking changes happen. Once a package reaches `1.0`, only what its top-level library exports (`zarvan_core.dart`, …) is covered by semver; anything under `lib/src/` is internal. See the project README's "API stability" section.

## Next steps

- Check the one-way dependency graph in [Packages](packages.md).
- Build a headless simulation test in [For developers](guides/for-developers.md).
- Inspect machine-readable engine operations in [Operations reference](reference/operations.md).
