# Splash screen and loading progress

Every game starts on a splash screen: the logo, a progress bar that fills as
the first scene loads, and, at the bottom, the engine build the game was
compiled against (`ZARVAN engine · <commit>`).

## Change the artwork

Override `Game.splash` (or pass `splash:` to `WaveCombatGame`) with a
`SplashConfig`. Every field is optional; the default is the ZARVAN logo.

```dart
class MyGame extends Game {
  @override
  SplashConfig get splash => const SplashConfig(
    logo: AssetImage('assets/logo.png'),
    title: 'My Game',
    accentColor: Color(0xFFC8A66A),
    minDuration: Duration(milliseconds: 1500),
  );
}
```

| Field | Meaning |
|---|---|
| `logo` | Any `ImageProvider`. Null shows the bundled ZARVAN logo. |
| `logoSize` | Logo size in logical pixels. |
| `title` | Game name under the logo. |
| `backgroundColor` | Null uses `GameConfig.backgroundColor` behind the default dark splash colour. |
| `accentColor` | Progress bar and engine-version colour. |
| `showEngineVersion` | Hide the footer with `false`. |
| `minDuration` | Keep the splash up at least this long. First scene only. |

To replace the whole screen, override `Game.buildLoadingScreen`; it can listen
to `Game.loadingProgress` (`fraction` and `label`) for the same progress.
Failed scene loads replace the splash with `Game.buildLoadingErrorScreen`; the
default tells the player to check logs, while games can override it to show
their own recovery UI. The underlying exception is available as
`Game.loadingMonitor.error`.

## The engine commit in the footer

The footer shows `ZARVAN_COMMIT`, a compile-time define:

- `zarvan build-release` passes it for you: the commit from `pubspec.lock` for
  a git dependency, or `git describe --tags --always --dirty` of the engine
  checkout for a local `path:` dependency.
- Otherwise pass `--dart-define=ZARVAN_COMMIT=<value>` to `flutter run` or
  `zarvan build-flutter <target>`. Without it the footer reads `ZARVAN engine · dev`.

Progress is reported by `GameRunner`: preparing, world, assets (per asset when
the scene calls `reportAssetProgress(done, total)`), warming up, ready.

## Scene loading overlay

After the first scene has loaded, `GameRunner` tracks scene changes, scene
overlays, local packed-asset reads, and remote asset-pack work. If tracked work
lasts longer than 100 ms, a blurred dark overlay appears over the current game
with its active label and progress when available. Short work does not flash an
overlay. The running scene is paused and input is blocked while it is visible.

Game-owned asynchronous work outside those engine paths is opt-in. In a
`Scene`, use `withLoading('Saving', saveGame)` or call
`loadingController.begin('Uploading')` and finish the returned task when the
operation ends. That lets the engine combine concurrent work into one overlay.
The controller and overlay are managed by `GameRunner`; a game does not need
to add a widget or worker thread itself.
Custom loading screens can inspect `game.loadingController?.tasks`; scenes can
use `scene.loadingController?.tasks`. Both expose immutable snapshots of every
active operation, including its label and reported progress.
The built-in overlay lists up to three concurrent tasks with their progress and
shows a count when more are active.

Native asset archive verification and decompression run through the platform
worker in a Dart isolate. The worker boundary is platform-neutral; Web currently
uses its inline implementation. See [shared networking](networking.md) for
network requests and SDK operations that need the same loading behavior.

Games and scenes can also register preparation work with the loading pipeline.
Steps declare dependencies and relative weights; independent steps run in
parallel, while dependent steps wait for their prerequisites. Failures stop the
scene from entering by default and identify the failed step. Set a step's
`failurePolicy` to `GameLoadFailurePolicy.continuePipeline` for best-effort work
such as prefetching a likely next room; the failure is recorded on the context
and dependent steps can inspect it with `failureForStep`.
For idempotent work that may fail transiently, set `retryPolicy` to retry a
bounded number of times; steps run once unless a policy is supplied.

```dart
@override
List<GameLoadStep> loadingSteps(Scene scene) => [
  GameLoadStep(
    id: 'remote-config',
    label: 'Loading game settings',
    weight: 2,
    run: (context, progress) async {
      final config = await settings.load(client: context.network.getClient());
      context.setValue('game-config', config);
      progress.report(1);
    },
  ),
  GameLoadStep(
    id: 'player-profile',
    label: 'Loading player profile',
    dependsOn: const ['remote-config'],
    run: (context, progress) async {
      final config = context.requireValue<Map<String, dynamic>>('game-config');
      await profile.load(apiBase: config['apiBase'] as String);
      progress.report(1);
    },
  ),
  GameLoadStep(
    id: 'download-dlc',
    label: 'Loading extra content',
    dependsOn: const ['remote-config'],
    shouldRun: (context) =>
        context.requireValue<Map<String, dynamic>>('game-config')['dlcEnabled']
            as bool,
    run: (context, progress) async {
      await downloadDlc();
      progress.report(1);
    },
  ),
];
```

```dart
GameLoadStep(
  id: 'prefetch-next-room',
  label: 'Preparing next room',
  failurePolicy: GameLoadFailurePolicy.continuePipeline,
  retryPolicy: GameLoadRetryPolicy(
    maxAttempts: 3,
    delay: const Duration(milliseconds: 250),
  ),
  run: (context, progress) async {
    await downloadNextRoom();
    progress.report(1);
  },
)
```

Override `Scene.loadingSteps` for scene-specific work. Both hooks run after the
scene asset bundle is available and before `populate`; step IDs must be unique
across the two lists. `Game.maxParallelLoadingSteps` controls concurrency and
defaults to four. Use `GameLoadingContext.assetBundle`, `world`, `gameState`,
`scene`, and `network` to work with the scene being prepared. Steps can pass
temporary typed results to dependent steps with `context.setValue` and
`context.requireValue`; these values live for one scene load and are not
persisted. A step's `shouldRun` condition is checked after its dependencies;
skipped IDs are available through `context.skippedSteps`. Dependencies express
ordering, so a dependent step still runs after a skipped step unless it also
checks the relevant config. Steps using the continue policy appear in
`context.stepFailures`; dependents can check one with `failureForStep(id)`.
Tasks registered by a game run on each scene load, so memoize any one-time
initialization in the game or SDK itself. Replacing a scene signals cancellation to its pending
preparation steps; custom work can check `context.cancellation.isCancelled` or
call `throwIfCancelled()` between chunks. Network and platform APIs only stop
immediately when their own call supports cancellation.

`Game.loadingMonitor` is a `ChangeNotifier` with a `steps` map keyed by stable
step ID. Each immutable snapshot reports label, lifecycle state, progress,
dependencies, weight, attempt number, elapsed time, and error. Elapsed time
includes retry backoff. `weightedProgress` reports the pipeline's aggregate
progress and `activeStepCount` counts running/retrying steps. A custom
`buildLoadingScreen` can listen to it to show parallel work and skipped,
retried, or failed steps alongside the overall `Game.loadingProgress` bar.
The monitor's `state` is `running`, `succeeded`, `failed`, or `cancelled` for
the full scene load, including asset loading, population, and warm-up. Optional
step failures can be present even when the scene load succeeds.

## Warm-up

After the world is populated and before the first frame, the engine warms what
the world will actually use: it compiles the lighting, GPU-shadow and
normal-map shaders only if the world has lights or normal-mapped sprites, and
draws each once offscreen so the GPU pipeline is built before play. Override
`Scene.warmUp(world)` to prime your own caches or pools; it runs on the splash,
before `onEnter`.
