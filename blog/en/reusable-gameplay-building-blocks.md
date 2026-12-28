---
title: "Reusable gameplay building blocks: Match-3 and text fitting"
description: "A look at two recent additions that let game projects reuse generic gameplay and text layout behavior without handing over their game rules."
date: "2026-12-19"
---
Game genres share useful mechanics, but they rarely share the decisions that make a particular game feel right. A match-3 game may need a board matcher; it still owns its swap rules, scoring, special pieces, and cascade timing. A world-space label may need to fit a fixed box; the game still decides what the label says and when it changes.

Recent ZARVAN updates put those reusable pieces in the engine while leaving game-specific rules in the project.

## A small, pure Match-3 matcher

`package:zarvan_gameplay/match3.dart` exports `Match3Matcher.findMatches`. Give it a flat row-major board and its width; it finds equal-value runs across rows and columns. Intersecting runs are merged into one group, so a T or L shape is represented as one connected match.

The matcher does not own or mutate the board. It does not decide whether a swap is valid, clear pieces, apply gravity, refill cells, or award points. That boundary keeps the helper useful across different rulesets and lets each game control its own turn sequence.

```dart
import 'package:zarvan_gameplay/match3.dart';

final matches = Match3Matcher.findMatches(
  board,
  width: boardWidth,
);
```

The [Match-3 guide](https://meetarash.ir/zarvan/gameplay/match-3/) documents board layout, deterministic group ordering, and validation rules.

## Fitting world-space text

ZARVAN Flutter also provides `WorldTextFitter`, which measures text with Flutter font metrics and chooses a size that fits a fixed box. It supports multi-line and right-to-left labels. A game can calculate the fitted size when its text changes, then store that result in its normal text component.

That keeps presentation mechanics reusable without moving game data or simulation into Flutter. The [Flutter package guide](https://meetarash.ir/zarvan/packages/zarvan_flutter/) has the API details.

## Where the boundary sits

These additions follow one rule: the engine should own general-purpose behavior, while projects keep the choices that define their game. A matcher can report a connected group; only the game can say what that group means. A text fitter can choose a size; only the game knows which text belongs in the scene.

This gives projects a useful starting point without requiring them to adopt a complete genre framework.

| Helper | Package | Responsibility | Intentionally left to the game |
|---|---|---|---|
| `Match3Matcher.findMatches` | `zarvan_gameplay` | Finds horizontal/vertical runs and merges intersecting T/L shapes | Swap validation, clearing, gravity, refills, scoring, combos |
| `WorldTextFitter` | `zarvan_flutter` | Measures text metrics (multi-line & RTL) to fit a fixed box | Label wording, localization, animation, update triggers |
