---
title: "Recipe: show where a unit can move"
description: "Compute reachable grid cells with GridNavigator.reachable and paint a move-range overlay with CustomPainter, Camera, or MoveRangeHighlightSystem in ZARVAN."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">Turn-based strategy · Grid navigation &amp; HUD · Test-verified</p>

# Recipe: show where a unit can move

`GridNavigator.reachable` returns every cell a unit can reach within a budget,
mapped to the cheapest cost to get there — exactly what a blue "you can go
here" overlay needs.
</div>

## Goal & prerequisites

| Requirement | Details |
|---|---|
| **Goal** | Compute reachable grid cells for a selected unit and draw them over the board without blocking pointer taps |
| **Packages** | `zarvan_core`, `zarvan_flutter` (plus `zarvan_strategy` if using `MoveRangeHighlightSystem`) |
| **Imports** | `package:flutter/widgets.dart hide Velocity`, `package:zarvan_core/zarvan_core.dart`, `package:zarvan_flutter/zarvan_flutter.dart hide Text` |
| **Registrations** | `registerCoreComponents(world)`, `registerFlutterComponents(world)` |

## Computing reachable cells

```dart
final cells = nav.reachable(
  GridPosition(3, 3),                       // where the unit is
  2,                                        // its current action points
  blocked: (col, row) => col == 4 && row == 3,   // other units' cells
);

cells[(5, 3)];                // 2 — reached by walking around the blocker
cells.containsKey((4, 3));    // false — occupied
cells.containsKey((3, 3));    // false — the start cell is excluded
```

Terrain costs are respected (a forest cell costing 3 is unreachable on a
budget of 2), and diagonals follow the navigator's rules.

In a live match, use `occupiedBy` from `zarvan_core` so every *other* unit on the grid blocks movement automatically without excluding the moving unit itself:

```dart
final unitPos = world.componentsOf<GridPosition>().get(unit)!;
final ap = world.componentsOf<ActionPoints>().get(unit)!;
final cells = nav.reachable(
  unitPos,
  ap.current,
  blocked: occupiedBy(world.componentsOf<GridPosition>(), unit),
);
```

## Painting it

A `CustomPainter` placed above the `EngineView` and sharing its `Camera`:

```dart
class MoveRangePainter extends CustomPainter {
  MoveRangePainter(this.cells, this.camera, {this.cellSize = 48});

  final Iterable<(int, int)> cells;
  final Camera camera;
  final double cellSize;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = const Color(0x5540E0D0);
    for (final (col, row) in cells) {
      final topLeft = camera.worldToScreen(col * cellSize, row * cellSize, size);
      final bottomRight = camera.worldToScreen((col + 1) * cellSize, (row + 1) * cellSize, size);
      canvas.drawRect(Rect.fromPoints(topLeft, bottomRight), fill);
    }
  }

  @override
  bool shouldRepaint(MoveRangePainter old) => old.cells != cells || old.camera != camera;
}
```

Using it:

```dart
Stack(children: [
  EngineView(/* … */),
  IgnorePointer(
    child: CustomPaint(
      size: Size.infinite,
      painter: MoveRangePainter(cells.keys, camera),
    ),
  ),
]);
```

`IgnorePointer` keeps taps flowing through to the game. Recompute `cells`
when the selection changes or a unit moves — not every frame.

## Built-in sprite alternative: `MoveRangeHighlightSystem`

If you prefer an atlas sprite tile per reachable cell instead of a Flutter `CustomPainter`, `zarvan_strategy` includes `MoveRangeHighlightSystem`. Pass `moveHighlight` to `installStrategySystems`:

```dart
installStrategySystems(
  world,
  navigator: nav,
  cellSize: 48,
  moveHighlight: (atlasId: 'terrain', region: 'highlight'),
);
```

`MoveRangeHighlightSystem` watches the single selected unit, recomputes only when `'$unit:${pos.col},${pos.row}:${points.current}'` changes, and spawns temporary `MoveRangeMarker` sprites behind units (`zIndex: -5` by default).

## Full scene & widget wiring context

```dart
import 'package:flutter/widgets.dart' hide Velocity;
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;

Widget buildBoardWithOverlay({
  required World world,
  required AtlasRegistry atlasRegistry,
  required Camera camera,
  required GridNavigator nav,
}) {
  final selected = selectedEntities(world);
  final Iterable<(int, int)> cells;
  if (selected.length == 1) {
    final unit = selected.single;
    final pos = world.componentsOf<GridPosition>().get(unit);
    final ap = world.componentsOf<ActionPoints>().get(unit);
    cells = (pos != null && ap != null)
        ? nav
            .reachable(
              pos,
              ap.current,
              blocked: occupiedBy(world.componentsOf<GridPosition>(), unit),
            )
            .keys
        : const [];
  } else {
    cells = const [];
  }

  return Stack(
    children: [
      EngineView(
        world: world,
        atlasRegistry: atlasRegistry,
        camera: camera,
      ),
      IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: MoveRangePainter(cells, camera, cellSize: 48),
        ),
      ),
    ],
  );
}
```

## Which budget to pass

| You want to show… | Budget |
|---|---|
| Where it can go this turn | `ActionPoints.current` |
| Its full potential next turn | `ActionPoints.max` |
| Attack range | not this API — attack range is Chebyshev distance (`GridPosition.chebyshev`) |

## Expected result & headless testing

Both the Dijkstra reachability map and the `MoveRangePainter` canvas draw are verified in `packages/zarvan_strategy/test/doc_examples_test.dart`:

```dart
import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;

void main() {
  test('reachable cells respect blockers and painter draws without error', () {
    final nav = GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1);
    final cells = nav.reachable(
      GridPosition(3, 3),
      2,
      blocked: (c, r) => c == 4 && r == 3,
    );

    expect(cells.containsKey((4, 3)), isFalse);
    expect(cells[(5, 3)], 2);

    final painter = MoveRangePainter(cells.keys, Camera(x: 192, y: 192));
    final recorder = PictureRecorder();
    painter.paint(Canvas(recorder), const Size(384, 384));
    recorder.endRecording();

    expect(painter.shouldRepaint(MoveRangePainter(cells.keys, painter.camera)), isFalse);
    expect(painter.shouldRepaint(MoveRangePainter({(0, 0)}, painter.camera)), isTrue);
  });
}
```

Run the test suite:

```bash
cd packages/zarvan_strategy
flutter test test/doc_examples_test.dart
```

## Common pitfalls & variations

!!! tip "Caching `cells` and choosing `occupiedBy`"
    - `MoveRangePainter.shouldRepaint` compares `old.cells != cells` by reference. Recompute and cache `cells` only when selection, `GridPosition`, or `ActionPoints.current` changes rather than returning a fresh `Map.keys` iterable on every Flutter rebuild.
    - Note that `occupiedBy` treats *all* other units (allies and enemies) as blockers, matching `OrderSystem.withNavigator`. If your game allows walking through allies, write a custom `blocked` predicate that checks `Team.id != unitTeam`.

!!! note "Attack range vs. move range"
    `GridNavigator.reachable` uses path cost (`terrainCost`) and refuses diagonal corner-cutting around impassable walls. Attack range (`AttackProfile.range`) is measured in direct Chebyshev distance (`from.chebyshev(to) <= attackRange`), so compute attack highlights separately rather than passing `attackRange` into `reachable`.

## Related recipes & tutorials

- [Tutorial 2 · Turn-based strategy](../tutorials/02-turn-based-strategy.md)
- [Fog of war with walls](fog-of-war.md)
- [Write your own turn-based AI](custom-turn-ai.md)
- [Turn-based strategy concepts](../concepts/turn-based-strategy.md)

*Verified by `doc_examples_test.dart` ("move-range overlay").*
