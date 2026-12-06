# zarvan_flutter

**Runtime:** Flutter · **Audience:** developers · **Depends on:** `zarvan_core`

The Flutter shell: game and scene lifecycle, input, audio, persistence, and
startup orchestration. Rendering belongs in `zarvan_rendering`; gameplay and
AI rules belong in `zarvan_core`, and reusable physics belongs in `zarvan_physics`.

## What's inside

| Area | What it gives you |
|---|---|
| `Game`, `Scene`, `runGame` | You extend `Game` and return the first `Scene`; `runGame` handles orientation, asset loading, lifecycle, scene switching and the render loop. |
| Loading pipeline | Game and scene preparation steps declare dependencies, run in parallel when possible, report weighted progress, and stop loading on failure. |
| Shared networking | `Game.network` / `Scene.network` provide a shared `package:http` client and opt-in loading tracking for requests and SDK operations. |
| `GameConfig` | Atlases, audio, startup splash hand-off and per-game settings. |
| Renderer integration | `zarvan_rendering` is composed with the shell and re-exported by the Flutter public library. |
| Input | Keyboard, pointer, mobile touch controls, joystick, haptics. |
| Camera | Follow, bounds, shake. |
| Audio | `AudioManager` and sound events. |
| Save/load | Persist and restore a `World`. |
| UI | Splash screen and the UI builder. |
| Error reporting | `ErrorReportingManager` and reporters. |
| Testing | Test-support widgets for headless scene tests. |

Call `registerFlutterComponents(world)` next to `registerCoreComponents(world)` so
the Flutter-side components serialize like everything else.

## Quick example

```dart
class MyGame extends Game {
  @override
  GameConfig get config => const GameConfig();

  @override
  Scene createInitialScene() => MyScene();
}

void main() => runGame(MyGame());
```

See [Rendering](../concepts/rendering.md), [Lighting](../concepts/lighting.md),
[Post-processing](../concepts/post-processing.md), the
[splash screen and loading](../concepts/splash-screen.md),
[shared networking](../concepts/networking.md), and [Audio](../concepts/audio.md).

## Install

Not on pub.dev yet (pre-1.0). Depend on it through git, the same way `zarvan create` wires generated projects:

```yaml
dependencies:
  zarvan_flutter:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_flutter
      ref: main
```

## Links

- [Source and README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_flutter)
- [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_flutter/CHANGELOG.md)
- [Generated API reference](https://meetarash.ir/zarvan/api/zarvan_flutter/)
- [All packages](../packages.md)

## Scene UI helpers

`zarvan_flutter` exports reusable scene helpers without imposing a widget
layout or deciding how a game draws its pages:

- `composeImageCardArtwork` fits an image into a fixed raster, clips rounded
  corners, and optionally pre-renders a blurred lower caption tint. Use
  `CardImageFit.cover` to fill the card or `contain` to preserve the full image;
  the returned `ui.Image` is owned by the caller and must be disposed.
- `ResponsiveWorldLayout` maps design-canvas rectangles to the current world
  using one scale factor. `fromTop` distributes extra height by a share, while
  `fromBottom` keeps controls attached to the viewport bottom.
- `ViewportScrollController` clamps offsets, accepts cumulative drag distance,
  and eases toward requested offsets using simulation `dt`.
- `TabTransitionController` exposes a fractional tab position and a brief blur
  value for the game to apply to its own transition.
- `IndependentImageCarousel` chooses unique values for slots; the game owns
  each slot's timer, image loading, and animation.

```dart
import 'dart:ui' as ui;

final card = await composeImageCardArtwork(
  source: sourceImage,
  size: const ui.Size(320, 220),
  style: const ImageCardArtworkStyle(
    fit: CardImageFit.cover,
    cornerRadius: 20,
    bottomOverlayFraction: .36,
    bottomBlurSigma: 10,
  ),
);
// Keep `card` alive while it is used, then call card.dispose().

final layout = ResponsiveWorldLayout(
  designSize: const ui.Size(400, 800),
  viewport: ui.Rect.fromLTWH(0, 0, world.width, world.height),
);
final panelRect = layout.fromTop(
  const ui.Rect.fromLTWH(20, 120, 360, 180),
  extraHeightShare: .4,
);

final scroll = ViewportScrollController(maxOffset: 900);
scroll.scrollTo(240, smooth: true);
scroll.update(dt); // Call from the scene update loop.
```
