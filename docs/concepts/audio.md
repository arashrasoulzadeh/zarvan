# Audio

`zarvan_flutter` provides `AudioManager` for playback and `GameAudio` for
named, game-facing cues. `AudioManager` owns the platform players; games can
keep sound names and asset paths in one registry instead of scattering paths
through gameplay code.

```dart
final audio = AudioManager();
final cues = GameAudio(
  audio,
  sounds: {
    'jump': 'sfx/jump.wav',
    'confirm': 'sfx/confirm.wav',
  },
  tracks: {
    'menu': 'music/menu.mp3',
    'cave': 'music/cave.mp3',
  },
);

await cues.sfx('jump');
await cues.music('menu');
await cues.crossfadeMusic('cave');
await cues.fadeMusicOut();
```

`AudioManager` accepts an optional Flutter `AssetBundle` for audio entries
stored in ZARVAN packs. Bind the bundle supplied to a loaded scene before
preloading or playing its cues:

```dart
audio.bindAssetBundle(scene.assetBundle);
await audio.preloadSounds(const ['sfx/jump.wav']);
```

With no bundle, the manager keeps using loose Flutter assets. Packed audio
payloads are cached as bytes after the first request and played with the same
player pool as loose sounds.

## Prepare scene audio during loading

Use `GameAudio.preloadStep` from a game or scene's loading steps to warm only
the named assets that scene needs immediately. The step integrates with the
loading pipeline's dependencies and progress, and can optionally warm a small
pool of short-effect players for selected sounds on outputs that support it:

```dart
@override
List<GameLoadStep> get loadingSteps => [
  cues.preloadStep(
    id: 'scene-audio',
    label: 'Preparing scene audio',
    sounds: const ['jump', 'confirm'],
    tracks: const ['cave'],
    warmupPlayers: 2,
  ),
];
```

Keep long tracks out of the selected list unless they are needed at entry. An
output without preloading support simply skips this optional work. See the
[loading guide](splash-screen.md) for dependencies, concurrency, cancellation,
and progress reporting.

Unknown names throw an `ArgumentError` listing the registered names. Use
`GameAudio.silent` in headless runs: it validates names without producing
sound. `GameAudio` also exposes `sfxVolume` and `musicVolume` multipliers.

## Mix controls

`AudioBus` separates one-shot effects into `effects`, `ui`, and `voice` groups.
Set each mix level with `AudioManager.setBusVolume`; an individual call's
`volume` is multiplied by its bus level. `playSound` also accepts a `priority`.
At the active voice limit, a new sound replaces the lowest-priority active
sound only when its priority is higher; otherwise it is dropped.

Music plays through a persistent player. `crossfadeMusic` starts the next track
on a second player and ramps between tracks (700 ms by default).
`fadeMusicOut` fades the current track to silence (500 ms by default) before
stopping it. Pass `Duration.zero` for an immediate transition.

## App focus

`AudioManager` observes Flutter app lifecycle changes. When the app loses focus
or goes to the background, it pauses music and active one-shot sounds; on
resume, it continues them. A music request made while unfocused is deferred
until the app resumes. This policy is built into the manager, so game code
doesn't need to wire its own focus listener.

## Spatial one-shots

`playPositionalSound` calculates pan and distance attenuation once, which is
useful for an impact whose source does not move. For a moving source or
listener, use `playFollowingSound` and provide position callbacks; it updates
the pan and attenuation while the sound plays. `maxDistance` sets the range,
and the default linear falloff reaches silence at that distance.

```dart
await audio.playFollowingSound(
  'sfx/engine.wav',
  sourceAt: () => player.position,
  listenerAt: () => camera.position,
  maxDistance: 800,
);
```

See the [`zarvan_flutter` package guide](../packages/zarvan_flutter.md) and
the [API reference](https://meetarash.ir/zarvan/api/zarvan_flutter/) for the
full method signatures.
