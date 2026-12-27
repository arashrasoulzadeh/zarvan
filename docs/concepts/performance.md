# Performance

Measure before you optimise. The engine gives you a per-system profiler, a set of benchmarks,
and a fixed-timestep loop that keeps the simulation cost predictable.

The profiler samples are executed by
`packages/zarvan_core/test/doc_examples_performance_test.dart`.

## Find the slow system: `WorldProfiler`

```dart
world.profiler = WorldProfiler();     // off by default: a world without one pays nothing
// ... run some frames ...
print(world.profiler!.format());
```

```text
# example output - your numbers will differ
step 0.412ms  events 0.020ms  entities 1840
collision  avg 0.188ms  max 0.390ms
movement   avg 0.075ms  max 0.120ms
...
```

- `report()` lists systems slowest first, each with `lastMs`, a smoothed `averageMs` and the worst
  `maxMs` since the last `reset()`.
- `stepMs`, `eventsMs` and `entityCount` describe the latest step; `stepHistory` keeps the last
  120 step times (a ring buffer) for a graph.
- `toJson()` gives the same data for tooling and agents.
- In the [studio](../studio/user-guide.md#play-test), the preview has a **Profiler** switch that
  shows these numbers live.

The profiler measures *simulation*. Rendering cost (drawing thousands of sprites, shaders,
lighting) is separate: a world can step in 0.3 ms and still render slowly. On a device, use Flutter's
own tools (DevTools performance overlay) for that side.

## Benchmarks

`zarvan_core/benchmark/` has micro-benchmarks for the pieces that scale with entity count:

```bash
cd packages/zarvan_core
dart run benchmark/world_step_benchmark.dart
dart run benchmark/collision_system_benchmark.dart
dart run benchmark/entity_churn_benchmark.dart
dart run benchmark/particle_system_benchmark.dart
dart run benchmark/world_view_benchmark.dart
```

Each prints a time per run for several entity counts (for example `WorldStep(movement only,
n=1000)`), so you can see whether a change is linear or worse. Numbers depend on the machine; compare
before and after on the *same* one, and run twice. The CLAUDE.md rule for this repo is to re-run the
relevant benchmark for any change to a hot path.

Benchmark classes report per run of `run()`, not per batch: the harness's `exercise()` calls `run()` ten
times, so every benchmark here overrides `exercise()` to call it once. Do not compare numbers taken before
that fix. `collision_system_benchmark.dart` sizes the world to its entity count (a fixed-width world made
large counts pile into one row and look quadratic), so read its growth as the system's real scaling.
`zarvan_flutter/benchmark/sprite_benchmark_test.dart` covers the sprite draw path
(`flutter test benchmark --reporter expanded`).

## Rendering cost and battery

- **Cap the frame rate** a game does not need. `GameConfig.maxFps` (also `"maxFps"` in `game_config.json`)
  throttles the ticker; a quiz or turn-based strategy game looks the same at 30 fps and does about half the
  work. New strategy projects from `zarvan create` start at 30.
- **A paused `EngineView` costs nothing.** `paused: true` mutes its ticker, so the app is not woken per
  frame while a menu or dialog covers the game.
- **Off-screen things are not drawn.** Sprites, shapes and particle dots wholly outside the view (plus
  `EngineView.cullBufferPx`, 96 by default, so a sprite is never popped at the edge) are skipped. The check is
  `spriteOnScreen` and is conservative: it uses the sprite's bounding circle, so it never hides a visible one.
- **Reduce sprite coverage when raster-bound.** `GameConfig.spriteRenderScale` (or `EngineView.spriteRenderScale`)
  scales sprite width and height without moving it or changing simulation/collision geometry. At `0.75`, each
  sprite covers about 56% of its former pixel area; at `0.5`, about 25%. Check visual quality and raster timing
  on target devices before choosing a value.
  A single five-second profile run on the SM S731B with 20,000 Bunnymark sprites measured raster median/P95
  of `10.123/13.556 ms` at `1.0` and `3.446/11.143 ms` at `0.75`; this is an experiment, not the official
  cross-engine result, and needs repeat runs to quantify device and thermal variation. See the
  [paired experiment data](../data/sprite-lod-android-sm-s731b-2026-12-19.json).
  For automatic size-based reduction, opt in with `GameConfig.autoSpriteLod: true`; its default is `false`, and
  `GameConfig.spriteLodMaxDimensionPx` sets the longest projected world-sprite side before reduction begins.
  A Bunnymark device run with auto LOD forced to a 32 px threshold measured `8.196/12.154 ms` raster median/P95
  at 20,000 sprites, versus `10.123/13.556 ms` in the same-harness 1.0 control. The default 128 px threshold
  leaves Bunnymark's 37 px-high sprites unchanged; 32 px was used to exercise the feature. Both are single runs.
- **Shaders compile before the first frame.** `EngineWarmup` primes lighting, GPU-shadow, normal-map and the
  shader effects a world uses (`effect:<kind>`), so the first use does not hitch. The loading screen
  also loads the post-processing shader when `Game.postFx` is already on; if you switch it on later, call
  `ShaderPostProcessed.warmUp()` first.
- **Rank shaders before tuning them.** `dart run tool/shader_cost.dart` (in `packages/zarvan_flutter`) lists
  every fragment shader by the transcendental calls and texture reads a pixel pays, weighted by loops. It is a
  static estimate (a GPU cannot be timed from Dart), so use it to pick what to profile on a device, and
  profile there before changing how a shader looks.
- **A `maxFps` cap really sleeps.** When the cap leaves room between frames (30 fps on a 60 or 120 Hz
  display), `EngineView` stops its ticker until the next frame is due instead of waking at the display rate
  to skip frames. A cap close to the display rate (60 on 60 Hz) keeps the vsync ticker, since sleeping would
  save nothing.
- **Trace a slow start.** With `logFrameTimings` on, one `[zarvan:startup]` line lists each phase of the first
  load (`init`, `font`, `populate`, `assets`, `warm-up`, `scene-ready`, `splash-held`, `first-frame`) as
  `label=total(+own)ms`.
- **Measure frames on a device** with `GameConfig.logFrameTimings` (a game can wire it to a
  `--dart-define`), which logs `FrameTimingMonitor` percentiles every 3 s, including `fps=`, the frames actually rendered per second. A
  game capped at 30 that reports 120 is still waking the display every frame.

## Idle activity diagnostics

Set `FrameStats.collectActivityDiagnostics = true` on the stats object passed
to `EngineView.frameStats` to count engine ticker callbacks, processed ticks,
scheduled sleeps, timer wakeups and explicit wakes. `toJson()` includes the
counters while enabled. Call `resetActivity()` between measurement windows.
These counts cover engine scheduling and cannot measure OS wakeups or battery
energy. Use a device power profiler for those measurements.

For physics allocation investigations, run the opt-in VM service profiler
from `packages/zarvan_physics` with
`dart --enable-vm-service=0 benchmark/zone_allocation_profile.dart`.
It reports JIT allocation classes, resident memory and observed GC events.
Service reads can contribute to the counts. Profile release AOT separately.

## Keep the step cost predictable

- **Fixed timestep.** Set `GameConfig.fixedTimestepSeconds` (for example `1 / 60`, or `1 / 20` for
  strategy games). The simulation then always advances by the same `dt`, so results are identical across devices -
  which replays and multiplayer need - and one slow frame cannot produce one huge step.
- **Iterate by entity id** in systems that must be deterministic; a component store's dense order
  depends on add/remove history (see the real-time strategy guide's determinism section).
- **Cap what grows**: particle `rate × lifetime`, projectiles, and anything spawned per frame all
  count as entities and show up in `entityCount`.
- **Avoid per-step allocation** in systems you write (build lists once, reuse them); `Archetype`
  gives dense iteration over entities that share a component set when a hot loop needs it.
- **Cache `ComponentStore` handles outside hot loops.** `world.componentsOf<T>()` performs a single
  `Map<Type>` lookup once, whereas calling `world.getComponent<T>(id)` inside a per-entity loop
  repeats that lookup on every entity.
- **Built-in ECS fast paths.** `ComponentStore` backs its sparse and dense-to-entity indices with
  geometrically growing `Int32List` buffers, `world.query3` specializes its iterator by the smallest
  store and short-circuits on the first missing component, and `World.destroy` caches the `Parent`
  store reference so worlds without parented entities skip the lookup and list allocation.
- **Export deltas instead of full worlds on hot ticks.** For periodic agent or network snapshots,
  prefer `WorldDeltaExporter` over calling `jsonEncode(world.toJson())`, which can cause multi-ms
  frame spikes as entity counts grow.
- **Pass a `SpatialHash` to `raycastEntities` / `world.raycast` and `world.findNear`** in large
  worlds so queries inspect only the touched grid cells instead of scanning every entity.
  `SpatialHash` uses a flat open-addressing table with generation-stamped `clear()` to avoid
  per-tick `Map.remove` churn.

## Background work: `JobSystem`

For CPU-heavy work that does not need the live world, `JobSystem` runs a `Job` on a pool of worker
isolates (default 3):

```dart
class SumJob implements Job<List<int>, int> {
  @override
  int run(List<int> input) => input.fold(0, (a, b) => a + b);
}

final jobs = JobSystem(workerCount: 2);
final total = await jobs.dispatch(SumJob(), [1, 2, 3]);                 // 6
final squares = await jobs.dispatchBatch(SquareJob(), [1, 2, 3]);       // results in input order
jobs.shutdown();
```

- A job is a **class** (a closure cannot cross isolates) and its input and output must be sendable:
  numbers, strings, lists, maps and plain objects, not entities of a live `World` or anything holding
  native resources. Copy the data you need into the input.
- An error thrown in a job is rethrown to the caller of `dispatch`; the system keeps working.
- Workers start on the first dispatch (or `start()`); concurrent callers share that start.
- `shutdown()` fails any jobs still in flight with a `StateError`, and the system can be started
  again afterwards.
- It costs a copy of the input and output per job, so it pays off for work that takes noticeably
  longer than that (broadphase over thousands of entities, large searches), not for small tasks.
- Isolates are unavailable on the web: do not use it in a game that ships there.
- Ready-made jobs: prefer `PackedBroadphaseJob` (`TransferableTypedData` zero-copy typed arrays)
  over the legacy `CollisionBroadphaseJob` for off-thread broadphase, and `PathfindingJob` (four-way
  A* over a tile grid using per-isolate generation-stamped scratch buffers; returning tile centres;
  it knows nothing about gravity, so it is for top-down or flying movement).

These behaviours are tested in `packages/zarvan_core/test/job_system_test.dart`.

## Draw order and culling

The painter checks whether collected items are already sorted by depth and
original order. It sorts only when that check finds an inversion. Consecutive
sprites using the same atlas region reuse its half diagonal for culling.
The final radius still includes sprite scale, render scale and camera zoom.
See [render order measurements](../benchmarks.md#render-order-and-sprite-culling)
for ordered and mixed depth results.
