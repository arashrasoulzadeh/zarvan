# zarvan_flutter

The Flutter app and platform shell for ZARVAN. It owns scene and game
lifecycle, input, audio, persistence, and platform services. Rendering
components, cameras, effects, and drawing systems are implemented by
[`zarvan_rendering`](../zarvan_rendering/README.md) and re-exported here for
convenient game imports. Shared engine data lives in
[`zarvan_core`](../zarvan_core/README.md), while generic collision and
movement behavior lives in [`zarvan_physics`](../zarvan_physics/README.md).
This package contains no genre-specific gameplay rules.

## Contents

- [Install](#install)
- [Quick start: `Game` + `Scene`](#quick-start-game--scene)
- [`GameConfig`](#gameconfig)
- [Components/systems this package adds](#componentssystems-this-package-adds)
- [Sprites and atlases](#sprites-and-atlases)
- [Input](#input)
- [Parallax backgrounds](#parallax-backgrounds)
- [Particle effects](#particle-effects)
- [Draw order (z-index)](#draw-order-z-index)
- [Fitting world-space text](#fitting-world-space-text)
- [Masking/clipping (`ClipShape`)](#maskingclipping-clipshape)
- [Flat shapes (`Shape`)](#flat-shapes-shape)
- [Game-owned fragment shaders](#game-owned-fragment-shaders)
- [Capturing an image](#capturing-an-image)
- [Lighting (`Light2D`)](#lighting-light2d)
- [Audio](#audio)
- [Save/load](#saveload)
- [Camera](#camera)
- [Fixed timestep](#fixed-timestep)
- [Testing](#testing)

## Install

```yaml
dependencies:
  zarvan_flutter:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_flutter
      ref: main
```

(Normally you don't add this directly — `zarvan create` wires it up
for you. See [zarvan_tools](../zarvan_tools/README.md).)

## Quick start: `Game` + `Scene`

This is the intended way to build a game — extend `Game`, implement one
or more `Scene`s (a `Scene` is one level/room), call `runGame`. `Game`
itself only configures the app and picks the first `Scene`; each
`Scene` owns populating its own `World`, loading its own assets, and
its own starting camera:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Velocity, Text;

Future<void> main() async {
  runGame(MyGame());
}

class MyGame extends Game {
  @override
  GameConfig get config => const GameConfig(worldWidth: 800, worldHeight: 600);

  @override
  Scene createInitialScene() => MainScene();
}

class MainScene extends Scene {
  @override
  Future<void> populate(
    World world, SceneController scenes, GameState state,
  ) async {
    // GameRunner already built `world` (sized from config) and called
    // registerCoreComponents/registerFlutterComponents for you — just
    // add your own systems and spawn entities.
    world.addSystem(MovementSystem());
    world.addSystem(CollisionSystem());
    // ...
  }
}
```

`Game` has optional overrides you'll commonly want:

| Method | Default | Override for |
|---|---|---|
| `createInitialScene()` | (required) | The first `Scene` `GameRunner` loads |
| `createInitialState()` | empty `GameState` | Seeding starting values (coins collected, etc.) that survive scene switches |
| `createInputController()` | `null` (no keyboard/touch input) | Custom key bindings — also drives on-screen touch controls, see below |
| `cameraFollowEntity(world)` | `null` (static camera) | Camera-follow target (usually the player) |
| `onPause()` / `onResume()` | no-op | Save-on-pause, pausing audio, etc. |
| `onScreenButtons()` | one `"jump"` button | Which touch buttons to show and what action each sets |
| `onScreenJoystickVertical` | `false` | Set `true` if the joystick should also drive `"up"`/`"down"` (top-down games) |

`Scene` has its own overrides:

| Method | Default | Override for |
|---|---|---|
| `populate(world, scenes, state)` | (required) | Adding systems, spawning entities |
| `loadAssets()` | empty `AtlasRegistry` | Loading sprite atlases before the first frame |
| `createCamera(world)` | centered on the world | Starting camera position/zoom for this scene |
| `needsContinuousUpdates` | `true` | A static page can sleep between input and animation |

A game with rooms/doors implements one `Scene` per room and calls
`scenes.loadScene(NextRoomScene())` from inside `populate` (typically
from a collision handler) to switch — `GameRunner` always builds a
fresh `World` for the new scene, but the `GameState` your `Game`
created is passed through unchanged, so it's the one place to stash
anything that must survive the switch.

`GameRunner` (what `runGame` wraps in a `MaterialApp`/`Scaffold`) also
handles app-lifecycle pause/resume automatically (`config.pauseOnBackground`)
and applies `config.orientation` on startup.

A static scene may override `needsContinuousUpdates` to return `false` after
its transitions and motion finish. `EngineView` then stops requesting frames;
pointer input wakes it before the scene handles the tap or drag. Animated scenes
keep the default `true`, so their frame pacing is unchanged. Timer-driven work
can call `requestFrame()` to wake a sleeping scene without polling in between.

## `GameConfig`

JSON-serializable app settings, loaded from a bundled asset:

```json
{
  "title": "My Game",
  "orientation": "landscape",
  "worldWidth": 800,
  "worldHeight": 480,
  "backgroundColor": 4278190080,
  "showFpsOverlay": false,
  "pauseOnBackground": true,
  "onScreenControls": "auto",
  "maxFps": 60,
  "spriteRenderScale": 0.75,
  "autoSpriteLod": false,
  "spriteLodMaxDimensionPx": 128
}
```

`maxFps` (`null` default — uncapped, runs at whatever the platform's raw
display callback delivers) caps how often the world steps/repaints — a
ceiling on frequency, not a guaranteed rate on a device that can't reach
it. Schedules against a virtual clock advancing by a fixed `1 / maxFps`
each processed frame rather than the last raw callback's own timestamp,
so a refresh rate that isn't an exact multiple of the cap (90Hz capped
to 60fps, say) still gets a clean, consistent rate instead of
alternating gaps.

For GPU-bound scenes with large sprites, set `GameConfig.spriteRenderScale`
(or `EngineView.spriteRenderScale` for a standalone view) to a value from
greater than `0` through `1`. For example, `0.75` reduces each sprite's
rendered width and height while preserving its center, world position, and
simulation. The default `1.0` preserves existing visuals. This trades detail
for raster work and does not change collision geometry.
The separate `autoSpriteLod` option (default `false`) applies a size threshold
to world-space sprites; screen-space HUD sprites are excluded. Sprites that
cover at least 80% of the viewport in both dimensions keep their authored size,
so slightly undersized full-screen backgrounds do not collapse into small
centered images. Enable it deliberately and inspect the art in your game before
shipping.

`showFpsOverlay` shows a top-left debug panel (not just fps despite the
name): fps, tick count, live entity/sprite/particle counts, and
resident memory where available (not on web — `dart:io` has no memory
API there, so that line is simply omitted).

`orientation` is one of `"portrait"`, `"landscape"`, `"auto"` —
**note: this only has any effect on Android/iOS**; browsers ignore
`SystemChrome.setPreferredOrientations` entirely, so on web the
viewport shape is just whatever the browser window is. `"auto"` leaves
the app's native manifest/platform orientation policy untouched and does
not call `SystemChrome.setPreferredOrientations`.

`onScreenControls` is one of `"auto"` (shown on Android/iOS, hidden
elsewhere), `"on"`, `"off"` — see [Mobile touch controls](#mobile-touch-controls).

## Fitting world-space text

`WorldTextFitter` uses Flutter font metrics to shrink text to a fixed box. It
supports right-to-left labels and either single-line or wrapped text, which is
useful when prices or localized copy change at runtime:

```dart
const fitter = WorldTextFitter(
  width: 140,
  height: 28,
  fontSize: 18,
  rtl: true,
  fontFamily: 'MyGameFont',
);
final fittedFontSize = fitter.fit('A changing localized label');
```

Use `WorldTextFitter.singleLine(label)` when creating or updating a label that
must not contain line breaks. The fitter only measures text; apply its returned
font size to the game's `Text` component when the label changes, rather than
measuring it every frame.

### Startup splash hand-off

The operating system shows the native Android/iOS launch screen before
Flutter can execute Dart. ZARVAN's `SplashConfig` begins only after Flutter
draws its first frame, so startup has two stages:

```text
native launch screen → ZARVAN SplashConfig → initial scene
```

Projects generated by `zarvan create` receive a neutral native launch screen
using the platform app icon, followed by the branded ZARVAN splash. Existing
projects must update their native launch resources separately; a Dart package
cannot change them early enough during process startup.

### Branded loading artwork

`Game.splash` can use full-screen artwork and place its logo, title and loading
progress over a clear part of the image. `SplashConfig` also controls the image
fit, content alignment, progress track, bar thickness, corner radius and
percentage label. Games can also provide a version label beneath the progress
bar. When the first scene is ready, the loading screen fades smoothly into it:

```dart
@override
SplashConfig get splash => SplashConfig(
  title: 'My Game',
  backgroundImage: const AssetImage('assets/splash.jpg'),
  contentAlignment: Alignment.bottomCenter,
  accentColor: const Color(0xFFFFD12A),
  progressTrackColor: const Color(0x88333333),
  progressBarHeight: 12,
  progressBorderRadius: 8,
  showProgressPercent: true,
  versionLabel: 'Version 1.2.3',
);
```

Add the image to the app's Flutter asset manifest. With no background image,
the existing solid-color splash remains the default. Override
`Game.buildLoadingScreen` only when the default layout itself needs replacing.

## Components/systems this package adds

Registered via `registerFlutterComponents(world)` (called automatically
by `GameRunner`):

| Component | Purpose |
|---|---|
| `Sprite(atlasId, region, rotation, scaleX, scaleY)` | Which atlas region to draw at this entity's `Position` |
| `AnimationState(clip, frameIndex, elapsed, playing)` | Playback state for a looping/one-shot frame sequence |
| `InputState(pressedActions)` | Logical input actions currently pressed (`"left"`, `"jump"`, ...) |

Plus `AnimationSystem`, which advances `AnimationState` and writes the
current frame's region onto the entity's `Sprite`.

Building an `AnimationClip` from a sprite sheet's numbered frames
(`walk_0`, `walk_1`, ...)? `AnimationClip.sequence('walk', 'walk', 8)`
generates the region list for you instead of writing
`List.generate(8, (i) => 'walk_$i')` at every call site.

**Crossfading between clips**: set `AnimationState.crossfadeSeconds` (`0`
default — an instant cut) on an entity, and the next time its clip
changes, the outgoing frame fades out as a transient `AnimationTransition`
(add `AnimationTransitionSystem()` to actually count it down/remove it)
instead of popping instantly to the new one. Frozen-frame, not fully
animated — the outgoing clip doesn't keep playing during the fade, it's
just the one frame it was on, fading to transparent.

**Resizable UI panels**: `NineSliceSprite(atlasId, region, width:, height:,
insetLeft:, insetTop:, insetRight:, insetBottom:)` splits one atlas
region into a 3x3 grid — corners drawn at native size, edges stretch
along one axis, the center stretches both — so a dialog-box/panel
background can resize to any `width`/`height` without its border art
stretching into mush the way a plain scaled `Sprite` would. Always
screen-space (`Position` is viewport pixels, ignoring the camera), same
as `HudBar`.

## Sprites and atlases

`SpriteAtlasCatalog` supports version 1 single-sheet catalogs and version 2
indexed page catalogs. Version 2 maps each source image to a numbered atlas
page. `groupForAsset` selects the page for a path; load and unload that page
without decoding the rest of the folder. Pages can be bounded to 2048×2048 at
build time while retaining source resolution. `SpriteAtlas.loadFromAssets` and
`AtlasRegistry.loadFromAssets` accept an optional `targetPixelSize` to decode a
smaller texture and scale manifest regions to match. Use this when a source
image is displayed at a known maximum size to reduce texture memory.

```dart
final atlas = await SpriteAtlas.loadFromAssets(
  imageAssetPath: 'assets/characters.png',
  manifestAssetPath: 'assets/characters.json',
);
atlasRegistry.register('characters', atlas);
```

Manifest shape:

```json
{"regions": {"player_idle": {"x": 0, "y": 0, "w": 32, "h": 32}}}
```

`Sprite` components store an atlas *id* + region *name* (plain
strings), not a decoded image — so they stay JSON-serializable for
agent-authored content. `AtlasRegistry` resolves ids to the actual
loaded `SpriteAtlas` at render time.

## Input

```dart
@override
InputController createInputController() => InputController();
```

Default bindings: arrow keys → `"left"`/`"right"`/`"up"`/`"down"`,
space → `"jump"`. Pass a custom `bindings` map to `InputController` for
your own scheme. To let a system read input, attach the *same*
`InputState` instance (`controller.state`) as a component on the
player entity in `Scene.populate` (`zarvan_gameplay`'s `spawnPlayer`
does this for you — see its README).

### Mobile touch controls

Returning an `InputController` from `createInputController()` also
gets you an on-screen joystick + buttons for free — `GameRunner` shows
`OnScreenControls`, wired to the *same* controller, whenever
`config.onScreenControls` resolves to true (Android/iOS by default
under `"auto"`). No separate touch-handling code needed: the joystick
and buttons call `controller.setAction(...)`, the exact same method a
keyboard binding uses internally, so `PlatformerInputSystem` (or any
system reading `InputState`) never knows whether an action came from a
key press or a finger.

```dart
@override
List<OnScreenButtonSpec> onScreenButtons() => const [
      OnScreenButtonSpec('jump', 'JUMP'),
      OnScreenButtonSpec('attack', 'ATK'),
    ];

@override
bool get onScreenJoystickVertical => false; // true for top-down games
```

Force controls on/off regardless of platform via `GameConfig.onScreenControls`
(useful for testing touch controls in a desktop browser).

The joystick is **floating** by default (`VirtualJoystick.floating`,
default `true`): invisible until touched, then drawn wherever the
finger lands within its touch region — not fixed permanently in the
corner. This is the standard mobile-game pattern, and it's what avoids
a persistent joystick overlapping gameplay it can't get out of the way
of (e.g. a camera-followed player rendered underneath a fixed-position
joystick near a world edge — found during manual testing of this
engine's own sample game). Pass `floating: false` for the classic
always-visible joystick instead. `VirtualJoystick`/
`VirtualButton` also work standalone if `OnScreenControls`'s
joystick-bottom-left/buttons-bottom-right layout doesn't fit your game.

#### Custom/sprite buttons

`OnScreenButtonSpec('jump', 'JUMP')` (the default constructor) gives
you a plain colored circle with a label. For a button styled to match
your game's art, use `OnScreenButtonSpec.custom(...)` instead:

```dart
@override
List<OnScreenButtonSpec> onScreenButtons() => const [
      OnScreenButtonSpec.custom(
        'jump',
        atlasId: 'ui',            // an atlas registered via loadAssets()
        region: 'button_jump',    // region drawn while idle
        pressedRegion: 'button_jump_pressed', // swapped in while held
        diameter: 72,
      ),
      OnScreenButtonSpec.custom(
        'attack',
        label: 'ATK',             // no atlasId/region -> falls back to
        shape: BoxShape.rectangle, // colored shape + label instead
        borderRadius: BorderRadius.all(Radius.circular(8)),
        idleColor: Color(0xFF883322),
        pressedColor: Color(0xFFCC5533),
      ),
    ];
```

`atlasId` is resolved against the same `AtlasRegistry` returned by
`loadAssets()` — the one already backing your game's sprites. If
`atlasId`/`region` are omitted, or the id doesn't resolve (e.g. the
atlas hasn't loaded), the button falls back to the color/shape/label
rendering, so `OnScreenButtonSpec.custom` is safe to use even before
assets finish loading.

#### Feel: haptics, press animation, analog joystick

Every button scales down slightly (`AnimatedScale`, 80ms) while held,
and both buttons and the joystick play a short vibration
(`HapticFeedback.selectionClick()`, a no-op on platforms without
haptic support such as web) the moment they're pressed or a new
direction starts. Both are on by default — disable per-widget with
`hapticFeedback: false` on `OnScreenControls`/`VirtualButton`/
`VirtualJoystick`.

The joystick reports only discrete `"left"`/`"right"`/`"up"`/`"down"`
by default. Pass `analogOutput: true` (on `OnScreenControls` or
`VirtualJoystick` directly) to also get continuous displacement on
`InputState.axis('moveX')`/`axis('moveY')` (range -1..1) — useful for
variable-speed movement or analog aiming instead of fixed-speed
digital movement. Axis values reset to `0` on release. Existing
systems that only read `isPressed(...)` are unaffected either way.

```dart
final speed = baseSpeed * inputState.axis('moveX').abs().clamp(0.3, 1.0);
```

## Parallax backgrounds

```dart
final sky = world.spawn();
world.componentsOf<Position>().set(sky, Position(0, 0));
world.componentsOf<ParallaxLayer>().set(sky, ParallaxLayer('bg', 'sky', scrollFactorX: 0.2));

final mountains = world.spawn();
world.componentsOf<Position>().set(mountains, Position(0, 40));
world.componentsOf<ParallaxLayer>().set(mountains, ParallaxLayer('bg', 'mountains', scrollFactorX: 0.5));
```

`ParallaxLayer` is an atlas region (same `atlasId`/`region` idea as
`Sprite`) that scrolls at `scrollFactorX`/`scrollFactorY` — the
fraction of camera movement it tracks: `0` stays fixed to the screen,
`1` scrolls exactly like normal world content, anything in between
reads as "further away." `EngineView` draws every layer first, behind
tiles/sprites/particles. `tileX`/`tileY` (default `tileX: true`) repeat
the region across the whole viewport so one authored strip covers
arbitrarily wide scrolling — turn either off for a layer meant to
appear once (a fixed logo, say) instead of tiled.

## Particle effects

```dart
final emitter = world.spawn();
world.componentsOf<Position>().set(emitter, Position(playerX, playerY));
world.componentsOf<ParticleEmitter>().set(emitter, ParticleEmitter(
  burstCount: 20,          // one-shot -- set again for another burst
  speedMin: 60, speedMax: 160,
  lifetimeMin: 0.3, lifetimeMax: 0.6,
  colorArgb: 0xFFFFAA33,
));
```

`ParticleEmitter`/`Particle`/`ParticleSystem` live in `zarvan_rendering`
with the renderer-owned visual components and systems.
Register `ParticleSystem()` alongside `MovementSystem()` — spawned
particles get `Position`/`Velocity` from the emitter's origin and rely
on `MovementSystem` to actually move, not a separate step. Set
`emitter.rate` instead of/alongside `burstCount` for continuous
emission (a torch, a waterfall). `EngineView` draws every `Particle` on
top of sprites: a particle with its own `Sprite` component renders that
region scaled by `Particle.scale`, otherwise a plain circle in
`Particle.colorArgb` — both fade via `Particle.alpha` as the particle
ages toward its lifetime.

## Draw order (z-index)

Every renderable — `Sprite`, `ParallaxLayer`, `TileMap`, `Particle`
(`Particle.zIndex` comes from the `ParticleEmitter.zIndex` that spawned
it) — has a `zIndex` (an `int`, default `0`). `EngineView` draws lower
`zIndex` first (further back) and higher last (further forward),
regardless of which kind of renderable it is:

```dart
world.componentsOf<Sprite>().set(id, Sprite('atlas', 'idle', zIndex: 10)); // draws in front of...
world.componentsOf<ParallaxLayer>().set(bg, ParallaxLayer('atlas', 'sky', zIndex: -10)); // ...this
```

Ties (the common case: everything left at the default `0`) fall back to
the engine's original fixed order — parallax, then tiles, then sprites,
then particles, each in `ComponentStore` order — so a game that never
sets `zIndex` renders exactly as before this existed. Use it for a
foreground mask/overhang `TileMap` layer drawn above characters, a
sprite that should always render in front of/behind everything else,
or reordering parallax layers relative to gameplay content.

Sprite batching (see below) still applies *within* a `zIndex` — sprites
sharing both a `zIndex` and an atlas batch into one `Canvas.drawAtlas`
call; different `zIndex` values always mean separate draw calls, since
they can't be interleaved with other kinds' draws otherwise.

Note: this orders *draw calls*, not alpha compositing — two overlapping
opaque sprites at different `zIndex` behave as you'd expect (the higher
one fully covers the lower one where they overlap), but z-index alone
can't say "this shape cuts a hole in what's behind it" or "only show
the scene through this shape" — see `ClipShape` below for that.

## Masking/clipping (`ClipShape`)

```dart
final spotlight = world.spawn();
world.componentsOf<Position>().set(spotlight, Position(playerX, playerY));
world.componentsOf<ClipShape>().set(spotlight, ClipShape(radius: 80)); // reveal (default)

final vignette = world.spawn();
world.componentsOf<Position>().set(vignette, Position(viewportCenterX, viewportCenterY));
world.componentsOf<ClipShape>().set(
    vignette, ClipShape(radius: 400, mode: ClipShapeMode.cutout, softness: 40));
```

Circle (`isCircle: true`, the default, sized by `radius`) or rect
(`width`/`height`), centered on the entity's own `Position`.
`ClipShapeMode.reveal` (the default) shows the scene *only* where at
least one reveal shape covers it — a hard-edged spotlight/peephole, or
a growing/shrinking wipe transition; `ClipShapeMode.cutout` does the
opposite, punching a hole through the already-drawn scene wherever it
covers, showing nothing there at all — a vignette is a cutout shape
sized to the screen's edges with the visible area left uncovered in
the middle. `softness` (`0` default, hard edge) blurs the shape's
boundary, same convention as `Light2D.shadowEdgeSoftness` below. Zero
cost when no `ClipShape` of a given mode exists in the world.

## Flat shapes (`Shape`)

Circles, rounded rectangles and rings drawn from code -- no atlas needed.
Centred on the entity's `Position`.

```dart
final dot = world.spawn();
world.componentsOf<Position>().set(dot, Position(0, 0));
world.componentsOf<Shape>().set(
  dot,
  Shape(kind: ShapeKind.ring, width: 80, strokeWidth: 4,
      colorArgb: 0xFFFF8800, dashLength: 8, gapLength: 6),
);
```

`strokeWidth: 0` fills a circle or rounded rect, `> 0` outlines it; a ring is
always an outline. `dashLength`/`gapLength` dash an outline. `alpha` fades the
whole shape. `screenSpace: true` ignores the camera (like `Text.screenSpace`).
`rotation` rotates the shape around its centre, in radians.
200 shapes cost about 0.5 ms of paint per frame
(`benchmark/shape_benchmark_test.dart`).

## Game-owned fragment shaders

Games can keep their fragment shader source alongside their own assets and
have ZARVAN compile and draw it as a live scene effect. Register the shader in
the game's Flutter manifest and attach its compiled asset key to an entity:

```yaml
flutter:
  shaders:
    - shaders/quiz_world.frag
```

```dart
world.spawnWith([
  Position(world.width / 2, world.height / 2),
  ShaderEffect(
    shaderAsset: 'shaders/quiz_world.frag',
    width: world.width,
    height: world.height,
    zIndex: -100,
  ),
]);
```

The shader is rendered by the engine every frame. Its float uniforms are the
screen-space rect `(left, top, width, height)`, elapsed seconds, image count,
blur, and image aspect, followed by `rimArgb`, `armArgb`, and `coreArgb` as
RGBA floats, then four `params` values (missing values are zero). Game-owned
background shaders usually need no image samplers; effects can use
`ShaderEffect.params` for their own four controls. Shader assets are compiled
by Flutter, so the path must be listed under `flutter.shaders`. Set
`ShaderEffect.rotation` to rotate the effect around its centre, in radians.

## Instant touches (`Scene.handlePointerDown`)

`Scene.handleTap` fires when the finger lifts. For timer-driven UI (picking a
card before an enemy arrives) override `handlePointerDown`, which fires the
instant the pointer touches, with the world position. `EngineView` exposes it
as `onWorldPointerDown`.

For mouse wheel or trackpad scrolling over a scene (for example, scrollable
hubs or menus), override `Scene.handleScroll(world, scenes, worldPosition, scrollDelta)`.
`EngineView` exposes the raw signal as `onWorldScroll`.

## Capturing an image

`captureWorldToPng` renders a world once, off screen, to PNG bytes of an exact
pixel size -- no widget, nothing shown, nothing stepped.

```dart
final png = await captureWorldToPng(cardWorld, width: 1080, height: 1920,
    backgroundColor: const Color(0xFF101820));
await File(path).writeAsBytes(png);
```

The world is only read, so it is safe on a live world. In widget tests wrap the
call in `tester.runAsync`.

## Lighting (`Light2D`)

```dart
final torch = world.spawn();
world.componentsOf<Position>().set(torch, Position(torchX, torchY));
world.componentsOf<Light2D>().set(torch, Light2D(
  radius: 160,
  intensity: 0.9,
  colorArgb: 0x88FF8800,   // warm orange tint; alpha is tint strength
  castsShadows: true,       // TileMap walls actually block this light
  flickerSpeed: 3, flickerAmount: 0.15, // gentle guttering
));
```

Set `EngineView(ambientBrightness: 0.15)` (default `1.0` — no
darkening at all, zero extra cost) to darken the whole scene and let
`Light2D` entities reveal it back in a circle/cone around themselves.
Everything below is opt-in and off by default — a plain `Light2D()`
behaves exactly like the very first version of this component:

- **`castsShadows`** (`false` default): samples `shadowRayCount` (`48`
  default) rays via `raycastTileMap` — the same primitive AI line-of-
  sight uses — to build a real visibility polygon, so `TileMap` walls
  actually block light instead of it shining straight through them.
  `blockOneWayPlatforms` (`false` default) additionally makes one-way
  platforms opaque to light, matching how they *look* even though they
  don't collide from below.
- **`coneAngle`/`coneDirection`** (`null`/`0` default — full 360°
  point light): a flashlight/directional beam instead, composing for
  free with `castsShadows` since both go through the same polygon code.
- **`colorArgb`** (`0x00FFFFFF` default — transparent, no tint pass at
  all): an additive color tint layered on top of the brightness reveal,
  strongest at the center. **`overbrightIntensity`** (`0` default) is a
  separate, independent additive white glow — unlike the brightness
  reveal alone (which can only ever erase darkness back to "fully
  revealed," never past it), this genuinely stacks brighter where two
  lights overlap.
- **`flickerSpeed`/`flickerAmount`** (`0`/`0.3` default): a
  `LightFlickerSystem` (add it once per `World`) oscillates
  `intensity`/`radius` around `baseIntensity`/`baseRadius` for a
  guttering torch/failing-bulb effect.
- **`minZIndex`/`maxZIndex`** (`null` default — affects every
  `zIndex`): scopes a light to one z-band, so a ground-level torch
  doesn't dim/reveal a foreground overlay or background parallax layer
  sitting at a different `zIndex`.
- **`openAirFalloffScale`** (`1.0` default — no shrink): only with
  `castsShadows` on, a ray that travels its *entire* radius
  unobstructed (open sky above an outdoor level, say) is pulled in to
  `radius * openAirFalloffScale` instead of reaching the full radius —
  a ray that hits a real surface short of the radius is always left
  untouched, so the light still fully illuminates whatever it's
  actually next to.
- **`shadowEdgeSoftness`**/**`shadowSmoothingSeconds`**/
  **`cacheShadowGeometry`**: cosmetic/perf knobs for a shadow-casting
  light's polygon — blurred edges, smoothed per-ray distances for a
  moving light (reads as the shadow lagging into place — off by
  default for exactly that reason), and reusing last frame's raycast
  sweep for a light that hasn't moved, respectively.

`EngineView` also viewport-culls a light whose screen-space circle
never reaches the visible rect before doing any of the expensive
per-ray work.

## Audio

```dart
final audio = AudioManager();
await audio.playSound('sfx/jump.wav');
await audio.playMusic('music/theme.mp3', loop: true);
await audio.crossfadeMusic('music/cave.mp3');
await audio.playSound('sfx/confirm.wav', bus: AudioBus.ui, priority: 5);
await audio.setBusVolume(AudioBus.ui, 0.7);

// Data-driven cues from AnimationClip.frameEvents:
AnimationSfxSystem(audio, soundIds: {'swing': 'sfx/sword.wav'})
  ..attach(world);
AnimationShakeSystem(camera)..attach(world);
AnimationParticleSystem()..attach(world);
DialogueSfxSystem(audio)..attach(world); // PlaySoundEvent (dialogue + cinematic)
```

Use `audio.fadeMusicOut()` for a smooth stop. `AudioManager.playFollowingSound`
recalculates pan and distance attenuation while a source or listener moves;
ordinary one-shots can keep using `playPositionalSound`'s one-time calculation.

`AudioManager` pauses music and active effects while the app is unfocused,
then resumes them when it returns. A music request made while unfocused is
started after focus returns.

See [docs/examples/animation-events.md](../../docs/examples/animation-events.md).
For bespoke cues, subscribe to `AnimationFrameEvent` / `PlaySoundEvent`
directly.

## Save/load

```dart
await SaveGame.save(world);                    // default slot
final restored = await SaveGame.load(newWorld); // returns false if none
```

Uses `shared_preferences` (works identically on Android/iOS/web/desktop
— raw `File` I/O doesn't exist on web at all). `load` spawns fresh
entities into `newWorld` via `Level.loadInto` — call it on a freshly
constructed `World`, not one `Scene.populate` has already filled.
Multiple save slots via the `slot` parameter.

**Schema versioning**: pass `version:` (default `1`) to `save`/`load` —
bump it whenever a save-affecting shape changes (a component's fields,
which components a save cares about). A mismatched save throws
`SaveVersionException` unless you pass a `migrate` callback to `load`,
which receives the raw saved world JSON and the version it was written
at, and returns JSON patched up to the current version. A save written
before versioning existed has no envelope at all and is treated as
version `1`.

## Camera

```dart
final camera = Camera(x: 0, y: 0, zoom: 1);
camera.follow(playerX, playerY, viewportSize: size, worldWidth: w, worldHeight: h);
```

`follow` clamps so the viewport never shows past world bounds (unless
the world is smaller than the viewport, in which case it just centers).

Set `camera.shakeFreeFromZ` to a z-index and anything drawn at or above it
ignores camera shake, so a HUD placed in world units is not jolted along
with the game (`null`, the default, shakes everything).

## Fixed timestep

```dart
EngineView(world: world, atlasRegistry: registry, camera: camera,
    fixedTimestepSeconds: 1 / 60)
```

`null` (default) steps `world.step(dt)` once per rendered frame with
whatever `dt` that frame actually took — simple, but ties simulation
determinism to the display's refresh rate. Set `fixedTimestepSeconds`
to instead accumulate real elapsed time and run `world.step` in fixed-
size chunks (capped at 5 catch-up steps per rendered frame — a slow
frame drops the backlog rather than spiraling into more and more
simulation work). Rendered `Sprite`/`Particle`/`Light2D` positions are
smoothly interpolated between the last two simulated states using the
leftover fractional accumulator, so motion still reads smoothly on a
display faster than the fixed step, instead of visibly stepping.

## Testing

```bash
flutter test
flutter analyze --fatal-infos
```

Note: fully simulating platform plugins (audio, shared_preferences) in
widget tests has diminishing returns past a point — see
`test/audio_manager_test.dart`'s comment for where this project drew
that line. Real playback/orientation/lifecycle behavior should be
verified on an actual device, not assumed from passing unit tests.

## Reusable scene UI helpers

`zarvan_flutter` also exports small state and artwork helpers for custom
scene-rendered interfaces:

- `composeImageCardArtwork` fits or crops an image into a fixed raster, masks
  rounded corners, and can bake a blurred bottom caption tint once.
- `AtlasRegistry.loadImageCardArtwork` stores that prepared raster under an
  atlas id, coalesces concurrent requests, and keeps it in memory until
  `unregister` releases it.
- `ResponsiveWorldLayout` projects authored rectangles onto a changing world
  size with uniform scaling and top or bottom anchoring.
- `ViewportScrollController` owns bounded offset, drag, and time-based smooth
  scrolling state for a scene's own content.
- `TabTransitionController` supplies a fractional tab position and motion-blur
  value while the game draws its own tab art.
- `IndependentImageCarousel` assigns unique source items to independently
  rotating slots without coordinating their animation or timers.

These helpers do not impose widgets, page structure, labels, or game content.

```dart
import 'dart:ui' as ui;

final artwork = await composeImageCardArtwork(
  source: sourceImage,
  size: const ui.Size(320, 220),
  style: const ImageCardArtworkStyle(
    fit: CardImageFit.cover,
    cornerRadius: 20,
    bottomOverlayFraction: .36,
    bottomBlurSigma: 10,
  ),
);
// Dispose the returned ui.Image when the scene no longer needs it.

final scroll = ViewportScrollController(maxOffset: 900);
scroll.scrollTo(240, smooth: true);
scroll.update(dt); // Call from the scene update loop.
```
