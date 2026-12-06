---
title: "Tutorials"
description: "Linear, runnable ZARVAN walkthroughs across platformer, turn-based strategy, idle, quiz, multiplayer, and AI agent workflows."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">LINEAR WALKTHROUGHS · RUNNABLE OUTCOMES</p>

# Tutorials

Nine step-by-step walkthroughs — each ends with a working game, headless simulation, or verified agent workflow built only on public ZARVAN package APIs.
</div>

## Learning paths

**New to the engine?** Start with [Getting started](../getting-started.md) to install `zarvan_tools` and verify Flutter (`Dart ^3.9.0`), then pick the path that matches your game or tool. Choose Tutorial 3 if you want an AI agent, bot, or LLM to play or test your game.

| # | Genre / Focus | Tutorial | Packages used | What you build | Prerequisites | Time |
|---|---|---|---|---|---|---|
| 1 | Platformer | [A tiny platformer](01-hello-world.md) | `zarvan_core`, `zarvan_flutter`, `zarvan_gameplay` | Player, solid ground, patrol enemy, coin, health bar | [Getting started](../getting-started.md) | ~30 min |
| 2 | Turn-based strategy | [Turn-based strategy](02-turn-based-strategy.md) | `zarvan_core`, `zarvan_flutter`, `zarvan_gameplay` | 8×8 grid skirmish vs `AggressiveAI`, terrain costs, fog of war, victory events | [Getting started](../getting-started.md) | ~30 min |
| 3 | Agent-driven gameplay | [An agent-driven game](03-agent-driven-game.md) | `zarvan_core`, `zarvan_gameplay` | Pure-JSON agent that inspects `FogOfWar` / world state, submits orders, and beats the built-in AI | [Turn-based concepts](../concepts/turn-based-strategy.md), Tutorial 2 | ~20 min |
| 4 | Multiplayer | [Multiplayer](04-multiplayer.md) | `zarvan_core` | Pure-Dart authoritative host and two WebSocket clients, each on their own team | [Tutorial 2](02-turn-based-strategy.md), [Networking](../concepts/networking.md) | ~25 min |
| 5 | Idle / incremental | [An idle game](05-idle-game.md) | `zarvan_core`, `zarvan_gameplay`, `zarvan_tools` | Data-driven `assets/idle_game.json` economy, CLI validation, and balance simulation | [Getting started](../getting-started.md) | ~30 min |
| 6 | Agent & tool API | [Drive the engine from an agent](06-agent-api.md) | `zarvan_tools` | Start MCP / REST / CLI operations, author and lint a level, and undo edits cleanly | [Getting started](../getting-started.md) | ~15 min |
| 7 | Top-down action | [A top-down collection game](07-top-down-game.md) | `zarvan_core`, `zarvan_flutter` | Four-direction movement and tagged pickups without genre-package gravity | [Getting started](../getting-started.md) | ~20 min |
| 8 | Headless quiz bank | [Build and test a quiz bank](08-quiz-game.md) | `zarvan_core`, `zarvan_gameplay`, `zarvan_tools` | Deterministic question bank, round JSON, and balance simulation via CLI | [Getting started](../getting-started.md) | ~20 min |
| 9 | Flutter quiz app | [Build a Flutter quiz app](09-flutter-quiz-app.md) | `zarvan_core`, `zarvan_flutter`, `zarvan_gameplay` | Complete portrait consumer app, engine-drawn quiz screens, and persistent progress | [Tutorial 8](08-quiz-game.md) | ~30 min |

## Quick CLI scaffold

Install `zarvan_tools` once and scaffold the starter template that matches your tutorial:

```bash
dart pub global activate --source git \
  https://github.com/arashrasoulzadeh/zarvan.git \
  --git-path packages/zarvan_tools

zarvan create my_game                          # platformer (default_game)
zarvan create my_topdown --template topdown_game
zarvan create my_war --template strategy_game
zarvan create bakery --template idle_game

cd my_game
flutter run
```

!!! tip "Verify generated starters without launching Flutter"
    All four templates wire self-referencing Git dependencies (`ref: main`). Before editing `lib/main.dart`, you can check levels and economies headlessly with `zarvan lint assets/levels/main.level.json --playable` or `zarvan idle validate assets/idle_game.json`.

## Recommended progression

```mermaid
flowchart LR
    GS[Getting started] --> T1[1 · Platformer]
    GS --> T2[2 · Strategy]
    GS --> T5[5 · Idle]
    GS --> T6[6 · Agent API]
    GS --> T7[7 · Top-down]
    GS --> T8[8 · Quiz]
    T8 --> T9[9 · Quiz app]
    T2 --> T3[3 · Agent-driven]
    T2 --> T4[4 · Multiplayer]
    T1 -.-> T3
    T6 -.-> T1
    T6 -.-> T5
```

## Next steps

- [Examples](../examples/README.md) — standalone, copy-pasteable recipes for gameplay, AI, ECS extensions, and save/replay
- [ZARVAN Studio user guide](../studio/user-guide.md) — edit the same level and graph JSON visually on macOS, Windows, or Linux
- [CLI reference](../reference/cli.md) — full `zarvan` command reference (`create`, `lint`, `pack-assets`, `build`, `studio`)
- [Showcase](../showcase.md) — play live Flutter Web demos and compare engine outputs
