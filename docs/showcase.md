---
title: "Showcase"
description: "Real ZARVAN game and simulation outputs with focused code samples."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">LIVE RUNTIME &amp; VERIFIED OUTPUTS</p>

# Showcase

Play real games compiled with `zarvan_core` + `zarvan_flutter` right in your browser, and inspect concrete simulation, rendering, database, and progression outputs backed by automated tests and checked-in benchmarks.
</div>

## Play the runtime

This is a live Flutter Web build using `zarvan_core` and `zarvan_flutter` — not a screenshot. Pick a demo below; the same compiled runtime loads every mode through its `?demo=` query parameter.

<div class="zv-live-demo">
<div class="zv-live-bar">
<button class="is-active" data-demo="pong" data-hint="W/S or ↑/↓ to move · first to 11 · R restarts">Pong</button>
<button data-demo="snake" data-hint="Arrow keys or WASD · collect the gold · R restarts">Snake</button>
<button data-demo="breakout" data-hint="A/D or ←/→ · clear the wall · 3 lives · R restarts">Breakout</button>
<button data-demo="transitions" data-hint="Click or press Space to cycle built-in scene transitions live">Transitions</button>
<button data-demo="features" data-hint="Responsive 7-scene feature showcase (Desktop / Tablet / Mobile) with a live debugger in every scene">Features</button>
<a data-open href="app/?demo=pong">Open full screen ↗</a>
</div>
<div class="zv-live-stage"><div class="zv-live-box"><div class="zv-spin"><i></i>Loading real ZARVAN runtime…</div><iframe src="app/?demo=pong" title="Live ZARVAN game" loading="lazy" allow="autoplay"></iframe></div></div>
<div class="zv-live-hint">W/S or ↑/↓ to move · first to 11 · R restarts</div>
</div>

## Interactive feature showcase

Launch `?demo=features` for a responsive showcase that adapts automatically across **Desktop** (`>= 960px`: sidebar + stage + docked debugger), **Tablet** (`600–959px`: top scene chips + collapsible debugger), and **Mobile** (`< 600px`: compact scene chips + bottom debugger). Every scene includes a live debugger with entity counts, tick/paint timing, camera state, interactive controls, and an inspectable `world.toJson()` snapshot:

| Scene | Query param | Features demonstrated |
|---|---|---|
| Physics & Raycast | `?demo=features&scene=physics` | `raycastTileMap`, `raycastEntitiesAll`, hit normals, `RigidBodyWorld2D` |
| Rendering & Y-Sort | `?demo=features&scene=rendering` | `EngineView.ySort`, `zIndex`, `Shape` primitives (`roundedRect`, `diamond`, `ring`, `ribbon`) |
| Camera & Rotation | `?demo=features&scene=camera` | `Camera.rotation`, `zoom`, `shake()`, `worldToScreen` / `screenToWorld` |
| Lighting & Particles | `?demo=features&scene=lighting` | `Light2D` point/cone/tint, `LightFlickerSystem`, `ParticleEmitter` |
| Post-FX & Shaders | `?demo=features&scene=postFx` | `PostProcessed` (`ColorGrade`/`Vignette`/`Scanlines`), `ShaderPostFx` (`crt`, `bloomOnly`) |
| Procedural Gen | `?demo=features&scene=procedural` | `MazeGenerator`, `ValueNoise2D.fbm`, `BSPGenerator`, `CellularAutomataGenerator` |
| Input, AI & Replay | `?demo=features&scene=aiInput` | `InputBuffer`, deterministic `BTRandomSelector`, JSON world snapshot |

## Games

<div class="zv-showcase-grid" markdown>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--agent"><span class="zv-agent-node">WorldView</span><span class="zv-agent-arrow">→</span><span class="zv-agent-node">Action</span><span class="zv-agent-arrow">→</span><span class="zv-agent-node">World</span></div>

### Agent-driven game

The agent sees JSON, chooses orders, and gets rejected when it proposes an
illegal move. The engine remains the referee.

```dart
final view = world.viewFor(agentId);
final action = policy.choose(view);
world.apply(action);
```

[Verified in Tutorial 3 · Build the agent game](tutorials/03-agent-driven-game.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--network"><span>HOST</span><i></i><span>CLIENT A</span><i></i><span>CLIENT B</span></div>

### Multiplayer world

One host owns the simulation; two clients receive snapshots and submit orders.
The mirror worlds never simulate or mutate authority locally.

```dart
final host = GameServer(world: world, transport: WebSocketTransport());
host.listen();
```

[Verified in Tutorial 4 · Build multiplayer](tutorials/04-multiplayer.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
![Idle game output](img/idle-game.png)

### Idle economy

An economy generated from one JSON file: offline earnings, generators, upgrades,
prestige, challenges, and validation without launching Flutter.

```dart
final session = IdleSession.load(store);
final reward = session.applyOffline(elapsed: elapsed);
session.save();
```

[Verified in Tutorial 5 · Build the idle game](tutorials/05-idle-game.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
![ZARVAN Studio level editor](img/studio-level-editor.png)

### ZARVAN Studio workspace

Visual desktop authoring for levels, atlas sprites, parallax layers, dialogue graphs,
database snapshots, and `.zarvanasset` packs.

```bash
cd packages/zarvan_studio && flutter run -d macos
```

[Explore Desktop apps & Studio](desktop-apps.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
![Turn-based strategy skirmish](img/strategy-skirmish.png)

### Turn-based strategy skirmish

One-call wiring over `zarvan_core` turn rules and `zarvan_flutter`: vision, order execution, AI turns, win conditions, grid-to-world sync, and selection markers in deterministic order.

```dart
installStrategySystems(
  world,
  navigator: GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1),
  cellSize: 48,
  fog: true,
  aiTeams: {'blue': AggressiveAI()},
);
spawnStrategyUnit(world, team: 'red', col: 1, row: 6, cellSize: 48);
spawnStrategyUnit(world, team: 'blue', col: 5, row: 1, cellSize: 48);
startTurnBasedGame(world, ['red', 'blue']);
```

[Verified in Tutorial 2 · Turn-based strategy](tutorials/02-turn-based-strategy.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
![Post-processing presets](img/postfx-presets.jpg)

### Post-processing &amp; lighting stack

Two composable layers in `zarvan_flutter`: zero-snapshot `PostProcessed` (`ColorGrade`, `Vignette`, `Scanlines`) and single-pass `ShaderPostFx` (bloom, chromatic aberration, pixelate, CRT, grain), paired with `Light2D` shadows and `DayNightCycle`.

```dart
game.postFx.value = const ShaderPostFx.crt();

PostProcessed(
  effects: const [
    ColorGrade(saturation: 0.7, brightness: 0.85, tint: Color(0xFF8CC8FF)),
    Vignette(strength: 0.5),
  ],
  child: GameRunner(game: game),
);
```

[Read Post-processing &amp; screen effects](concepts/post-processing.md){ .md-button }
</article>

</div>

## Simulations

<div class="zv-showcase-grid" markdown>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--ecs"><b>Entity</b><span>Position</span><span>Velocity</span><span>Health</span></div>

### ECS world step

The engine's smallest runtime unit: registered components, ordered systems, and
a fixed step that can be asserted in a pure Dart test.

```dart
world.addSystem(MovementSystem());
world.step(const Duration(milliseconds: 16));
expect(world.get<Position>(player).x, 11);
```

[Core concept · Read the ECS model](concepts/ecs.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--json"><span>{</span><span>"entity": "player",</span><span>"position": [10, 12],</span><span>"velocity": [60, 0]</span><span>}</span></div>

### JSON world snapshot

The same representation can cross a process boundary, become a save file, or
be reduced into an observation for an agent.

```dart
final snapshot = world.toJson();
final restored = World.fromJson(snapshot);
```

[Core concept · Read content as data](concepts/content-as-data.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--fog"><span class="visible"></span><span class="visible"></span><span class="hidden"></span><span class="visible"></span><span class="hidden"></span><span class="visible"></span></div>

### Fog of war

Visibility is not a renderer trick: walls block sight, explored cells persist,
and illegal attacks fail when the target is outside the team's view.

```dart
final visible = fog.canSee(observer, target);
final view = fog.filter(world.viewFor(observer));
```

[Verified example · Add fog of war](examples/fog-of-war.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--bars"><span style="--value:82%"></span><span style="--value:46%"></span><span style="--value:64%"></span></div>

### Rendering benchmark

Measure simulation and rendering separately. The checked-in post-processing
dataset records the device, resolution, preset, and frame-time conditions.

```dart
benchmark('world step', () {
  for (var i = 0; i < 1000; i++) world.step(dt);
});
```

[Checked-in data · See benchmarks](benchmarks.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--timeline"><span>input</span><i></i><span>systems</span><i></i><span>snapshot</span><i></i><span>replay</span></div>

### Replayable simulation

Commands and snapshots make a run reproducible for tests, multiplayer debugging,
and agent evaluation. The important output is a comparable state, not a replay video.

```dart
final replay = Replay.from(commands);
replay.run(seed: 42);
expect(replay.snapshot, expected);
```

[Concept + profiler · Read the performance model](concepts/performance.md){ .md-button }
</article>

</div>

## Data &amp; progression

<div class="zv-showcase-grid" markdown>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--json"><span>AES-GCM</span><span>_id</span><span>findBy</span><span>transaction</span></div>

### Encrypted JSON document database (`zarvan_core/database.dart`)

Pure-Dart collections of JSON documents with stable string `_id` values, declared equality indexes, explicit one-step migrations, serialized rollback-safe transactions, and optional `AesGcmDatabaseCipher` encryption — no SQL or SQLite.

```dart
final database = await Database.open(
  name: 'quiz-content',
  storage: KeyValueDatabaseStorage(store, key: 'quiz-content'),
  cipher: AesGcmDatabaseCipher.fromBase64Url(base64Key),
  schema: const DatabaseSchema(
    version: 1,
    indexedFields: {'questions': {'categoryId'}},
  ),
);
await database.transaction((tx) async {
  tx.insert('questions', {'_id': 'space.earth', 'categoryId': 'space'});
});
final planets = database.collection('questions').findBy('categoryId', 'space');
```

[Package guide · `zarvan_core/database.dart`](packages/../core/database.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--ecs"><b>AchievementCatalog</b><span>metric</span><span>target</span><span>toJson()</span></div>

### Data-driven achievements (`zarvan_gameplay`)

Zero-dependency, declarative JSON catalogs with `all`/`any` requirement modes, bounded inputs, runtime catalog swapping (`replaceCatalog`), unlock event streams, and portable JSON save state.

```dart
final catalog = AchievementCatalog.fromJson(jsonDecode(jsonString));
final tracker = AchievementTracker(
  catalog,
  saveData: saveData['achievements'],
);
tracker.listen((event) => showToast('Unlocked: ${event.achievement.title}'));
tracker.record('coins_collected');
saveData['achievements'] = tracker.toJson();
```

[Package guide · `zarvan_gameplay`](packages/zarvan_gameplay.md){ .md-button }
</article>

</div>

!!! note
    The showcase deliberately separates player-facing output from simulation
    output. Follow the linked page for the complete runnable or tested path;
    the snippets here are intentionally short.

## Next steps

- [Getting started](getting-started.md) — install `zarvan_tools` and scaffold a starter in five minutes
- [Tutorials](tutorials/README.md) — step-by-step walkthroughs across platformers, strategy, idle, quiz, multiplayer, and agents
- [Examples](examples/README.md) — copyable gameplay, AI, ECS, and save/replay recipes
- [Benchmarks](benchmarks.md) — checked-in post-processing and simulation measurements
- [Desktop apps &amp; ZARVAN Studio](desktop-apps.md) — visual level, graph, database, and `.zarvanasset` tooling
