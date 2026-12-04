---
title: "Recipe: add a health bar"
description: "Attach a screen-space HUD health bar or a world-space floating health bar using spawnHealthHudBar, HealthHudSystem, and HudBar in ZARVAN."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">Platformer &amp; HUD · Source-verified recipe</p>

# Recipe: add a health bar

Attach a `HudBar` to any entity with a `Health` component and let `HealthHudSystem` mirror `Health.current` and `Health.max` every tick — either pinned to the viewport HUD or floating above an enemy in world space.
</div>

## Goal & prerequisites

| Requirement | Details |
|---|---|
| **Goal** | Display a live health bar for a player (screen-space HUD) or an enemy (world-space) with automatic value sync |
| **Packages** | `zarvan_core`, `zarvan_flutter`, `zarvan_platformer` |
| **Imports** | `package:zarvan_core/zarvan_core.dart`, `package:zarvan_flutter/zarvan_flutter.dart`, `package:zarvan_platformer/zarvan_platformer.dart` |
| **Registrations** | `registerCoreComponents(world)`, `registerFlutterComponents(world)`, `registerPlatformerComponents(world)` |

!!! note
    `GameRunner` calls `registerCoreComponents` and `registerFlutterComponents` automatically, so inside a `Scene.populate` you only need to add `registerPlatformerComponents(world)`. In headless `flutter test` setups without `GameRunner`, call all three registration functions before spawning.

## Screen-space HUD bar

Call `spawnHealthHudBar` with `source` pointing at the entity that owns `Health`:

```dart
final player = spawnPlayer(world, x: 0, y: 0, input: input, maxHealth: 100);

spawnHealthHudBar(
  world,
  source: player,
  x: 20, y: 20,          // screen-space pixels (screenSpace defaults true)
  width: 200, height: 20,
  fillColorArgb: 0xFFE0304C,
  backgroundColorArgb: 0x80000000,
);
```

Syncing `value`/`maxValue` from `player`'s `Health` every tick is
handled by `HealthHudSystem` — already included if you called
`installPlatformerSystems(world, ...)`. If you're not using that helper,
add it yourself: `world.addSystem(HealthHudSystem())`.

### `spawnHealthHudBar` parameters

| Parameter | Type | Default | Meaning |
|---|---|---|---|
| `source` | `EntityId` | *(required)* | Entity whose `Health` component is mirrored via `HealthHudLink` |
| `x`, `y` | `double` | *(required)* | Top-left pixel offset when `screenSpace: true`, or world units when `false` |
| `width`, `height` | `double` | `100`, `12` | Dimensions of the rendered bar |
| `fillColorArgb` | `int` | `0xFFE0304C` | Foreground fill color (ARGB) |
| `backgroundColorArgb` | `int` | `0x80000000` | Empty track color behind the fill (ARGB) |
| `screenSpace` | `bool` | `true` | `true` pins to the viewport; `false` transforms with `Camera` |
| `zIndex` | `int` | `0` | Draw order relative to other renderables (`Sprite.zIndex`) |

## Full scene wiring context

In a game scene, wire `registerPlatformerComponents`, `spawnPlayer`, `installPlatformerSystems`, and `spawnHealthHudBar` together inside `Scene.populate`:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_platformer/zarvan_platformer.dart';

class LevelScene extends Scene {
  LevelScene(this.input);
  final InputState input;

  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {
    registerPlatformerComponents(world);

    final player = spawnPlayer(
      world,
      x: 100,
      y: 100,
      input: input,
      maxHealth: 100,
    );

    installPlatformerSystems(world, player: player);

    spawnHealthHudBar(
      world,
      source: player,
      x: 20,
      y: 20,
      width: 200,
      height: 20,
      fillColorArgb: 0xFFE0304C,
      backgroundColorArgb: 0x80000000,
    );
  }
}
```

Whenever game code calls `damageEntity(world, player, 30)` or `healEntity(world, player, 10)`, `HealthHudSystem` copies the updated `Health.current` and `Health.max` onto the `HudBar` during the next `world.step(dt)`.

## Floating over an enemy instead of pinned to the screen

Pass `screenSpace: false` so the bar renders in world coordinates and scrolls/zooms with `Camera`:

```dart
final enemyBar = spawnHealthHudBar(
  world,
  source: enemy,
  x: enemy_x, y: enemy_y - 20, // world-space units now
  width: 40, height: 6,
  screenSpace: false,
);

// screenSpace: false means Position isn't auto-followed — update it
// yourself each tick (e.g. in a small custom System) to track the enemy:
world.componentsOf<Position>().set(
  enemyBar,
  Position(world.componentsOf<Position>().get(enemy)!.x, world.componentsOf<Position>().get(enemy)!.y - 20),
);
```

To automate tracking for all world-space bars and clean up bars when enemies die, add a lightweight function system and a `DeathEvent` listener:

```dart
world.addSystemFn('follow-world-health-bars', (world, dt) {
  final links = world.componentsOf<HealthHudLink>();
  final positions = world.componentsOf<Position>();
  final bars = world.componentsOf<HudBar>();

  for (var i = 0; i < links.length; i++) {
    final barId = links.entityAt(i);
    final bar = bars.get(barId);
    if (bar == null || bar.screenSpace) continue;

    final sourcePos = positions.get(links.denseAt(i).source);
    if (sourcePos == null) continue;

    positions.set(barId, Position(sourcePos.x, sourcePos.y - 20));
  }
});

world.events.on<DeathEvent>((e) {
  final links = world.componentsOf<HealthHudLink>();
  for (var i = 0; i < links.length; i++) {
    if (links.denseAt(i).source == e.entity) {
      world.commands.destroy(links.entityAt(i));
    }
  }
});
```

See `HudBar.screenSpace`'s doc comment
([hud_bar.dart](../../packages/zarvan_flutter/lib/src/rendering/hud_bar.dart)) for the full
explanation of why world-space bars aren't auto-followed.

## Expected result & headless testing

You can verify `spawnHealthHudBar`, `HealthHudSystem`, and manual world-space tracking without opening a Flutter window:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_platformer/zarvan_platformer.dart';

void main() {
  test('HealthHudSystem keeps the bar synced with Health', () {
    final world = World(width: 800, height: 600);
    registerCoreComponents(world);
    registerFlutterComponents(world);
    registerPlatformerComponents(world);

    final player = spawnPlayer(
      world,
      x: 0,
      y: 0,
      input: InputController().state,
      maxHealth: 100,
    );
    installPlatformerSystems(world, player: player, includeAnimation: false);

    final bar = spawnHealthHudBar(
      world,
      source: player,
      x: 20,
      y: 20,
      width: 200,
      height: 20,
    );

    damageEntity(world, player, 30);
    world.step(1 / 60);

    final hudBar = world.componentsOf<HudBar>().get(bar)!;
    expect(hudBar.value, 70);
    expect(hudBar.maxValue, 100);
    expect(hudBar.fraction, closeTo(0.7, 1e-9));
  });
}
```

Run the platformer recipe suite from `packages/zarvan_platformer`:

```bash
cd packages/zarvan_platformer
flutter test test/doc_examples_recipes_test.dart
```

## Common pitfalls & variations

!!! note "World-space bars and `HealthHudSystem` lifetime"
    - Setting `screenSpace: false` only tells the renderer to use `Camera.worldToScreen`; `HealthHudSystem` intentionally never mutates `Position`.
    - When a `source` entity is destroyed or has no `Health`, `HealthHudSystem` silently skips the bar rather than throwing so a HUD bar outliving an enemy by a tick never crashes. Destroy or hide the bar in a `DeathEvent` listener or keep it around for a boss defeat animation.

!!! tip "Variations: shake-free HUD and non-health meters"
    - Set `zIndex` above `camera.shakeFreeFromZ` if you want world-space UI elements to stay unaffected by camera shake, or keep `screenSpace: true` (screen-space bars ignore `Camera` transforms completely).
    - `HudBar` is a generic filled bar primitive (`value`, `maxValue`, `fraction`) — you can spawn a `HudBar` directly without `HealthHudLink` for stamina, mana, or boss poise (`Health.stability` / `Health.effectiveMaxStability`).

## Related recipes & tutorials

- [Tutorial 1 · A tiny platformer](../tutorials/01-hello-world.md)
- [Platformer gameplay concepts](../concepts/platformer.md)
- [Spawn an enemy with patrol AI](spawn-enemy-with-patrol-ai.md)
- [Rendering concepts](../concepts/rendering.md)
