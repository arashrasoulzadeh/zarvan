---
title: "Match-3 matching"
description: "Find and group horizontal and vertical matches on a row-major board with zarvan_gameplay."
---

# Match-3 matching

`package:zarvan_gameplay/match3.dart` provides a small, generic board matcher.
It finds equal-value runs horizontally and vertically and merges runs that
overlap at a cell. It does not own the board or define swapping, scoring,
special pieces, clearing, gravity, refill, or presentation.

```dart
import 'package:zarvan_gameplay/match3.dart';

final matches = Match3Matcher.findMatches(
  board,
  width: boardWidth,
);
```

The board is a flat list in row-major order. Index `(row, column)` as
`row * width + column`. Each returned `Set<int>` contains the indices of one
connected match group. A T or L intersection is therefore one set. Groups are
ordered by their lowest board index, which makes deterministic game logic and
tests easier to inspect.

Pass the minimum run length with `minimumRun` when a game uses a rule other
than three. The list length must be divisible by `width`; invalid dimensions
and run lengths throw `ArgumentError`.

The game remains responsible for simulating a tentative swap, accepting or
reverting it, then applying any game-specific effects. The matcher is pure and
does not mutate the input list.
