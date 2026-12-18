---
title: "zarvan_gameplay"
description: "Feature libraries for platformer, strategy, idle, quiz, factory puzzles, and achievement gameplay."
---

# zarvan_gameplay

`zarvan_gameplay` groups game-specific rules and feature adapters by domain. Import only the feature library used by the game. Generic collision and movement stay in [`zarvan_physics`](zarvan_physics.md); the shared renderer stays in [`zarvan_rendering`](zarvan_rendering.md).

| Feature | Public library | Guide |
|---|---|---|
| Platformer | `package:zarvan_gameplay/platformer.dart` | [Platformer](../gameplay/platformer.md) |
| Strategy | `package:zarvan_gameplay/strategy.dart` | [Strategy](../gameplay/strategy.md) |
| Idle | `package:zarvan_gameplay/idle.dart` | [Idle](../gameplay/idle.md) |
| Quiz | `package:zarvan_gameplay/quiz.dart` | [Quiz](../gameplay/quiz.md) |
| Match-3 | `package:zarvan_gameplay/match3.dart` | [Match-3 matching](../gameplay/match-3.md) |
| Factory puzzle | `package:zarvan_gameplay/factory_puzzle.dart` | [Conveyors, glitches, surges, and robot assembly](../gameplay/factory-puzzle.md) |
| Achievements | `package:zarvan_gameplay/achievements.dart` | [Achievements](../gameplay/achievements.md) |

The package currently uses Flutter for its genre-specific screens and adapters. Its component, session, and game-rule APIs remain separated into focused feature libraries.

Its Material widgets come from the standalone `material_ui` package. The package requires Flutter 3.47 or newer and Dart 3.13 or newer.
