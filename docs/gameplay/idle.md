---
title: "zarvan_gameplay"
description: "Idle and incremental games in ZARVAN with JSON-driven economies, BigNumber math, offline catch-up, prestige, Flutter widgets, and wave combat."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · GENRE PACKAGE · DEPENDS ON zarvan_core, zarvan_flutter, zarvan_gameplay, `zarvan_core/schemas.dart`</p>

# Gameplay · Idle

**Runtime:** Flutter (plus `idle_logic.dart` pure-Dart re-export) · **Audience:** developers, game makers · **Depends on:** `zarvan_core`, `zarvan_physics`, `zarvan_rendering`, `zarvan_flutter`, `shared_preferences`

Idle and incremental games driven by a single JSON definition (resources, generators, upgrades, achievements, prestige layers, challenges, golden offers, offline rules, and optional auto-buyers). The Flutter-free rules live in `zarvan_core` (`package:zarvan_core/zarvan_core_idle.dart`) so the CLI balance simulator can run headlessly; `zarvan_gameplay` re-exports them and adds Flutter controllers, persistence, widgets, menu scenes, and portrait wave combat.

</div>

## What's inside

| Area | Key exports | What it does |
|---|---|---|
| Core rules (re-exported) | `loadIdleDefinition`, `validateIdleDefinition`, `IdleSystem`, `AutoBuySystem`, `BoostSystem`, `BigNumber`, `BigTreasury`, `OfflineProgress`, `simulateIdle`, `IdleAnalytics` | Economy math, modifier stack, prestige, challenges, golden offers, offline credit, and balance simulation (`idle_logic.dart`). |
| Session & controller | `IdleController`, `IdleSession`, `IdleLifecycleHost`, `IdleSfx` | `IdleController` steps the world at ~10 Hz and throttles UI notifications; `IdleSession` handles save/load, migrations, offline catch-up, autosave, export/import codes, cloud sync, and return reminders. |
| Save stores | `FileSaveStore`, `BrowserSaveStore`, `PrefsSaveStore`, `MemorySaveStore`, `CloudSaveStore`, `HttpCloudSaveStore` | Pluggable local and HTTP(S) cloud persistence across IO, web, mobile, and tests. |
| Flutter UI widgets | `ResourceHeader`, `GeneratorList`, `UpgradeList`, `PrestigePanel`, `PrestigeShop`, `ResearchPanel`, `SeasonPassPanel`, `TimeWarpPanel`, `OfflineSummaryDialog`, `AchievementList`, `ChallengePanel`, `StatsPanel`, `GoldenOffer`, `IdleSettingsPanel`, `SaveCodePanel`, `ThrottledListenableBuilder`, `showIdlePauseMenu`, `showIdleCredits` | Ready-made panels wired to `IdleController` with locale-aware number formatting (`NumberStyle`, `decimalSeparator`) and urgent rebuilds on player actions. |
| Menu scenes | `HomeScene`, `LevelSelectScene`, `GlossaryScene`, `MenuButton` | Data-driven title screen (`HomeConfig`) and zone carousel (`LevelSelectConfig`). |
| Wave combat | `WaveCombatScene`, `WaveCombatConfig`, `LevelData`, `AutoCombatSystem`, `FighterDeathSystem`, `spawnFighter`, `installCombatFx`, `StatusBadges`, `WalkPhase`, `WaveProgress` | Portrait walk-and-fight RPG layer built on `zarvan_gameplay` and `zarvan_flutter`. |

## Quick example

```dart
import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_gameplay/idle.dart';

Future<(IdleController, IdleSession)> startIdleSession() async {
  final world = World(width: 10, height: 10);
  registerCoreComponents(world);

  final json = jsonDecode(await rootBundle.loadString('assets/idle_game.json'))
      as Map<String, dynamic>;
  final game = loadIdleDefinition(world, json);

  world
    ..addSystem(IdleSystem())
    ..addSystem(AutoBuySystem())
    ..addSystem(BoostSystem());

  final controller = IdleController(world: world)..start();
  final session = IdleSession(
    controller: controller,
    store: MemorySaveStore(), // Use FileSaveStore, BrowserSaveStore, or PrefsSaveStore in production
    offline: game.offline,
    whileAway: () {
      final buyers = world.componentsOf<AutoBuyer>();
      if (buyers.length > 0) {
        runAutoBuyer(world, controller.wallet, buyers.denseAt(0));
      }
    },
  )
    ..load()
    ..startAutosave();

  return (controller, session);
}
```

## CLI balance simulation

Scaffold a project or tune pacing and prestige curves from the command line without running the Flutter app:

```bash
zarvan create bakery --template idle_game
cd bakery && flutter run

zarvan idle validate assets/idle_game.json
zarvan idle simulate assets/idle_game.json --days 2 --prestige-at 2
```

## Caveats and best practices

!!! note "Core vs Flutter split"
    All pure-Dart economy rules, `BigNumber`, and `simulateIdle` live in `zarvan_core/zarvan_core_idle.dart` (also re-exported by `idle_logic.dart`). Keep game balance tests and server logic against `zarvan_core_idle.dart` so they run under `dart test` without Flutter.

!!! warning "`IdleController` requires a `BigTreasury` in `world`"
    `IdleController.wallet` looks up the world's first `BigTreasury` dynamically on every access (so restoring a `WorldSnapshot` never leaves a stale reference). Calling `loadIdleDefinition` creates it automatically; if you build a world manually, attach a `BigTreasury` before constructing `IdleController` or calling `wallet`.

!!! tip "Use `whileAway` slices when offline auto-buyers are active"
    By default `IdleSession.load()` pays offline progress at the current income rate. If players have unlocked `AutoBuyer`, pass `whileAway` so `OfflineProgress.applyInSlices` splits the absence into `awaySlices` (default 200) and lets the auto-buyer reinvest mid-absence. Also remember `OfflineSummary? summary = session.load()` returns `null` if no save exists or nothing was earned, and wrap long UI panels with `ThrottledListenableBuilder` so 10 Hz ticks don't rebuild hundreds of rows unnecessarily.

## Install

Not on pub.dev yet (pre-1.0). Depend on it through git, the same way `zarvan create` wires generated projects:

```yaml
dependencies:
  zarvan_gameplay:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_gameplay
      ref: main
```

## Next steps

- Read [Idle games](../concepts/idle-games.md) for JSON schema, prestige layers, cloud saves, and wave combat.
- Follow [Tutorial 5: Idle game](../tutorials/05-idle-game.md) for an end-to-end walkthrough.
- See [Source and README](../../packages/zarvan_gameplay/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_gameplay)), [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_gameplay/CHANGELOG.md), and [Generated API reference](https://meetarash.ir/zarvan/api/zarvan_gameplay/).
- Browse [All packages](../packages.md).
