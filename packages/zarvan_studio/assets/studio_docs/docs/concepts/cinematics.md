---
title: "Cinematics and scene transitions"
description: "Script cutscenes with CinematicSystem, pan and zoom the camera with CameraPanStep/ScreenTintStep, swap scenes with SceneTransitionConfig, and play pre-rendered VideoPlayer clips."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_CORE · ZARVAN_FLUTTER · SEQUENCING · TRANSITIONS</p>

# Cinematics and scene transitions

Three tools, from smallest to largest: a **cinematic** scripts a sequence
inside a scene, a **scene transition** covers and reveals the swap between
scenes, and a **video** plays a pre-rendered clip. The core cinematic samples
are executed by `packages/zarvan_core/test/doc_examples_cinematics_test.dart`,
and the camera/tint steps by `packages/zarvan_flutter/test/cinematic_camera_steps_test.dart`.
</div>

## Cinematics: a script of steps

A `CinematicSystem` plays `CinematicStep`s one after another. It is an ordinary
`System`, so it works equally well for a dedicated cutscene `Scene` or a short
beat inside a playable level (a door opening, a boss intro).

```dart
final events = <String>[];
world.events.on<CinematicCompleteEvent>((_) => events.add('done'));

final cinematic = CinematicSystem([
  CallbackStep((w) => events.add('show line')),   // a one-off effect
  WaitStep(1.5),                                   // a beat
  TweenStep(                                       // drive any value 0 -> 1
    duration: 2,
    easing: EasingType.easeInOutQuad,
    onUpdate: (w, t) => events.add('t=${t.toStringAsFixed(1)}'),
  ),
  SetFlagStep(flag: 'intro_seen'),                 // remember it happened
]);
world.addSystem(cinematic);
```

### Built-in steps

| Step | Package | What it does | `skip(world)` behavior |
|---|---|---|---|
| `WaitStep(duration)` | `zarvan_core` | Waits `duration` seconds. | Marks elapsed time complete. |
| `CallbackStep(action)` | `zarvan_core` | Runs `action(world)` once on `start` and completes immediately. | `start` already ran if active; skipped steps never run. |
| `TweenStep(duration:, easing:, onUpdate:)` | `zarvan_core` | Eases `t` from `0.0` to `1.0` and invokes `onUpdate(world, t)` each tick. | Sets elapsed to `duration` and calls `onUpdate(world, 1.0)`. |
| `PlaySoundStep(soundId:, volume:, waitForCompletion:, duration:)` | `zarvan_core` | Emits `PlaySoundEvent(soundId, volume: volume)` on `start`. | Completes without waiting. |
| `SetFlagStep(flag:, value:)` | `zarvan_core` | Writes `state.data[flag] = value` into entity `0`'s `GameState`. | Runs `start` if needed when skipped? No-op once skipped; pair with `CallbackStep` if mandatory. |
| `MoveCameraStep(...)` / `FollowEntityStep(...)` | `zarvan_core` | Core-level entity/camera-rig position helpers. | Jumps to target coordinates / emits final follow event. |
| `CameraPanStep(camera, toX:, toY:, duration:, easing:)` | `zarvan_flutter` | Captures `camera.x`/`.y` on `start` and smoothly pans to `(toX, toY)`. | Snaps `camera.x = toX`, `camera.y = toY`. |
| `CameraZoomStep(camera, toZoom:, duration:, easing:)` | `zarvan_flutter` | Captures `camera.zoom` on `start` and animates to `toZoom`. | Sets `camera.zoom = toZoom`. |
| `CameraShakeStep(camera, magnitude:, duration:)` | `zarvan_flutter` | Calls `camera.shake(magnitude:, duration:)` and waits `duration`. | Stops holding up the sequence; shake decays naturally. |
| `CameraFollowStep(camera, target, duration:, smoothing:)` | `zarvan_flutter` | Tracks `target`'s `Position` for `duration` (`smoothing` in `0..1`). | Snaps `camera.x`/`.y` to `target`'s `Position`. |
| `ScreenTintStep(colorArgb:, fromAlpha:, toAlpha:, duration:, entity:)` | `zarvan_flutter` | Spawns (or reuses) a `ScreenTint` entity and animates its alpha. | Spawns `entity` if needed and sets alpha to `toAlpha`. |
| `PlayVideoStep(video:, skipOnTap:)` | `zarvan_flutter` | Initializes and updates a `VideoPlayer` until playback finishes. | Stops the video when `skipOnTap` is `true`. |

Extend `CinematicStep` (`start`, `update`, `skip`) to define custom steps.

### Camera-pan and flash cutscene example (`zarvan_flutter`)

Because `Camera` is a rendering object outside the ECS `World`, `CameraPanStep`
and `CameraZoomStep` capture their starting values when `start(world)` runs — so
consecutive pans chain cleanly without tracking previous endpoints.

```dart
final camera = Camera(x: 0, y: 0, zoom: 1);
final flashEntity = world.spawn();

final bossIntro = CinematicSystem([
  // Pan from current camera position to the boss throne.
  CameraPanStep(
    camera,
    toX: 480,
    toY: 220,
    duration: 1.4,
    easing: EasingType.easeInOutQuad,
  ),
  // Dramatic zoom-in + screen shake + sound cue.
  CameraZoomStep(camera, toZoom: 1.5, duration: 0.6),
  PlaySoundStep(soundId: 'sfx/boss_roar.wav', volume: 0.9),
  CameraShakeStep(camera, magnitude: 8, duration: 0.5),
  // Share one flashEntity across both ScreenTintSteps so alpha returns to 0.
  ScreenTintStep(
    colorArgb: 0xFFFFFFFF,
    fromAlpha: 0,
    toAlpha: 0.7,
    duration: 0.1,
    entity: flashEntity,
  ),
  ScreenTintStep(
    colorArgb: 0xFFFFFFFF,
    fromAlpha: 0.7,
    toAlpha: 0,
    duration: 0.35,
    entity: flashEntity,
  ),
  WaitStep(0.5),
  CameraZoomStep(camera, toZoom: 1.0, duration: 0.6),
]);

world.addSystem(bossIntro);
```

!!! warning "Camera steps vs. `Scene.cameraFollowEntity`"
    When running `CameraPanStep`, `CameraZoomStep`, or `CameraFollowStep` inside
    a `Scene`, leave `cameraFollowEntity(world)` returning `null` while the
    cinematic is playing. Otherwise `EngineView` snaps `camera.x`/`.y` back to
    the followed entity on every frame.

!!! tip "Share one `entity` for two-step flashes"
    If you chain two `ScreenTintStep`s (fade up, then fade back down) without
    passing the same `entity`, each step spawns its own `ScreenTint` entity —
    leaving the first tint stuck at `toAlpha` forever.

### Event sequencing, input gating, and skipping

- **Strict sequential execution:** `CinematicSystem.update` runs `steps[_index]`. When `update` returns `true`, it immediately increments `_index` and calls the next step's `start(world)` on the same tick.
- **Event bus timing:** `CinematicCompleteEvent` and `PlaySoundEvent` are queued on `world.events` and flushed once at the end of `world.step(dt)` (after all registered systems finish). Wire `DialogueSfxSystem(audio)..attach(world)` so `PlaySoundStep` plays through `AudioManager`.
- **Input control:** `CinematicSystem` never disables input itself. Check `cinematic.isPlaying` before reading player input, and resume control when `CinematicCompleteEvent` arrives.
- **Honest skipping:** calling `cinematic.skip(world)` calls `start` (if the current step has not started yet) and `skip` on every remaining step in order, leaving the world in each step's end state and emitting `CinematicCompleteEvent`.
- **Dynamic extension:** `cinematic.addStep(step)` appends steps while `isPlaying` is `true` (once completed, the cinematic stays finished).

## Scene transitions

See the [transitions gallery](transitions.md) for interactive live previews of
every built-in transition type.

`GameRunner` swaps scenes via `SceneController.loadSceneWithTransition(next, config)`:

```dart
const config = SceneTransitionConfig(
  type: SceneTransitionType.fade,   // fade | iris | crossfade | slideLeft/Right/Up/Down | pixelDissolve | portal | pageTurn | lanterns | ripple
  duration: 0.6,
  easing: EasingType.easeInOutQuad,
  fadeColorArgb: 0xFF000000,        // the colour a fade goes through
  inputGraceSeconds: 0.1,           // blocks stray taps right after reveal
);
sceneController.loadSceneWithTransition(NextScene(), config);
```

| Mode | Types | How it plays | Wall-clock time |
|---|---|---|---|
| **Two-phase world components** | `fade`, `iris` | Spawns `ScreenTint` or `ClipShape` to cover the outgoing scene, swaps scenes, then reveals the incoming scene. | `2 * duration` |
| **One-phase snapshot** (`usesSnapshot == true`) | `crossfade`, `slideLeft`, `slideRight`, `slideUp`, `slideDown`, `pixelDissolve`, `portal`, `pageTurn`, `lanterns`, `ripple` | Captures a snapshot of the outgoing frame, loads the new scene immediately underneath, and animates the outgoing snapshot away. | `1 * duration` |

A `null` config swaps immediately. `SceneTransitionConfig` implements
`toJson()` and `fromJson()`, so a level or scene descriptor can declare its own
transition in JSON.

## Video

`VideoPlayer` plays a pre-rendered MP4 or WebM clip listed under
`flutter: assets:` in `pubspec.yaml`:

```dart
final intro = VideoPlayer(
  assetPath: 'assets/cutscenes/intro.mp4',
  loop: false,
  volume: 0.9,
);
await intro.initialize();
intro.play();

// Or wrap it in a CinematicSystem / Scene:
final step = PlayVideoStep(video: intro, skipOnTap: true);
final scene = VideoScene(video: intro, autoPlay: true);
```

Available controls include `initialize()`, `play()`, `pause()`, `stop()`,
`seek(Duration)`, `setVolume(double)`, `setPlaybackSpeed(double)`, and `dispose()`.
Use a pre-rendered video for motion the engine cannot draw dynamically; use a
`CinematicSystem` when the sequence must react to live world state or skip
cleanly to a deterministic end state.

## Next steps

- [Transitions gallery](transitions.md)
- [Tweens and particles](effects.md)
- [Audio](audio.md)
- [`zarvan_flutter` package reference](../packages/zarvan_flutter.md)
