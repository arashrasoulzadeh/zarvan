---
title: "zarvan_gameplay"
description: "Multiple-choice and fill-in-the-blank quiz games in ZARVAN with engine-drawn scenes, QuizSession, encrypted content databases, and analytics."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · GENRE PACKAGE · DEPENDS ON zarvan_core, zarvan_flutter, `zarvan_core/database.dart`, `zarvan_core/schemas.dart`</p>

# Gameplay · Quiz

**Runtime:** Flutter · **Audience:** developers, game makers · **Depends on:** `zarvan_core`, `zarvan_physics`, `zarvan_rendering`, `zarvan_flutter`

Multiple-choice and fill-in-the-blank quiz games. The Flutter-free rules (`QuizBank`, `QuestionFactory`, `QuizRound`, `QuizScoring`, `QuizRun`, `QuizProgress`, `validateBank`) live in `zarvan_core` (`package:zarvan_core/zarvan_core_quiz.dart`, re-exported here) and are also exposed as `quiz.*` operations and `zarvan quiz` commands. **Every screen is drawn by the engine** as a `Scene` using engine shapes, text, and shaders (no Flutter widgets). Nothing language-specific is hardcoded: stop words, strings, fonts, and themes are passed in by your game.

</div>

## What's inside

| Export | Kind | What it does |
|---|---|---|
| `QuizSession` | Session controller | Owns the active `QuizRound` and `QuizProgress`; drives the race clock via `tick`, saves after every answer to a `KeyValueStore`, books finished rounds (stars, coins, records), offers endless continues, and exposes a broadcast `events` stream (`RoundStarted`, `AnswerGiven`, `HintUsed`, `ContinueOffered`, `ContinueResolved`, `RoundEnded`). |
| `QuizContentRepository` | Asset loader | Loads a `QuizBank` and language-specific stop-word JSON from Flutter assets (`load`) or raw strings (`parse`) and builds a `QuestionFactory`. |
| `QuizContentDatabase` | Content DB | Reads versioned JSON or AES-GCM encrypted (`loadEncrypted`) image-quiz databases, validates category/question/parent relations, and provides fast lookups. |
| `QuizKit`, `QuizSettings`, `QuizStrings`, `QuizThemes`, `QuizAdGate` | Shared configuration | Bundles the session, `QuestionFactory`, localization strings, theme resolver, persisted settings, optional rewarded-ad gate, share hook, portraits (`QuizPortraits`), card art (`QuizCardArt`), and shader transitions. |
| `QuizScreen`, `QuizGroup` | Base `Scene` | Portrait `Scene` (`360 x 640`, `QuizScreen.worldWidth` x `QuizScreen.worldHeight`) drawing in `QuizTheme` and routing taps to `UiButton`s. |
| `QuizHomeScreen`, `QuizStagesScreen`, `QuizGameScreen`, `QuizResultScreen` | Core flow screens | Main player flow from author/chapter selection through gameplay and rewards. |
| `QuizSettingsScreen`, `QuizAboutScreen`, `QuizTutorialScreen` | Supporting screens | Settings (theme mode, sound, haptics), about/credits (`QuizAbout`), and first-run tutorial. |
| `QuizAnalyticsObserver` | Analytics bridge | Subscribes to `QuizSession.events` and emits provider-neutral `run_start`, `answer`, `hint`, `continue_offered`, `continue`, and `run_end` events. |

Modes (re-exported from `zarvan_core_quiz.dart`): `StageMode`, `EndlessMode` (offers one continue), `RaceMode` (timed), `DailyMode` (one run per date).

## Quick example

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_gameplay/quiz.dart';

Future<QuizKit> buildQuizKit({
  required KeyValueStore store,
  required QuizStrings strings,
  required QuizThemes themes,
}) async {
  final repo = await QuizContentRepository.load(
    bankAsset: 'assets/quiz_bank.json',
    stopWordsAsset: 'assets/stop_words.json',
  );
  final session = await QuizSession.open(store);
  final settings = await QuizSettings.load(store);

  return QuizKit(
    session: session,
    factory: repo.factory,
    strings: strings,
    themes: themes,
    settings: settings,
  );
}

class MyQuizGame extends Game {
  MyQuizGame(this.kit);
  final QuizKit kit;

  @override
  GameConfig get config => const GameConfig(
    title: 'Word Quiz',
    worldWidth: QuizScreen.worldWidth,
    worldHeight: QuizScreen.worldHeight,
    orientation: GameOrientation.portrait,
    onScreenControls: OnScreenControlsMode.off,
    fixedTimestepSeconds: 1 / 60,
  );

  @override
  ViewportConfig get viewportConfig => const ViewportConfig.fittingWorld(
    QuizScreen.worldWidth,
    QuizScreen.worldHeight,
  );

  @override
  Scene createInitialScene() =>
      kit.session.progress.flags['tutorialDone'] == true
          ? QuizHomeScreen(kit)
          : QuizTutorialScreen(kit);
}
```

## Caveats and best practices

!!! note "Engine-drawn scenes, not Flutter widgets"
    All `Quiz*Screen` classes extend `Scene` (not `Widget`) and target the portrait `360 x 640` world (`QuizScreen.worldWidth` x `QuizScreen.worldHeight`). Pass `ViewportConfig.fittingWorld(QuizScreen.worldWidth, QuizScreen.worldHeight)` and `OnScreenControlsMode.off` in your `Game`. Note that `QuizHomeScreen` uses `shaders/brand_logo.frag` declared in `zarvan_gameplay`'s `pubspec.yaml`.

!!! warning "Core vs Flutter split and gameplay rules"
    Pure-Dart quiz logic (`QuizBank`, `QuestionFactory`, `QuizRound`, `QuizProgress`, `validateBank`) lives in `zarvan_core_quiz.dart` so headless CI and `zarvan quiz` commands run without Flutter. In gameplay, a hint costs **20 coins** and is **never offered in `RaceMode`**, and a `DailyMode` challenge already played on `QuizKit.today` cannot be started again on that date.

!!! tip "Encrypted content databases and analytics"
    For image-based quiz packs, use `QuizContentDatabase.loadEncrypted(assetPath, key: key)` (backed by `zarvan_core/database.dart`'s `AesGcmDatabaseCipher`) so categories and questions are validated in one authenticated envelope. Attach `QuizAnalyticsObserver(session, event: ..., flush: ...).start()` once at startup to bridge `QuizSession.events` into `zarvan_analytics` or `AnalyticsManager`.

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

- Read [Quiz games](../concepts/quiz-games.md) for bank structure, scoring, and mode rules.
- Follow [Tutorial 8: Quiz game](../tutorials/08-quiz-game.md) for headless validation and [Tutorial 9: Flutter quiz app](../tutorials/09-flutter-quiz-app.md) for a complete app.
- See [Source and README](../../packages/zarvan_gameplay/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_gameplay)) and [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_gameplay/CHANGELOG.md).
- Browse [All packages](../packages.md).
