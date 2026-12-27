// GENERATED — do not edit.
// dart run tool/gen_bundled_docs.dart

/// Curated markdown bodies for [kRemoteDocsPages] (engine.docs offline).
const kBundledDocs = <String, String>{
  'agents.md': '''---
title: Agent hub
description: Entry points, permission boundaries and verified control loops for agents working with ZARVAN.
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">AGENT-NATIVE INFRASTRUCTURE · 123 OPERATIONS · 19 GROUPS</p>

# Agent hub

Choose the role before choosing an API. A repository coding agent, a game-content operator, and a runtime NPC have distinct permissions, discovery endpoints, and control loops.
</div>

<div class="zv-pillars" markdown>
<div markdown>**01 / Observe**Compact `WorldView`, JSON snapshots, or project file trees without mutating authority.</div>
<div markdown>**02 / Validate**Check mutations with `dryRun: true`, `level.validate`, and diff previews before writes.</div>
<div markdown>**03 / Act**Execute 115+ typed operations identically via MCP, HTTP REST, JSON-RPC, or CLI.</div>
<div markdown>**04 / Replay**Record commands and seeded RNG to replay deterministically in CI.</div>
</div>

| Role | Start here | Contract |
|---|---|---|
| Coding agent modifying the engine | [Repository AGENTS.md](../AGENTS.md) | Public Dart exports, source, tests and package manifests |
| Project author/operator | [Tutorial 6](tutorials/06-agent-api.md) | Operation registry over MCP, REST, JSON-RPC or CLI |
| External strategy player | [Tutorial 3](tutorials/03-agent-driven-game.md) | Filtered observations and validated orders |
| Trusted runtime behavior | [Runtime agent API](concepts/agent-api.md) | `Behavior.decide(WorldView, EntityId)` returns an `Action` |

Repository coding agents must follow [AGENTS.md](../AGENTS.md). Use
[FOR_AGENTS.MD](https://github.com/arashrasoulzadeh/zarvan/blob/main/FOR_AGENTS.MD) for task navigation,
[ENGINE_SYSTEMS.md](https://github.com/arashrasoulzadeh/zarvan/blob/main/ENGINE_SYSTEMS.md) for mechanics, systems, docs and tests, and the
[complete tracked-file inventory](https://github.com/arashrasoulzadeh/zarvan/blob/main/agent-index/README.md) for exact paths across all packages.
Keep these references current in the same repository change. This inventory
measures path coverage, not runtime test success; operator and NPC agents
must still discover their live API.

## Discover the contract

Before invoking a tool, call `engine.capabilities` to discover restrictions and registry version, `engine.operations` to enumerate available operations, and `engine.operation` with `{"name":"level.list"}` (or the operation you need) to obtain its input schema, errors and examples. Use `engine.docs` for available Markdown documentation.

```bash
zarvan engine capabilities --json
zarvan engine operations --json
zarvan engine operation level.list --json
```

See [operations](reference/operations.md), [components](reference/components.md), [events](reference/events.md), and [transports](reference/transports.md). Published discovery resources: [llms.txt](https://meetarash.ir/zarvan/llms.txt) (index) and [llms-full.txt](https://meetarash.ir/zarvan/llms-full.txt) (complete technical Markdown). See [API reference](api-reference.md) for public Dart libraries.

## Build games through the engine

Use `game.build` through the live operation registry for game compilation.
Preview the operation, then set `apply: true` to execute. For signed store
outputs use `release.build`. These operations delegate to the ZARVAN CLI and
return pipeline events, the run ID and the exit code. The returned event list
is bounded. Full events are persisted in `.zarvan/build/runs.jsonl`.

For CLI access use `zarvan build web --release --json` or
`zarvan build-release --android --json`. Inspect `--plan` or `--preflight`
on a platform build before execution when needed. Use
`zarvan build --history --json` to inspect prior runs. Do not run Flutter
build, pub get or install directly. Custom project steps should use
`zarvan.flutter` to capture their output in the same run. See the
[build pipeline](tools/build.md).

## Retrieve only the context you need

The site publishes [agent-docs/manifest.json](https://meetarash.ir/zarvan/agent-docs/manifest.json), a versioned JSON index with source paths, canonical page URLs, Markdown URLs, language and SHA-256 hashes. The hashes identify content, not engine compatibility. The [world operation group](https://meetarash.ir/zarvan/agent-docs/operations/world.md) and other per-group Markdown references carry the common permission contract; discover their URLs in the manifest.

Prefer a single relevant Markdown page or group over the full corpus. For exact parameters and permissions of the installed engine, still query the live registry. Relative links in raw Markdown refer to the original source paths.

## Author and edit project files

Use the structured `level.*`, `graph.*`, `animation.*`, `i18n.*`, and other
domain operations when they fit the file type. For custom Dart code, app
configuration, and other UTF-8 project files, `project.read_file`,
`project.write_file`, `project.patch_file`, and `project.delete_file` provide a
reviewable fallback across MCP and CLI. `project.write_binary` creates or
replaces base64 encoded image, audio, and other binary assets. Writes and deletes show a diff and
require the confirmation token returned by the preview. Use `project.write_binary`
for base64 encoded assets up to 16 MiB; deletes support those assets too. Level
JSON still goes through level validation; API credentials, signing keys,
repository metadata, and symbolic-link targets are excluded. Use
`project.read_file` and `project.tree` before editing, then run the project\'s
appropriate analyzer, tests, or content validator.

## Observe, validate, act, observe again

1. Inspect project or world state before editing.
2. Validate content with `level.validate`, `level.lint` or `project.problems`; inspect the returned result, not only the transport status.
3. Preview project writes where supported; destructive operations require confirmation. For `world.patch`, pass `dryRun: true` to validate and `strict: true` when applying.
4. Inspect the resulting diff, warnings and state. Undo journalled file edits if necessary; in-memory world operations are not file undo entries.

In trusted Dart code, use the actual behavior signature:

```dart
import \'package:zarvan_core/zarvan_core.dart\';

class IdleBehavior implements Behavior {
  @override
  Action decide(WorldView view, EntityId self) {
    return const NoOpAction();
  }
}
```

Register the behavior in a `BehaviorRegistry`, attach `AIState` to an entity and install `AISystem`. The system calls `decide` and applies each action immediately. See the [custom behavior recipe](examples/custom-behavior.md).

## Permission and safety boundaries

- `--read-only` protects against operations classified as file writes or destructive operations; some operations classified as reads change session or sandbox-world state. Use an explicit server allowlist when observation must not change that state. Legacy CLI commands do not all use the registry policy; do not treat the CLI flag as a filesystem sandbox.
- `WorldView` is a cooperative interface, not a security sandbox: it exposes the underlying world and may return mutable component objects. Never execute arbitrary untrusted Dart as an NPC.
- Filter observations for external strategy agents before sending them. Fog-aware order validation does not make a full world snapshot private.
- The API can perform file edits; use least privilege, previews, validation and confirmation. Never expose the bearer token to an untrusted agent.
- Use public exports, fixed simulation steps and seeded randomness. Verify changes with tests.

For a linear workflow, see [For AI agents](guides/for-ai-agents.md).

### Extending a build

Query `zarvan build --capabilities` for the installed handler types, then inspect
`zarvan build --dry-run --build-profile ci --json` against the project config.
Use `pipeline.plugins` for versioned aliases, `pipeline.hooks` for lifecycle
steps, `when` for structured conditions and `matrix` for bounded expansion.
Use `--build-profile` to select overlays. Skipped steps report `outputs.skipped`.
Require owner approval before enabling `ZARVAN_ALLOW_DEPLOY=1`; use declared
secret aliases and never put secret values in YAML or command arguments. See the
[build guide](tools/build.md#profiles-plugins-and-lifecycle-hooks) for the schema
and delivery restrictions.

### Build operations

Use `zarvan build --doctor` before a locked build and
`zarvan build --profile-report --run-id RUN_ID` to inspect recorded timing.
`zarvan build-ops` provides lock, reproduce, provenance, SBOM, cache service
and release operations. Discover installed handlers with
`zarvan build --capabilities`. Read the [build guide](tools/build.md#build-operations-and-release-infrastructure)
before configuring trusted plugins, workers, signing or deployment.
''',

  'guides/for-ai-agents.md': '''# For AI agents

Use this guide if you are building an agent that reads, changes or plays a ZARVAN world. If you are modifying the engine repository itself, read [AGENTS.md](../../AGENTS.md) instead. Then use the [engine systems map](https://github.com/arashrasoulzadeh/zarvan/blob/main/ENGINE_SYSTEMS.md) and [complete tracked-file inventory](https://github.com/arashrasoulzadeh/zarvan/blob/main/agent-index/README.md) to locate mechanics, source, docs and tests. Maintaining 100% tracked-path coverage is a repository coding rule, not a runtime API requirement.

## Choose a role

| Role | Observes | Acts through |
|---|---|---|
| Trusted runtime NPC | `WorldView` | `Behavior.decide(view, self)`, returning an `Action` |
| External strategy player | A team-filtered observation | Validated orders |
| Author/operator | Project files, schemas, sandbox-world snapshots | Operation registry (MCP, CLI, REST or JSON-RPC) |

The runtime Dart interface is cooperative, not process isolation. A custom behavior can access mutable state; never execute arbitrary untrusted Dart as a behavior. See [runtime agent API](../concepts/agent-api.md).

## Discover before calling

1. Call `engine.capabilities` to check availability and restrictions.
2. Call `engine.operations` to enumerate visible operations.
3. Call `engine.operation` with `{"name":"level.list"}` (or the desired operation) to obtain its exact input schema, errors and examples.
4. Call `engine.docs` for available Markdown pages or read the [published index](https://meetarash.ir/zarvan/llms.txt) or [full technical Markdown](https://meetarash.ir/zarvan/llms-full.txt).

Use the [operations reference](../reference/operations.md), [component shapes](../reference/components.md), [events](../reference/events.md) and [transport quick start](../reference/transports.md).

## Retrieve focused context

Read [the documentation manifest](https://meetarash.ir/zarvan/agent-docs/manifest.json) for raw Markdown URLs and operation-group files. Choose only the pages that match the task. Use the live registry when published docs and the installed version differ. For repository work, see [custom components](../examples/custom-component-system.md), [operation extensions](extending-operations.md) and [replay diagnosis](../examples/debug-deterministic-replay.md).

## Validate before applying

Dart patches use a two-step pattern:

```dart
final problems = world.checkPatch(patch);
if (problems.isEmpty) {
  world.applyPatch(patch, strict: true);
}
```

The `world.patch` registry operation separately accepts `dryRun: true` to return problems without applying a patch. Inspect both the result envelope and validation data. Use `strict: true` for actual application.

For project content, inspect `project.problems`, `level.validate` or `level.lint`; preview file writes and inspect the resulting diff. Destructive edits require a confirmation token. Journalled file writes can be undone; sandbox-world changes are not file undo entries.

## Rules and limits

- Treat `--read-only` as a restriction on operation kinds, not immutable simulation state. Some read-classified operations change session or in-memory worlds. Restrict the server allowlist if observation must be side-effect free. Legacy CLI commands do not all use the registry policy.
- Treat full snapshots as privileged: filter them before sharing with an external player. Order validation does not prevent information leaks.
- Use `world.random` and fixed timesteps for deterministic simulation.
- Register components before expecting them to appear in serialization. See [FAQ](../faq.md#my-component-isnt-saved-or-loaded).
- Do not guess missing parameters, enum values, imports or result shapes. Inspect live schemas and public exports.

Continue with [agent hub](../agents.md), [external strategy player tutorial](../tutorials/03-agent-driven-game.md) or [operator tutorial](../tutorials/06-agent-api.md).
''',

  'guides/extending-operations.md': '''# Extend the operation registry

**Audience:** engine contributors. The registry is the common contract for agent discovery, CLI, MCP, REST and JSON-RPC.

## Locate the correct layer

- Operation declarations: `packages/zarvan_core/lib/src/ops/groups/`.
- Registry assembly: [all_operations.dart](../../packages/zarvan_core/lib/src/ops/all_operations.dart).
- Parameter and result types: [param.dart](../../packages/zarvan_core/lib/src/ops/param.dart), [result.dart](../../packages/zarvan_core/lib/src/ops/result.dart).
- CLI and API transport adapters live in `zarvan_tools`; they reuse the shared operation registry and handlers.

## Example: a pure read

This is an illustrative operation declaration, not an installed ZARVAN operation. Add it only if the feature is needed.

```dart
Operation(
  name: \'example.echo\',
  summary: \'Return the supplied text unchanged.\',
  description: \'Returns the supplied text without changing state.\',
  kind: OperationKind.read,
  scope: OperationScope.pure,
  idempotent: true,
  params: const [
    Param(\'text\', ParamType.string,
      required: true, description: \'Text to return unchanged.\'),
  ],
  handler: (ctx, args) => OpOutcome.data({\'text\': args[\'text\']}),
  examples: const [
    Example(\'Echo text\', {\'text\': \'hello\'}, expect: {\'text\': \'hello\'}),
  ],
)
```

Import `package:zarvan_core/zarvan_core_ops.dart` when using public operation types. When adding a built-in operation inside core, follow the sibling source imports and register it in the appropriate group.

## Contract checklist

Choose the operation kind according to actual effects. A read-classified operation may still mutate an in-memory session; disclose those effects and never use this classification to bypass file-write policy. Project content writes should return an `OpOutcome.proposal` with a `Proposal` of `FileChange` records for the safety pipeline. Do not write project content directly from the handler. Destructive edits require preview and confirmation.

Describe every parameter, default, unit and constraint. Return stable error codes with useful paths and hints. Keep secrets out of examples, logs and outputs. Add examples, tests for invalid input and permissions, and output schema where practical.

## Validate and regenerate

```bash
(cd packages/zarvan_core && dart analyze --fatal-infos && dart test)
(cd packages/zarvan_tools && dart run tool/gen_api_docs.dart > ../../docs/reference/operations.md)
(cd packages/zarvan_tools && dart run tool/gen_api_docs.dart --transports > ../../docs/reference/transports.md)
(cd packages/zarvan_core && dart run tool/gen_bundled_docs.dart)
(cd packages/zarvan_tools && dart test)
mkdocs build --strict
```

Verify the operation is discoverable via `engine.operation`, that its declared example works and that applicable transports return the same envelope. See [documentation conventions](../contributing-docs.md).
''',

  'examples/custom-component-system.md': '''# Recipe: a custom component and system

**Audience:** Dart game developers and coding agents. **Runtime:** pure Dart. Use this pattern for gameplay data that must serialize, validate and step without Flutter.

## Define the data, schema and system

The example stores energy, consumes one unit per second, and clamps at zero. Put it in a Dart file in a project that depends on `zarvan_core`.

```dart
import \'package:zarvan_core/zarvan_core.dart\';

class Energy {
  Energy(this.amount);
  double amount;

  Map<String, dynamic> toJson() => {\'amount\': amount};

  factory Energy.fromJson(Map<String, dynamic> json) {
    final amount = (json[\'amount\'] as num).toDouble();
    if (!amount.isFinite || amount < 0) {
      throw FormatException(\'Energy must be finite and non-negative.\');
    }
    return Energy(amount);
  }
}

const energySchema = ComponentSchema(\'energy\', [
  FieldSchema(\'amount\', FieldType.double, min: 0, required: true),
]);

void registerEnergy(World world) {
  world.components.register<Energy>(
    \'energy\',
    (energy) => energy.toJson(),
    Energy.fromJson,
    schema: energySchema,
  );
}

World makeEnergyWorld() {
  final world = World(width: 320, height: 240);
  registerEnergy(world);
  world.addSystemFn(\'energy-drain\', (world, dt) {
    final store = world.componentsOf<Energy>();
    for (var i = 0; i < store.length; i++) {
      final energy = store.denseAt(i);
      final next = energy.amount - dt;
      energy.amount = next < 0 ? 0 : next;
    }
  });
  return world;
}
```

Registration binds the stable JSON name to the Dart type and serializers. Register once per world, before spawning the component or loading a level. The schema describes the JSON contract; constructor/deserializer checks still matter because callers can enter through different APIs.

## Exercise it

```dart
final world = makeEnergyWorld();
final id = world.spawnWith([Energy(5)]);
world.step(0.5);
assert(world.getComponent<Energy>(id)!.amount == 4.5);

final patch = <String, dynamic>{
  \'entities\': [
    {
      \'id\': id,
      \'components\': {
        \'energy\': {\'amount\': 2},
      },
    },
  ],
};
final problems = world.checkPatch(patch);
if (problems.isEmpty) world.applyPatch(patch, strict: true);
```

This updates an existing entity. It does not create missing entities or merge individual fields into the old component automatically.

## Agent and Studio integration

A game-local registration makes the component available in that world. It does **not** automatically add the schema to the engine-wide `allComponentSchemas` used by the stock CLI, MCP server and Studio. A reusable engine component requires an exported schema in `zarvan_core/schemas.dart`, registration in the correct runtime package, and regenerated component documentation. For a game-specific tool, supply the game\'s schemas explicitly to its validator.

Do not put a game-specific component into core solely to make the stock tools accept it.

## Verification

The example has a regression test in [custom_component_docs_test.dart](../../packages/zarvan_core/test/custom_component_docs_test.dart):

```bash
cd packages/zarvan_core
dart test test/custom_component_docs_test.dart
```

Related: [ECS](../concepts/ecs.md), [component reference](../reference/components.md), [content as data](../concepts/content-as-data.md).
''',

  'examples/debug-deterministic-replay.md': '''# Recipe: diagnose a divergent replay

**Audience:** developers and agents investigating reproducibility. **Runtime:** pure Dart.

The goal is to find the first differing tick, not to compare only the final world.

## Capture the inputs

Record the engine Git ref, initial level/content version, world seed, system order, fixed timestep, and all external input or agent orders by tick. Copy mutable input maps before recording them with `ReplayRecorder`. The recorder stores arbitrary input data and timing; it does not automatically capture every simulation decision.

## Reproduce with two worlds

```dart
import \'package:zarvan_core/zarvan_core.dart\';

World makeWorld() {
  final world = World(width: 320, height: 240, seed: 42);
  registerCoreComponents(world);
  world.addSystem(MovementSystem());
  world.spawnWith([Position(0, 0), Velocity(10, 0)]);
  return world;
}

void main() {
  final a = makeWorld();
  final b = makeWorld();
  for (var tick = 0; tick < 60; tick++) {
    a.step(1 / 60);
    b.step(1 / 60);
    // Compare canonicalized snapshot JSON at this tick in a test.
  }
}
```

In a regression test, compare `WorldSnapshot.capture(a).toJson()` with the equivalent snapshot from `b` after every step. Dart\'s test `equals` matcher compares nested maps and lists structurally. If a mismatch appears, report the tick, entity ID, component name, expected value and actual value. Keep the seed and inputs fixed while reducing the reproduction.

## Diagnose the first differing tick

| Symptom | Inspect |
|---|---|
| Different random choice | World seed and `world.random.state`; find unseeded random generators |
| Different position or timer | Exact step duration, number of steps, system phase/order |
| Different entity IDs | Spawn/destruction order, deferred commands and initialization |
| Different agent decision | Observations, behavior memory, order of actions |
| Snapshot missing data | Component registration and serializers |
| Replay diverges after restore | System-owned mutable state, queued callbacks, timers or external side effects |

## Choose the right state API

`World.toJson()` is the inspection format. `applyPatch` updates existing entities. `WorldSnapshot.capture(world)` captures registered entity components, tick and random state; `snapshot.restoreInto(world)` restores that data into a configured world. It does not serialize arbitrary Dart callbacks, installed systems or external resources. Rebuild the same systems and include game-specific state needed by the simulation.

A fixed timestep and seed are necessary for reproducibility, not a guarantee of it. Keep real-time UI, audio and network arrival timing outside deterministic game rules.

See [ECS](../concepts/ecs.md), [networking](../concepts/networking.md) and [save/load](save-load.md).
''',

  'concepts/agent-api.md': '''# The agent-facing API: `Behavior` + `WorldView` + `AISystem`

This is the engine\'s other AI-agent-friendly pillar (alongside
[content-as-data.md](content-as-data.md)): an interface for a runtime
agent/NPC to *drive an entity during simulation* — whether that agent
is a hand-written state machine, a rule-based patrol AI, or an
LLM-backed decision-maker — using a cooperative separation between observation and action. This is not a security boundary for untrusted Dart.

## Why separate observation from action

A behavior that could freely mutate `World` could, by a bug or a bad
LLM tool call, break invariants another system depends on (move an
entity outside the map, delete a component another system reads
unconditionally, etc.). The intended pattern is to inspect a `WorldView`, then return an `Action` for `AISystem` to apply. A custom Dart behavior is trusted code: `WorldView.world` exposes the underlying `World`, and component queries can return mutable objects. Do not treat this interface as process isolation or execute arbitrary untrusted code.

```
Behavior.decide(WorldView, EntityId self) -> Action
                                                 |
                                                 v
                                    AISystem: action.apply(world)
```

## `WorldView`: observation queries

`packages/zarvan_core/lib/src/ecs/world_view.dart`. Wraps a `World` and
provides query helpers. The returned components are not necessarily immutable:

```dart
class MyBehavior implements Behavior {
  @override
  Action decide(WorldView view, EntityId self) {
    final myPos = view.component<Position>(self);
    if (myPos == null) return const NoOpAction();

    for (final other in view.entitiesWith<Position>()) {
      if (other == self) continue;
      // Inspect other entities; do not mutate their components here.
    }

    return const NoOpAction();
  }
}
```

Useful queries: `component<T>(id)`, `hasComponent<T>(id)`,
`entitiesWith<T>()`, `entitiesWithAll<A, B>()`, and a closest-entity
helper — see the full list in `world_view.dart` or
`packages/zarvan_core/README.md`\'s agent-API section.

## `Action`: the intended way to cause a change

```dart
abstract class Action {
  void apply(World world);
}
```

The engine ships generic actions (e.g. `NoOpAction`,
`SetVelocityAction` in `packages/zarvan_core/lib/src/ai/set_velocity_action.dart`)
plus whatever your game defines itself — a game-specific `Action`
subclass is how you extend this without the engine needing to know
about your domain logic:

```dart
class StopAction implements Action {
  StopAction(this.target);
  final EntityId target;

  @override
  void apply(World world) {
    final velocity = world.getComponent<Velocity>(target);
    if (velocity == null) return;
    velocity.x = 0;
    velocity.y = 0;
  }
}
```

## `Behavior` + `BehaviorRegistry`

```dart
abstract class Behavior {
  Action decide(WorldView view, EntityId self);
}
```

Behaviors carry logic (closures, state machines) so — unlike plain-data
components — they\'re registered under a string id rather than embedded
in JSON, and `AIState.behaviorId` references that id:

```dart
import \'package:zarvan_core/zarvan_core.dart\';

void main() {
  final world = World(width: 320, height: 240);
  registerCoreComponents(world);

  final behaviors = BehaviorRegistry();
  behaviors.registerFn(\'idle\', (view, self) => const NoOpAction());
  world.addSystem(AISystem(behaviors));

  final entity = world.spawn();
  world.setComponent(entity, AIState(\'idle\'));
  world.step(1 / 60);
}
```

`AIState.memory` is a free-form JSON-serializable blackboard (a
waypoint index, a cooldown timer) a behavior can carry state in between
ticks without needing its own component type — mutate it directly on
the `AIState` you read via `view.component<AIState>(self)` inside
`decide`, as a documented convention for trusted behaviors. Other component mutation should be expressed through actions.

## `AISystem`

Runs every `AIState`-tagged entity once per tick: resolves its
`behaviorId` via the registry, calls `decide`, applies the returned
`Action`. Builds one `WorldView` per tick, then calls and applies each behavior in sequence. It is a live view, not an immutable snapshot: earlier actions can affect later observations. `AISystem` does not independently validate arbitrary custom `Action.apply` implementations.

## `zarvan_gameplay`\'s ready-made behaviors

`PatrolBehavior`, `FollowBehavior`, `AvoidanceBehavior`,
`PathFollowBehavior` (`packages/zarvan_gameplay/lib/src/ai/`) are
concrete `Behavior` implementations for common enemy AI — read one of
these as a worked example of writing your own.

## See also

- [ecs.md](ecs.md) — `World`/`ComponentStore`/`System` underneath all of this.
- [content-as-data.md](content-as-data.md) — the other read/write path (patching from outside simulation, vs. deciding during it).
- [examples/custom-behavior.md](../examples/custom-behavior.md) — a focused, minimal worked example.
- [`packages/zarvan_core/README.md`](../../packages/zarvan_core/README.md)\'s "The agent-facing API" section.

## Two doors, one idea: real-time and turn-based

The cooperative principle — *an agent proposes, the engine applies* — has two
shapes in this engine:

| | Real-time (platformer) | Turn-based (strategy) |
|---|---|---|
| Agent type | `Behavior` | `TurnAI` (or any external program) |
| Reads | `WorldView` (live observation) | `World.toJson()` snapshot, or the typed stores |
| Proposes | an `Action` returned from `decide` | `Order`s passed to `submitOrder` |
| Applied by | `AISystem` | `OrderSystem` |
| Refused when | the action implementation rejects it | not that team\'s turn, game over, or the order is illegal |
| Cadence | every tick | once per team turn |

For untrusted external agents, expose a validated protocol with filtered observations, not the mutable Dart world. `TurnAI.playTurn` receives `World` and is also trusted code; built-in strategies follow order and fog rules by convention.

For a complete turn-based agent that sees only JSON, see
[Tutorial 3](../tutorials/03-agent-driven-game.md); for a hand-written
opponent, the [custom TurnAI recipe](../examples/custom-turn-ai.md).

## Filtered observations

The `world.snapshot` operation accepts optional `components` and `region`
selectors. For example, call it in a persistent server session with

```json
{"worldId":"WORLD_ID","components":["position"],"region":{"x":0,"y":0,"width":400,"height":300}}
```

The result is marked `partial` and contains entity data only. Region bounds
are inclusive and use world coordinates. Use a game-controlled authorization
and visibility policy before exposing observations to untrusted agents.
The Dart equivalent is `WorldObservation.snapshot`.

For trusted entity synchronization, `AdaptiveWorldExporter` can send deltas
and periodic full entity baselines. The receiver must replace its entity
baseline when `full` is true. Keep a separate exporter per receiver and supply
all changed IDs when using trusted dirty tracking. See the [ECS guide](ecs.md).
''',

  'reference/components.md': '''# Component reference

<!-- Generated by packages/zarvan_core/tool/gen_component_docs.dart. Do not edit. -->

Every built-in component and the exact JSON shape it serializes to — what you see in `World.toJson()` and what `applyPatch` / `Level.loadInto` accept. This page is generated from `zarvan_core/schemas.dart`, the same schemas the studio and `zarvan lint` validate against, so it is always current.

**125 components** across 1 package. Jump to: [zarvan_core](#zarvan_core)

## zarvan_core

Engine and gameplay component data. The renderer and gameplay packages register their component schemas from this library.

### `position`

| Field | Type | Notes |
|---|---|---|
| `x` | `double` | required; default `0` |
| `y` | `double` | required; default `0` |

### `velocity`

| Field | Type | Notes |
|---|---|---|
| `x` | `double` | required; default `0` |
| `y` | `double` | required; default `0` |

### `collider`

| Field | Type | Notes |
|---|---|---|
| `radius` | `double` | required; 0 to ∞ |
| `blocksLight` | `bool` | default `false` |
| `pushable` | `bool` | default `true` |
| `collisionGroup` | `int` | default `1` |
| `collisionMask` | `int` | default `-1` |

### `aiState`

| Field | Type | Notes |
|---|---|---|
| `behaviorId` | `string` | required |
| `memory` | `object` | may be null |

### `button`

| Field | Type | Notes |
|---|---|---|
| `actionId` | `string` | required |

### `buttonHitBox`

| Field | Type | Notes |
|---|---|---|
| `width` | `double` | required; 0 to ∞ |
| `height` | `double` | required; 0 to ∞ |

### `roomExit`

| Field | Type | Notes |
|---|---|---|
| `targetSceneId` | `string` | required |
| `spawnPoint` | `string` | required |

### `tileMap`

| Field | Type | Notes |
|---|---|---|
| `cols` | `int` | required; 1 to ∞ |
| `rows` | `int` | required; 1 to ∞ |
| `tileWidth` | `double` | required; 0 to ∞ |
| `tileHeight` | `double` | required; 0 to ∞ |
| `tiles` | `list` | required |
| `solidTileIds` | `list` |  |
| `oneWayTileIds` | `list` |  |
| `slopeUpRightTileIds` | `list` |  |
| `slopeUpLeftTileIds` | `list` |  |
| `ladderTileIds` | `list` |  |
| `conveyorSpeedByTileId` | `object` | map values `double` |
| `frictionByTileId` | `object` | map values `double` |
| `atlasId` | `string` | may be null |
| `regionByTileId` | `object` | map values `string` |
| `zIndex` | `int` | default `0` |
| `backgroundTiles` | `list` | may be null |
| `foregroundTiles` | `list` | may be null |
| `tileAnimations` | `object` | may be null; map values `list` |
| `tileAnimationFps` | `double` | 0 to ∞; default `6` |
| `collisionGroups` | `object` | may be null; map values `int` |

### `particle`

| Field | Type | Notes |
|---|---|---|
| `age` | `double` | 0 to ∞ |
| `lifetime` | `double` | required; 0 to ∞ |
| `startScale` | `double` | 0 to ∞ |
| `endScale` | `double` | 0 to ∞ |
| `startAlpha` | `double` | 0 to 1 |
| `endAlpha` | `double` | 0 to 1 |
| `colorArgb` | `int` |  |
| `zIndex` | `int` |  |
| `followEmitter` | `bool` |  |
| `emitterEntityId` | `int` | may be null |

### `particleEmitter`

| Field | Type | Notes |
|---|---|---|
| `rate` | `double` | 0 to ∞ |
| `burstCount` | `int` | 0 to ∞ |
| `speedMin` | `double` | 0 to ∞ |
| `speedMax` | `double` | 0 to ∞ |
| `angleMin` | `double` |  |
| `angleMax` | `double` |  |
| `lifetimeMin` | `double` | 0 to ∞ |
| `lifetimeMax` | `double` | 0 to ∞ |
| `startScale` | `double` | 0 to ∞ |
| `endScale` | `double` | 0 to ∞ |
| `startAlpha` | `double` | 0 to 1 |
| `endAlpha` | `double` | 0 to 1 |
| `colorArgb` | `int` |  |
| `zIndex` | `int` |  |
| `emissionShape` | `enumeration` | one of `point`, `circle`, `rect`, `edge`; default `point` |
| `emissionRadius` | `double` | 0 to ∞ |
| `emissionHalfWidth` | `double` | 0 to ∞ |
| `emissionHalfHeight` | `double` | 0 to ∞ |
| `edgeStartX` | `double` |  |
| `edgeStartY` | `double` |  |
| `edgeEndX` | `double` |  |
| `edgeEndY` | `double` |  |
| `followEmitter` | `bool` |  |
| `accumulator` | `double` | 0 to ∞ |

### `tween`

| Field | Type | Notes |
|---|---|---|
| `from` | `double` | required |
| `to` | `double` | required |
| `duration` | `double` | required; 0 to ∞ |
| `elapsed` | `double` | 0 to ∞ |
| `loop` | `bool` |  |
| `pingPong` | `bool` |  |
| `easing` | `enumeration` | one of `linear`, `easeInQuad`, `easeOutQuad`, `easeInOutQuad`; default `linear` |
| `reversed` | `bool` |  |

### `triggerZone`

| Field | Type | Notes |
|---|---|---|
| `triggerId` | `string` | required |
| `data` | `object` | may be null |

### `pushable`

| Field | Type | Notes |
|---|---|---|
| `pushSpeed` | `double` | 0 to ∞ |

### `dialogueGraph`

| Field | Type | Notes |
|---|---|---|
| `nodes` | `object` | required; map values `object` |
| `startNodeId` | `string` | required |
| `metadata` | `object` | may be null |

### `gameState`

| Field | Type | Notes |
|---|---|---|
| `data` | `object` |  |
| `migrationVersion` | `int` | 1 to ∞; default `1` |

### `inventory`

| Field | Type | Notes |
|---|---|---|
| `items` | `object` | map values `int` |

### `particleForces`

| Field | Type | Notes |
|---|---|---|
| `radius` | `double` | 0 to ∞; default `100` |
| `strength` | `double` | default `500` |
| `isWind` | `bool` | default `false` |
| `windDirection` | `double` | default `0` |
| `falloffExponent` | `double` | 0 to ∞; default `2` |

### `hearing`

| Field | Type | Notes |
|---|---|---|
| `range` | `double` | required; 0 to ∞ |

### `soundEvent`

| Field | Type | Notes |
|---|---|---|
| `x` | `double` | required |
| `y` | `double` | required |
| `loudness` | `double` | required; 0 to ∞ |
| `tag` | `string` | may be null |
| `data` | `object` | may be null |

### `team`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |

### `actionPoints`

| Field | Type | Notes |
|---|---|---|
| `max` | `int` | required; 0 to ∞ |
| `current` | `int` | 0 to ∞ |

### `turnState`

| Field | Type | Notes |
|---|---|---|
| `order` | `list` | required |
| `activeIndex` | `int` | 0 to ∞ |
| `round` | `int` | 1 to ∞ |
| `eliminated` | `list` |  |
| `winner` | `string` | may be null |

### `gridPosition`

| Field | Type | Notes |
|---|---|---|
| `col` | `int` | required |
| `row` | `int` | required |

### `gridFootprint`

| Field | Type | Notes |
|---|---|---|
| `size` | `int` | 1 to ∞ |

### `orderQueue`

| Field | Type | Notes |
|---|---|---|
| `orders` | `list` | items use `type` variants: `move`: `col` (int, required), `row` (int, required); `attack`: `target` (int, required, min 0); `defend`; `overwatch` |

### `selected`

A marker: present or absent, no fields.

### `countdownTimer`

| Field | Type | Notes |
|---|---|---|
| `name` | `string` | required |
| `remaining` | `double` | required; 0 to ∞ |
| `interval` | `double` | may be null; 0 to ∞ |

### `tags`

| Field | Type | Notes |
|---|---|---|
| `tags` | `list` | required |

### `prefabRef`

| Field | Type | Notes |
|---|---|---|
| `name` | `string` | required |

### `name`

| Field | Type | Notes |
|---|---|---|
| `value` | `string` | required |

### `parent`

| Field | Type | Notes |
|---|---|---|
| `entity` | `int` | required; 0 to ∞ |

### `unitStats`

| Field | Type | Notes |
|---|---|---|
| `maxHp` | `int` | required; 1 to ∞ |
| `hp` | `int` | 0 to ∞ |
| `attack` | `int` | 0 to ∞; default `1` |
| `defense` | `int` | 0 to ∞; default `0` |

### `vision`

| Field | Type | Notes |
|---|---|---|
| `range` | `int` | required; 0 to ∞ |

### `fogOfWar`

| Field | Type | Notes |
|---|---|---|
| `cols` | `int` | required; 1 to ∞ |
| `rows` | `int` | required; 1 to ∞ |
| `visible` | `object` | map values `list` |
| `explored` | `object` | map values `list` |

### `attackProfile`

| Field | Type | Notes |
|---|---|---|
| `range` | `int` | 1 to ∞; default `1` |
| `cost` | `int` | 0 to ∞; default `1` |

### `statusEffects`

| Field | Type | Notes |
|---|---|---|
| `effects` | `list` |  |

### `objective`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `col` | `int` | required |
| `row` | `int` | required |
| `owner` | `string` | may be null |

### `objectiveRules`

| Field | Type | Notes |
|---|---|---|
| `holdTurnsToWin` | `int` | required; 1 to ∞ |
| `holds` | `object` | map values `int` |

### `realtimeStats`

| Field | Type | Notes |
|---|---|---|
| `speed` | `double` | 0 to ∞; default `2` |
| `attackInterval` | `double` | 0 to ∞; default `1` |
| `moveProgress` | `double` | 0 to ∞ |
| `cooldown` | `double` | 0 to ∞ |

### `vip`

A marker: present or absent, no fields.

### `flag`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `homeTeam` | `string` | required |
| `homeCol` | `int` | required |
| `homeRow` | `int` | required |
| `col` | `int` |  |
| `row` | `int` |  |
| `carrier` | `int` | may be null |

### `deliveryZone`

| Field | Type | Notes |
|---|---|---|
| `team` | `string` | required |
| `col` | `int` | required |
| `row` | `int` | required |

### `flagRules`

| Field | Type | Notes |
|---|---|---|
| `capturesToWin` | `int` | required; 1 to ∞ |
| `captures` | `object` | map values `int` |

### `treasury`

| Field | Type | Notes |
|---|---|---|
| `team` | `string` | required |
| `amounts` | `object` | map values `int` |
| `incomePerSecond` | `object` | map values `double` |
| `carry` | `object` | map values `double` |

### `producer`

| Field | Type | Notes |
|---|---|---|
| `cost` | `object` | map values `int` |
| `seconds` | `double` | required; 0 to ∞ |
| `template` | `object` | map values `object` |
| `queued` | `int` | 0 to ∞ |
| `progress` | `double` | 0 to ∞ |
| `paid` | `bool` |  |
| `requires` | `list` |  |

### `resourceNode`

| Field | Type | Notes |
|---|---|---|
| `resource` | `string` | required |
| `amount` | `int` | required; 0 to ∞ |

### `depot`

| Field | Type | Notes |
|---|---|---|
| `accepts` | `list` |  |

### `gatherer`

| Field | Type | Notes |
|---|---|---|
| `capacity` | `int` | 1 to ∞ |
| `secondsPerUnit` | `double` | 0 to ∞ |
| `node` | `int` | may be null |
| `phase` | `enumeration` | one of `idle`, `toNode`, `harvesting`, `toDepot` |
| `carrying` | `string` | may be null |
| `carried` | `int` | 0 to ∞ |
| `progress` | `double` | 0 to ∞ |

### `construction`

| Field | Type | Notes |
|---|---|---|
| `remaining` | `double` | required; 0 to ∞ |
| `needsBuilder` | `bool` |  |

### `builder`

| Field | Type | Notes |
|---|---|---|
| `site` | `int` | may be null |

### `techState`

| Field | Type | Notes |
|---|---|---|
| `team` | `string` | required |
| `researched` | `list` |  |

### `provides`

| Field | Type | Notes |
|---|---|---|
| `tech` | `list` |  |

### `bigTreasury`

| Field | Type | Notes |
|---|---|---|
| `amounts` | `object` | map values `string` |
| `incomePerSecond` | `object` | map values `string` |

### `spawner`

| Field | Type | Notes |
|---|---|---|
| `prefab` | `string` | required |
| `every` | `double` | 0 to ∞; default `1` |
| `count` | `int` | 1 to ∞; default `1` |
| `maxAlive` | `int` | 0 to ∞; default `0` |
| `total` | `int` | 0 to ∞; default `0` |
| `delay` | `double` | 0 to ∞; default `0` |
| `radius` | `double` | 0 to ∞; default `0` |
| `active` | `bool` | default `true` |
| `waves` | `list` |  |
| `elapsed` | `double` | 0 to ∞; default `0` |
| `spawned` | `int` | 0 to ∞; default `0` |
| `cycles` | `int` | 0 to ∞; default `0` |
| `waveIndex` | `int` | 0 to ∞; default `0` |

### `spawnedBy`

| Field | Type | Notes |
|---|---|---|
| `spawner` | `int` | required |

### `joint`

| Field | Type | Notes |
|---|---|---|
| `kind` | `enumeration` | one of `spring`, `rope`, `rod`; default `spring` |
| `other` | `int` | may be null |
| `anchorX` | `double` | default `0` |
| `anchorY` | `double` | default `0` |
| `length` | `double` | 0 to ∞; default `50` |
| `stiffness` | `double` | 0 to ∞; default `40` |
| `damping` | `double` | 0 to ∞; default `4` |
| `breakDistance` | `double` | 0 to ∞; default `0` |

### `conveyorZone`

| Field | Type | Notes |
|---|---|---|
| `width` | `double` | 0 to ∞; default `64` |
| `height` | `double` | 0 to ∞; default `16` |
| `speedX` | `double` | default `60` |
| `speedY` | `double` | default `0` |

### `teleporter`

| Field | Type | Notes |
|---|---|---|
| `width` | `double` | 0 to ∞; default `32` |
| `height` | `double` | 0 to ∞; default `32` |
| `targetX` | `double` | default `0` |
| `targetY` | `double` | default `0` |
| `targetEntity` | `int` | may be null |
| `cooldown` | `double` | 0 to ∞; default `0.5` |

### `sprite`

| Field | Type | Notes |
|---|---|---|
| `atlasId` | `string` | required |
| `region` | `string` | required |
| `rotation` | `double` | default `0` |
| `scaleX` | `double` | default `1` |
| `scaleY` | `double` | default `1` |
| `screenSpace` | `bool` | default `false` |
| `offsetX` | `double` | default `0` |
| `offsetY` | `double` | default `0` |
| `clipTop` | `double` | default `0` |
| `clipBottom` | `double` | default `1` |
| `zIndex` | `int` | default `0` |
| `normalAtlasId` | `string` | may be null |
| `tintArgb` | `int` | may be null |

### `hitFlash`

| Field | Type | Notes |
|---|---|---|
| `remaining` | `double` | 0 to ∞; default `0` |
| `tintArgb` | `int` | default `4294914867` |

### `animationState`

| Field | Type | Notes |
|---|---|---|
| `clip` | `object` | required |
| `frameIndex` | `int` | 0 to ∞; default `0` |
| `elapsed` | `double` | 0 to ∞; default `0` |
| `playing` | `bool` | default `true` |
| `crossfadeSeconds` | `double` | 0 to ∞; default `0` |

### `spriteStates`

| Field | Type | Notes |
|---|---|---|
| `clips` | `object` | required; map values `object` |
| `current` | `string` | default `idle` |
| `restState` | `string` | default `idle` |
| `holdStates` | `list` |  |

### `oneShotFx`

A marker: present or absent, no fields.

### `inputState`

| Field | Type | Notes |
|---|---|---|
| `pressed` | `list` |  |
| `axes` | `object` | map values `double` |

### `parallaxLayer`

| Field | Type | Notes |
|---|---|---|
| `atlasId` | `string` | required |
| `region` | `string` | required |
| `scrollFactorX` | `double` | default `0.5` |
| `scrollFactorY` | `double` | default `0` |
| `tileX` | `bool` | default `true` |
| `tileY` | `bool` | default `false` |
| `fitHeight` | `bool` | default `false` |
| `zIndex` | `int` | default `0` |

### `text`

| Field | Type | Notes |
|---|---|---|
| `text` | `string` | required |
| `fontSize` | `double` | 1 to ∞; default `16` |
| `colorArgb` | `int` | default `4294967295` |
| `align` | `enumeration` | one of `left`, `center`, `right`; default `center` |
| `screenSpace` | `bool` | default `false` |
| `zIndex` | `int` | default `0` |
| `maxWidth` | `double` | may be null; 0 to ∞ |
| `textScale` | `double` | 0 to ∞; default `1` |
| `alpha` | `double` | 0 to 1; default `1` |
| `rtl` | `bool` | may be null |
| `fontFamily` | `string` | may be null |
| `shadowArgb` | `int` | may be null |

### `hudBar`

| Field | Type | Notes |
|---|---|---|
| `value` | `double` | required; 0 to ∞ |
| `maxValue` | `double` | required; 0 to ∞ |
| `width` | `double` | 0 to ∞; default `100` |
| `height` | `double` | 0 to ∞; default `12` |
| `fillColorArgb` | `int` | default `4283300428` |
| `backgroundColorArgb` | `int` | default `2147483648` |
| `screenSpace` | `bool` | default `true` |
| `zIndex` | `int` | default `0` |

### `shape`

| Field | Type | Notes |
|---|---|---|
| `kind` | `enumeration` | one of `circle`, `roundedRect`, `ring`; default `circle` |
| `width` | `double` | 0 to ∞; default `40` |
| `height` | `double` | 0 to ∞; default `40` |
| `cornerRadius` | `double` | 0 to ∞; default `0` |
| `rotation` | `double` | default `0` |
| `strokeWidth` | `double` | 0 to ∞; default `0` |
| `colorArgb` | `int` | default `4294967295` |
| `dashLength` | `double` | 0 to ∞; default `0` |
| `gapLength` | `double` | 0 to ∞; default `0` |
| `screenSpace` | `bool` | default `false` |
| `alpha` | `double` | 0 to 1; default `1` |
| `zIndex` | `int` | default `0` |

### `nineSliceSprite`

| Field | Type | Notes |
|---|---|---|
| `atlasId` | `string` | required |
| `region` | `string` | required |
| `width` | `double` | required; 0 to ∞ |
| `height` | `double` | required; 0 to ∞ |
| `insetLeft` | `double` | required; 0 to ∞ |
| `insetTop` | `double` | required; 0 to ∞ |
| `insetRight` | `double` | required; 0 to ∞ |
| `insetBottom` | `double` | required; 0 to ∞ |
| `zIndex` | `int` | default `0` |

### `animationTransition`

| Field | Type | Notes |
|---|---|---|
| `atlasId` | `string` | required |
| `region` | `string` | required |
| `scaleX` | `double` | default `1` |
| `scaleY` | `double` | default `1` |
| `rotation` | `double` | default `0` |
| `zIndex` | `int` | default `0` |
| `remainingSeconds` | `double` | required; 0 to ∞ |
| `totalSeconds` | `double` | required; 0 to ∞ |

### `light2d`

| Field | Type | Notes |
|---|---|---|
| `radius` | `double` | 0 to ∞; default `100` |
| `intensity` | `double` | 0 to ∞; default `1` |
| `colorArgb` | `int` | default `16777215` |
| `coneAngle` | `double` | may be null; 0 to ∞ |
| `coneDirection` | `double` | default `0` |
| `castsShadows` | `bool` | default `false` |
| `blockOneWayPlatforms` | `bool` | default `false` |
| `flickerSpeed` | `double` | 0 to ∞; default `0` |
| `flickerAmount` | `double` | 0 to ∞; default `0.3` |
| `flickerAffectsRadius` | `bool` | default `true` |
| `baseIntensity` | `double` | may be null; 0 to ∞ |
| `baseRadius` | `double` | may be null; 0 to ∞ |
| `flickerElapsed` | `double` | 0 to ∞; default `0` |
| `shadowRayCount` | `int` | 1 to ∞; default `48` |
| `shadowSmoothingSeconds` | `double` | 0 to ∞; default `0` |
| `shadowEdgeSoftness` | `double` | 0 to ∞; default `8` |
| `minZIndex` | `int` | may be null |
| `maxZIndex` | `int` | may be null |
| `cacheShadowGeometry` | `bool` | default `false` |
| `overbrightIntensity` | `double` | 0 to ∞; default `0` |
| `openAirFalloffScale` | `double` | 0 to ∞; default `1` |
| `useGpuShadows` | `bool` | default `false` |

### `backdropBlur`

| Field | Type | Notes |
|---|---|---|
| `sigma` | `double` | 0 to ∞; default `0` |
| `belowZIndex` | `int` | required |

### `shaderEffect`

| Field | Type | Notes |
|---|---|---|
| `kind` | `enumeration` | one of `portal`, `glow`, `shine`; default `portal` |
| `shaderAsset` | `string` |  |
| `width` | `double` | required; 0 to ∞ |
| `height` | `double` | required; 0 to ∞ |
| `rotation` | `double` | default `0` |
| `zIndex` | `int` | default `0` |
| `speed` | `double` | 0 to ∞; default `1` |
| `images` | `list` |  |
| `blur` | `double` | 0 to ∞; default `0.03` |
| `detail` | `double` | 1 to ∞; default `30` |
| `rimGlow` | `double` | 0 to ∞; default `1` |
| `saturation` | `double` | 0 to ∞; default `1` |
| `border` | `double` | 0 to ∞; default `0` |
| `intensity` | `double` | 0 to ∞; default `0.5` |
| `period` | `double` | 0 to ∞; default `5` |
| `rimArgb` | `int` | default `4290068492` |
| `armArgb` | `int` | default `4294952253` |
| `coreArgb` | `int` | default `4294963640` |
| `params` | `list` |  |

### `screenTint`

| Field | Type | Notes |
|---|---|---|
| `colorArgb` | `int` | required |

### `staticTileMapCache`

| Field | Type | Notes |
|---|---|---|
| `chunkSizeCells` | `int` | 1 to 64; default `8` |
| `revision` | `int` | 0 to ∞; default `0` |

### `clipShape`

| Field | Type | Notes |
|---|---|---|
| `isCircle` | `bool` | default `true` |
| `radius` | `double` | 0 to ∞; default `100` |
| `width` | `double` | 0 to ∞; default `200` |
| `height` | `double` | 0 to ∞; default `200` |
| `mode` | `enumeration` | one of `reveal`, `cutout`; default `reveal` |
| `softness` | `double` | 0 to ∞; default `0` |

### `playerOptions`

| Field | Type | Notes |
|---|---|---|
| `masterVolume` | `double` | 0 to 1 |
| `musicVolume` | `double` | 0 to 1 |
| `sfxVolume` | `double` | 0 to 1 |
| `controlScheme` | `string` |  |
| `keyboardBindings` | `object` | map values `int` |
| `gamepadBindings` | `object` | map values `int` |
| `touchBindings` | `object` | map values `string` |
| `textScale` | `double` | 0 to ∞ |
| `highContrast` | `bool` |  |
| `colorblindMode` | `string` |  |
| `reduceMotion` | `bool` |  |
| `screenShakeIntensity` | `double` | 0 to ∞ |
| `dialogueSpeed` | `double` | 0 to ∞ |
| `locale` | `string` |  |
| `showFpsOverlay` | `bool` |  |
| `custom` | `object` |  |

### `sceneTransition`

| Field | Type | Notes |
|---|---|---|
| `config` | `object` | required |
| `covering` | `bool` |  |
| `progress` | `double` | 0 to 1 |
| `isRunning` | `bool` |  |
| `isComplete` | `bool` |  |

### `selectionMarker`

| Field | Type | Notes |
|---|---|---|
| `owner` | `int` | required; 0 to ∞ |

### `gravity`

| Field | Type | Notes |
|---|---|---|
| `scale` | `double` | 0 to ∞; default `1` |
| `fallMultiplier` | `double` | 0 to ∞; default `1` |

### `platformBody`

| Field | Type | Notes |
|---|---|---|
| `width` | `double` | required; 0 to ∞ |
| `height` | `double` | required; 0 to ∞ |
| `oneWay` | `bool` | default `false` |

### `platformerController`

| Field | Type | Notes |
|---|---|---|
| `grounded` | `bool` | default `false` |
| `jumpSpeed` | `double` | 0 to ∞; default `300` |
| `jumpRequested` | `bool` |  |
| `coyoteTimeSeconds` | `double` | 0 to ∞ |
| `jumpBufferSeconds` | `double` | 0 to ∞ |
| `maxAirJumps` | `int` | 0 to ∞ |
| `wallJumpPushSpeed` | `double` | 0 to ∞ |
| `wallSlideMaxFallSpeed` | `double` | may be null; 0 to ∞ |
| `dashSpeed` | `double` | 0 to ∞ |
| `dashDurationSeconds` | `double` | 0 to ∞ |
| `jumpCutMultiplier` | `double` | 0 to ∞ |
| `timeSinceGrounded` | `double` | 0 to ∞ |
| `timeSinceJumpPressed` | `double` | 0 to ∞ |
| `airJumpsUsed` | `int` | 0 to ∞ |
| `touchingWallLeft` | `bool` |  |
| `touchingWallRight` | `bool` |  |
| `dashRequested` | `bool` |  |
| `dashTimeRemaining` | `double` | 0 to ∞ |
| `dashUsed` | `bool` |  |
| `jumpHeldLastTick` | `bool` |  |
| `hitstunSeconds` | `double` | 0 to ∞ |
| `facingSign` | `double` |  |
| `climbSpeed` | `double` | 0 to ∞ |
| `onLadder` | `bool` |  |
| `groundFriction` | `double` | 0 to ∞ |
| `ledgeGrabEnabled` | `bool` |  |
| `ledgeGrabbing` | `bool` |  |
| `ledgeMantleTargetX` | `double` |  |
| `ledgeMantleTargetY` | `double` |  |
| `inWater` | `bool` |  |

### `movementAnimationSet`

| Field | Type | Notes |
|---|---|---|
| `idle` | `object` | required |
| `walk` | `object` | required |
| `jump` | `object` | may be null |
| `moveThreshold` | `double` | 0 to ∞ |

### `jumpAnimationSet`

| Field | Type | Notes |
|---|---|---|
| `start` | `object` | required |
| `rising` | `object` | required |
| `peak` | `object` | required |
| `falling` | `object` | required |
| `landing` | `object` | required |
| `completed` | `object` | required |
| `peakVelocityThreshold` | `double` | 0 to ∞ |
| `startHoldSeconds` | `double` | 0 to ∞ |
| `landingHoldSeconds` | `double` | 0 to ∞ |
| `completedHoldSeconds` | `double` | 0 to ∞ |
| `moveInterruptThreshold` | `double` | 0 to ∞ |

### `jumpAnimationPhaseState`

| Field | Type | Notes |
|---|---|---|
| `elapsed` | `double` | 0 to ∞ |

### `health`

| Field | Type | Notes |
|---|---|---|
| `current` | `double` | required; 0 to ∞ |
| `max` | `double` | required; 1 to ∞ |
| `invincibleSeconds` | `double` | 0 to ∞ |
| `isGuarding` | `bool` | default `false` |
| `guardDamageReduction` | `double` | 0 to 1; default `1` |
| `stability` | `double` | 0 to ∞ |
| `maxStability` | `double` | 0 to ∞ |
| `guardBreakStunSeconds` | `double` | 0 to ∞ |
| `guardBreakTimer` | `double` | 0 to ∞ |
| `stabilityRegenPerSecond` | `double` | 0 to ∞ |

### `checkpoint`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `activated` | `bool` | default `false` |

### `lastCheckpoint`

| Field | Type | Notes |
|---|---|---|
| `x` | `double` | required |
| `y` | `double` | required |

### `projectile`

| Field | Type | Notes |
|---|---|---|
| `damage` | `double` | required; 0 to ∞ |
| `lifetimeSeconds` | `double` | 0 to ∞ |
| `elapsed` | `double` | 0 to ∞ |
| `owner` | `int` | may be null |

### `healthHudLink`

| Field | Type | Notes |
|---|---|---|
| `source` | `int` | required |

### `waterZone`

| Field | Type | Notes |
|---|---|---|
| `width` | `double` | required; 0 to ∞ |
| `height` | `double` | required; 0 to ∞ |
| `maxFallSpeed` | `double` | 0 to ∞ |
| `swimUpSpeed` | `double` | 0 to ∞ |

### `weapon`

| Field | Type | Notes |
|---|---|---|
| `kind` | `enumeration` | one of `melee`, `ranged`; default `melee` |
| `damage` | `double` | 0 to ∞ |
| `cooldownSeconds` | `double` | 0 to ∞ |
| `cooldownRemaining` | `double` | 0 to ∞ |
| `meleeRange` | `double` | 0 to ∞ |
| `meleeRadius` | `double` | 0 to ∞ |
| `meleeDurationSeconds` | `double` | 0 to ∞ |
| `meleeHitboxFromAnimation` | `bool` | default `false` |
| `projectileSpeed` | `double` | 0 to ∞ |
| `projectileRadius` | `double` | 0 to ∞ |
| `projectileLifetimeSeconds` | `double` | 0 to ∞ |
| `comboCount` | `int` | 0 to ∞ |
| `comboWindowSeconds` | `double` | 0 to ∞ |
| `comboTimer` | `double` | 0 to ∞ |
| `currentComboStep` | `int` | 0 to ∞ |
| `comboDamageMultipliers` | `list` | may be null |
| `comboCooldowns` | `list` | may be null |
| `comboMeleeRanges` | `list` | may be null |
| `comboMeleeRadii` | `list` | may be null |
| `comboMeleeDurations` | `list` | may be null |
| `atlasId` | `string` | may be null |
| `spriteRegion` | `string` | may be null |

### `enemyCombat`

| Field | Type | Notes |
|---|---|---|
| `state` | `enumeration` | one of `idle`, `patrol`, `alert`, `approach`, `telegraph`, `attack`, `recovery`, `reposition`, `stagger`, `guard`, `retreat` |
| `stateTimer` | `double` | 0 to ∞ |
| `target` | `int` | may be null |
| `detectionRange` | `double` | 0 to ∞ |
| `engageRange` | `double` | 0 to ∞ |
| `attackRange` | `double` | 0 to ∞ |
| `telegraphDuration` | `double` | 0 to ∞ |
| `attackDuration` | `double` | 0 to ∞ |
| `recoveryDuration` | `double` | 0 to ∞ |
| `repositionDuration` | `double` | 0 to ∞ |
| `staggerDuration` | `double` | 0 to ∞ |
| `guardDuration` | `double` | 0 to ∞ |
| `retreatHealthFraction` | `double` | 0 to 1 |
| `approachSpeed` | `double` | 0 to ∞ |
| `repositionSpeed` | `double` | 0 to ∞ |
| `retreatSpeed` | `double` | 0 to ∞ |
| `patrolSpeed` | `double` | 0 to ∞ |
| `patrolMinX` | `double` | may be null |
| `patrolMaxX` | `double` | may be null |

### `parry`

| Field | Type | Notes |
|---|---|---|
| `parryTimer` | `double` | 0 to ∞ |
| `parryCooldownTimer` | `double` | 0 to ∞ |
| `parryWindowSeconds` | `double` | 0 to ∞ |
| `parryStunSeconds` | `double` | 0 to ∞ |
| `parryCooldownSeconds` | `double` | 0 to ∞ |

### `generator`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `owned` | `int` | 0 to ∞ |
| `maxOwned` | `int` | may be null; 1 to ∞ |
| `costResource` | `string` |  |
| `cost` | `object` | required; `type` variants: `geometric`: `base` (string, required), `growth` (double, required, min 1); `linear`: `base` (string, required), `step` (string, required); `table`: `prices` (list, required, items string, min items 1), `tailGrowth` (double, may be null, min 1, default 1) |
| `output` | `object` | map values `string` |
| `requires` | `list` |  |
| `milestones` | `list` |  |

### `upgrade`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `cost` | `object` | map values `string` |
| `target` | `string` |  |
| `multiplier` | `string` |  |
| `bonusPerOwned` | `string` | may be null |
| `synergyOf` | `string` | may be null |
| `purchased` | `bool` |  |
| `requires` | `list` |  |

### `idleModifiers`

| Field | Type | Notes |
|---|---|---|
| `additive` | `object` | map values `string` |
| `multiplicative` | `object` | map values `string` |

### `idleStats`

| Field | Type | Notes |
|---|---|---|
| `runEarned` | `object` | map values `string` |
| `lifetimeEarned` | `object` | map values `string` |
| `prestigeCount` | `int` | 0 to ∞ |
| `taps` | `int` | 0 to ∞ |
| `secondsPlayed` | `double` | 0 to ∞ |
| `eventCounts` | `object` | map values `int` |

### `prestigeRule`

| Field | Type | Notes |
|---|---|---|
| `currency` | `string` | required |
| `basedOn` | `string` | required |
| `divisor` | `string` |  |
| `exponent` | `double` | 0 to ∞ |
| `bonusPerUnit` | `double` | 0 to ∞ |
| `startingAmounts` | `object` | map values `string` |
| `keepUpgrades` | `bool` |  |
| `keepGenerators` | `list` |  |
| `id` | `string` |  |
| `resetsCurrencies` | `list` |  |

### `achievement`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `stat` | `string` | required |
| `atLeast` | `string` | required |
| `reward` | `string` |  |
| `unlocked` | `bool` |  |

### `researchNode`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `cost` | `object` | map values `string` |
| `requires` | `list` |  |
| `unlocks` | `list` |  |
| `purchased` | `bool` |  |

### `timeWarpOffer`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `seconds` | `int` | required; 1 to ∞ |
| `cost` | `object` | map values `string` |

### `seasonPass`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `xpStat` | `string` | required |
| `tiers` | `list` |  |
| `claimed` | `int` | 0 to ∞ |

### `boost`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `multiplier` | `string` | required |
| `remaining` | `double` | required; 0 to ∞ |

### `goldenEvents`

| Field | Type | Notes |
|---|---|---|
| `meanInterval` | `double` | required; 1 to ∞ |
| `lifetime` | `double` | required; 0 to ∞ |
| `rewards` | `list` | required |
| `countdown` | `double` |  |
| `offered` | `int` | may be null; 0 to ∞ |
| `offerRemaining` | `double` | 0 to ∞ |

### `autoBuyer`

| Field | Type | Notes |
|---|---|---|
| `enabled` | `bool` |  |
| `intervalSeconds` | `double` | 0.01 to ∞ |
| `mainResource` | `string` |  |
| `maxPerRun` | `int` | 1 to ∞ |
| `elapsed` | `double` | 0 to ∞ |

### `challenge`

| Field | Type | Notes |
|---|---|---|
| `id` | `string` | required |
| `name` | `string` | may be null |
| `rules` | `list` |  |
| `goalStat` | `string` | required |
| `goalAtLeast` | `string` | required |
| `reward` | `string` |  |
| `active` | `bool` |  |
| `completed` | `bool` |  |

### `combatRole`

| Field | Type | Notes |
|---|---|---|
| `side` | `enumeration` | required; one of `hero`, `enemy` |

### `enemyPowers`

| Field | Type | Notes |
|---|---|---|
| `rageBelowHp` | `double` | 0 to 1; default `0` |
| `rageAttackSpeed` | `double` | 0 to ∞; default `1` |
| `rageAttack` | `double` | 0 to ∞; default `1` |
| `dodge` | `double` | 0 to 1; default `0` |
| `firstStrike` | `double` | 0 to ∞; default `1` |
| `firstStrikeUsed` | `bool` | default `false` |
| `bleedFraction` | `double` | 0 to ∞; default `0` |
| `bleedSeconds` | `double` | 0 to ∞; default `0` |
| `poisonFraction` | `double` | 0 to ∞; default `0` |
| `poisonSeconds` | `double` | 0 to ∞; default `0` |
| `poisonMaxStacks` | `int` | 1 to ∞; default `1` |
| `stunChance` | `double` | 0 to 1; default `0` |
| `stunSeconds` | `double` | 0 to ∞; default `0` |
| `volleyEvery` | `int` | 0 to ∞; default `0` |
| `volleyArrows` | `int` | 0 to ∞; default `0` |
| `volleyDamage` | `double` | 0 to ∞; default `1` |
| `attacksMade` | `int` | 0 to ∞; default `0` |

### `combatStats`

| Field | Type | Notes |
|---|---|---|
| `maxHp` | `double` | required; 0 to ∞ |
| `attack` | `double` | required; 0 to ∞ |
| `attackSpeed` | `double` | required; 0 to ∞ |
| `armor` | `double` | required; 0 to ∞ |
| `cooldown` | `double` | 0 to ∞; default `0` |
| `critChance` | `double` | 0 to 1; default `0` |
| `critMultiplier` | `double` | 0 to ∞; default `1.5` |

### `conditions`

| Field | Type | Notes |
|---|---|---|
| `active` | `list` |  |

### `hitRecoil`

| Field | Type | Notes |
|---|---|---|
| `direction` | `double` | required; -1 to 1 |
| `amplitude` | `double` | required; 0 to ∞ |
| `life` | `double` | required; 0 to ∞ |
| `age` | `double` | 0 to ∞; default `0` |

### `screenFlash`

| Field | Type | Notes |
|---|---|---|
| `rgb` | `int` | required; 0 to 16777215 |
| `peak` | `double` | required; 0 to 1 |
| `life` | `double` | required; 0 to ∞ |
| `age` | `double` | 0 to ∞; default `0` |

### `windupTint`

| Field | Type | Notes |
|---|---|---|
| `remaining` | `double` | required; 0 to ∞ |
| `tintArgb` | `int` | required |

### `damageNumber`

| Field | Type | Notes |
|---|---|---|
| `life` | `double` | required; 0 to ∞ |
| `riseSpeed` | `double` | required |
| `colorArgb` | `int` | required |
| `popScale` | `double` | 0 to ∞; default `1` |
| `popSeconds` | `double` | 0 to ∞; default `0.15` |
| `driftX` | `double` | default `0` |
| `age` | `double` | 0 to ∞; default `0` |

### `factoryTrackNode`

| Field | Type | Notes |
|---|---|---|
| `nodeId` | `string` | required |
| `kind` | `enumeration` | required; one of `spawn`, `belt`, `switch`, `splitter`, `station`, `reject` |
| `outgoingNodeIds` | `list` | required |
| `travelSeconds` | `double` | 0 to ∞; default `0.5` |

### `factoryRouteSwitch`

| Field | Type | Notes |
|---|---|---|
| `routeIndex` | `int` | 0 to ∞; default `0` |
| `lockSeconds` | `double` | 0 to ∞; default `0.18` |
| `lockRemainingSeconds` | `double` | 0 to ∞; default `0` |

### `factoryPart`

| Field | Type | Notes |
|---|---|---|
| `partKind` | `string` | required |
| `currentNodeId` | `string` | required |
| `edgeProgressSeconds` | `double` | 0 to ∞; default `0` |
| `speedMultiplier` | `double` | 0 to ∞; default `1` |
| `selectedNextNodeId` | `string` | may be null |

### `factoryPartSpawner`

| Field | Type | Notes |
|---|---|---|
| `partKinds` | `list` | required |
| `spawnNodeId` | `string` | required |
| `intervalSeconds` | `double` | 0 to ∞; default `1.5` |
| `elapsedSeconds` | `double` | 0 to ∞; default `0` |
| `nextPartIndex` | `int` | 0 to ∞; default `0` |
| `active` | `bool` | default `true` |

### `robotAssemblyStation`

| Field | Type | Notes |
|---|---|---|
| `robotKind` | `string` | required |
| `recipe` | `object` | required; map values `int` |
| `inventory` | `object` | default `{}`; map values `int` |
| `assemblySeconds` | `double` | 0 to ∞; default `0.75` |
| `assemblyProgressSeconds` | `double` | 0 to ∞; default `0` |
| `scrapPerBot` | `int` | 0 to ∞; default `10` |
| `botsCompleted` | `int` | 0 to ∞; default `0` |

### `factoryWaveState`

| Field | Type | Notes |
|---|---|---|
| `botQuota` | `int` | required; 1 to ∞ |
| `botsAssembled` | `int` | 0 to ∞; default `0` |
| `efficiency` | `double` | 0 to 100; default `100` |
| `combo` | `int` | 0 to ∞; default `0` |
| `scrap` | `int` | 0 to ∞; default `0` |
| `ended` | `bool` | default `false` |

### `factoryGlitch`

| Field | Type | Notes |
|---|---|---|
| `kind` | `enumeration` | required; one of `jammedRoller`, `sparkingWire`, `overheatedBot` |
| `remainingSeconds` | `double` | required; 0 to ∞ |
| `efficiencyDrainPerSecond` | `double` | 0 to ∞; default `0` |

### `factoryGlitchDirector`

| Field | Type | Notes |
|---|---|---|
| `eligibleNodeIds` | `list` | required |
| `maxConcurrent` | `int` | 0 to ∞; default `1` |
| `cooldownSeconds` | `double` | 0 to ∞; default `12` |
| `glitchDurationSeconds` | `double` | 0 to ∞; default `8` |
| `efficiencyDrainPerSecond` | `double` | 0 to ∞; default `2` |
| `elapsedSeconds` | `double` | 0 to ∞; default `0` |
| `active` | `bool` | default `true` |

### `factorySurgeDirector`

| Field | Type | Notes |
|---|---|---|
| `intervalSeconds` | `double` | 0 to ∞; default `20` |
| `durationSeconds` | `double` | 0 to ∞; default `6` |
| `speedMultiplier` | `double` | 0 to ∞; default `1.5` |
| `scrapBonusPerBot` | `int` | 0 to ∞; default `5` |
| `secondsUntilSurge` | `double` | 0 to ∞; default `20` |
| `remainingSeconds` | `double` | 0 to ∞; default `0` |
| `active` | `bool` | default `true` |

### `factoryUpgradeProgression`

| Field | Type | Notes |
|---|---|---|
| `scrapBalance` | `int` | 0 to ∞; default `0` |
| `levels` | `object` | default `{}`; map values `int` |

''',

  'getting-started.md': '''# Getting started

From nothing to a running game in about five minutes.

> Just want the engine API in the fewest lines? [Writing games with less code](concepts/authoring.md) is the shortest tour; `GameBuilder.create` sets up a simulation in one call.

```mermaid
flowchart LR
    A[Install CLI] --> B[zarvan create] --> C[flutter run] --> D[Edit data / Dart]
    D --> E[MCP / CLI ops: lint · validate · simulate]
```

## Prerequisites

| Need | Version | Check |
|---|---|---|
| Flutter SDK (includes Dart) | Dart `^3.9.0` | `flutter --version` |
| Git | any recent | `git --version` |

Git matters because projects depend on the engine through a git dependency,
not pub.dev ([why](#why-a-git-dependency)).

## 1. Install the CLI

```bash
dart pub global activate --source git \\
  https://github.com/arashrasoulzadeh/zarvan.git \\
  --git-path packages/zarvan_tools
```

`zarvan` is now on your `PATH` (add `~/.pub-cache/bin` if the command
prints a warning).

## 2. Pick a starter and create it

=== "Platformer"

    ```bash
    zarvan create my_game
    ```

    A player, solid ground, patrol enemy, coin, health bar, keyboard and
    on-screen controls. Continue with [Tutorial 1](tutorials/01-hello-world.md).

=== "Top-down"

    ```bash
    zarvan create my_topdown --template topdown_game
    ```

    Four-direction movement and pickups. Continue with [Tutorial 7](tutorials/07-top-down-game.md).

=== "Turn-based strategy"

    ```bash
    zarvan create my_war --template strategy_game
    ```

    An 8×8 skirmish against an AI; map and units in
    `assets/levels/skirmish.level.json` (editable via `level.*` /
    `strategy.simulate_turns`). Continue with
    [Tutorial 2](tutorials/02-turn-based-strategy.md).

=== "Idle / incremental"

    ```bash
    zarvan create bakery --template idle_game
    ```

    Generators, upgrades, prestige, challenges, golden offers and offline
    catch-up — the economy is one JSON file. Continue with
    [Tutorial 5](tutorials/05-idle-game.md).

For quiz content there is no dedicated starter yet; use [Tutorial 8](tutorials/08-quiz-game.md) and `zarvan_gameplay`.

Then, for a generated starter:

```bash
cd my_game          # or my_topdown / my_war / bakery
flutter run         # pick a device, or: flutter run -d chrome
```

## 3. What you got

```text
my_game/
├── lib/main.dart            Game subclass, first Scene, runGame()
├── assets/
│   ├── game_config.json     world size, orientation, background colour
│   └── levels/main.level.json   (platformer) the starting level, as data
├── test/widget_test.dart    boots the game and finds the EngineView
└── pubspec.yaml             engine packages as git dependencies
```

### The shape of `main.dart`

```dart
class MyGame extends Game {
  @override
  GameConfig get config => _config;            // loaded from game_config.json

  @override
  Scene createInitialScene() => MainScene();
}

class MainScene extends Scene {
  @override
  Future<void> populate(
    World world, SceneController scenes, GameState state,
  ) async {
    // Core + Flutter components are already registered by GameRunner.
    world.addSystem(MovementSystem());
    final player = world.spawn();
    world.setComponent(player, Position(100, 100));
    world.setComponent(player, Velocity(0, 0));
  }
}

void main() => runGame(MyGame());
```

| Piece | Role |
|---|---|
| `Game` | App-level config, input controller, first scene. |
| `Scene` | One screen. Owns a fresh `World`; `populate` fills it, `loadAssets` loads sprites, `handleTap` receives taps. |
| `GameState` | Survives scene switches (score, unlocks). |
| `runGame` | Starts the Flutter shell. |

New to `World`, `spawn` and `componentsOf`? Read the [ECS guide](concepts/ecs.md).

## 4. Keep going

| Next | Why |
|---|---|
| [Tutorials](tutorials/README.md) | Build a platformer, a strategy game, or an agent-driven game. |
| [Tutorial 6 · Agent API](tutorials/06-agent-api.md) | MCP / REST / CLI: create → open → edit → validate → undo. |
| [Operations reference](reference/operations.md) | Every op (same on MCP, REST, JSON-RPC, CLI). |
| [Cheat sheet](reference/cheatsheet.md) | The calls you\'ll use most, on one page. |
| [FAQ](faq.md) | If something doesn\'t work. |

## Everyday commands

```bash
zarvan upgrade --ref main                     # move the engine pin forward
zarvan lint assets/levels/main.level.json     # validate a level (add --playable)
zarvan idle validate assets/idle_game.json    # idle definition check
zarvan strategy simulate-turns assets/levels/skirmish.level.json --turns 4
zarvan project problems --json               # from your game project
zarvan pack-assets --input art --output-image assets/packed/atlas.png
```

See the [CLI reference](reference/cli.md) and [transports](reference/transports.md) for MCP/REST.

Published docs (when `engine.docs` has no local `docs/`):
<https://meetarash.ir/zarvan/> (`engine.capabilities` → `docsUrl`).

## Why a git dependency?

The packages aren\'t on pub.dev yet (pre-1.0). A generated project depends on
`zarvan_core`, `zarvan_flutter` and the genre package (`zarvan_gameplay` or
`zarvan_gameplay`) through a **self-referencing git dependency** — same repo
URL and `ref` for each — rather than local `path:` entries. Pub treats a
resolved commit and a consumer\'s `ref: main` as different descriptions of the
same package and refuses to solve if they\'re mixed; the self-referencing form
avoids that. Don\'t hand-edit these to `path:`; use `zarvan upgrade`.
Details: the "Non-obvious constraints" section of
[CLAUDE.md](https://github.com/arashrasoulzadeh/zarvan/blob/main/CLAUDE.md).

## Working on the engine itself

```bash
git clone https://github.com/arashrasoulzadeh/zarvan.git
cd zarvan
(cd packages/zarvan_core && dart test)
(cd packages/zarvan_flutter && flutter test)
```

See [CONTRIBUTING](https://github.com/arashrasoulzadeh/zarvan/blob/main/CONTRIBUTING.md).
''',

  'tutorials/01-hello-world.md': '''# Tutorial: a tiny platformer

Builds up a minimal but real game — a player, solid ground, one patrol
enemy, one collectible, a health bar — using only public API. Follow
[getting-started.md](../getting-started.md) first to scaffold and run
`my_game`; this tutorial edits `lib/main.dart`.

Every snippet below is checked against current signatures in
`packages/zarvan_core/lib/src/` and `packages/zarvan_gameplay/lib/src/`.

## Step 1 — a `Game` and a `Scene`

```dart
import \'package:zarvan_core/zarvan_core.dart\';
import \'package:zarvan_flutter/zarvan_flutter.dart\' hide Text;
import \'package:zarvan_gameplay/platformer.dart\';

class MyGame extends Game {
  final input = InputController();
  // InputController() with no args uses InputController.defaultBindings():
  // arrow keys -> left/right/up/down, space -> jump. Pass a custom
  // Map<LogicalKeyboardKey, String> to `bindings:` for different keys.

  @override
  GameConfig get config => const GameConfig(worldWidth: 800, worldHeight: 480);

  @override
  InputController? createInputController() => input;

  @override
  Scene createInitialScene() => MainScene(input);
}

void main() => runGame(MyGame());
```

The `InputController` is created once by `Game` and handed to the
`Scene` explicitly — `Scene.populate` doesn\'t receive it implicitly,
so pass `input.state` (an `InputState`) into your `Scene`\'s
constructor, the same pattern `spawnPlayer` expects (`input:` takes an
`InputState`, not the `InputController` itself).

## Step 2 — register platformer components and spawn the player

```dart
class MainScene extends Scene {
  MainScene(this.input);
  final InputController input;
  late final EntityId player;
  final behaviors = BehaviorRegistry();

  @override
  Future<void> populate(
    World world, SceneController scenes, GameState state,
  ) async {
    registerPlatformerComponents(world);

    player = spawnPlayer(
      world,
      x: 100, y: 100,
      input: input.state,
      jumpSpeed: 480,
      maxHealth: 100,
    );

    installPlatformerSystems(world, player: player, behaviors: behaviors);
  }
}
```

`spawnPlayer` attaches `Position`/`Velocity`/`Collider`/`Gravity`/
`PlatformerController` and, because `maxHealth: 100` was passed, also
`Health` + a `LastCheckpoint` at the spawn point. `installPlatformerSystems`
wires gravity, jump, collision, input, animation, health-tick, and
attack systems in the one order that\'s actually correct — see
[concepts/platformer.md](../concepts/platformer.md) for why this
matters.

## Step 3 — solid ground: a `TileMap`

```dart
final tileMap = TileMap(
  tileWidth: 32, tileHeight: 32,
  cols: 25, rows: 15,
  tiles: List.generate(25 * 15, (i) => i >= 25 * 13 ? 1 : 0), // tile id 1 fills the bottom two rows
  solidTileIds: {1}, // tile id 1 is solid; 0 is empty/passable
);
final groundEntity = world.spawn();
world.setComponent(groundEntity, tileMap);
```

`TileMap` also supports `oneWayTileIds` (platforms you can jump up
through), `slopeUpLeftTileIds`/`slopeUpRightTileIds` (ramps), and
ladder/conveyor/friction tile sets — see
`packages/zarvan_core/README.md`\'s `TileMap` section before authoring a
real level; the sketch above only uses the minimum for one solid floor.

## Step 4 — one patrol enemy

```dart
behaviors.register(\'patrol\', PatrolBehavior(minX: 300, maxX: 500, speed: 60));

final enemy = spawnEnemy(
  world,
  x: 400, y: 400,
  behaviorId: \'patrol\',
  affectedByGravity: true,
  maxHealth: 20,
);
```

`spawnEnemy` attaches `AIState(\'patrol\')`, so `AISystem` (already
wired by `installPlatformerSystems` since `behaviors` was passed)
drives it via the registered `PatrolBehavior` every tick — see
[concepts/agent-api.md](../concepts/agent-api.md) for how that decision
loop works.

## Step 5 — a health bar

```dart
spawnHealthHudBar(world, source: player, x: 20, y: 20, width: 200, height: 20);
```

`HealthHudSystem` (already included in `installPlatformerSystems`)
keeps this bar\'s `HudBar.value`/`maxValue` synced from the player\'s
`Health` every tick — nothing else to wire up.

## Step 6 — one collectible

```dart
final coinId = world.spawn();
world.setComponent(coinId, Position(450, 380));
world.setComponent(coinId, Collider(8));
world.setComponent(coinId, Sprite(\'items\', \'coin\')); // if you have an atlas loaded

world.setComponent(player, Inventory({\'coin\': 0}));
dealPickupOnTouch(world, {coinId}, \'coin\');
```

`dealPickupOnTouch` wires a collision listener that calls
`collectItem` (adds to the player\'s `Inventory`, emits
`ItemCollectedEvent`) and destroys the coin entity by default.

## Step 7 — combat (optional)

Give the enemy a `Weapon` or let the player attack it — see
[concepts/platformer.md](../concepts/platformer.md)\'s Combat section
and `packages/zarvan_gameplay/README.md` for `Weapon`/`AttackSystem`
setup; it\'s deliberately left out of this base tutorial to keep it
focused, but every helper it needs (`damageEntity`,
`installProjectileDamage`) is already covered there.

## Run it

```bash
flutter run
```

You should see a player that falls onto solid ground, can move/jump
with the bound keys, an enemy pacing between x=300 and x=500, a health
bar in the top-left, and a coin that disappears (and increments
`Inventory`) on contact.

## Next

- [examples/](../examples/README.md) — smaller focused recipes (save/load, custom Behavior, more).
- [concepts/](../concepts/architecture.md) — the underlying model for everything used above.
''',

  'tutorials/02-turn-based-strategy.md': '''# Tutorial 2: a turn-based strategy skirmish

**You will build:** an 8×8 battlefield where you command two red units
against a computer-controlled blue army, with terrain that slows movement,
fog of war, and a victory message.

![The skirmish battlefield: grass, forest and mountain tiles, two red units bottom-left and two blue units top-right](../img/strategy-skirmish.png)

**Time:** about 30 minutes. **Prerequisite:** [Getting started](../getting-started.md).
Background reading, if you want it:
[Turn-based strategy concepts](../concepts/turn-based-strategy.md).

!!! tip "Skip the typing"
    `zarvan create my_war --template strategy_game` generates the skirmish
    already assembled: map and units in `assets/levels/skirmish.level.json`
    (edit with `level.*` or `strategy.simulate_turns`), systems and AI in
    `lib/main.dart`. This tutorial shows the same pieces so you can change them.

Every code block below is executed by
`packages/zarvan_gameplay/test/doc_examples_test.dart`, so what you read is
what runs.

## What you are making

```mermaid
flowchart LR
    You[You tap] -->|select + order| R[Red units]
    R -->|attack| B[Blue units]
    AI[AggressiveAI] -->|same submitOrder API| B
    B -->|attack| R
```

## Step 1 — a world and a grid

The *grid* is a `GridNavigator`: how big the board is and what it costs to
enter each cell. Start with every cell costing 1.

```dart
final world = World(width: 384, height: 384);
registerCoreComponents(world);
registerFlutterComponents(world);   // GameRunner does both for you inside a Scene

const cell = 48.0;                  // pixels per grid cell
final nav = GridNavigator(cols: 8, rows: 8, terrainCost: (col, row) => 1);
```

`terrainCost` returns the action points needed to *enter* a cell, or `null`
for a wall.

## Step 2 — install the systems

```dart
installStrategySystems(world, navigator: nav, cellSize: cell);
```

One call registers orders, turn handling, win detection, grid-to-pixel sync,
selection markers and combat, **in the order that works**. Printing
`world.systemOrder` shows
`[orders, turn, winCondition, gridToWorld, selectionMarkers]`.

## Step 3 — spawn two armies

```dart
final knight = spawnStrategyUnit(world,
    team: \'red\', col: 1, row: 6, cellSize: cell,
    maxHp: 12, attack: 5, actionPoints: 4);
final archer = spawnStrategyUnit(world,
    team: \'red\', col: 2, row: 6, cellSize: cell,
    attack: 3, actionPoints: 3);
final goblin = spawnStrategyUnit(world,
    team: \'blue\', col: 5, row: 2, cellSize: cell,
    maxHp: 8, attack: 2);
```

`spawnStrategyUnit` attaches `Team`, `GridPosition`, `Position`,
`ActionPoints`, `UnitStats` (and `Vision` / `Sprite` if you pass
`visionRange` / `atlasId` + `spriteRegion`). Defaults: 10 hp, 3 attack,
0 defense, 3 action points.

| Unit | Team | Cell | HP | Attack | Points |
|---|---|---|---|---|---|
| knight | red | (1, 6) | 12 | 5 | 4 |
| archer | red | (2, 6) | 10 | 3 | 3 |
| goblin | blue | (5, 2) | 8 | 2 | 3 |

## Step 4 — start the clock

```dart
startTurnBasedGame(world, [\'red\', \'blue\']);
```

!!! warning "Spawn first, then start"
    Starting the clock refills the first team\'s action points. A unit spawned
    afterwards begins with 0 points and can\'t act until its team\'s next turn.

Red moves first. `turnStateOf(world)!.activeTeam` is `\'red\'` and the knight
has 4 points.

## Step 5 — taps become orders

`GridTapController` turns a world-space tap into the right call:

```dart
final taps = GridTapController(cell);

taps.handleTap(world, const Offset(1.5 * cell, 6.5 * cell)); // tap the knight → selected
taps.handleTap(world, const Offset(1.5 * cell, 4.5 * cell)); // tap an empty cell → move order
world.step(1 / 60);                                          // the order executes
```

The knight walks two cells north, paying 1 point per cell, so it has 2 left.

Tapping an **enemy** issues an attack. The unit first walks into range:

```dart
taps.handleTap(world, const Offset(5.5 * cell, 2.5 * cell)); // tap the goblin
```

In a real game, put this in your scene:

```dart
@override
void handleTap(World world, SceneController scenes, Offset worldPosition) {
  taps.handleTap(world, worldPosition);
}
```

and give the player a way to pass the turn — the template uses a strip below
the grid:

```dart
if (worldPosition.dy >= 8 * cell) endTurn(world);
```

## Step 6 — terrain

Make some cells slow and some impassable using a `TileMap`:

```dart
const forest = 2, mountain = 3;
final map = TileMap(
  cols: 5, rows: 1, tileWidth: 48, tileHeight: 48,
  tiles: [0, forest, forest, mountain, 0],
  solidTileIds: {mountain},
);
final nav = GridNavigator.fromTileMap(map, terrainCosts: {forest: 3});
```

| Tile | Cost |
|---|---|
| `0` grass | 1 |
| `2` forest | 3 |
| `3` mountain | impassable |

Show the player where a unit can go with `reachable`:

```dart
final reach = nav.reachable(GridPosition(0, 0), 4);   // Map<(col,row), cost>
reach[(1, 0)];                                        // 3 — one forest cell
reach.containsKey((2, 0));                            // false — 3 + 3 > 4
```

Draw those cells as translucent rectangles: see
[Move-range overlay](../examples/move-range-overlay.md).

## Step 7 — an opponent

Pass a `TurnAI` for each computer-controlled team:

```dart
installStrategySystems(
  world,
  navigator: nav,
  cellSize: cell,
  aiTeams: {\'blue\': AggressiveAI()},
);
```

When blue\'s turn starts, `AggressiveAI` orders every unit that has action
points to attack the nearest enemy blue can see. The engine executes the
orders, then ends the turn by itself once nothing queued is affordable.

## Step 8 — react to what happens

Events are how your UI, sounds and score keep up. Subscribe once:

```dart
final log = <String>[];
world.events.on<UnitDamagedEvent>((e) => log.add(\'hit \${e.target} for \${e.amount}\'));
world.events.on<VictoryEvent>((e) => log.add(\'\${e.team} wins\'));
```

| Event | Use it for |
|---|---|
| `TurnStartedEvent` | "Your move" banner, clearing selection |
| `MovedEvent` | Footstep sounds |
| `UnitDamagedEvent` | Damage numbers, hit flash |
| `UnitDefeatedEvent` | Death animation |
| `VictoryEvent` | End screen |

## Step 9 — play a whole game headlessly

Because rules don\'t depend on Flutter, you can run the entire game in a test
or a script. Here red\'s hero attacks every round and blue\'s AI answers:

```dart
for (var round = 0; round < 10 && turnStateOf(world)!.winner == null; round++) {
  submitOrder(world, hero, AttackOrder(orc));
  world.step(1 / 60);                       // orders execute
  endTurn(world);
  for (var i = 0; i < 4; i++) {
    world.step(1 / 60);                     // AI plans, acts, hands the turn back
  }
}
// turnStateOf(world)!.winner == \'red\'
```

## Step 10 — fog of war

```dart
final walls = {(4, 3)};
installStrategySystems(
  world,
  navigator: nav,
  cellSize: cell,
  fog: true,
  blocksSight: (col, row) => walls.contains((col, row)),
);
spawnStrategyUnit(world, team: \'red\', col: 2, row: 3, cellSize: cell, visionRange: 4);
```

Now enemies behind the wall at (4, 3) are invisible to red, and so are
attacks against them. See the [fog recipe](../examples/fog-of-war.md).

## Checkpoint: what you should see

- Tapping a red unit shows a cyan bar under it.
- Tapping a free cell moves it, spending one point per step.
- Tapping a blue unit walks over and hits it for `attack − defense`.
- Passing the turn makes blue move toward you and attack.
- The last unit of a team dying shows the victory message and freezes input.

## Where to go next

- Write your own opponent: [Custom TurnAI](../examples/custom-turn-ai.md).
- Let an LLM or script play: [Tutorial 3](03-agent-driven-game.md).
- Persist a game: [Save and restore](../examples/save-restore-turn-game.md).
- Everything in one place: [Cheat sheet](../reference/cheatsheet.md).
''',

  'tutorials/05-idle-game.md': '''# 5 · An idle game in an afternoon

You will generate a cookie-clicker-style game, change its economy by editing one JSON file, check the pacing
without playing, and wire in the player-facing extras. No Dart is needed until you opt into automation.

## 1. Generate it

![The finished game](../img/idle-game.png)

```bash
zarvan create bakery --template idle_game
cd bakery
flutter run
```

You get a tap button, generators and upgrades, resource header, golden offers, prestige, challenges,
achievements, a stats card, durable saving (files on mobile/desktop, `localStorage` on web), and a
"while you were away" summary on both cold start and resume. The whole game is `assets/idle_game.json`.

## 2. Change the economy

Open `assets/idle_game.json`. Each generator has a price curve (`base` × `growth`^owned) and an output per
second. Add a new one after `mine`, and reward owning many of them with a milestone:

```json
{ "id": "factory", "name": "Factory",
  "cost": { "type": "geometric", "base": "130000", "growth": 1.15 },
  "output": { "coins": "260" },
  "milestones": [ { "owned": 25, "multiplier": "2" }, { "owned": 50, "multiplier": "2" } ] }
```

Prices can also be a hand-written table for the first few copies:
`{ "type": "table", "prices": ["10", "25", "60"], "tailGrowth": 1.2 }`.

Validate without launching the app:

```bash
zarvan idle validate assets/idle_game.json
```

Mistakes are reported with the path to them (`generators[4].cost.growth must be a number >= 1`).

## 3. Check the pacing without playing

```bash
zarvan idle simulate assets/idle_game.json --days 2 --prestige-at 2
```

It prints when income passes each power of ten, when it prestiges or clears challenges, and whether the design
stalls. The same simulator is pinned as a golden in the engine\'s tests, so any change in pacing becomes a
visible diff.

## 4. Extras already in the template

- **Offline earnings:** `"offline": { "capHours": 8, "efficiency": 0.5 }` — `OfflineSummaryDialog` on return,
  with an `onDouble` stub for a rewarded-ad 2× (`IdleSession.doubleOffline`).
- **Prestige layers and achievements:** Progress tab (one `PrestigePanel` per layer, `AchievementList`).
- **Challenges:** `"challenges"` in the JSON + `ChallengePanel` on Progress.
- **Auto-buyer:** `"autoBuyer"` + `AutoBuySystem` + offline `whileAway` that calls `runAutoBuyer`.
- **Synergy upgrades:** e.g. `"bonusPerOwned": "0.01", "synergyOf": "grandma"` on a farm upgrade.
- **Golden offers:** `"golden"` block + `GoldenEventSystem` + `GoldenOffer` (tap quickly when it appears).
- **Save codes + number format:** Settings tab (`SaveCodePanel`; format/decimal mark persist via `PlayerOptions`).
- **Return reminder:** `LogReturnNotifier` prints schedule/cancel — swap for a real notification plugin.

Read the [idle games guide](../concepts/idle-games.md) for how each piece works (prestige layers, cloud save,
analytics, trust model).
''',

  'tutorials/06-agent-api.md': '''# 6 · Drive the engine from an AI agent (MCP, REST, CLI)

Everything the studio and the CLI can do to a project is also an **operation** an agent can call: build a level, validate
it, step the world, undo a mistake. One registry, four doors:

| Door | Use it for |
|---|---|
| `zarvan <group> <verb>` | scripts, CI, humans in a terminal |
| MCP tools (`zarvan_tools`, stdio or HTTP) | Claude Desktop, Claude Code and other MCP clients |
| REST `POST /v1/<group>/<verb>` | your own services |
| JSON-RPC `POST /rpc` | batches, typed clients |

The full list, with every parameter, is the generated [operations reference](../reference/operations.md).

## 1. Start the server

From a checkout of the engine repo:

```bash
cd packages/zarvan_tools
dart run bin/zarvan_tools.dart --project /path/to/your/game
```

That speaks MCP over stdio, which is what MCP clients launch. To use it from Claude Desktop add it to the client\'s MCP
server list:

```json
{
  "mcpServers": {
    "game-engine": {
      "command": "dart",
      "args": ["run", "/path/to/engine/packages/zarvan_tools/bin/zarvan_tools.dart", "--project", "/path/to/your/game"]
    }
  }
}
```

Useful server flags: `--read-only` (blocks non-read operation kinds, not in-memory world changes), `--deny \'release.*\'`, `--allow \'level.*\'`.

## 2. What an agent does

Start with `engine.capabilities`, `engine.operations`, and `engine.operation` to discover exact schemas and permissions. Keep a single MCP/HTTP server process for stateful world operations; separate CLI invocations do not share in-memory worlds.

A typical session, as tool calls:

1. `project.info`, `schema.components` - what is here, what can an entity hold?
2. `level.create`, `level.add_entity`, `level.move_entity`, `level.paint_tile` - build.
3. `level.validate` / `level.lint` with `playable: true` / `project.problems` - check it. Fix what they report.
4. `world.build` then `world.step` and `world.query` - run the level headlessly and look at the result. Nothing is written.
5. `undo.undo` - take back the last change. Journalled file edits are recorded in `.studio/undo/` (the last 100).

Removing things (`level.remove_entity`, `graph.remove_node`, ...) is **destructive**: the first call returns a preview and
a `confirmation` token, the second call with that token applies it. Tokens are tied to the server process and expire
after five minutes.

## 3. The same thing from a shell

```bash
zarvan level add-entity assets/levels/forest.json --name coin --components position
zarvan level lint assets/levels/forest.json --playable
zarvan undo undo
zarvan --read-only level list --json     # the exact result envelope
```

Registry-backed commands take `--json` (print the envelope), `--stdin` or `--args \'{...}\'` (parameters as JSON), and file writes take
`--dry-run` to preview. The `world.patch` operation instead takes `dryRun: true` in its JSON parameters.

## 4. Over HTTP

```bash
dart run bin/zarvan_tools.dart --http --project /path/to/your/game
TOKEN=\$(cat /path/to/your/game/.studio/api-token)
curl -H "Authorization: Bearer \$TOKEN" -X POST localhost:7421/v1/level/list
curl -H "Authorization: Bearer \$TOKEN" localhost:7421/v1/openapi.json
```

The server listens on localhost by default, needs the token for everything except `GET /v1/health`, limits request and result
sizes and rate, and logs each call (no arguments, no results) to `.studio/api-requests.jsonl`. Send an
`Idempotency-Key` header with a write to make retries safe. Configuration can live in `zarvan_tools.yaml` in the project.


## 5. A complete sandbox-world workflow

Run these commands in Bash with `curl` and `jq` installed, after starting
the HTTP server above and setting `TOKEN`. This example creates only an
in-memory world. Use the same server process for every call.

```bash
set -euo pipefail

api() {
  curl -fsS -H "Authorization: Bearer \$TOKEN" \\
    -H \'Content-Type: application/json\' \\
    -X POST "http://127.0.0.1:7421/v1/\$1" -d "\$2"
}

built=\$(api world/build \'{"json":{"entities":[{"name":"probe","components":{"position":{"x":0,"y":0},"velocity":{"x":1,"y":0}}}]},"systems":["movement"]}\')
world_id=\$(jq -er \'select(.ok).data.worldId\' <<< "\$built")
entity_id=\$(jq -er \'.data.named.probe\' <<< "\$built")

patch=\$(jq -n --arg w "\$world_id" --argjson id "\$entity_id" \\
  \'{worldId:\$w,strict:true,dryRun:true,patch:{entities:[{id:\$id,components:{position:{x:10,y:20}}}]}}\')

# Validate the proposal without mutating state.
api world/patch "\$patch" | jq -e \'.ok and .data.ok\'

# Apply the same checked patch and inspect the resulting component.
api world/patch "\$(jq \'.dryRun = false\' <<< "\$patch")" | jq -e \'.ok and .data.applied\'
query=\$(jq -n --arg w "\$world_id" \'{worldId:\$w,component:"position"}\')
api world/query "\$query" | jq \'.data\'

# Release the in-memory world.
api world/discard "\$(jq -n --arg w "\$world_id" \'{worldId:\$w}\')" | jq -e \'.ok\'
```

The position query should include the probe at `x: 10, y: 20`. The world is
not a running Flutter game; only the headless systems chosen at build time
are installed. These world operations do not write project content, so they
are allowed even on a read-only server unless the allow/deny policy excludes
them. Inspect both outer `ok` and inner validation results before applying.

## What an agent cannot do

Operations that need the Flutter SDK (`project.create`, `project.upgrade`, `release.build`) are exposed through MCP,
REST and JSON-RPC when the API host has the `zarvan` CLI installed. The server delegates them to that child process;
configure its path with `--cli-executable`. They return a command preview until called with `apply:true`. Applied
commands run outside the API undo journal, so inspect their output and filesystem effects before continuing.
''',

  'tutorials/07-top-down-game.md': '''# 7 · A top-down collection game

**You will build:** a top-down game with four-direction movement and collectible coins. The starter uses `zarvan_core` and `zarvan_flutter`, not platformer gravity or jump systems.

## 1. Create and run

Follow [Getting started](../getting-started.md) to install the CLI.

```bash
zarvan create my_topdown --template topdown_game
cd my_topdown
flutter run
```

Move the player with the arrow keys or the on-screen joystick. Touch the coins to remove them. The generated game draws its own simple sprite atlas.

## 2. Understand the starter

Open `lib/main.dart`. The scene spawns a player with position, velocity, collider and sprite components, then five tagged coins. The input system runs in `SystemPhase.prePhysics` and the movement system advances the position. The coin pickup system uses a proximity query and deferred destruction.

The following extract is from the starter (inside `MainScene.populate`, where `world`, `input` and `_player` already exist):

```dart
SystemPresets.core(world);
world.addSystemFn(\'topdown-input\', (world, dt) {
  final s = input.state;
  final v = world.getComponent<Velocity>(_player)!;
  v.x = ((s.isPressed(\'right\') ? 1 : 0) -
      (s.isPressed(\'left\') ? 1 : 0)) * 160.0 + s.axis(\'moveX\') * 160;
  v.y = ((s.isPressed(\'down\') ? 1 : 0) -
      (s.isPressed(\'up\') ? 1 : 0)) * 160.0 + s.axis(\'moveY\') * 160;
}, phase: SystemPhase.prePhysics);

world.addSystemFn(\'coin-pickup\', (world, dt) {
  final p = world.getComponent<Position>(_player)!;
  for (final id in world.findNear(p.x, p.y, 22, exclude: _player)) {
    if (world.hasTag(id, \'coin\')) world.commands.destroy(id);
  }
});
```

See the [canonical template source](../../packages/zarvan_tools/templates/topdown_game/lib/main.dart.tmpl). This is an extract, not a standalone program.

## 3. Make a change

Change the movement speed from 160 to 100 in both axes; rerun and confirm movement is slower. Add another coin with a unique position. Use deferred `world.commands.destroy` when removing entities during queries.

The starter creates its world in Dart, so there is no authored level file for an agent to edit yet. To make the layout data-driven, move entity definitions into level JSON and load them through `Level.loadInto`; see [Content as data](../concepts/content-as-data.md).

## 4. Validate

```bash
flutter analyze
flutter test
```

Manually check movement in every direction and collection of each coin. For more complex games, add headless tests using [GameTester](../concepts/authoring.md).

Next: [pickups and waves](../examples/pickups-doors-waves.md), [ECS](../concepts/ecs.md), [rendering](../concepts/rendering.md).
''',

  'tutorials/08-quiz-game.md': '''# 8 · Build and test a quiz bank

**You will build:** a small quiz content bank, generate deterministic questions, run a round and simulate its difficulty with the CLI. This is a headless workflow; a Flutter game can use the same bank and rules through `zarvan_gameplay`. There is no dedicated quiz starter in the current CLI.

## 1. Create a bank

Install the CLI using [Getting started](../getting-started.md). In a game project, save this as `assets/bank.json`:

```json
{
  "version": 1,
  "authors": [{"id": "a", "name": "A"}],
  "items": [
    {"id": "x", "author": "a", "tier": "easy", "fame": 1, "lines": ["الف بب", "جج دد"]},
    {"id": "y", "author": "a", "tier": "easy", "fame": 1, "lines": ["ابر باد", "ماه شب"]}
  ]
}
```

The example is intentionally tiny and follows the registry\'s documented bank shape. Real banks need enough distinct items and distractors to fill the selected round.

## 2. Validate and generate

Run the registry-backed CLI from the project directory (or pass the global `--project /path/to/game`).

```bash
zarvan quiz validate-bank --args \'{"bank":"assets/bank.json","stageSize":2}\' --json
zarvan quiz generate --args \'{"bank":"assets/bank.json","itemId":"x","seed":42}\' --json
```

Inspect the outer `ok` and the validation report\'s `data.ok`, errors and warnings. Generating a question with the same bank, stop words, tier and seed gives the same question. If the bank is too small, add items and rerun validation.

## 3. Start and answer a round

Discover the exact mode schema with `zarvan engine operation quiz.start --json`. A stage takes a bank, mode, author and tier; a daily also needs its date. An endless or race round can take a seed base.

```bash
zarvan quiz start --args \'{"bank":"assets/bank.json","mode":"endless","seedBase":"demo"}\' --json
```

Keep the returned `data.run`. Invoke `quiz.answer` with the same bank and mode, the returned run object and a zero-based choice index. Replace the run with the new `data.run` on each answer. `quiz.state` summarizes the run without advancing it. Unlike `world.*`, these operations are stateless: the run travels in the request and response.

For an untrusted player, do not expose internal run JSON containing question-answer information; provide a filtered player-facing view instead.

## 4. Tune difficulty

With a representative bank, simulate multiple rounds. For example:

```bash
zarvan quiz simulate --args \'{"bank":"assets/bank.json","mode":"endless","runs":10,"policy":"accuracy:0.7","seed":1}\' --json
```

Use a realistic bank for meaningful balance results. The engine\'s fixed-seed policies are reproducible, not a prediction of actual human performance.

## 5. Integrate with a game

Continue with [Tutorial 9: Build a Flutter quiz app](09-flutter-quiz-app.md) for a complete application entry point and integration smoke test.

Use [zarvan_gameplay](../packages/zarvan_gameplay.md) for the session, content repository, `QuizKit` and engine-drawn screens. A game supplies its bank, stop words, localized strings, themes, settings and persistence. See the [package README](../../packages/zarvan_gameplay/README.md) for its screen integration contract and [Quiz games](../concepts/quiz-games.md) for modes and rules.

## Checkpoint

The bank validates, repeated generation with the same seed is consistent, and you can pass the returned run into the next call without relying on process state. For exact parameters and error codes, use [Operations](../reference/operations.md#quiz).
''',

  'tutorials/09-flutter-quiz-app.md': '''# 9 · Build a Flutter quiz app

**You will build:** a small portrait quiz with engine-drawn screens, deterministic questions and persistent player progress. Start with [Tutorial 8](08-quiz-game.md) if you want to understand the rules or validate a production question bank before integrating the UI.

## 1. Create a consumer project

Create a Flutter application (outside the engine repository):

```bash
flutter create word_garden
cd word_garden
```

Add the three engine dependencies under the existing `dependencies:` section of `pubspec.yaml`. Keep the Flutter SDK dependency. These Git refs must agree with the engine\'s own sibling dependency refs; the example uses the current main-ref layout.

```yaml
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
  zarvan_flutter:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_flutter
      ref: main
  zarvan_gameplay:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_gameplay
      ref: main
```

## 2. Add the application

Replace `lib/main.dart` with the following complete demo. The bank contains short original English sentences rather than external copyrighted content. Each tier has two items; the stage is deliberately shortened to two questions. The UI strings and themes are game-owned configuration, not hidden defaults. Production games should supply a larger bank, fonts suitable for their language, and their own content and branding.

```dart
import \'package:flutter/widgets.dart\' show WidgetsFlutterBinding;
import \'package:zarvan_core/zarvan_core.dart\' show KeyValueStore;
import \'package:zarvan_flutter/zarvan_flutter.dart\';
import \'package:zarvan_gameplay/quiz.dart\';

Future<QuizKit> createKit(KeyValueStore store) async {
  final bank = QuizBank.fromJson({
    \'version\': 1,
    \'authors\': [
      {\'id\': \'garden\', \'name\': \'Word Garden\'},
    ],
    \'items\': [
      for (final (tier, sentences) in [
        (\'easy\', [
          \'bright flowers grow beside rivers\',
          \'gentle birds sing above trees\',
        ]),
        (\'medium\', [
          \'silver moonlight covers quiet valleys\',
          \'autumn leaves drift across meadows\',
        ]),
        (\'hard\', [
          \'distant thunder echoes through mountains\',
          \'morning mist surrounds ancient forests\',
        ]),
        (\'literary\', [
          \'amber twilight softens silent horizons\',
          \'patient tides polish weathered stones\',
        ]),
      ])
        for (var i = 0; i < sentences.length; i++)
          {
            \'id\': \'\$tier-\$i\',
            \'author\': \'garden\',
            \'tier\': tier,
            \'fame\': 10 - i,
            \'lines\': [sentences[i]],
          },
    ],
  });
  return QuizKit(
    session: await QuizSession.open(store),
    factory: QuestionFactory(bank, const {}),
    strings: strings,
    themes: themes,
    settings: await QuizSettings.load(store),
    stageMode: const StageMode(
      questionCount: 2,
      passAt: 1,
      starAt: [1, 2],
    ),
    transitions: false,
  );
}

class WordGarden extends Game {
  WordGarden(this.kit);
  final QuizKit kit;

  @override
  GameConfig get config => const GameConfig(
    title: \'Word Garden\',
    worldWidth: QuizScreen.worldWidth,
    worldHeight: QuizScreen.worldHeight,
    orientation: GameOrientation.portrait,
    onScreenControls: OnScreenControlsMode.off,
    fixedTimestepSeconds: 1 / 60,
  );

  @override
  ViewportConfig get viewportConfig => const ViewportConfig.fittingWorld(
    QuizScreen.worldWidth, QuizScreen.worldHeight,
  );

  @override
  Scene createInitialScene() =>
      kit.session.progress.flags[\'tutorialDone\'] == true
          ? QuizHomeScreen(kit)
          : QuizTutorialScreen(kit);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await PreferencesKeyValueStore.open();
  runGame(WordGarden(await createKit(store)));
}

const strings = QuizStrings(
  appName: \'Word Garden\',
  coins: \'coins\',
  settings: \'Settings\',
  about: \'About\',
  dailyChallenge: \'Daily\',
  dailyDone: \'Done\',
  dailyTodayPlay: \'Five new questions\',
  chapters: \'Chapters\',
  wallTitle: \'Collections\',
  chaptersDone: \'complete\',
  outOf: \'of\',
  continueGame: \'Continue\',
  endless: \'Endless\',
  race: \'Race\',
  stageLockedHint: \'Pass the previous stage\',
  stars: \'stars\',
  stage: \'Stage\',
  next: \'Next\',
  hint: \'Hint\',
  lives: \'Lives\',
  clock: \'Time\',
  score: \'Score\',
  streak: \'Streak\',
  result: \'Result\',
  stageResultPassed: \'Passed\',
  stageResultFailed: \'Try again\',
  newRecord: \'New record\',
  coinsEarned: \'Coins earned\',
  backToMenu: \'Menu\',
  playAgain: \'Again\',
  share: \'Share\',
  copied: \'Copied\',
  shareFailed: \'Could not share\',
  continueWithAd: \'Continue with an ad\',
  continueQuestion: \'Out of lives. One more for an ad?\',
  noThanks: \'No, finish\',
  tutorialTitle: \'Find the word\',
  tutorialBody: \'One word is missing\',
  tutorialDone: \'Start\',
  tutorialTip: \'A hint costs 20 coins\',
  theme: \'Theme\',
  themeSystem: \'System\',
  themeLight: \'Light\',
  themeDark: \'Dark\',
  sound: \'Sound\',
  haptics: \'Haptics\',
  aboutSource: \'Original demo sentences\',
  aboutVersion: \'Version\',
  aboutLicenseNote: \'Demo content\',
  difficulty: \'Difficulty\',
  notEnoughCoins: \'Not enough coins\',
  loadError: \'Save not read\',
  rewardAd: \'15 coins for an ad\',
  tierNames: [\'Easy\', \'Medium\', \'Hard\', \'Literary\'],
  number: _plain,
);
String _plain(int n) => \'\$n\';

const themes = QuizThemes(
  light: QuizTheme(
    background: 0xFFFFFFFF,
    ink: 0xFF111111,
    soft: 0xFF888888,
    surface: 0xFFEEEEEE,
    accent: 0xFF1F6F6B,
    onAccent: 0xFFFFFFFF,
    correct: 0xFF2E7D32,
    wrong: 0xFFC62828,
  ),
  dark: QuizTheme(
    background: 0xFF101010,
    ink: 0xFFEEEEEE,
    soft: 0xFF999999,
    surface: 0xFF222222,
    accent: 0xFF6FC2BC,
    onAccent: 0xFF101010,
    correct: 0xFF66BB6A,
    wrong: 0xFFEF5350,
    isDark: true,
  ),
);
```

## 3. Run and check

```bash
flutter pub get
flutter analyze
flutter run
```

Complete the tutorial, open the chapter, play a short stage, and return to the menu. Restart the app and check that progress is retained. The demo does not wire ads, sharing, sound or haptic hooks. It uses a tiny bank for integration, not meaningful balance testing. Expand the bank before relying on long endless/race sessions.

Flutter\'s generated counter widget test no longer applies after replacing the app entry point; replace it with a game-specific test rather than retaining the original counter assertions.

## 4. Understand the responsibilities

| Layer | Responsibility |
|---|---|
| `QuizBank`, `QuestionFactory`, `QuizRound` | Portable content and deterministic rules |
| `QuizSession` | Current run, feedback, score, rewards and progress |
| `QuizKit` | Session, content factory, strings, themes, settings and optional hooks |
| `QuizScreen` and subclasses | Engine-drawn screens and transitions |
| `Game`, `runGame` | Flutter lifecycle, rendering, viewport and scene management |
| `PreferencesKeyValueStore` | Platform-backed persistence; use `MemoryKeyValueStore` for tests |

For a real asset-backed game, declare bank and stop-word files under `flutter.assets` and call `QuizContentRepository.load(bankAsset: ..., stopWordsAsset: ...)` instead of embedding the bank. Supply its `factory` to the kit. Use a game-specific `QuizStrings` and `QuizThemes`; select `rtl: true` and a font with the appropriate glyphs when necessary.

## Verification

The exact demo is also checked by a package-level smoke test (see [tutorial_app_docs_test.dart](../../packages/zarvan_gameplay/test/tutorial_app_docs_test.dart)). It constructs the kit with an in-memory store and starts a short stage, without launching a device or testing platform persistence. Run `flutter test test/tutorial_app_docs_test.dart` from `packages/zarvan_gameplay`.

Related: [Quiz package](../packages/zarvan_gameplay.md), [quiz rules](../concepts/quiz-games.md), [agent operations](../reference/operations.md#quiz).
''',

  'concepts/ecs.md': '''# The ECS: World, Entity, Component, System

`zarvan_core`\'s simulation model, in `packages/zarvan_core/lib/src/ecs/`.

## Entity

An `EntityId` is just an id (see `packages/zarvan_core/lib/src/ecs/entity.dart`)
— an entity has no data or behavior of its own; it\'s only ever the key
components are stored under.

```dart
final id = world.spawn(); // EntityId
```

## Component

A component is plain data with `toJson`/`fromJson` — e.g. `Position`,
`Velocity`, `Collider` (`packages/zarvan_core/lib/src/world/`). Each
component type lives in its own `ComponentStore<T>`. Use the per-entity calls
for one entity and `world.componentsOf<T>()` when you loop over all of them:

```dart
world.setComponent(id, Position(100, 100));          // throws if the entity is dead
final pos = world.getComponent<Position>(id);        // Position?
final has = world.hasComponent<Position>(id);        // bool
final all = world.componentsOf<Position>();          // the whole collection
```

A component type must be **registered** before it participates in
`World.toJson()`/`applyPatch()`/`Level.loadInto()` — see
[content-as-data.md](content-as-data.md). Engine built-ins are
registered by `registerCoreComponents`/`registerFlutterComponents`/
`registerPlatformerComponents`; your own game-specific components are
registered the same way via `world.components.register<T>(id, toJson,
fromJson)`. An unregistered component silently can\'t be serialized —
this is a documented common mistake (see `CLAUDE.md`\'s ECS section).

## System

A `System` is one unit of simulation logic that runs every tick over
whichever entities it cares about (`packages/zarvan_core/lib/src/ecs/system.dart`):

```dart
abstract class System {
  void update(World world, double dt);
}
```

Add one with `world.addSystem(YourSystem())`. **System phase and registration order
matter** — a system that reads state another system produces this
tick must run after it. `zarvan_gameplay`\'s `installPlatformerSystems`
exists specifically because getting this order right by hand is a real,
easy-to-get-wrong problem (see its own doc comment in
`packages/zarvan_gameplay/lib/src/system_pack.dart` for the concrete
bug this caused once: jump consumption running before tile-based
grounding was resolved).

## World

`World` owns every `ComponentStore`, the system list, and the fixed-
timestep tick counter:

```dart
final world = World(width: 800, height: 600);
registerCoreComponents(world); // Position, Velocity, ... (needed once per world)
world.addSystem(MovementSystem());
final id = world.spawn();
world.componentsOf<Position>().set(id, Position(0, 0));
world.componentsOf<Velocity>().set(id, Velocity(50, 0));
```

`GameRunner` (in `zarvan_flutter`) creates one `World` per `Scene` and
drives its systems on a fixed timestep each frame — you don\'t call
`update` yourself in a normal Flutter game; you only add systems and
spawn entities in `Scene.populate`.

## Queries

For ad-hoc iteration outside a hand-written system loop (typically in a
`Behavior`, see [agent-api.md](agent-api.md)), `WorldView` provides
`entitiesWith<T>()` and `entitiesWithAll<A, B>()` — see
`packages/zarvan_core/lib/src/ecs/world_view.dart`.

## Events

`EventBus` (`packages/zarvan_core/lib/src/ecs/event_bus.dart`) is the
decoupling mechanism between systems that shouldn\'t directly call each
other — e.g. a collision system emitting a "damage" event a combat
system subscribes to, rather than the collision system importing and
calling combat logic directly. See `packages/zarvan_core/README.md`\'s
"Events" section for the concrete API and `event_helpers.dart` for the
common-case wrappers.

## See also

- [content-as-data.md](content-as-data.md) — serializing/patching a `World` as JSON.
- [agent-api.md](agent-api.md) — the cooperative `Behavior`/`WorldView` interface for trusted runtime agents.
- [`packages/zarvan_core/README.md`](../../packages/zarvan_core/README.md) — full API reference.

## Time scale, hit-stop, pooling and spawners

**Time scale.** `world.timeScale` (1 normal, `0.25` slow motion, `0` pause) multiplies the `dt` every system and timer
receives. A system that must keep real time (UI, camera, input) adds `implements RealTimeSystem`. Events still flush
every step, so a paused world can react to input. `world.hitStop(0.07)` freezes simulated time for that many *real*
seconds, then resumes at the current scale: one call for a heavy blow. Neither is part of a save.

**Pooling.** `EntityPool(world)` recycles the component *objects* of short-lived entities (bullets, sparks):
`pool.acquire()` returns a `PooledEntity` whose `recycled` flag says whether it carries stale components from an earlier
use (set every field you rely on) or is brand new (build it as usual); `pool.release(id)` strips the entity into the
stash. The pool\'s `created` and `recycled` counters show whether it is working.

**Spawners.** A `Spawner` component on an entity with a `Position`, plus a `SpawnerSystem(prefabRegistry)`, spawns a
prefab on a schedule as pure data: `{"prefab": "coin", "every": 2, "delay": 1, "maxAlive": 5, "total": 20, "radius": 30}`,
or timed bursts with `"waves": [{"at": 5, "count": 3}]`. The first periodic spawn is at `delay`; `maxAlive` counts the
spawner\'s live spawns (each is tagged `SpawnedBy`) and a blocked spawner waits instead of banking a burst; `total`
retires it; spawns are deterministic for the world\'s seed. Each emits a `Spawned` event.

## Joints

A `Joint` component ties its entity to another entity (`other`) or to a fixed world point (`anchorX`, `anchorY`) by
distance, and `JointSystem` solves it each step: `{"kind": "spring", "other": 12, "length": 50, "stiffness": 40,
"damping": 4}`. The kinds: `spring` pulls toward `length` both ways, `rope` only pulls when stretched past it, `rod`
holds exactly that distance (a pendulum is a rod to a fixed point). `breakDistance` snaps the joint (removing it and
emitting `JointBroken`). Springs and ropes push the ends\' `Velocity`; a rod corrects `Position` directly and removes the
speed along the rod. Register `JointSystem` **before** `MovementSystem` so the change is integrated in the same step. A
destroyed far end leaves the joint inert.

## Developer console

`DevConsole` is a Flutter-free command console: `run(line)` parses (quotes supported), executes and logs; `previous()`/`next()` walk history; `complete(typed)` suggests command, prefab and component names; unknown commands get a "did you mean". Built-ins: `help`, `timescale`, `pause`, `resume`, `step`, `hitstop`, `entities`, `inspect`, `systems`, `spawn`, `kill`, `teleport`, `set`. Games add cheats with `addCommand(ConsoleCommand(...))`. In Flutter, show `DevConsoleOverlay(console: console)` (for example behind a debug-only toggle).

## Incremental observation

`WorldDeltaExporter` can export trusted `dirtyEntities` with
`compareValues: false`. When entity membership is stable, the exporter skips
the live-entity scan. `world.entities.revision` changes on creation,
destruction and ID reuse and is not serialized. Call `reset()` before
starting a new baseline. Mark every changed entity dirty when using this mode.
See the [benchmark](../benchmarks.md#performance-tuning).

If an ID is destroyed and reused between exports, it appears in both
`removed` and `entities`. Remove the old receiver entity and recreate it
before applying the replacement components. `World.applyPatch` alone does
not handle entity removal or creation. Switching worlds emits a full baseline.

## Adaptive and filtered observations

`AdaptiveWorldExporter` chooses an entity baseline when the trusted dirty
fraction reaches `fullThreshold` or the export interval expires. A result with
`full: true` replaces the receiver\'s entity baseline. The envelope follows
`WorldDeltaExporter` and excludes world variables. Include every changed ID in
`dirtyEntities`. Switching worlds or tracking modes starts a new baseline.

```dart
final exporter = AdaptiveWorldExporter(fullThreshold: 0.75, fullInterval: 60);
final update = exporter.export(world, dirtyEntities: changedIds);
```

For independent read-only observations, select component names and an inclusive
world-space rectangle. The returned JSON is detached from live component data
and marked `partial`. It is unsuitable as a synchronization baseline.
For a small `entities` selection, snapshots visit the requested live IDs
directly and preserve the insertion order of `world.entities.all`.

```dart
final view = WorldObservation.snapshot(
  world,
  components: {\'position\'},
  region: ObservationRegion(0, 0, 400, 300),
);
```

The `world.snapshot` operation accepts the same `components` and `region`
selectors. A region object contains `x`, `y`, `width` and `height`.
The caller controls authorization and visibility policy. A rectangular
selection alone does not enforce fog-of-war or access permissions.

## Level mechanics

`ConveyorZone` drags bodies inside its rectangle at a velocity; `Teleporter` moves bodies to a point or entity with a per-body cooldown and emits `Teleported`. Register `ConveyorZoneSystem` before movement and `TeleporterSystem` anywhere. `DestructibleTiles(map, {tileId: DestructibleTile(hits:, becomes:)})` breaks tiles via `hit(col,row)` or `blast(x,y,radius)`. Both components have schemas, so the studio can place them.

Large sparse conveyor and teleporter workloads use a tick-local spatial index. Candidates retain dense component order and moved bodies are updated for later zones. Small, clustered or unsupported coordinate layouts use the ordered scan. See the [zone benchmark](../performance-baseline.md#level-zones-spatial-filtering) for measured tradeoffs.

## UI toolkit models

Pure-Dart building blocks for in-game UI: `layoutStack(bounds, [40, null, null], gap:, padding:, vertical:)` splits space between fixed and flexible children; `anchorRect(parent, UiAnchor.bottomRight, w, h, dx:, dy:)` pins a box to a corner, edge or centre; `ScrollListModel` handles clamped scrolling, fling inertia, hit-testing and keyboard selection; `TextInputModel` holds text, caret, length limit and character filter. `zarvan_flutter` renders them as widgets: `ModelScrollList` (drag, fling, wheel, arrow-key selection, tap hit-testing; builds only visible rows), `ModelTextField`, `GameTabs`, `showGamePopup` (pinned with `anchorRect`) and `GameTooltip`.
''',

  'concepts/idle-games.md': '''# Idle games

The idle / incremental genre layer is **shipped**: create a game with
`zarvan create my_game --template idle_game`, edit `assets/idle_game.json`,
and tune pacing with `zarvan idle simulate` / `idle validate`. Genre UI and
session code live in `zarvan_gameplay`; numbers, offline catch-up, economy rules and
the balance simulator live in `zarvan_core` (`zarvan_core_idle.dart`) so CLI and
agents can use them without Flutter.

Samples are executed by `packages/zarvan_core/test/doc_examples_idle_test.dart` and
`packages/zarvan_gameplay/test/doc_examples_test.dart`. Remaining idle work (device bench,
cloud-save walkthrough, localisation, research UI, …) lives under Idle polish in
[`TODO.md`](https://github.com/arashrasoulzadeh/zarvan/blob/main/TODO.md).

## Find the part you need

| Goal | Section |
|---|---|
| Create a game or choose the genre layer | [Creating a new idle game](#creating-a-new-idle-game) |
| Represent huge values and multiple currencies | [Numbers](#numbers-that-do-not-overflow), [BigTreasury](#resources-bigtreasury) |
| Design data-driven economy and progression | [Describing a whole game as data](#describing-a-whole-game-as-data), [More rules](#more-rules-all-data) |
| Handle persistence and offline progress | [Offline progress](#offline-progress), [Saving and returning](#saving-and-returning), [Storage choices](#storage-choices), [Trust](#trust-the-clock-and-the-save) |
| Build menus and battle UI | [The screens](#the-screens), [Wave combat](#wave-combat-portrait-auto-fighter) |
| Balance a game with an agent | [Tuning without playing](#tuning-without-playing), [idle operations](../reference/operations.md#idle) |

## Creating a new idle game

```bash
zarvan create bakery --template idle_game
cd bakery && flutter run
```

Everything below is available as data and/or a widget. The template wires the
common path; optional blocks are noted.

| Subsystem | Where | In template? |
|---|---|---|
| Resources + generators + upgrades | `assets/idle_game.json` | yes |
| Cost curves (`geometric` / `linear` / `table`) | definition | yes (geometric) |
| Milestones on generators | definition | add when you want |
| Tech gates (`requires` on generators/upgrades) | definition + `TechState` in Dart | opt-in |
| Taps + timed boosts | `IdleController.tap` / `BoostSystem` | yes |
| Achievements | definition + `AchievementList` | yes |
| Prestige (single or layered `prestiges`) | definition + `PrestigePanel` | yes (layered) |
| Challenges | definition + `ChallengePanel` | yes |
| Golden offers | `"golden"` + `GoldenEventSystem` + `GoldenOffer` | yes |
| Auto-buyer | `"autoBuyer"` + `AutoBuySystem` + `whileAway` | yes |
| Synergy upgrades | `"bonusPerOwned"` + `"synergyOf"` | yes (sample) |
| Offline catch-up + lifecycle | `IdleSession` + `IdleLifecycleHost` | yes (cold start + resume; `onDouble` stub) |
| Durable save | web `BrowserSaveStore` / else `FileSaveStore` | yes |
| Export code / cloud hook | `SaveCodePanel` / `CloudSaveStore` | export yes; cloud is a contract |
| Return reminder | `ReturnNotifier` | yes (`LogReturnNotifier` stub) |
| Stats | `StatsPanel` | yes |
| Number formats | `IdleSettingsPanel` / `PlayerOptions` | yes (persisted) |
| Pause / credits / volumes | `showIdlePauseMenu`, `showIdleCredits`, volume sliders | yes |
| SFX hooks | `IdleSfx` on `IdleController` | yes (log stubs; wire `AudioManager`) |
| Prestige shop | `PrestigeShop` / `UpgradeList(costResource:)` | yes (gem sample) |
| Research tree | `"research"` + `ResearchPanel` / `buyResearch` | yes (gates Mine) |
| Time warp | `"timeWarps"` + `TimeWarpPanel` / `buyTimeWarp` | yes (1h for 1 gem) |
| Season pass | `"seasonPass"` + `SeasonPassPanel` / `claimSeasonPass` | yes |
| Localised names | `nameKey` + `StringTable` / `assets/i18n/en.json` | yes |
| Definition JSON Schema | `schema.idle_game` / `idleGameDefinitionJsonSchema` | yes |
| Balance check | `zarvan idle simulate` / `idle.validate` | CLI / agent |
| Headless agent ops | `idle.*` on MCP/REST/CLI | yes |

Automation is on by default in the template (`"autoBuyer"` + `AutoBuySystem()` after
`IdleSystem()`, plus `whileAway:` that calls `runAutoBuyer(world, wallet, buyer)`). Flip
`AutoBuyer.enabled` when the player unlocks it.

![The idle game template after fifty minutes of simulated play: resources and income at the top, a row of buy buttons per generator, greyed-out ones unaffordable](../img/idle-game.png)

## Numbers that do not overflow

An incremental game\'s totals outgrow a 64-bit integer within hours, and a `double` stops at 1e308. `BigNumber`
stores `mantissa * 10^exponent`, so the range is effectively unbounded and arithmetic never overflows:

```dart
final a = BigNumber.parse(\'1.5e300\');
final b = BigNumber.from(2000);
a * b;                     // 3e303
a + BigNumber.one;         // unchanged: a term 17 orders of magnitude smaller is lost, like a double
a.pow(2); a.sqrt(); a.log10(); a.floor();
a > b;                     // total order, also across signs and zero
```

- It keeps about **15 significant digits**. That is the right trade for an idle game and the wrong one for money.
- Division by zero, `NaN` and infinity throw instead of spreading.
- JSON is the string `"1.5e300"`; it round-trips exactly.
- Compare results of long arithmetic chains with `approxEquals`, not `==`.

## Showing them

```dart
formatBigNumber(BigNumber.from(1234567));                                  // 1.23M
formatBigNumber(BigNumber.parse(\'4.5e12\'), style: NumberStyle.scientific); // 4.50e12
formatBigNumber(BigNumber.from(999999));                                   // 1.00M  (rounding carries)
```

Styles: `suffix` (`K M B T Qa Qi Sx Sp Oc No Dc`, then scientific), `scientific`, `engineering`. Numbers below 1000 print
plainly. `decimals` and `decimalSeparator` are configurable.

## Resources: `BigTreasury`

`BigTreasury` is the idle-scale counterpart of the strategy `Treasury`: named resources and per-second income as
`BigNumber`s.

```dart
final wallet = BigTreasury(
  amounts: {\'coins\': BigNumber.from(10)},
  incomePerSecond: {\'coins\': BigNumber.from(5)},
);
wallet.accrue(1.0);                                   // income is rate x time
wallet.spend({\'coins\': BigNumber.from(50000)});       // true, or false and nothing taken
```

`accrue` is correct for any step size: one six-hour step gives the same result as 21,600 one-second steps, which
is what makes offline catch-up cheap. It is a registered component (`bigTreasury`), so it saves with the world.

## Offline progress

```dart
final summary = OfflineProgress.catchUp(
  wallet,
  lastActiveAt: leftAt,       // save this when the app pauses
  now: DateTime.now(),        // pass the clock in; the engine never reads it itself
);
summary.gained;               // {coins: 54000} for the "while you were away" screen
summary.credit.capped;        // true if the absence hit the cap
```

`OfflineConfig` sets the **cap** (default 8 hours), the **efficiency** (fraction of normal income earned away) and
the **minimum** absence (default 30 s; anything shorter earns and shows nothing). A clock that moved *backwards*
grants nothing. `OfflineProgress.untilCap` tells you when the cap will be reached, for a reminder.

!!! warning "Constant rates by default"
    Catch-up assumes your income rates stay the same while away. If your game has automation that spends money
    on upgrades (auto-buyers), pass `whileAway:` to `IdleSession` (or call `OfflineProgress.applyInSlices`): the
    absence is paid in slices (200 by default) and your callback runs between them to buy things and
    `recomputeIncome`, so each slice earns at the then-current rate. It is as accurate as the slice count.

## Describing a whole game as data

`zarvan_gameplay` loads an idle game from one JSON file: resources, **generators** (things you buy copies of that
make resources every second), **upgrades** (one-time multipliers), **achievements** and a **prestige** rule.

```json
{
  "resources": { "coins": { "start": "15" }, "gems": {} },
  "generators": [
    { "id": "cursor", "name": "Cursor",
      "cost": { "type": "geometric", "base": "15", "growth": 1.15 },
      "output": { "coins": "0.1" } }
  ],
  "upgrades": [ { "id": "x2", "target": "cursor", "multiplier": "2", "cost": { "coins": "100" } } ],
  "achievements": [ { "id": "rich", "stat": "lifetime:coins", "atLeast": "100000", "reward": "1.1" } ],
  "prestige": { "currency": "gems", "basedOn": "coins", "divisor": "1e6", "exponent": 0.5, "bonusPerUnit": 0.05 },
  "offline": { "capHours": 8, "efficiency": 0.5 }
}
```

```dart
final game = loadIdleDefinition(world, json);   // throws IdleDefinitionException listing every problem
world.addSystem(IdleSystem());                   // accrues income every step
buyGenerator(world, game.wallet, cursor);                  // ×1
buyGenerator(world, game.wallet, cursor, count: null);     // as many as affordable
```

`validateIdleDefinition(json)` returns the problems without throwing, each with its path
(`generators[1].cost.growth must be a number >= 1`), so an editor or an agent can fix them all at once. The full
example is `packages/zarvan_gameplay/example/cookie_clicker.json`.

- **Cost curves:** `geometric` (`base * growth^owned`, growth 1.07-1.15 is typical) and `linear`. Buying ×10 or
  "max" uses closed forms, so a budget of 1e200 is answered instantly.
- **Income** is `owned × output × (purchased upgrades targeting it) × (game-wide modifiers)`. Modifiers are named
  sources in `IdleModifiers` (prestige, achievements, boosts), so the player can be told why the number is what it is.
- **Prestige:** gain is `floor((earnedThisRun / divisor) ^ exponent)` of a permanent currency that adds
  `bonusPerUnit` to a game-wide multiplier per unit held. `performPrestige` resets resources, generators and
  (unless `keepUpgrades`) upgrades, and keeps the currency, lifetime stats and achievements.
- **Achievements** are goals over stats (`lifetime:`, `run:`, `owned:`, `prestiges`, `taps`, `seconds`) with an
  optional multiplier reward. Check them with `checkAchievements` after purchases and every few seconds.
- **Taps and boosts:** `tapEarn` and `activateBoost` (a timed multiplier; restarting the same boost refreshes it).

## Saving and returning

`IdleSession` saves the whole world with a version and a timestamp, migrates old saves, and pays offline progress
when the app returns:

```dart
final session = IdleSession(controller: controller, store: FileSaveStore(path),
    migrator: SaveMigrator(currentVersion: 2, migrations: {1: upgradeV1ToV2}),
    offline: game.offline);
final away = session.load();              // restore + offline catch-up; null on a first run
session.startAutosave();                  // every 30 s
```

Wrap the screen in `IdleLifecycleHost(session: session, onAway: showSummary, child: ...)` to save when the app is
backgrounded and settle the time away on return. A crash mid-write falls back to the previous save;
`exportCode()` / `importCode()` move a game between devices as a copyable `GSAVE1...` text; a save from a newer
game is refused with a readable message and left untouched.

## The screens

`IdleController` runs the clock (about ten UI updates a second) and is the one place the UI calls to buy, tap or
prestige. The ready-made widgets read from it: `ResourceHeader`, `GeneratorList` (×1 / ×10 / ×100 / Max, disabled
when unaffordable, lazily built so hundreds of rows stay smooth), `UpgradeList`, `OfflineSummaryDialog`
(with an optional "Double it" button for a rewarded ad: pass `onDouble`, then call `IdleSession.doubleOffline`),
`PrestigePanel` (previews the gain and asks before resetting), `ChallengePanel`, `AchievementList`,
`StatsPanel` (taps / prestiges / play time / earned), `GoldenOffer` and `IdleSettingsPanel`.
`controller.setStyle(NumberStyle.scientific)` switches every number at once (styles: `suffix`, `scientific`,
`engineering`, `grouped`).

## Storage choices

`FileSaveStore` (atomic, with a backup) on mobile and desktop; `BrowserSaveStore` (`localStorage`) on the web;
`MemorySaveStore` in tests. For several devices, implement `CloudSaveStore` over your platform\'s service and call
`IdleSession.syncCloud`: the save from the device that was active later wins, `resolve:` lets you ask the player,
and a pulled save pays no offline time. `SaveCodePanel` lets players move a game by copying text.

### Cloud-save walkthrough

`CloudSaveStore` is only a contract (`fetch` / `push`). The package ships
`HttpCloudSaveStore` with injected HTTP so the same class works on IO, web, and
tests — you supply `getBody` / `putBody`:

```dart
final cloud = HttpCloudSaveStore(
  uri: Uri.parse(\'https://api.example.com/v1/saves/player1\'),
  getBody: (uri) async {
    final res = await http.get(uri, headers: {\'Authorization\': \'Bearer \$token\'});
    if (res.statusCode == 404) return null;
    return res.body;
  },
  putBody: (uri, body) async {
    await http.put(uri, headers: {\'Authorization\': \'Bearer \$token\', \'Content-Type\': \'application/json\'}, body: body);
  },
);
final result = await session.syncCloud(cloud, resolve: (local, remote) {
  // Ask the player which save to keep when both have progress.
  return true; // take remote
});
```

Game Center / Play Games: wrap their cloud-blob APIs the same way (read → JSON
string or null, write → UTF-8 bytes). Keep one authoritative clock when you care
about cheating (see Trust below); `syncCloud` alone is for convenience, not anti-cheat.

## More rules, all data

- **Milestones** on a generator (`"milestones": [{"owned": 25, "multiplier": "2"}]`) multiply its output; the row
  shows progress to the next.
- **Prestige** can keep chosen generators (`"keepGenerators": ["farm"]`) and upgrades (`keepUpgrades`).
- **Challenges** are restricted runs with a goal and a lasting reward: `"challenges": [{"id": "frugal", "rules": ["noUpgrades"],
  "goalStat": "run:coins", "goalAtLeast": "1e6", "reward": "3"}]`. Rules: `noUpgrades`, `noGenerator:<id>`,
  `incomeMultiplier:<factor>`. Starting one restarts the run (`startChallenge`), completing it (settled by
  `checkAchievements`) lifts the rules and multiplies income for good, and `ChallengePanel` lists, starts and abandons them.
- **Prestige layers:** use `"prestiges": [ {...}, {"id": "ascend", "currency": "stars", "basedOn": "gems", "divisor": "100",
  "resetsCurrencies": ["gems"]} ]` instead of a single `"prestige"`. A layer\'s gain counts toward the next layer\'s
  `basedOn`; a layer keeps the other layers\' currencies unless it lists them in `resetsCurrencies`; each has its own
  income bonus (`prestige`, `prestige:<id>`). Call `performPrestige(world, wallet, \'ascend\')` or show a
  `PrestigePanel(controller:, ruleId: \'ascend\')` per layer.
- **Achievements** can count your own events: call `recordIdleEvent(world, wallet, \'dragon_slain\')` and use
  `"stat": "event:dragon_slain"`.
- **Golden events** offer timed random boosts or payouts, reproducible from the seed: a `"golden": {"meanInterval": 90,
  "lifetime": 12, "rewards": [{"kind": "boost", "multiplier": "7", "seconds": 30}, {"kind": "payout", "seconds": 300}]}`
  block in the definition, `GoldenEventSystem(DeterministicRandom(seed))` in the world, and a `GoldenOffer(controller:)` widget
  (or `claimGolden` yourself).
- **Automation:** an `AutoBuyer` (in the definition as `"autoBuyer": {"intervalSeconds": 5, "maxPerRun": 10}`) buys the
  affordable purchase with the best payback on a timer; add `AutoBuySystem()` after `IdleSystem()`, flip `enabled` when
  the player unlocks it, and pass `whileAway:` that reads the buyer and calls `runAutoBuyer(world, wallet, buyer)` so
  offline catch-up also buys. `bestPurchase(world, wallet)` is the same recommendation as a function (for a "buy this next" hint).
- **Meta-progression:** a *talent tree* is `ResearchNode`s priced in the prestige currency (`cost: {"stars": "1"}`, `requires` to chain
  them), bought with `buyResearch`; achievements with a `reward` above 1 already give permanent multipliers. For return-visit loops,
  `LoginStreak(rewards: [...])` and `DailyQuests(pool: [...], perDay: 3, seed: s)` are plain saved data: call `streak.claim(now)` and
  `quests.rollover(now)` on start and resume, report game events with `quests.record(\'enemy_killed\')`, and credit the `Rewards` they
  return to the wallet yourself. The same date and seed give every device the same quests; a clock set backwards never resets a streak.
- **Wave-combat automation:** pass `WaveCombatConfig(automation: WaveAutomation(autoBuy: true, autoCast: true, autoRetry: true, autoAscend: true))`.
  Auto-buy takes the cheapest affordable upgrade every `buyIntervalSeconds`; auto-cast fires strikes when ready and heals/guards when
  the hero\'s hp falls below `healBelow`/`guardBelow`; auto-retry and auto-ascend leave the result screen after `endingDelaySeconds`
  (a cleared boss ascends when `autoAscend` is on, otherwise it retries). The object is read every frame, so a game flips the
  toggles when the player unlocks them.
- **Synergy upgrades:** `"bonusPerOwned": "0.01", "synergyOf": "grandma"` on an upgrade multiplies the target by
  `1 + bonusPerOwned * owned(synergyOf)` once purchased (stacks with a plain `multiplier` when both are set).
- **Research:** `"research": [{"id": "mining", "cost": {"coins": "5000"}, "unlocks": ["mining"]}]` plus
  `"requires": ["mining"]` on a generator/upgrade. `ResearchPanel` / `buyResearch` spends and `grantTech`s the unlocks.
- **Time warp:** `"timeWarps": [{"id": "hour", "seconds": 3600, "cost": {"gems": "1"}}]` — `TimeWarpPanel` /
  `buyTimeWarp` credits that many seconds of *current* income (not offline efficiency).
- **Season pass:** `"seasonPass": {"id": "spring", "xpStat": "lifetime:coins", "tiers": [{"at": "100", "grant": {"gems": "1"}}]}`
  — XP uses the same stat keys as achievements; `claimSeasonPass` (also called from `checkAchievements`)
  grants resources / multipliers / tech in order. `SeasonPassPanel` shows progress.
- **Localised names:** put `"nameKey": "gen.cursor"` on entities and load `StringTable.fromFlatLocale` from
  `assets/i18n/en.json`; pass it as `IdleController(strings:)`. Literal `name` remains the fallback.
- **Offline double:** pass `onDouble` to `OfflineSummaryDialog` (show a rewarded ad; return `true` if earned), then call
  `IdleSession.doubleOffline(summary)` when the dialog pops `true`. The template stubs `onDouble: () async => true`.
- **Number format persistence:** `IdleSettingsPanel(onStyleChanged:, onDecimalSeparatorChanged:)` — store the values in
  `PlayerOptions` (template uses `numberStyle` / `decimalSeparator` custom keys) and re-apply on boot.
- **Analytics** (`IdleAnalytics`) reports purchases, prestiges and returns through the consent-aware manager.

## Trust: the clock and the save

The engine makes a deliberate, simple choice: **a single-player idle game trusts the device**.

- *The clock.* Offline earnings come from the difference between two device times. `OfflineProgress` never
  grants negative time (the clock moved backwards) or more than the configured cap, so setting the clock
  forward can gain at most one cap\'s worth per return, which is the same as waiting. Time enters only through
  the `clock` you give `IdleSession`, so a game that needs more can pass a server-synchronised clock without
  touching the engine.
- *The save.* `SaveCodec` checksums detect damage, not editing: anyone can change a number and re-sign it. That
  is fine for a game with no shared state.
- *When it is not fine.* Leaderboards, competitive events or real-money purchases need the server to be the
  authority (server time, server-side validation of purchases and scores). That is outside the engine; keep
  the economy deterministic (it is) so a server can replay a claimed history and check it.

## Wave combat (portrait auto-fighter)

`zarvan_gameplay` also carries the genre\'s combat layer, which sits on `zarvan_gameplay` and needs no Flutter code in
the game. `WaveCombatGame.load(levelAsset: ..., combat: ...)` builds the whole game (engine config + level JSON, letterboxed
and scaled to the window), so a game\'s `main` is `runGame(await WaveCombatGame.load(...))`. Its scene,
`WaveCombatScene(level: ..., config: ...)`, is a whole portrait run: the hero walks (scenery scrolling in
parallax), meets the next enemy of a wave, auto-fights it, walks on, and ends with a boss; tapping after a win or loss
replays. A game supplies two things:

- `WaveCombatConfig` (code): where the art lives (`heroStem`, `enemyRoot`, `backgroundDir`, effect sheets), the
  fighter draw size, walk speed, messages, and the `HudLayout` (positions, sizes and colours of the labels and
  health bars; all world units, the defaults suit a 180x320 portrait world) and a `WaveUiArt` (generated UI art, each
  part optional: ornate `SpriteHealthBar`s from `ui_bars`, a `WavePath` of `ui_level_node` nodes with a divider line
  showing progress through the waves to the boss, and a parchment `ui_dialog_scroll` that opens behind the caption).
  `WaveCombatGame.load` also takes `splash:` (a `SplashConfig`, see [Splash screen](splash-screen.md)) and
  `viewportFit:` (`ViewportFit.cover` to fill the screen, see [Rendering](rendering.md)).
  `WaveCombatConfig.sun` (a `SunLight`: a warm light that dims the rest of the scene) and
  `WaveCombatConfig.lights` (`SceneLight`s anchored to the hero, the current enemy or a fixed point, with optional
  flicker) are optional and off by default. Defaults are faint; art that already has baked-in lighting usually
  wants neither.
- Progression and feel, all optional on `WaveCombatConfig`: `upgrades` (`HeroUpgrade`s bought with coins from kills; needs
  `WaveUiArt.buttonImage`, the `ui_button_atlas` sheet) with `coinsPerKill`/`bossCoins`; coins and levels live in
  `WaveCombatGame.progress`, so a **Retry** button after a defeat restarts from wave 1 with everything bought.
  `damageNumbers: DamageNumberStyle()` floats RPG-style numbers over the target (bigger for heavier hits, hotter colours
  by weight, gold and larger for criticals, a dark copy behind for legibility); `hitFeedback: HitFeedback()` adds
  knockback, a red flash and camera shake when the hero is hit, and a harder shake plus sparks on criticals.
- Fight depth, also optional: enemies act on the `powers` and boss `phases` in their sidecars that the engine
  understands (`EnemyPowers`: rage below a health fraction, dodge, a stronger first strike; other effects are
  ignored); `windupSeconds` telegraphs each enemy attack (a glow and a "!") and `HitFeedback.hitStopSeconds` freezes
  combat for a moment on heavy hits; `comboBonusPerHit` builds a damage combo from consecutive hits.
  `random_waves` in the level JSON (`RandomWaves`) shuffles waves inside blocks, turns some into tougher, larger
  elites that pay more coins, and can add one rare, nearly harmless treasure enemy (a chosen enemy\'s art) that pays
  many coins; `WaveCombatConfig.waveSeed` repeats a run.
- Player skill and squads, both optional on `WaveCombatConfig`. `timing: CombatTimingRules()` lets a tap during an
  enemy\'s "!" wind-up **parry** the swing (it is cancelled, a short counter bonus opens and the ultimate meter fills),
  and a tap just before the hero\'s own swing lands makes it a guaranteed **timed strike** critical. A tap outside
  both windows is a miss and locks taps out for a moment, so spamming does not work. `squad: SquadRule()` adds one or
  two weaker enemies behind the front one from chosen waves (bosses and treasure enemies stay alone); the back row
  is drawn smaller, tapping an enemy focuses it, and the wave ends when the whole squad is down. A `HeroSkill` with
  `hitsAll: true` strikes every living enemy, and one with `ultimate: true` is gated by the meter instead of a
  cooldown (its button shows the percentage until it is ready).
- Layout and feel of fights, also optional. `UpgradeLayout(menu: true)` hides every button behind one **Upgrades**
  button: tapping it pauses the game and opens a framed dialog (`WaveUiArt.panelImage`, a nine-slice frame; the
  game behind fades under a dark veil) holding the skills and upgrades; `iconOnly` draws icon buttons with at most a
  small number. `enemyScale` draws enemies smaller than the hero, with their feet on the hero\'s ground line;
  `meleeLunge: true` makes melee enemies dash to the hero as they wind up (to a random distance) and walk back
  afterwards, while enemies with a volley power stay put; squad members attack one at a time;
  `fightDelaySeconds` holds the first blow for a moment after the walk stops.
- Making it an idle game, all optional on `WaveCombatConfig`: **saving** (`WaveCombatGame.load(saveStore: await
  PrefsSaveStore.open())` persists coins, upgrades, stars, gear and counters through `HeroProgressStore`) and
  **offline earnings** (`offline: OfflineRule(...)`, paid out on the next launch and announced once);
  **checkpoints** (`checkpointEvery: 5` restarts at the best wave rounded down; the Retry button names it) and
  **prestige** (`prestigeBonusPerStar`: after the boss, **Ascend** trades coins and upgrades for a permanent star);
  **skills** (`HeroSkill`: strike, heal or guard buttons with cooldowns, needing `WaveUiArt.buttonImage`);
  **loot** (`LootTable`: elites and treasure enemies drop gear for the weapon, armor and charm slots);
  **conditions** from enemy powers (bleed, poison that stacks, stun and archer volleys, shown over the hero);
  **strings** (`WaveStrings`: every word the scene draws, for translation); a run summary and one-time hints.
- Testing: pass `metaLoader:` to `WaveCombatScene` (and override `loadAssets`) to run a whole scene with no assets.
- `LevelData` (JSON): `wave` and `boss` ids, hero/enemy anchors, balance (`preview_hero_scale`,
  `preview_boss_scale`), `parallax` layers with speeds, `enemy_ramp` (`{"start": 0.5, "waves": 8}`: early enemies start weaker and reach full strength), `hero_crit` (`{"chance": 0.2, "multiplier": 2}`), and `cues` (animation cues per state and frame, e.g. camera
  shake on the frame an attack lands).

Fighters have one sheet per state (`<id>_idle`, `_attack`, `_death`, each with a `.json` sidecar) and an optional
`history_fa`/`name` for the HUD. Pieces you can use on their own: `AutoCombatSystem` (with `enabled` to hold fire),
`FighterDeathSystem`, `spawnFighter`, `DialogueCaption` (a line typed in by the engine\'s `DialogueRunner`, with an
optional backdrop that opens and closes with it), `FighterHit` events with `installCombatFx` (sparks, slash and death smoke placed
on the defender\'s silhouette, particle bursts), `WalkPhase`, `WaveProgress`, `SceneHud`. Generic sprite, pivot,
effect and parallax machinery lives in [rendering](rendering.md#animation).

## Tuning without playing

`simulateIdle` (also `zarvan idle simulate` and the MCP/REST `idle.simulate` op) plays a definition with a
deterministic greedy strategy (buy the best payback, wait just long enough) and reports when income reaches each
power of ten, when achievements and prestiges happen, and why a design stalls. When `prestigeAt` is set it
prestiges **every** layer that meets the threshold (higher layers first, so a ready ascension is not starved by
cheaper first-layer prestiges); while a challenge is running it does not prestige (that would wipe the challenge\'s
run). Incomplete challenges are started in definition order as soon as none is active (`playChallenges: false`
skips them):

```bash
zarvan idle validate path/to/bakery/assets/idle_game.json
zarvan idle simulate path/to/bakery/assets/idle_game.json --days 3 --prestige-at 1.0
```

From an engine checkout you can also run
`dart run tool/simulate.dart example/cookie_clicker.json --days 3 --prestige-at 1.0` inside
`packages/zarvan_gameplay`. Use it to check that the early game is not a wall and that prestige pays at a sensible
time; it is a fair baseline, not an optimal player.


## Icon buttons and the walk clip

Give `WaveUiArt(iconsStem: \'assets/ui/ui_icons\')` a strip of square icons (a `<stem>.png` plus `.json` with `cell`/`gap`/`frames`, one icon per frame) and set `icon:` on a `HeroUpgrade` or `HeroSkill` to draw that frame on the left of its button; buttons without an index stay text-only.

A hero that ships `<heroStem>_walk.png` + `.json` plays that clip, looping, while `WalkPhase` moves it between fights, then returns to its rest state. Without the sheet nothing changes.
''',

  'concepts/settings.md': '''# Settings and accessibility options

`PlayerOptions` is the data model for a player\'s settings; `PlayerOptionsManager` loads, changes,
saves and announces them; `SettingsMenuScene` draws a menu bound to them. **The engine stores and
presents the options. Applying them to the game is your code\'s job** - see
[What the engine applies](#what-the-engine-applies).

Samples are executed by `packages/zarvan_core/test/doc_examples_player_options_test.dart` and
`packages/zarvan_flutter/test/doc_examples_settings_test.dart`.

## The options

| Group | Fields |
|---|---|
| Audio | `masterVolume`, `musicVolume`, `sfxVolume` (0..1) |
| Controls | `controlScheme`, `keyboardBindings`, `gamepadBindings`, `touchBindings` (action -> key/button) |
| Accessibility | `textScale` (0.5..3), `highContrast`, `colorblindMode` (`none`, `protanopia`, `deuteranopia`, `tritanopia`), `reduceMotion`, `screenShakeIntensity` (0..1), `dialogueSpeed` |
| Other | `locale`, `showFpsOverlay`, and a free-form `custom` map for your own keys |

Everything has a default, and `PlayerOptions.fromJson` fills in whatever a saved file lacks, so adding
an option in a later version never breaks an old save.

## Load, change, save, listen

```dart
final storage = InMemoryPlayerOptionsStorage();           // tests; see persistence below
final options = PlayerOptionsManager(storage);
options.addListener((o) => audio.setMasterVolume(o.masterVolume));

await options.load();                                     // defaults if nothing is stored

await options.setOption(\'masterVolume\', 0.4);             // one value
await options.update((o) => o.copyWith(reduceMotion: true, textScale: 1.5));   // several
await options.setOption(\'difficulty\', \'hard\');            // unknown key -> options.custom
options.getOption(\'masterVolume\');                        // 0.4
```

- Every change is **clamped** (volumes to 0..1, `textScale` to 0.5..3, shake to 0..1), saved to
  storage and then sent to listeners.
- `load()` also notifies, so UI built from the options initialises itself from one place.
- Keep the manager somewhere long-lived (your `Game`), not in a scene.

## Persistence

Storage is an interface (`PlayerOptionsStorage`: `load`, `save`, `clear`). `zarvan_flutter` provides
`SharedPreferencesPlayerOptionsStorage`, and `createPlayerOptionsManager()` builds a manager on it and
loads it:

```dart
final options = await createPlayerOptionsManager();       // survives restarts on every platform
```

An unreadable stored value is treated as "nothing stored" rather than crashing.

## A settings menu

Subclass `SettingsMenuScene`, give it the manager, and list widgets; each is bound to an option key and
writes back through the manager. Types: toggle, slider, dropdown, list, key binding, section header.

```dart
class MySettings extends SettingsMenuScene {
  @override
  String? get title => \'Settings\';

  @override
  List<SettingsWidgetSpec> get widgets => const [
        SettingsSliderSpec(id: \'vol\', label: \'Volume\', optionKey: \'masterVolume\', min: 0, max: 1),
        SettingsToggleSpec(id: \'motion\', label: \'Reduce motion\', optionKey: \'reduceMotion\'),
      ];

  @override
  void onValueChanged(String key, dynamic value) {
    // Apply immediately, e.g. audio.setMasterVolume(value) when key == \'masterVolume\'.
  }
}

scenes.pushSettingsMenu(MySettings()..optionsManager = options);   // as an overlay
```

`AccessibilitySettingsMenu` is ready-made, with high contrast, colorblind mode, reduce motion, text size
and shake intensity.

## What the engine applies

Be clear about this when you ship an accessibility menu:

- **Camera shake has a switch:** `Camera.shakeIntensity` multiplies every shake (`0` none, `1` as authored).
  Bind it once: `options.addListener((o) => camera.shakeIntensity = o.screenShakeIntensity);`. The engine does
  not read `PlayerOptions` itself.
- **Not applied by the engine:** volumes, `textScale`, `highContrast`, `reduceMotion`, `dialogueSpeed`. They
  are values for *your* systems to honour (skip your own animations when `reduceMotion` is on, scale your own
  UI text, and so on).

- **`colorblindMode`:** override `Game.colorblindMode` (templates read `PlayerOptions`) so
  `GameRunner` passes it into `EngineView`\'s colour-matrix filter each frame.
- **`screenShakeIntensity`:** override `Game.screenShakeIntensity` the same way; `GameRunner`
  applies it to the scene camera.
- `showFpsOverlay` as a `GameConfig` field does work (debug builds); the option is just the player-facing
  switch for you to wire to it.

A setting the player can change that does nothing is worse than no setting, so wire the options you
expose and leave the others out of your menu.
''',

  'reference/operations.md': '''# Operations

<!-- Generated by `dart run tool/gen_api_docs.dart` in packages/zarvan_tools. Do not edit. -->

Engine operations are available on CLI, MCP, REST and JSON-RPC. Flutter-dependent operations are delegated by the API server to the installed `zarvan` CLI (`--cli-executable`); they require Flutter and run as child processes. Read-classified operations do not write project content but can change session or sandbox-world state. Journalled file writes can be undone with `undo.undo`; destructive writes require preview and confirmation. Results are `{ok, data, warnings, diff?, undoId?, durationMs}` or `{ok:false, error:{code, message, hint?}}`.

CLI blocks show command syntax, not complete runnable examples. For registry-backed commands, supply missing parameters via `--args` (JSON object) or `--stdin`, and request `--json` for the result envelope. Discover schemas and examples with `engine.operation`; for legacy or CLI-only commands use `zarvan help`. Stateful `world.*` workflows need a persistent MCP/HTTP process; separate CLI invocations do not share worlds.

## animation

### `animation.clear_events`

Clear frameEvents cues on one frame of a clip JSON file.

Without `type`, clears every cue on the frame. With `type`, removes only matching cues. Undoable.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | string; required | Project-relative animation clip JSON file. |
| `frame` | integer; required | Zero-based index of the frame to edit. |
| `clip` | string | Clip name when the file contains multiple clips. |
| `type` | string | Optional event cue type to clear; omit to clear every type. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan animation clear-events <path>
```

REST: `POST /v1/animation/clear_events` · MCP tool: `animation.clear_events` · JSON-RPC method: `animation.clear_events`

### `animation.read`

Load AnimationClip JSON from a project path.

Accepts a single clip object, a name→clip map, or `{ "clips": [ … ] }`. Returns `{ form, clips, names }` where `clips` is name→clip.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | string; required | Project-relative animation clip JSON file. |

Errors: `not_found`, `validation_failed`.

```bash
zarvan animation read <path>
```

REST: `POST /v1/animation/read` · MCP tool: `animation.read` · JSON-RPC method: `animation.read`

### `animation.set_event`

Attach a frameEvents cue to a clip JSON file.

Ensures `frameEvents` exists, then appends `{type, data}` on `frame` (0-based). With `replaceType: true`, removes existing cues of that type on the frame first. Undoable.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | string; required | Project-relative animation clip JSON file. |
| `frame` | integer; required | Zero-based index of the frame to edit. |
| `type` | string; required | Type of the event cue to attach. |
| `clip` | string | Clip name when the file holds more than one clip. |
| `data` | object | Optional cue payload (e.g. {"id":"swing"}). |
| `replaceType` | boolean | Replace existing cues of this type on the frame. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `not_found`, `validation_failed`, `invalid_params`.

```bash
zarvan animation set-event <path>
```

REST: `POST /v1/animation/set_event` · MCP tool: `animation.set_event` · JSON-RPC method: `animation.set_event`

### `animation.set_pivot`

Set frameOffsetsX/Y for one frame of a clip JSON file.

Writes per-frame pivot offsets (atlas-pixel space). Pass `offsetX` and/or `offsetY`. Undoable.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | string; required | Project-relative animation clip JSON file. |
| `frame` | integer; required | Zero-based index of the frame to edit. |
| `clip` | string | Clip name when the file holds more than one clip. |
| `offsetX` | number | Horizontal pivot offset in atlas pixels. |
| `offsetY` | number | Vertical pivot offset in atlas pixels. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `not_found`, `invalid_params`.

```bash
zarvan animation set-pivot <path>
```

REST: `POST /v1/animation/set_pivot` · MCP tool: `animation.set_pivot` · JSON-RPC method: `animation.set_pivot`

### `animation.validate`

Validate AnimationClip JSON on disk.

Reports per-clip problems. `ok` is true when every clip passes.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | string; required | Project-relative animation clip JSON file. |

Errors: `not_found`.

```bash
zarvan animation validate <path>
```

REST: `POST /v1/animation/validate` · MCP tool: `animation.validate` · JSON-RPC method: `animation.validate`

## asset

### `asset.atlas_regions`

The named regions of one atlas, with their rectangles.

Look the atlas up by the id `asset.index` shows. Region objects are returned as the manifest stores them.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `atlas` | string; required | Atlas ID returned by asset.index. |

Errors: `not_found`.

```bash
zarvan asset atlas-regions <atlas>
```

REST: `POST /v1/asset/atlas_regions` · MCP tool: `asset.atlas_regions` · JSON-RPC method: `asset.atlas_regions`

### `asset.index`

List the project\'s atlases, images, audio, data files and prefabs.

Atlases come from `assets/studio_atlases.json` (which gives them an id levels can use as `atlasId`) and from any `X.json` with a `regions` map next to `X.png` (what `zarvan pack-assets` / `asset.pack` writes). Images already part of an atlas are not listed again under `images`.

*read*, needs an open project, idempotent.

```bash
zarvan asset index
```

REST: `POST /v1/asset/index` · MCP tool: `asset.index` · JSON-RPC method: `asset.index`

### `asset.pack`

Pack images into bounded sprite atlas pages and region manifests.

Recursively loads images under `input`, MaxRects-packs them (with optional resolution tiers via `scales`), and proposes PNG sheet(s) plus JSON manifest(s) that `SpriteAtlas.fromManifest` reads. Set `maxAtlasSize` to split large inputs into numbered pages without resizing source images. Needs an [ImageCodec] on the context (`zarvan_tools` / `zarvan_tools` inject one); without it returns `unsupported`. Same behaviour as `zarvan pack-assets`.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `input` | path; required | Directory of source images (scanned recursively). |
| `outputImage` | path; default `"assets/packed/atlas.png"` | Project-relative path of the packed PNG. |
| `outputManifest` | path | Defaults to outputImage with a .json extension. |
| `padding` | integer; default `2`; 0 to 64 | Pixel padding between packed regions. |
| `maxWidth` | integer; default `2048`; 1 to 16384 | Requested maximum atlas width in pixels. |
| `scales` | string; default `"1.0"` | Comma-separated tiers, e.g. "1.0,0.5,0.25". |
| `regionNames` | string; default `"basename"` | Use basename or input-relative image paths as atlas region names. |
| `recursive` | boolean; default `true` | Scan nested directories below input. |
| `format` | string; default `"png"` | Atlas output format: png or webp. |
| `quality` | integer; default `85`; 1 to 100 | Lossy WebP encoding quality (ignored for PNG). |
| `maxAttempts` | integer; default `20`; 1 to 100 | Grow-and-retry attempts before giving up. |
| `maxAtlasSize` | integer; default `0`; 0 to 16384 | Hard square atlas limit in pixels. Zero keeps the legacy single-sheet behavior. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `unsupported`, `not_found`, `validation_failed`, `internal`.

```bash
zarvan asset pack
```

REST: `POST /v1/asset/pack` · MCP tool: `asset.pack` · JSON-RPC method: `asset.pack`

## db

### `db.collection_names`

List collections in a game database.

Returns collection names in stable alphabetical order.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `database` | string; default `"game"` | Database name; defaults to `game`. |

```bash
zarvan db collection-names
```

REST: `POST /v1/db/collection_names` · MCP tool: `db.collection_names` · JSON-RPC method: `db.collection_names`

### `db.create`

Create an encrypted game database snapshot.

Creates an empty AES-256-GCM protected database under `.zarvan/databases/`. The project key comes from `ZARVAN_DB_KEY` in the process environment or local `.env`. This operation is undoable through the normal proposal pipeline.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `database` | string; default `"game"` | Database name; defaults to `game`. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `already_exists`, `forbidden`.

```bash
zarvan db create
```

REST: `POST /v1/db/create` · MCP tool: `db.create` · JSON-RPC method: `db.create`

### `db.delete`

Delete one document after a preview and confirmation.

Destructive. Preview the target document, then repeat with its confirmation token to commit the deletion.

*destructive*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `collection` | string; required | Collection name. |
| `id` | string; required | Stable document `_id` to remove. |
| `database` | string; default `"game"` | Database name; defaults to `game`. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan db delete <id>
```

REST: `POST /v1/db/delete` · MCP tool: `db.delete` · JSON-RPC method: `db.delete`

### `db.drop`

Delete an encrypted database after a preview and confirmation.

Destructive. This removes the whole database snapshot; preview and confirm it before deleting.

*destructive*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `database` | string; default `"game"` | Database name; defaults to `game`. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan db drop
```

REST: `POST /v1/db/drop` · MCP tool: `db.drop` · JSON-RPC method: `db.drop`

### `db.export`

Export a collection as JSON documents.

Returns decrypted document data for backup or migration. MCP callers must be trusted to receive the contents.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `collection` | string; required | Collection name. |
| `database` | string; default `"game"` | Database name; defaults to `game`. |
| `limit` | integer; default `1000`; 1 to 1000 | Maximum documents to return (1 to 1000). |
| `offset` | integer; default `0`; 0 to ∞ | Number of earlier `_id`-ordered documents to skip. |

```bash
zarvan db export
```

REST: `POST /v1/db/export` · MCP tool: `db.export` · JSON-RPC method: `db.export`

### `db.find`

Find documents by exact field value.

The agent operation scans the selected collection for an exact match. Game code can use the package API with declared indexes for fast repeated lookups. Pass any JSON value; null also matches a missing field.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `collection` | string; required | Collection name. |
| `field` | string; required | Document field to compare. |
| `value` | json; required | Exact JSON value to match. |
| `database` | string; default `"game"` | Database name; defaults to `game`. |

```bash
zarvan db find
```

REST: `POST /v1/db/find` · MCP tool: `db.find` · JSON-RPC method: `db.find`

### `db.get`

Read one document by stable `_id`.

Returns one document or `not_found`.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `collection` | string; required | Collection name. |
| `id` | string; required | Stable document `_id`. |
| `database` | string; default `"game"` | Database name; defaults to `game`. |

Errors: `not_found`.

```bash
zarvan db get <id>
```

REST: `POST /v1/db/get` · MCP tool: `db.get` · JSON-RPC method: `db.get`

### `db.import`

Import documents into a collection by stable `_id`.

Upserts each JSON document in one transaction. This merges those IDs and leaves other documents untouched.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `collection` | string; required | Collection name. |
| `documents` | array; required | JSON document objects. Use --args or MCP for objects. |
| `database` | string; default `"game"` | Database name; defaults to `game`. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan db import
```

REST: `POST /v1/db/import` · MCP tool: `db.import` · JSON-RPC method: `db.import`

### `db.insert`

Insert a JSON document with a unique `_id`.

The transaction fails with `already_exists` if the stable `_id` is already in the collection.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `collection` | string; required | Collection name. |
| `document` | object; required | JSON object with a unique non-empty string `_id`. |
| `database` | string; default `"game"` | Database name; defaults to `game`. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `already_exists`.

```bash
zarvan db insert
```

REST: `POST /v1/db/insert` · MCP tool: `db.insert` · JSON-RPC method: `db.insert`

### `db.key_status`

Check whether this game has a database key configured.

Reports only whether `ZARVAN_DB_KEY` is available. The key itself is never returned. Configure it with `zarvan db keygen` or the environment of the MCP server.

*read*, needs an open project, idempotent.

```bash
zarvan db key-status
```

REST: `POST /v1/db/key_status` · MCP tool: `db.key_status` · JSON-RPC method: `db.key_status`

### `db.list`

List documents in a database collection.

Returns documents in stable `_id` order. Results default to 100 documents and are capped at 1000 to keep MCP responses bounded. Use `offset` to fetch the next page.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `collection` | string; required | Collection name. |
| `database` | string; default `"game"` | Database name; defaults to `game`. |
| `limit` | integer; default `100`; 1 to 1000 | Maximum documents to return (1 to 1000). |
| `offset` | integer; default `0`; 0 to ∞ | Number of earlier `_id`-ordered documents to skip. |

```bash
zarvan db list
```

REST: `POST /v1/db/list` · MCP tool: `db.list` · JSON-RPC method: `db.list`

### `db.upsert`

Insert or replace a document by stable `_id`.

Atomically replaces the existing document with the same `_id`.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `collection` | string; required | Collection name. |
| `document` | object; required | JSON object with a stable non-empty string `_id`. |
| `database` | string; default `"game"` | Database name; defaults to `game`. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan db upsert
```

REST: `POST /v1/db/upsert` · MCP tool: `db.upsert` · JSON-RPC method: `db.upsert`

## engine

### `engine.capabilities`

List operation groups, unsupported operations and the active restrictions.

Tells a client what to expect before it calls anything: how many operations each group has, which ones are unavailable in this server runtime (for example, when a required CLI adapter is missing), whether the server is read-only and which operations the allow/deny lists hide.

*read*, idempotent.

```bash
zarvan engine capabilities
```

REST: `POST /v1/engine/capabilities` · MCP tool: `engine.capabilities` · JSON-RPC method: `engine.capabilities`

### `engine.docs`

List documentation pages, or return one page as markdown.

With a docs root (`zarvan_tools --docs-root` / `OpContext.docsRoot`) reads the local `docs/` tree: omit `page` to list readable `.md` files (drafts under `proposals/` and the studio QA checklist excluded); with `page` returns `{page, markdown, source: local}`. Without a docs root, serves the curated package bundle (`source: bundled`, markdown bodies for `kRemoteDocsPages`) so agents offline still get full pages; `url` / `docsUrl` remain for the site.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `page` | string | Docs-relative path (`.md` optional), e.g. concepts/ecs. |

Errors: `not_found`.

```bash
zarvan engine docs <page>
```

REST: `POST /v1/engine/docs` · MCP tool: `engine.docs` · JSON-RPC method: `engine.docs`

### `engine.health`

Report that the server is alive, its versions and whether a project is open.

Cheap liveness and identity check. Safe to call at any time; changes nothing.

*read*, idempotent.

```bash
zarvan engine health
```

REST: `POST /v1/engine/health` · MCP tool: `engine.health` · JSON-RPC method: `engine.health`

### `engine.operation`

Describe one operation: parameters as JSON Schema, errors, examples.

Everything needed to call an operation correctly, including its input JSON Schema.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `name` | string; required | group.verb |

Errors: `not_found`.

```bash
zarvan engine operation <name>
```

REST: `POST /v1/engine/operation` · MCP tool: `engine.operation` · JSON-RPC method: `engine.operation`

### `engine.operations`

List every operation (name, kind, scope, summary), optionally filtered.

The catalogue. Filter by `group` or `kind`; operations hidden by the allow/deny lists are not listed.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `group` | string | Only this group, e.g. level. |
| `kind` | enumeration; one of `read`, `write`, `destructive` | Restrict the catalogue to the specified operation kind. |

```bash
zarvan engine operations
```

REST: `POST /v1/engine/operations` · MCP tool: `engine.operations` · JSON-RPC method: `engine.operations`

## game

### `game.build`

Build or inspect a game using the ZARVAN build pipeline.

Delegates to zarvan build. Platform compilation, dependency resolution and project preparation share a pipeline run with structured events and history. Use inspect=plan or preflight to inspect without building. Preview first and use apply:true to invoke the CLI.

*write*, needs an open project, **needs Flutter; API delegates to the zarvan CLI**.

| Parameter | Type | Description |
|---|---|---|
| `platform` | enumeration; required; one of `web`, `android`, `apk`, `appbundle`, `ios`, `ipa`, `macos`, `windows`, `linux` | Game platform to build. |
| `mode` | enumeration; default `"release"`; one of `release`, `profile`, `debug` | Flutter build mode. |
| `inspect` | enumeration; default `"build"`; one of `build`, `plan`, `preflight` | Run or inspect the build. |
| `entrypoint` | string | Dart entrypoint. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan build <platform>
```

REST: `POST /v1/game/build` · MCP tool: `game.build` · JSON-RPC method: `game.build`

## graph

### `graph.add_node`

Add a node of a kind; the first node becomes the entry.

The id defaults to `<kind><index>`. Parameters start at the kind\'s defaults (non-dialogue graphs) and `params` overrides them. Problems with the graph so far come back as warnings.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative graph JSON file. |
| `kind` | string; required | Node kind from graph.node_kinds. |
| `id` | string | Optional ID for the new node; defaults to a generated ID. |
| `params` | object | Node parameter values overriding the kind defaults. |
| `x` | number; default `0` | Horizontal canvas position of the node. |
| `y` | number; default `0` | Vertical canvas position of the node. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan graph add-node <path>
```

REST: `POST /v1/graph/add_node` · MCP tool: `graph.add_node` · JSON-RPC method: `graph.add_node`

### `graph.compile`

Compile a behavior tree or state machine graph to engine JSON.

Behavior-tree children follow the canvas left to right. Dialogue graphs have no single compiled form here (`compiled` is null). With `output` the JSON is also written there.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative graph JSON file. |
| `output` | path | Optional project-relative path for the compiled JSON. |
| `id` | string; default `"fsm"` | Identifier assigned to the compiled state machine. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `validation_failed`.

```bash
zarvan graph compile <path>
```

REST: `POST /v1/graph/compile` · MCP tool: `graph.compile` · JSON-RPC method: `graph.compile`

### `graph.connect`

Connect an output port to an input port of the same type.

Ports are checked against the node kinds; a mismatch is `validation_failed` and nothing is written.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative graph JSON file. |
| `from` | string; required | Source node ID. |
| `fromPort` | string; required | Output port on the source node. |
| `to` | string; required | Destination node ID. |
| `toPort` | string; required | Input port on the destination node. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan graph connect <path>
```

REST: `POST /v1/graph/connect` · MCP tool: `graph.connect` · JSON-RPC method: `graph.connect`

### `graph.create`

Create an empty graph file.

Files live under `graphs/`. Fails with `conflict` when the file exists.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative graph JSON file. |
| `type` | enumeration; default `"dialogue"`; one of `dialogue`, `behaviorTree`, `stateMachine` | Graph type determining the available node kinds and validation rules. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `conflict`.

```bash
zarvan graph create <path>
```

REST: `POST /v1/graph/create` · MCP tool: `graph.create` · JSON-RPC method: `graph.create`

### `graph.disconnect`

Remove one connection.

Exact match on both ends; `not_found` when there is no such edge.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative graph JSON file. |
| `from` | string; required | Source node ID. |
| `fromPort` | string; required | Output port on the source node. |
| `to` | string; required | Destination node ID. |
| `toPort` | string; required | Input port on the destination node. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan graph disconnect <path>
```

REST: `POST /v1/graph/disconnect` · MCP tool: `graph.disconnect` · JSON-RPC method: `graph.disconnect`

### `graph.list`

List the project\'s graphs with their type and node count.

Every `graphs/*.json`.

*read*, needs an open project, idempotent.

```bash
zarvan graph list
```

REST: `POST /v1/graph/list` · MCP tool: `graph.list` · JSON-RPC method: `graph.list`

### `graph.node_kinds`

The node kinds available for a graph type, with ports and parameters.

Ports are typed (flow, string, number, boolean, entity, event); `connect` only joins equal types.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `type` | enumeration; default `"dialogue"`; one of `dialogue`, `behaviorTree`, `stateMachine` | Graph type determining the available node kinds and validation rules. |

```bash
zarvan graph node-kinds <type>
```

REST: `POST /v1/graph/node_kinds` · MCP tool: `graph.node_kinds` · JSON-RPC method: `graph.node_kinds`

### `graph.read`

Read a graph file.

The file as saved: type, graph (nodes, edges, variables, entryNodeId) and canvas layout.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative graph JSON file. |

```bash
zarvan graph read <path>
```

REST: `POST /v1/graph/read` · MCP tool: `graph.read` · JSON-RPC method: `graph.read`

### `graph.remove_node`

Remove a node and every edge touching it.

Destructive: previews first. Clears the entry node if it was this one.

*destructive*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative graph JSON file. |
| `id` | string; required | ID of the node to remove. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan graph remove-node <path>
```

REST: `POST /v1/graph/remove_node` · MCP tool: `graph.remove_node` · JSON-RPC method: `graph.remove_node`

### `graph.set_param`

Set one parameter of a node.

Free-form: the value is stored as given. Use graph.node_kinds to see what a kind expects.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative graph JSON file. |
| `node` | string; required | ID of the node to edit. |
| `param` | string; required | Name of the node parameter. |
| `value` | json; required | JSON value to store for the parameter. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan graph set-param <path>
```

REST: `POST /v1/graph/set_param` · MCP tool: `graph.set_param` · JSON-RPC method: `graph.set_param`

### `graph.validate`

Check a graph for unknown kinds, mismatched ports, unreachable nodes and cycles.

Uses the checks of the graph\'s type (trees check shape, state machines allow loops). `ok` is false when any issue exists.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative graph JSON file. |

```bash
zarvan graph validate <path>
```

REST: `POST /v1/graph/validate` · MCP tool: `graph.validate` · JSON-RPC method: `graph.validate`

## i18n

### `i18n.keys`

Report every i18n key, which locales have it, and placeholder mismatches.

Reads `assets/i18n/<locale>.json` files (flat `{ "key": "text" }` maps — the same shape the studio uses for its own catalogs). Without `locale`, compares every file; with `locale`, that file is checked against the union of keys from all locales. `missing` lists keys absent from a locale; `placeholderMismatches` lists keys whose `{name}` placeholders differ across locales. `ok` is true when both are empty.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `locale` | string | Focus the missing report on this locale (e.g. fa). |

```bash
zarvan i18n keys
```

REST: `POST /v1/i18n/keys` · MCP tool: `i18n.keys` · JSON-RPC method: `i18n.keys`

### `i18n.set`

Set one key\'s text in a locale catalog.

Writes `assets/i18n/<locale>.json` (creates the file when missing). Keys are sorted on write so diffs stay stable. Undoable via `undo.undo`.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `locale` | string; required | Locale identifier matching the catalog filename. |
| `key` | string; required | Translation key to create or update. |
| `text` | string; required | Localized text for the key. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan i18n set <locale>
```

REST: `POST /v1/i18n/set` · MCP tool: `i18n.set` · JSON-RPC method: `i18n.set`

## idle

### `idle.best_purchase`

The purchase the greedy advisor would make next, with its cost and income gain.

Loads the definition at its starting state (optionally with `owned` counts applied to generators) and asks the same advisor the auto-buyer and balance simulator use. `null` data means nothing adds income.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path | Project-relative idle game definition file; alternatively provide json. |
| `json` | json | Inline idle game definition instead of path. |
| `owned` | object | Generator id -> copies already owned. |
| `mainResource` | string; default `"coins"` | Resource ID used for income and balance reporting. |

Errors: `validation_failed`.

```bash
zarvan idle best-purchase <path>
```

REST: `POST /v1/idle/best_purchase` · MCP tool: `idle.best_purchase` · JSON-RPC method: `idle.best_purchase`

### `idle.format_number`

Write a big number the way the game shows it (1.5M, 1.5e6, 1,500,000).

Values are strings like "1.5e300" because they do not fit a double.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `value` | string; required | Big-number decimal or scientific-notation string. |
| `style` | enumeration; default `"suffix"`; one of `suffix`, `scientific`, `engineering`, `grouped` | Number display notation. |
| `decimals` | integer; default `2`; 0 to 10 | Number of decimal places to show. |

```bash
zarvan idle format-number <value>
```

REST: `POST /v1/idle/format_number` · MCP tool: `idle.format_number` · JSON-RPC method: `idle.format_number`

### `idle.simulate`

Play an idle game with a deterministic greedy strategy and report its pacing.

Always buys the best-payback purchase, waiting just long enough to afford it, and prestiges any layer when it would give `prestigeAt` times what is held of that layer\'s currency (higher layers first). Incomplete challenges are played in order unless `playChallenges` is false. Same input, same report. Use it to tune cost curves without playing.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path | Project-relative idle game definition file; alternatively provide json. |
| `json` | json | Inline idle game definition instead of path. |
| `days` | number; default `3`; 0.01 to 3650 | Number of in-game days to simulate. |
| `prestigeAt` | number; 0.01 to ∞ | Prestige a layer once its gain is this many times what is held of that layer\'s currency. |
| `playChallenges` | boolean; default `true` | Start and complete incomplete challenges in definition order. |
| `mainResource` | string; default `"coins"` | Resource ID used for income and balance reporting. |

Errors: `validation_failed`.

```bash
zarvan idle simulate <path>
```

REST: `POST /v1/idle/simulate` · MCP tool: `idle.simulate` · JSON-RPC method: `idle.simulate`

### `idle.state`

The wallet, income and owned counts of an idle game after a simulated stretch of play.

Loads the definition and, when `afterSeconds` is above zero, plays it with the greedy balance simulator for that long (no prestige). Numbers are formatted strings because they exceed a double.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path | Project-relative idle game definition file; alternatively provide json. |
| `json` | json | Inline idle game definition instead of path. |
| `afterSeconds` | integer; default `0`; 0 to 31536000 | Number of simulated seconds before reading state. |
| `mainResource` | string; default `"coins"` | Resource ID used for income and balance reporting. |

Errors: `validation_failed`.

```bash
zarvan idle state <path>
```

REST: `POST /v1/idle/state` · MCP tool: `idle.state` · JSON-RPC method: `idle.state`

### `idle.validate`

Check an idle game definition and list every problem with its path.

Give `path` (a project file such as assets/idle_game.json) or inline `json`. Nothing is run or written.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path | Project-relative idle game definition file; alternatively provide json. |
| `json` | json | The definition, instead of a file. |

```bash
zarvan idle validate <path>
```

REST: `POST /v1/idle/validate` · MCP tool: `idle.validate` · JSON-RPC method: `idle.validate`

## level

### `level.add_component`

Attach a component at its schema defaults, optionally overriding fields.

Conflicts when the entity already has the component; use level.set_field to change one.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `entity` | string; required | Name of the entity to edit. |
| `component` | string; required | Registered component name. |
| `values` | object | Map of fields to override on the new component. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `conflict`.

```bash
zarvan level add-component <path>
```

REST: `POST /v1/level/add_component` · MCP tool: `level.add_component` · JSON-RPC method: `level.add_component`

### `level.add_entity`

Add an entity whose components start at their schema defaults.

`components` names components to attach at their template values; `values` overrides fields as `{component: {field: value}}`. `index` inserts at a position, default is the end.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `name` | string | Optional name for the new entity. |
| `components` | array | Registered component names to attach at schema defaults. |
| `index` | integer; 0 to ∞ | Zero-based insertion index in the level entity list. |
| `values` | object | Map of component names to field overrides. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level add-entity <path>
```

REST: `POST /v1/level/add_entity` · MCP tool: `level.add_entity` · JSON-RPC method: `level.add_entity`

### `level.create`

Create a new level file, empty or from inline entities.

Fails with `conflict` when the file exists. `entities` is the level\'s entity list; omit it for an empty level.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `entities` | json | Entity list. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `conflict`.

```bash
zarvan level create <path>
```

REST: `POST /v1/level/create` · MCP tool: `level.create` · JSON-RPC method: `level.create`

### `level.diff`

What differs between two levels, by entity and component.

Entities are matched by name. Each side is a project file (`a`, `b`) or inline JSON (`aJson`, `bJson`). The result has the structured diff and the same text `zarvan studio diff` prints.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `a` | path | Project-relative path of the first level. |
| `b` | path | Project-relative path of the second level. |
| `aJson` | json | Inline JSON for the first level instead of a. |
| `bJson` | json | Inline JSON for the second level instead of b. |

```bash
zarvan level diff <a> <b>
```

REST: `POST /v1/level/diff` · MCP tool: `level.diff` · JSON-RPC method: `level.diff`

### `level.export_canonical`

Rewrite levels in the canonical format (indent, key order).

Only formatting changes. A level that does not load is skipped and listed under `skipped`. Without `paths` every level of the project is processed.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `paths` | array | Optional list of level paths; omit to process all levels. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level export-canonical
```

REST: `POST /v1/level/export_canonical` · MCP tool: `level.export_canonical` · JSON-RPC method: `level.export_canonical`

### `level.export_tmx`

Write a level\'s tile map as a Tiled .tmx file.

Only tiles and the four collision sets (solid, one-way, slopes) survive; ladders, conveyors, friction, extra layers, animations and atlas binding are listed under `lost`. Default output is next to the level.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level file containing the tile map. |
| `entity` | string | Entity holding the tileMap; default the first with one. |
| `output` | path | Optional project-relative path of the exported TMX file. |
| `image` | string; default `"tiles.png"` | Tileset image filename referenced by the exported map. |
| `tileset` | string; default `"tiles"` | Name of the tileset in the exported map. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level export-tmx <path>
```

REST: `POST /v1/level/export_tmx` · MCP tool: `level.export_tmx` · JSON-RPC method: `level.export_tmx`

### `level.fill_region`

Flood-fill the connected tiles matching the tile at col,row.

Four-connected fill, like the studio\'s bucket tool. Returns how many tiles changed.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `entity` | string; required | Name of the entity to edit. |
| `col` | integer; required; 0 to ∞ | Zero-based tile column. |
| `row` | integer; required; 0 to ∞ | Zero-based tile row. |
| `tileId` | integer; required; 0 to ∞ | Tile ID to write; 0 erases the tile. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level fill-region <path>
```

REST: `POST /v1/level/fill_region` · MCP tool: `level.fill_region` · JSON-RPC method: `level.fill_region`

### `level.import_tmx`

Create a level from a Tiled .tmx map.

Makes a new level whose single entity holds the imported tileMap. Fails with `conflict` if the output exists. A map with several tile layers needs `layer` (the layer name to import). Several tilesets and external `.tsx` tilesets (resolved next to the map) are supported. Unsupported maps (zlib/gzip-compressed layer data, XML tile elements) are `validation_failed` with the reason; re-export the layer as CSV or uncompressed base64.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `tmx` | path; required | Project-relative input Tiled TMX file. |
| `output` | path | Default: assets/levels/<tmx name>.json. |
| `entity` | string; default `"ground"` | Name for the entity holding the imported tileMap. |
| `layer` | string | Name of the tile layer to import; required when the map has more than one. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `conflict`.

```bash
zarvan level import-tmx <tmx>
```

REST: `POST /v1/level/import_tmx` · MCP tool: `level.import_tmx` · JSON-RPC method: `level.import_tmx`

### `level.lint`

Check a level loads and, optionally, that every entity is reachable from the spawn.

Always checks structure like the engine loader. With `playable:true` it also walks, falls and jumps over the tileMap from the spawn (a positioned entity named with "player" or "spawn") to every other positioned entity - the same heuristic the studio validator uses. A conservative model, not a physics simulation: it can pass a level that needs wall jumps or ladders. With `includeRender:true` and an [ImageCodec] on the context, the result also carries a base64 PNG structural preview (`pngBase64`) — the same image `zarvan lint --render` writes. Without a codec, `includeRender` adds a problem instead of failing the whole call. `ok` is false when something fails; `problems` says what.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path | Project-relative level JSON file; alternatively provide json. |
| `json` | json | Inline level JSON instead of path. |
| `playable` | boolean; default `false` | Run the tile-connectivity reachability heuristic in addition to structural checks. |
| `includeRender` | boolean; default `false` | Include a base64 PNG structural preview of the tileMap (needs ImageCodec). |

```bash
zarvan level lint <path>
```

REST: `POST /v1/level/lint` · MCP tool: `level.lint` · JSON-RPC method: `level.lint`

### `level.list`

List the project\'s level files with their entity count and lock state.

Every `.json` under `assets/levels` except the play-test snapshot. `lockedBy` appears when someone holds the advisory lock.

*read*, needs an open project, idempotent.

```bash
zarvan level list
```

REST: `POST /v1/level/list` · MCP tool: `level.list` · JSON-RPC method: `level.list`

### `level.lock`

Take the advisory edit lock on a level.

Writes `<level>.lock` naming this session as owner. Other writers are refused while a live lock is held; a lock older than two hours counts as abandoned. Conflicts when someone else holds it.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `locked`.

```bash
zarvan level lock <path>
```

REST: `POST /v1/level/lock` · MCP tool: `level.lock` · JSON-RPC method: `level.lock`

### `level.lock_status`

Who holds the advisory lock on a level, if anyone.

Reads `<level>.lock`. A lock older than two hours is treated as abandoned and reported as unlocked.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |

```bash
zarvan level lock-status <path>
```

REST: `POST /v1/level/lock_status` · MCP tool: `level.lock_status` · JSON-RPC method: `level.lock_status`

### `level.merge`

Three-way merge two edits of a level.

Per entity and component: one-sided changes win, identical changes apply once, differing ones are conflicts (ours is kept in the result). Without `output` only the merged level is returned. With `output` it is written, but never while conflicts remain.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `base` | path; required | Project-relative common ancestor level file. |
| `ours` | path; required | Project-relative level containing our edits. |
| `theirs` | path; required | Project-relative level containing the other edits. |
| `output` | path | Optional project-relative destination for the merged level. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `conflict`.

```bash
zarvan level merge
```

REST: `POST /v1/level/merge` · MCP tool: `level.merge` · JSON-RPC method: `level.merge`

### `level.move_entity`

Set an entity\'s position.

Writes the `position` component (created when absent).

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `name` | string; required | Name of the existing entity. |
| `x` | number; required | Horizontal world-space position. |
| `y` | number; required | Vertical world-space position. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level move-entity <path>
```

REST: `POST /v1/level/move_entity` · MCP tool: `level.move_entity` · JSON-RPC method: `level.move_entity`

### `level.paint_tile`

Set one tile of an entity\'s tileMap (0 erases).

The entity needs a `tileMap` component; `col`/`row` must be inside its grid.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `entity` | string; required | Name of the entity to edit. |
| `col` | integer; required; 0 to ∞ | Zero-based tile column. |
| `row` | integer; required; 0 to ∞ | Zero-based tile row. |
| `tileId` | integer; required; 0 to ∞ | Tile ID to write; 0 erases the tile. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level paint-tile <path>
```

REST: `POST /v1/level/paint_tile` · MCP tool: `level.paint_tile` · JSON-RPC method: `level.paint_tile`

### `level.read`

Read a level, one entity of it, or selected components.

Returns the level JSON. `entity` narrows to one named entity; `components` keeps only those components of each returned entity. Large levels can be paged with `entityOffset` and `entityLimit`.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `entity` | string | Only the entity with this name. |
| `components` | array | Only these components. |
| `entityOffset` | integer; default `0`; 0 to ∞ | Zero-based offset into the filtered entity list. |
| `entityLimit` | integer; default `1000`; 1 to 5000 | Maximum entities returned in this page. |

Errors: `not_found`.

```bash
zarvan level read <path>
```

REST: `POST /v1/level/read` · MCP tool: `level.read` · JSON-RPC method: `level.read`

### `level.remove_component`

Detach a component from an entity.

Destructive: previews first and needs `apply` plus the confirmation token.

*destructive*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `entity` | string; required | Name of the entity to edit. |
| `component` | string; required | Registered component name. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level remove-component <path>
```

REST: `POST /v1/level/remove_component` · MCP tool: `level.remove_component` · JSON-RPC method: `level.remove_component`

### `level.remove_entity`

Remove a named entity from a level.

Destructive: previews first and needs `apply` plus the confirmation token.

*destructive*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `name` | string; required | Name of the existing entity. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level remove-entity <path>
```

REST: `POST /v1/level/remove_entity` · MCP tool: `level.remove_entity` · JSON-RPC method: `level.remove_entity`

### `level.set_field`

Set one field of one component of an entity.

Creates the component when absent. The edited level must still validate.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `entity` | string; required | Name of the entity to edit. |
| `component` | string; required | Registered component name. |
| `field` | string; required | Name of the component field to set. |
| `value` | json; required | New JSON value for the field. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level set-field <path>
```

REST: `POST /v1/level/set_field` · MCP tool: `level.set_field` · JSON-RPC method: `level.set_field`

### `level.set_layer`

Set the draw order (zIndex) of one component of an entity.

The component must already exist on the entity.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `entity` | string; required | Name of the entity to edit. |
| `component` | string; required | Registered component name. |
| `z` | integer; required | Draw order to assign to the component. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan level set-layer <path>
```

REST: `POST /v1/level/set_layer` · MCP tool: `level.set_layer` · JSON-RPC method: `level.set_layer`

### `level.unlock`

Release the advisory edit lock on a level.

Only the owner releases a live lock unless `force` is true.

*write*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `force` | boolean; default `false` | Allow breaking a live lock owned by another session. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `locked`.

```bash
zarvan level unlock <path>
```

REST: `POST /v1/level/unlock` · MCP tool: `level.unlock` · JSON-RPC method: `level.unlock`

### `level.validate`

Check a level (a project file or inline JSON) against the component schemas.

Reports schema errors and warnings. Give either `path` or `json`. Nothing is written. Use `project.validate` for every level at once.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path | Project-relative level JSON file. |
| `json` | json | The level content, instead of a file. |

```bash
zarvan level validate <path>
```

REST: `POST /v1/level/validate` · MCP tool: `level.validate` · JSON-RPC method: `level.validate`

## prefab

### `prefab.list`

List the project\'s prefabs.

Every `prefabs/*.json`, with its entity count.

*read*, needs an open project, idempotent.

```bash
zarvan prefab list
```

REST: `POST /v1/prefab/list` · MCP tool: `prefab.list` · JSON-RPC method: `prefab.list`

### `prefab.place`

Place a prefab into a level at x,y.

Fresh copies are added at the end of the level; entity names are made unique (`torch` becomes `torch2`).

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `prefab` | string; required | Name of the prefab to place. |
| `x` | number; default `0` | Horizontal world-space placement coordinate. |
| `y` | number; default `0` | Vertical world-space placement coordinate. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan prefab place <path>
```

REST: `POST /v1/prefab/place` · MCP tool: `prefab.place` · JSON-RPC method: `prefab.place`

### `prefab.read`

Read one prefab.

The prefab JSON: its name and entities, positions relative to its origin.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `name` | string; required | Prefab name used to identify its saved JSON. |

Errors: `not_found`.

```bash
zarvan prefab read <name>
```

REST: `POST /v1/prefab/read` · MCP tool: `prefab.read` · JSON-RPC method: `prefab.read`

### `prefab.save`

Capture named entities of a level as a prefab.

Positions are stored relative to the group\'s top-left corner so the prefab can be placed anywhere. An existing prefab of the same name is replaced (undoable).

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative level JSON file. |
| `name` | string; required | Prefab name used to identify its saved JSON. |
| `entities` | array; required | Names of level entities to capture in the prefab. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan prefab save <path>
```

REST: `POST /v1/prefab/save` · MCP tool: `prefab.save` · JSON-RPC method: `prefab.save`

## project

### `project.close`

Close the open project.

Forgets the open project; project operations fail until another is opened.

*read*, needs an open project, idempotent.

Errors: `forbidden`.

```bash
zarvan project close
```

REST: `POST /v1/project/close` · MCP tool: `project.close` · JSON-RPC method: `project.close`

### `project.create`

Generate a new game project from a starter template (needs the Flutter SDK).

Runs `zarvan create` because it runs `flutter create` and `pub get`. The API server delegates to the installed `zarvan` CLI; call with `apply:true` to execute, otherwise it returns a command preview. Process writes are not journalled for undo.

*write*, **needs Flutter; API delegates to the zarvan CLI**.

| Parameter | Type | Description |
|---|---|---|
| `name` | string; required | Name of the generated Flutter project. |
| `template` | enumeration; default `"default_game"`; one of `default_game`, `topdown_game`, `strategy_game`, `idle_game` | Starter project to scaffold. |
| `org` | string; default `"com.example"` | Reverse-domain identifier for application bundles. |
| `outputDir` | string; default `"."` | Directory in which to create the generated project. |
| `ref` | string; default `"main"` | Engine Git ref to pin; internal dependency refs must agree. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan create <name>
```

REST: `POST /v1/project/create` · MCP tool: `project.create` · JSON-RPC method: `project.create`

### `project.delete_file`

Delete one text or binary file from the open project.

Individual UTF-8 text files up to 1 MiB and binary assets up to 16 MiB can be removed. The operation previews the diff and requires a confirmation token. Use project.tree and project.read_file to inspect text targets first.

*destructive*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative UTF-8 text file to remove. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `not_found`, `forbidden`, `too_large`, `confirmation_required`.

```bash
zarvan project delete-file <path>
```

REST: `POST /v1/project/delete_file` · MCP tool: `project.delete_file` · JSON-RPC method: `project.delete_file`

### `project.doctor`

A health check of the project: content problems and engine dependency wiring.

Runs the checks that can be made without running the game: every level, graph and the idle game (the same findings as `project.problems`), the project folder layout, and whether the `zarvan_*` dependencies in `pubspec.yaml` agree (same git url and ref, no mix of git and path). Returns a list of checks with `status` `ok`, `warn` or `error`; `ok` is true when none is an error. Checks that need the game\'s code (such as `World.validateSystemOrder`) belong in a test of your game: see `GameTester` in `zarvan_core_testing`.

*read*, needs an open project, idempotent.

```bash
zarvan project doctor
```

REST: `POST /v1/project/doctor` · MCP tool: `project.doctor` · JSON-RPC method: `project.doctor`

### `project.git_status`

Which files git sees as changed (empty when the project is not in a git repository).

M modified, A added, D deleted, R renamed, ? untracked, ! conflicted. Paths are relative to the project.

*read*, needs an open project, idempotent.

```bash
zarvan project git-status
```

REST: `POST /v1/project/git_status` · MCP tool: `project.git_status` · JSON-RPC method: `project.git_status`

### `project.info`

Name, version, engine refs and counts of the open project.

Read from `pubspec.yaml` and the project folders. Counts levels, graphs, prefabs and Dart files.

*read*, needs an open project, idempotent.

```bash
zarvan project info
```

REST: `POST /v1/project/info` · MCP tool: `project.info` · JSON-RPC method: `project.info`

### `project.manifest`

Write or update `project.json` (name, engine version, levels).

Merges into any existing `project.json`, keeping unknown keys (notes). `name` and `engineVersion` come from `pubspec.yaml`; `levels` lists every JSON under `assets/levels`. Undoable. Same payload as `zarvan studio project-manifest`.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan project manifest
```

REST: `POST /v1/project/manifest` · MCP tool: `project.manifest` · JSON-RPC method: `project.manifest`

### `project.open`

Open a game project folder; every project operation then works inside it.

Sets the one open project of this session. The folder must contain `pubspec.yaml` and game assets (`assets/levels`, `assets/idle_game.json`, and/or `assets/game_config.json`). This is the only operation that takes an absolute path. Servers started with a fixed `--project` refuse it.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `path` | string; required | Absolute or working-directory-relative project folder. |

Errors: `not_found`, `forbidden`.

```bash
zarvan project open <path>
```

REST: `POST /v1/project/open` · MCP tool: `project.open` · JSON-RPC method: `project.open`

### `project.patch_file`

Replace an exact text snippet in one project file.

Reads a UTF-8 text file and replaces the requested number of exact matches. The proposed change is diffed, validated, and requires a confirmation token before writing. Use project.read_file first so the match is based on current content.

*destructive*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative UTF-8 text file to patch. |
| `find` | string; required | Exact non-empty text to find. |
| `replace` | string; required | Text to insert in place of each match; may be empty. |
| `occurrences` | integer; default `1`; 1 to 10000 | Expected exact match count; mismatches fail without writing. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `not_found`, `validation_failed`, `forbidden`, `too_large`, `confirmation_required`.

```bash
zarvan project patch-file <path>
```

REST: `POST /v1/project/patch_file` · MCP tool: `project.patch_file` · JSON-RPC method: `project.patch_file`

### `project.problems`

Every problem in the project\'s levels, graphs and idle game as one flat list.

Combines `project.validate` (levels), the graph validators and the idle definition check. Each entry has the file, a severity (`error` or `warning`) and a message; fix errors first. Empty means the project is clean.

*read*, needs an open project, idempotent.

```bash
zarvan project problems
```

REST: `POST /v1/project/problems` · MCP tool: `project.problems` · JSON-RPC method: `project.problems`

### `project.read_file`

Read one text file of the project.

Any UTF-8 text file inside the project, up to 1 MiB. Binary files, credentials, signing files, repository metadata and the complete `.studio/` directory are refused.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative UTF-8 text file to read. |

Errors: `not_found`, `too_large`, `forbidden`.

```bash
zarvan project read-file <path>
```

REST: `POST /v1/project/read_file` · MCP tool: `project.read_file` · JSON-RPC method: `project.read_file`

### `project.search`

Find text in the project\'s code, level, graph and data files.

Case-insensitive substring search, as the studio\'s Find in project. Returns file, line and the line text.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `query` | string; required | Case-insensitive text substring to find. |
| `limit` | integer; default `200`; 1 to 2000 | Maximum number of matching results returned. |

```bash
zarvan project search <query>
```

REST: `POST /v1/project/search` · MCP tool: `project.search` · JSON-RPC method: `project.search`

### `project.symbols`

The names a project defines: its classes, atlas ids, entity names and the engine\'s components.

Found by scanning `lib/*.dart` for class declarations, `assets/studio_atlases.json`, the entity names of every level and the component schemas. Use `prefix` to get completions (case-sensitive) instead of the full lists.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `prefix` | string | Only names starting with this. |

```bash
zarvan project symbols
```

REST: `POST /v1/project/symbols` · MCP tool: `project.symbols` · JSON-RPC method: `project.symbols`

### `project.tree`

List the project files (generated and hidden folders left out), optionally by kind.

The same tree the studio shows. `filter` keeps one kind of file: code, level, graph, image, data or other.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `filter` | enumeration; default `"all"`; one of `all`, `code`, `level`, `graph`, `image`, `data`, `other` | File category to include in the project tree. |
| `limit` | integer; default `2000`; 1 to 20000 | Maximum number of matching results returned. |

```bash
zarvan project tree
```

REST: `POST /v1/project/tree` · MCP tool: `project.tree` · JSON-RPC method: `project.tree`

### `project.upgrade`

Upgrade a project to the current engine version (needs the Flutter SDK).

Runs `zarvan upgrade` because it runs `flutter pub upgrade`. The API server delegates to the installed `zarvan` CLI; call with `apply:true` to execute, otherwise it returns a command preview. Process writes are not journalled for undo.

*write*, needs an open project, **needs Flutter; API delegates to the zarvan CLI**.

| Parameter | Type | Description |
|---|---|---|
| `ref` | string; default `"main"` | Git ref (branch or tag) to upgrade engine packages to. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan upgrade
```

REST: `POST /v1/project/upgrade` · MCP tool: `project.upgrade` · JSON-RPC method: `project.upgrade`

### `project.validate`

Check every level in the project against the component schemas.

Loads each file under `assets/levels` (not the play-test snapshot) and reports schema errors and warnings per file, like `zarvan studio validate`. `strict` also counts warnings as failures in `ok`.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `strict` | boolean; default `false` | Treat warnings as failures. |

```bash
zarvan project validate
```

REST: `POST /v1/project/validate` · MCP tool: `project.validate` · JSON-RPC method: `project.validate`

### `project.write_binary`

Create or replace a binary asset in the open project.

Writes a base64-encoded asset such as an image, audio clip, or font. The decoded file is limited to 16 MiB. Changes show a hash and byte-size diff and require the returned confirmation token. API credentials, signing keys, repository metadata, and symbolic-link targets are excluded.

*destructive*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative binary asset path. |
| `contentBase64` | string; required | Complete new asset contents, base64 encoded, up to 16 MiB decoded. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `forbidden`, `invalid_params`, `too_large`, `confirmation_required`.

```bash
zarvan project write-binary <path>
```

REST: `POST /v1/project/write_binary` · MCP tool: `project.write_binary` · JSON-RPC method: `project.write_binary`

### `project.write_file`

Create or replace a UTF-8 text file in the open project.

Use this for game code and configuration that do not have a dedicated structured operation. The file is limited to 1 MiB. Changes always show a diff and require the returned confirmation token. Level JSON still passes the normal level validator. API credentials, signing keys, repository metadata and binary files are not writable through this operation.

*destructive*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `path` | path; required | Project-relative UTF-8 text file to create or replace. |
| `content` | string; required | Complete new file contents, up to 1 MiB of UTF-8 text. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `forbidden`, `too_large`, `confirmation_required`.

```bash
zarvan project write-file <path>
```

REST: `POST /v1/project/write_file` · MCP tool: `project.write_file` · JSON-RPC method: `project.write_file`

## quiz

### `quiz.answer`

Answer the current question; get the new run, the result and the next question.

Give the same bank and mode as quiz.start and the `run` it returned. With `hint` the hint is taken first (once per question; not in a race). The returned run already holds the next question unless the round is over.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `bank` | path | The bank file in the project (bank.json). |
| `json` | json | The bank inline, instead of a file. |
| `stopwords` | path | Stop-word file (`{"words": [...]}`). |
| `stopWords` | array | Stop words inline. |
| `mode` | json; required | stage, endless, race, daily, or a mode object such as {"type": "endless", "lives": 5}. |
| `run` | json; required | Run JSON returned by quiz.start or the previous quiz.answer. |
| `choice` | integer; required; 0 to 3 | Zero-based index of the selected option. |
| `hint` | boolean; default `false` | Use a hint before answering, if available. |

Errors: `invalid_params`, `conflict`.

```bash
zarvan quiz answer
```

REST: `POST /v1/quiz/answer` · MCP tool: `quiz.answer` · JSON-RPC method: `quiz.answer`

### `quiz.generate`

Make the question a player would see for an item, tier and seed.

Same as the game: the same bank, stop words, item, tier and seed always give the same `Question`. `tier` defaults to the item\'s own tier.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `bank` | path | The bank file in the project (bank.json). |
| `json` | json | The bank inline, instead of a file. |
| `stopwords` | path | Stop-word file (`{"words": [...]}`). |
| `stopWords` | array | Stop words inline. |
| `itemId` | string; required | ID of an item in the bank. |
| `tier` | enumeration; one of `easy`, `medium`, `hard`, `literary` | Question difficulty; defaults to the item tier. |
| `seed` | integer; default `0` | Deterministic seed for question generation. |

Errors: `not_found`, `validation_failed`.

```bash
zarvan quiz generate
```

REST: `POST /v1/quiz/generate` · MCP tool: `quiz.generate` · JSON-RPC method: `quiz.generate`

### `quiz.simulate`

Play many rounds with a fixed policy and report the score, stars and pass rate.

`policy` is `always_correct`, `random` (uniform over the options) or `accuracy:<p>`. Round r of a stage is attempt r+1; endless and race use `<seedBase>:<r>`; daily uses `date` plus r days. In a race each question advances the clock by `secondsPerQuestion`. Same inputs, same report. Use it to tune difficulty and the coin economy without playing.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `bank` | path | The bank file in the project (bank.json). |
| `json` | json | The bank inline, instead of a file. |
| `stopwords` | path | Stop-word file (`{"words": [...]}`). |
| `stopWords` | array | Stop words inline. |
| `mode` | json; required | stage, endless, race, daily, or a mode object such as {"type": "endless", "lives": 5}. |
| `author` | string | Stage: the chapter (default: the first author). |
| `tier` | enumeration; one of `easy`, `medium`, `hard`, `literary` | Stage: the tier (default easy). |
| `attempt` | integer; 1 to ∞ | Stage: attempt number; it changes which word is hidden. |
| `date` | string | Daily: the local date, YYYY-MM-DD. |
| `seedBase` | string | Endless and race: text the question seeds come from. |
| `policy` | string; default `"always_correct"` | Scripted answer policy: always_correct, random or accuracy:<p>. |
| `runs` | integer; default `100`; 1 to 10000 | Number of rounds to simulate. |
| `seed` | integer; default `1` | Deterministic seed for the simulated answer policy. |
| `secondsPerQuestion` | integer; default `4`; 0 to ∞ | Simulated time per question in race mode. |

```bash
zarvan quiz simulate
```

REST: `POST /v1/quiz/simulate` · MCP tool: `quiz.simulate` · JSON-RPC method: `quiz.simulate`

### `quiz.start`

Start a round in a mode and return the run with its first question.

The run is plain JSON (`QuizRun`): keep it and pass it to quiz.answer. Stage needs `author` and `tier`, daily needs `date`, endless and race may take a `seedBase`.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `bank` | path | The bank file in the project (bank.json). |
| `json` | json | The bank inline, instead of a file. |
| `stopwords` | path | Stop-word file (`{"words": [...]}`). |
| `stopWords` | array | Stop words inline. |
| `mode` | json; required | stage, endless, race, daily, or a mode object such as {"type": "endless", "lives": 5}. |
| `author` | string | Stage: the chapter (default: the first author). |
| `tier` | enumeration; one of `easy`, `medium`, `hard`, `literary` | Stage: the tier (default easy). |
| `attempt` | integer; 1 to ∞ | Stage: attempt number; it changes which word is hidden. |
| `date` | string | Daily: the local date, YYYY-MM-DD. |
| `seedBase` | string | Endless and race: text the question seeds come from. |

Errors: `invalid_params`.

```bash
zarvan quiz start
```

REST: `POST /v1/quiz/start` · MCP tool: `quiz.start` · JSON-RPC method: `quiz.start`

### `quiz.state`

Summarize a run: score, streak, lives, clock, stars, and whether it is over.

Reads the bank, mode and run; changes nothing.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `bank` | path | The bank file in the project (bank.json). |
| `json` | json | The bank inline, instead of a file. |
| `stopwords` | path | Stop-word file (`{"words": [...]}`). |
| `stopWords` | array | Stop words inline. |
| `mode` | json; required | stage, endless, race, daily, or a mode object such as {"type": "endless", "lives": 5}. |
| `run` | json; required | Run JSON returned by quiz.start or the previous quiz.answer. |

```bash
zarvan quiz state
```

REST: `POST /v1/quiz/state` · MCP tool: `quiz.state` · JSON-RPC method: `quiz.state`

### `quiz.validate_bank`

Check a quiz bank: ids, tiers, blankable words, wrong-option supply, stage sizes.

Reports (never throws) `errors` that make the bank unusable (duplicate id, empty lines, invalid tier, an item with no word to hide) and `warnings` (an item whose wrong options need the any-word fallback; an author and tier with fewer items than a stage needs), plus counts per author and tier. `ok` is false when there are errors, so the command exits 1.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `bank` | path | The bank file in the project (bank.json). |
| `json` | json | The bank inline, instead of a file. |
| `stopwords` | path | Stop-word file (`{"words": [...]}`). |
| `stopWords` | array | Stop words inline. |
| `stageSize` | integer; default `25`; 1 to ∞ | Items a stage needs. |

```bash
zarvan quiz validate-bank
```

REST: `POST /v1/quiz/validate_bank` · MCP tool: `quiz.validate_bank` · JSON-RPC method: `quiz.validate_bank`

## release

### `release.build`

Build a signed Android AAB and/or iOS IPA (needs the Flutter SDK).

Runs `zarvan build-release` because it needs the Flutter SDK and runs for minutes. The API server delegates to the installed `zarvan` CLI; call with `apply:true` to execute, otherwise it returns a command preview. Execution returns bounded pipeline events and the run ID; full logs are stored in the project build history. Release outputs and temporary signing files are outside the API undo journal. Signing passwords are sent via environment variables.

*write*, needs an open project, **needs Flutter; API delegates to the zarvan CLI**.

| Parameter | Type | Description |
|---|---|---|
| `android` | boolean; default `true` | Build Android App Bundle. |
| `ios` | boolean; default `false` | Build iOS IPA (requires macOS). |
| `flavor` | string | Optional Flutter build flavor. |
| `target` | string; default `"lib/main.dart"` | Flutter entry point. |
| `buildName` | string | Application version name; defaults to pubspec.yaml. |
| `buildNumber` | string | Store build number; defaults to pubspec.yaml. |
| `keystorePath` | string | Android signing keystore path. |
| `keystorePassword` | string | Android keystore password. |
| `keyAlias` | string | Android signing key alias. |
| `keyPassword` | string | Android signing key password. |
| `teamId` | string | Apple developer team ID. |
| `provisioningProfile` | string | iOS provisioning profile path. |
| `codesignIdentity` | string | iOS code signing identity. |
| `exportOptionsPlist` | string | iOS ExportOptions.plist path. |
| `noCodesign` | boolean; default `false` | Build an unsigned iOS package. |
| `splitPerAbi` | boolean; default `false` | Split Android output by ABI. |
| `verbose` | boolean; default `false` | Show verbose Flutter build output. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

```bash
zarvan build-release
```

REST: `POST /v1/release/build` · MCP tool: `release.build` · JSON-RPC method: `release.build`

### `release.plan`

Plan an Android or iOS release build (command, files, problems) without running it.

The same planning `zarvan build-release` does: the exact `flutter build` command line, the files it would create (their paths only; contents can hold secrets and are never returned), errors such as a missing signing setup and warnings. Pass the android or ios fields that apply.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `platform` | enumeration; required; one of `android`, `ios` | Target store platform for the release plan. |
| `target` | string; default `"lib/main.dart"` | Flutter application entry point. |
| `buildName` | string; default `"1.0.0"` | User-visible application version. |
| `buildNumber` | string; default `"1"` | Store build number. |
| `flavor` | string | Optional Flutter build flavor. |
| `keystorePath` | string | Path to the Android signing keystore. |
| `keystorePassword` | string | Password for the Android keystore; supply securely. |
| `keyAlias` | string | Alias of the Android signing key. |
| `keyPassword` | string | Password for the Android signing key; supply securely. |
| `gradleText` | string | Contents of android/app/build.gradle(.kts); checked for key.properties. |
| `teamId` | string | Apple developer team identifier. |
| `exportOptionsPlist` | string | Path to the iOS export options property list. |
| `noCodesign` | boolean; default `false` | Plan an unsigned iOS build. |

```bash
zarvan release plan <platform>
```

REST: `POST /v1/release/plan` · MCP tool: `release.plan` · JSON-RPC method: `release.plan`

## save

### `save.decode`

Read a save text back into its JSON.

Fails with `validation_failed` and a player-readable message when the text is damaged or not a save code.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `code` | string; required | Shareable save code to decode and verify. |

Errors: `validation_failed`.

```bash
zarvan save decode <code>
```

REST: `POST /v1/save/decode` · MCP tool: `save.decode` · JSON-RPC method: `save.decode`

### `save.encode`

Turn a save into the shareable text a player can copy (GSAVE1...).

The text carries the JSON in URL-safe base64 plus a checksum, so a typo is caught when it is imported.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `save` | object; required | Save JSON object. |

```bash
zarvan save encode
```

REST: `POST /v1/save/encode` · MCP tool: `save.encode` · JSON-RPC method: `save.encode`

### `save.migrate`

Check that a save can be upgraded to a version, and stamp it.

Runs the registered migrations from the save\'s `saveVersion` (1 when absent) up to `toVersion`. The engine ships no migrations of its own, so this reports `validation_failed` for any gap and succeeds only for a save already at `toVersion`; games register theirs with `SaveMigrator`.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `save` | object; required | Save JSON object. |
| `toVersion` | integer; required; 1 to ∞ | Target save schema version. |

```bash
zarvan save migrate
```

REST: `POST /v1/save/migrate` · MCP tool: `save.migrate` · JSON-RPC method: `save.migrate`

## schema

### `schema.component`

Describe one component: fields, types, ranges, defaults and its JSON Schema.

Includes the default template, which is exactly what `level.add_entity` starts a component with.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `name` | string; required | Registered component name from schema.components. |

Errors: `not_found`.

```bash
zarvan schema component <name>
```

REST: `POST /v1/schema/component` · MCP tool: `schema.component` · JSON-RPC method: `schema.component`

### `schema.components`

List every component the engine knows, with its field count.

Names usable in `level.add_entity` and `level.set_field`. `filter` keeps names containing that text.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `filter` | string | Case-insensitive substring of the name. |

```bash
zarvan schema components
```

REST: `POST /v1/schema/components` · MCP tool: `schema.components` · JSON-RPC method: `schema.components`

### `schema.idle_game`

JSON Schema for a whole `assets/idle_game.json` definition file.

Draft 2020-12 schema for the document [validateIdleDefinition] accepts. Component field schemas remain under `schema.component` (generator, upgrade, …).

*read*, idempotent.

```bash
zarvan schema idle-game
```

REST: `POST /v1/schema/idle_game` · MCP tool: `schema.idle_game` · JSON-RPC method: `schema.idle_game`

### `schema.template`

The default JSON of a component (every field at its default).

Start from this when building a component by hand.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `name` | string; required | Registered component name from schema.components. |

```bash
zarvan schema template <name>
```

REST: `POST /v1/schema/template` · MCP tool: `schema.template` · JSON-RPC method: `schema.template`

### `schema.validate_component`

Check one component value against its schema without touching any file.

Runs the same validator as level validation on a one-entity level, so the answers agree with `level.validate`.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `name` | string; required | Registered component name from schema.components. |
| `value` | json; required | Component JSON to validate against its schema. |

```bash
zarvan schema validate-component <name>
```

REST: `POST /v1/schema/validate_component` · MCP tool: `schema.validate_component` · JSON-RPC method: `schema.validate_component`

## strategy

### `strategy.rules`

Describe the turn-based components, orders, systems and AI kinds the engine ships.

A static catalogue for agents authoring strategy levels or calling `strategy.simulate_turns`. Nothing is loaded or run.

*read*, idempotent.

```bash
zarvan strategy rules
```

REST: `POST /v1/strategy/rules` · MCP tool: `strategy.rules` · JSON-RPC method: `strategy.rules`

### `strategy.simulate_turns`

Run a headless turn-based skirmish for a few team-turns and return the event log.

Loads a level (`path` or inline `json`) with team/grid/AP/unitStats entities, wires `OrderSystem` + `AITurnSystem` + win/combat, and steps until `turns` team-turns have ended (or someone wins). `ai` selects AggressiveAI or TacticalAI for every team. Uses a TileMap navigator when the level has one; otherwise an open grid sized to the units. Deterministic for the same level + args. Nothing is written.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `path` | path | Project-relative level file describing the skirmish. |
| `json` | json | Inline skirmish level JSON instead of path. |
| `turns` | integer; default `1` | How many team-turns (TurnEndedEvent) to run before stopping. |
| `ai` | enumeration; default `"aggressive"`; one of `aggressive`, `tactical` | Built-in AI policy for simulated teams. |

Errors: `validation_failed`.

```bash
zarvan strategy simulate-turns <path>
```

REST: `POST /v1/strategy/simulate_turns` · MCP tool: `strategy.simulate_turns` · JSON-RPC method: `strategy.simulate_turns`

## undo

### `undo.list`

List recent writes that can be undone, newest first.

Reads the journal in `.studio/undo/`. Each entry has the operation, who did it, when and which files it touched.

*read*, needs an open project, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `limit` | integer; default `20`; 1 to 100 | Maximum journal entries returned, newest first. |

```bash
zarvan undo list
```

REST: `POST /v1/undo/list` · MCP tool: `undo.list` · JSON-RPC method: `undo.list`

### `undo.redo`

Redo the newest undone write (or a given entry).

Re-applies a journal entry that was undone, if its files are still as the undo left them (or `force`).

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `id` | string | Entry id from undo.list; default the newest undone. |
| `force` | boolean; default `false` | Allow restoring a journal entry despite conflicting file changes. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `not_found`, `conflict`.

```bash
zarvan undo redo
```

REST: `POST /v1/undo/redo` · MCP tool: `undo.redo` · JSON-RPC method: `undo.redo`

### `undo.undo`

Undo the newest write (or a given entry) by restoring the files it changed.

Restores the files of a journal entry to their content before that write. It refuses if a file changed after the entry (so a later edit is not lost) unless `force` is true. An undone entry can be redone.

*write*, needs an open project.

| Parameter | Type | Description |
|---|---|---|
| `id` | string | Entry id from undo.list; default the newest not yet undone. |
| `force` | boolean; default `false` | Allow restoring a journal entry despite conflicting file changes. |
| `apply` | boolean | Write now (default for write operations) or only preview (default for destructive ones). |
| `confirmation` | string | The token returned by the preview of a destructive operation; applies exactly that change. |

Errors: `not_found`, `conflict`.

```bash
zarvan undo undo
```

REST: `POST /v1/undo/undo` · MCP tool: `undo.undo` · JSON-RPC method: `undo.undo`

## variable

### `variable.bind`

Bind an entity to a variable template in a sandbox world.

Initializes independent values for a live entity. Changes only the in-memory world.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `entity` | integer; required | Live entity ID. |
| `template` | string; required | Entity template name. |

```bash
zarvan variable bind <worldId>
```

REST: `POST /v1/variable/bind` · MCP tool: `variable.bind` · JSON-RPC method: `variable.bind`

### `variable.list`

List definitions and values in a sandbox world.

Returns the predefined variable registry and all bound values.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |

```bash
zarvan variable list <worldId>
```

REST: `POST /v1/variable/list` · MCP tool: `variable.list` · JSON-RPC method: `variable.list`

### `variable.preview`

Preview a variable write without changing the world.

Checks permissions and constraints. Custom before hooks are not run; requiresHooks indicates when the final value cannot be predicted.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `id` | string; required | Stable variable definition ID. |
| `entity` | integer | Entity ID for an entity scoped variable. |
| `value` | json; required | Proposed primitive value. |

```bash
zarvan variable preview <worldId>
```

REST: `POST /v1/variable/preview` · MCP tool: `variable.preview` · JSON-RPC method: `variable.preview`

### `variable.preview_batch`

Preview a batch of variable writes.

Each write contains id, optional entity, and value. Preview checks access and constraints without executing hooks.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `writes` | json; required | List of variable writes. |

```bash
zarvan variable preview-batch <worldId>
```

REST: `POST /v1/variable/preview_batch` · MCP tool: `variable.preview_batch` · JSON-RPC method: `variable.preview_batch`

### `variable.read`

Read one scoped variable in a sandbox world.

Use the stable definition ID and an entity ID for entity scope.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `id` | string; required | Stable variable definition ID. |
| `entity` | integer | Entity ID for an entity scoped variable. |

```bash
zarvan variable read <worldId>
```

REST: `POST /v1/variable/read` · MCP tool: `variable.read` · JSON-RPC method: `variable.read`

### `variable.write`

Write a variable in a sandbox world.

Applies type checks, permissions and hooks. Only changes the in-memory world. The operation context actor is the writer identity.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `id` | string; required | Stable variable definition ID. |
| `entity` | integer | Entity ID for an entity scoped variable. |
| `value` | json; required | New primitive value. |

```bash
zarvan variable write <worldId>
```

REST: `POST /v1/variable/write` · MCP tool: `variable.write` · JSON-RPC method: `variable.write`

### `variable.write_batch`

Apply an atomic batch of variable writes.

Each write contains id, optional entity, and value. Preview checks access and constraints without executing hooks.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `writes` | json; required | List of variable writes. |

```bash
zarvan variable write-batch <worldId>
```

REST: `POST /v1/variable/write_batch` · MCP tool: `variable.write_batch` · JSON-RPC method: `variable.write_batch`

## world

### `world.build`

Load a level into a headless in-memory world and return its id.

Give `path` (a project level) or inline `json`. `systems` chooses what runs on each step (tween); physics systems are installed by `zarvan_physics`. At most 4 worlds exist at once and an unused one expires after 10 minutes. Nothing is written.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `path` | path | Project-relative level file; alternatively provide json. |
| `json` | json | Inline level JSON instead of path. |
| `variables` | json | Optional array of variable definitions for this sandbox world. |
| `systems` | array | Subset of: tween. |

Errors: `rate_limited`, `validation_failed`.

```bash
zarvan world build <path>
```

REST: `POST /v1/world/build` · MCP tool: `world.build` · JSON-RPC method: `world.build`

### `world.describe`

What is in the world: counts, components with their fields, systems, warnings.

The data form of the world summary: tick, seed, size, entity count, each component in use with its count and schema fields, the system order (with enabled flags), queued commands, order problems and debug warnings. Cheaper than a snapshot when you only need to know what exists.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |

```bash
zarvan world describe <worldId>
```

REST: `POST /v1/world/describe` · MCP tool: `world.describe` · JSON-RPC method: `world.describe`

### `world.discard`

Drop a world from memory.

Frees a slot; unknown ids are `not_found`.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |

```bash
zarvan world discard <worldId>
```

REST: `POST /v1/world/discard` · MCP tool: `world.discard` · JSON-RPC method: `world.discard`

### `world.patch`

Change entities in a world with a snapshot-shaped patch.

The same patch `World.applyPatch` takes: `{entities: [{id, components: {name: json}}]}`. Affects only the in-memory world. By default dead entities and unknown component names are skipped silently; `strict` makes any problem an error (nothing is applied), and `dryRun` only reports the problems with their paths and applies nothing.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `patch` | json; required | Snapshot-shaped JSON with an entities list and component maps. |
| `strict` | boolean; default `false` | Reject invalid patches before applying any changes. |
| `dryRun` | boolean; default `false` | Validate without applying; inspect data.ok and data.problems. |

```bash
zarvan world patch <worldId>
```

REST: `POST /v1/world/patch` · MCP tool: `world.patch` · JSON-RPC method: `world.patch`

### `world.query`

Entities that have a component, optionally matching field values.

`where` is `{field: value}` compared for equality against the component JSON.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `component` | string; required | Registered component name, e.g. position. |
| `where` | object | Optional component field/value equality filters. |

```bash
zarvan world query <worldId>
```

REST: `POST /v1/world/query` · MCP tool: `world.query` · JSON-RPC method: `world.query`

### `world.snapshot`

The world as plain JSON (tick, entities and their components).

`entities` limits the output to those entity ids. Optional `components` and `region` select an entity-only projection marked partial. Region bounds are inclusive world coordinates.

*read*, idempotent.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `entities` | array | Optional entity IDs to include in the snapshot. |
| `components` | array | Optional registered component names to include. |
| `region` | object | Optional world rectangle with x, y, width and height. |

```bash
zarvan world snapshot <worldId>
```

REST: `POST /v1/world/snapshot` · MCP tool: `world.snapshot` · JSON-RPC method: `world.snapshot`

### `world.step`

Advance a world by a number of fixed steps.

Each step is `dt` seconds (default 1/60). Returns the new tick and per-component entity counts.

*read*.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | ID returned by world.build in the same server process. |
| `ticks` | integer; default `1`; 1 to 100000 | Number of fixed simulation steps to run. |
| `dt` | number; default `0.016666666666666666`; 0.0001 to 1 | Seconds per simulation step. |

```bash
zarvan world step <worldId>
```

REST: `POST /v1/world/step` · MCP tool: `world.step` · JSON-RPC method: `world.step`

''',

  'reference/cli.md': '''# CLI reference: `zarvan`

Install:

```bash
dart pub global activate --source git \\
  https://github.com/arashrasoulzadeh/zarvan.git \\
  --git-path packages/zarvan_tools
```

Run `zarvan help <command>` any time; the tables below mirror that output.

The `zarvan <group> <verb>` operation commands are generated from the same
registry used by MCP, REST, and JSON-RPC. Use `zarvan project write-file`,
`zarvan project patch-file`, and `zarvan project delete-file` for project text
files; each previews a diff and takes a `--confirmation` token to apply. Use
`--args` or `--stdin` for complete file contents, and `--json` for the result
envelope. See the [operations reference](operations.md) for all parameters and
the [agent hub](../agents.md) for validation and safety behavior.
Binary assets can be created or replaced with `zarvan project write-binary`
using base64 input; `project delete-file` handles text and binary files. The
CLI keeps its random confirmation key under the ignored `.studio/` directory,
so a token from a preview works in a later `zarvan` process. File operations
cannot read or overwrite that key.

| Command | One line |
|---|---|
| [`create`](#create) | Scaffold a new Flutter game |
| [`upgrade`](#upgrade) | Re-pin engine packages to a new git ref |
| [`lint`](#lint) | Validate a level JSON file |
| [`pack-assets`](#pack-assets) | Pack images into one atlas |
| [`build`](#build) | Build a platform target or run a configured pipeline |
| [`build-flutter`](#build-flutter) | Run the project pipeline, resolve dependencies, and build a target |
| [`build-install`](#build-install) | Run the pipeline, build a mobile target, then install it |
| [`build-release`](#build-release) | Signed Android AAB / iOS IPA |
| [`studio`](#studio) | Edit and validate level data from the command line |

## create

```bash
zarvan create my_game [--template strategy_game] [--org com.acme]
```

| Option | Default | Meaning |
|---|---|---|
| `--template` | `default_game` | `default_game` — a platformer starter. `topdown_game` — four-direction movement and pickups using core and `zarvan_flutter` only. `strategy_game` — a turn-based skirmish against an AI (uses `zarvan_gameplay`). `idle_game` — a playable idle/incremental game driven by `assets/idle_game.json` (uses `zarvan_gameplay`). |
| `--org` | `com.example` | Reverse-domain id for Android/iOS bundles. |
| `--output-dir` | `.` | Parent directory for the new project. |
| `--engine-repo` | this repo\'s URL | Git URL the generated `pubspec.yaml` depends on. |
| `--ref` | `main` | Git branch or tag to pin to. |

Project names must be `lower_snake_case`. The command refuses to overwrite an
existing directory.

## build

Use a platform target to resolve dependencies, run the optional project pipeline
and compile the game through Flutter.

```bash
zarvan build web --project-dir path/to/game --release
zarvan build android --project-dir path/to/game --release
zarvan build ios --project-dir path/to/game --release
```

Targets are `web`, `android`, `apk`, `appbundle`, `ios`, `ipa`, `macos`, `windows` and
`linux`. `android` selects an App Bundle. Use `apk` for an APK. Flutter and the
host platform must support the requested target. Signing follows Flutter\'s
project configuration. For signing options and multi-platform release builds,
see [release builds](../releasing.md).

Use `--release`, `--profile` or `--debug` to select a mode. `--entrypoint` selects
the Dart entrypoint. Repeat `--dart-define=KEY=VALUE` or
`--flutter-arg=--flag` to pass additional values. Web builds also accept
`--base-href` and `--pwa-strategy`. Use `--no-pub` to reuse a current package
graph. A stale graph is refreshed. Use `--json` for JSON Lines events.

To make `zarvan build` select a platform by default, add `gameBuild` alongside
the pipeline in `zarvan.build.yaml`.

```yaml
version: 1
gameBuild:
  defaultTarget: web
pipeline:
  steps: {}
```

An explicit platform overrides the default. Pipeline inspection and maintenance
flags still operate on the pipeline. `--target` selects pipeline step IDs.
Use `--config` to choose a different pipeline file.

Use `--plan --json` or `--preflight --json` to inspect a build before running
it. Historical reports support `--diagnose=RUN_ID` and
`--compare=RUN_A --against=RUN_B`. Use `--resume=RUN_ID` to require verified
cache entries for previously successful steps. See the [build guide](../tools/build.md#build-assistance-for-agents)
for cache trust requirements and limitations.

With no platform or configured default, `zarvan build` reads `zarvan.build.yaml` from the project root and executes its
dependency graph. The `command` step accepts an executable and argument array,
so it does not parse shell operators. `build-release` uses the same runner for
preflight, configured atlas preparation, and the selected platform builds.

```bash
zarvan build --project-dir path/to/game
```

Use `--json` to stream one JSON event per line to stdout for an agent or build
panel, or `--json-summary` to emit a single compact summary JSON object at the
end of the run without `stepLog` noise. Interactive terminals show the overall
pipeline percentage and active step on a single updating status line (respecting
`--no-color` and `NO_COLOR`); redirected output stays plain text. After a run,
human output prints a summary table with durations, cache status, and artifact
sizes, plus the stderr tail of any failed step.

Additional inspection and maintenance flags:

- `--dry-run --format=mermaid|dot` — export the dependency graph in Mermaid or DOT format (and probe cache status in `text`/`json` modes).
- `--schema` — print the JSON Schema for `zarvan.build.yaml`.
- `--explain <stepId>` — inspect a step\'s config, cache probe outcome, and last recorded run state.
- `--prune-cache [--cache-max-age-days N] [--cache-max-bytes N]` — evict old or excess entries from `.zarvan/cache/build`.
- `--history [--latest] [--limit N] [--status succeeded|failed|incomplete] [--step ID]` — filter persisted run history.

```yaml
version: 1
pipeline:
  maxParallel: 3
  onFailure: stop
  steps:
    check_dart:
      uses: command
      with:
        command: dart
        args: [--version]
    report:
      uses: command
      needs: [check_dart]
      with:
        command: dart
        args: [--version]
      onFailure: continue
```

`needs` names prerequisite step IDs. The runner schedules independent steps up
to `maxParallel`. `onFailure` is `stop` or `continue`; failed dependencies are
blocked, while independent work can continue under the latter policy.
Steps that declare both `inputs` and `outputs` use the local content cache at
`.zarvan/cache/build`. Run and step events are appended as JSON Lines to
`.zarvan/build/runs.jsonl`; declared outputs are reported with size and SHA-256
metadata.

## upgrade

Run inside a generated project:

```bash
zarvan upgrade --ref v0.2.0
```

Rewrites the `ref:` of each supported ZARVAN engine dependency found in the
project\'s `pubspec.yaml`, then runs `flutter pub upgrade`. Only dependencies
your project actually has are touched.

## lint

```bash
zarvan lint assets/levels/main.level.json
zarvan lint level.json --render level.png --playable
```

| Option | Meaning |
|---|---|
| *(none)* | Validate the file against the content DSL. Exit 0 with a summary, or 1 with the exact error path (e.g. `entities[2].components["position"] must be an object`). |
| `--render <png>` | Also rasterize the `TileMap` (solid / one-way / slope colour-coded, entities as dots). Same preview as `level.lint` with `includeRender` (API returns base64). |
| `--[no-]playable` | Also flood-fill from the spawn entity and report anything unreachable. A conservative tile-connectivity heuristic, **not** a physics simulation. |

Great in CI, and for an agent to check a level it just wrote.

## pack-assets

```bash
zarvan pack-assets --input art/sprites --output-image assets/packed/atlas.png --scales 1.0,0.5
```

MaxRects bin-packs images into sheet(s) plus region manifests. Options: `--input/-i`,
`--output-image/-o`, `--output-manifest/-m`, `--padding` (default 2),
`--max-width` (default 2048, a hint not a cap), `--scales` (e.g.
`"1.0,0.5,0.25"` → `atlas@0.5x.png` …), `--region-names basename|relative`,
and `--format png|webp`. `--quality 1..100` selects lossy WebP quality
(default 85).

Use `--group-by-directory` with `--output-directory` and `--catalog` to create
one atlas per image-containing directory. Add `--group-depth N` to select
directories exactly N levels below the input and pack their contents
recursively. `--group-id-prefix` and `--append-catalog` let multiple source
roots write into one catalog. `--source-prefix` and `--output-prefix` record
project-relative asset paths; repeat `--exclude` for directories to skip. When
configured with `packedAtlasGroups` in `assets/game_config.json`,
`zarvan build-release` runs each grouped source before the Flutter build.

Run `zarvan pack-configured-assets` to execute the same configured packing step
before a non-release Flutter target. Source MD5 hashes and pack options,
including WebP quality, are cached; unchanged groups reuse their generated
sheets and manifests.

## build-release

The release command runs project preflight, configured atlas preparation, and
the selected platform builds as tracked pipeline steps. Existing flags and
release plans remain available.

```bash
zarvan build-release --android --keystore-path release.jks --keystore-password "\$KS_PASS" \\
    --key-alias upload --key-password "\$KEY_PASS"
zarvan build-release --no-android --ios --team-id ABCDE12345 --dry-run
```

| Option | Meaning |
|---|---|
| `-a/--[no-]android` | Build an AAB with `flutter build appbundle` (default on). |
| `-i/--[no-]ios` | Build an IPA with `flutter build ipa` (default off, macOS only). |
| `--build-name`, `--build-number` | Override the `pubspec.yaml` version. |
| `--keystore-path/-password`, `--key-alias/-password` | Android signing - all four, or none. |
| `--team-id` | iOS: generate an automatic-signing `ExportOptions.plist` for this team. |
| `--export-options-plist` | iOS: your own export options (needed for manual signing). |
| `--provisioning-profile`, `--codesign-identity` | Accepted, but an **error** without `--export-options-plist`: `flutter build ipa` has no such flags, so put them in the plist. |
| `--no-codesign` | Unsigned iOS build for testing. |
| `--[no-]split-per-abi` | Smaller per-ABI downloads. |
| `-f/--flavor`, `-t/--target`, `-d/--project-dir` | Flutter build selection. |
| `--[no-]dry-run`, `-v/--[no-]verbose` | Print instead of run / more output. |
| `--json` | Write structured pipeline events as JSON Lines to stdout. |
| `--[no-]parallel` | Run Android and iOS builds concurrently on macOS after `assets` (default on). |

Flutter has no `--keystore` flag, so Android signing works through `android/key.properties`: the command
writes it for the build (and deletes it afterwards, since it holds passwords) and **refuses to build
if the project\'s `android/app/build.gradle(.kts)` does not read it**, printing the snippet to add. Without that
refusal Flutter would sign with the debug key, which Google Play rejects. See [Releasing](../releasing.md).

!!! warning
    Passwords on the command line end up in shell history. Prefer environment
    variables (as above) or your CI\'s secret store.

For platform builds, `--verbose` forwards verbose logging to Flutter. Silent builds emit a periodic heartbeat.

<a id="build-flutter"></a>
<a id="build-install"></a>

## build-flutter and build-install

Use these commands for Flutter package and game builds so dependency resolution,
build output, and failures are reported through the `zarvan` CLI:

```bash
zarvan build-flutter web --project-dir path/to/game --release
zarvan build-install apk --project-dir path/to/game --device-id emulator-5554
```

Both commands resolve dependencies first. When `zarvan.build.yaml` exists, they
then run that project pipeline (for example, to validate and pack declared
assets) before compiling. Flutter includes shaders declared by resolved
Flutter packages. `build-install` performs the same steps and then runs
`flutter install`. Flutter selects a single connected
device automatically; use `--device-id` when several are connected. Use
`--no-pub` to reuse the current package resolution. `--base-href`, `--pwa-strategy`,
`--target`, `--build-name`, `--build-number`, and repeated `--dart-define`
options map to Flutter flags. Repeat `--flutter-arg` for additional flags.
Use `--offline` to run `pub get --offline` against the local cache when
pub.dev is unavailable. It requires all dependencies to be cached and cannot
be combined with `--no-pub`.
Use `--console=auto|plain|pretty` to select the human display. Auto uses
interactive progress on capable terminals and key/value records for pipes
and CI. `--no-color` and `--ascii` control display styling. These options
also work with `build` and `build-release`. See the [build guide](../tools/build.md#console-output).
Pass `--json` to emit JSON Lines pipeline events with `kind`, `runId`,
`sequence` and step details. Dependency resolution, project preparation, build
and optional install share one run ID and are saved in
`.zarvan/build/runs.jsonl`. A successful command also emits the legacy
`buildSucceeded` record. Use `zarvan build --history --json` to inspect runs.
Signed releases use `zarvan build-release --json` with the same event format.


## idle validate

```bash
zarvan idle validate assets/idle_game.json
```

Checks an idle game definition and prints every problem with its path (`generators[2].cost.growth must be a number >= 1`),
exit 1 if there are any; on success prints `OK` with the number of generators and upgrades. Run it after editing the JSON, in
CI, or from an agent.

## idle simulate

```bash
zarvan idle simulate assets/idle_game.json --days 2 --prestige-at 2
```

Plays an idle game definition with a deterministic greedy strategy (always buy the best payback, prestige any
layer when it pays `--prestige-at` times what you hold of that layer\'s currency, play incomplete challenges in
order) and prints when income passes each power of ten, each prestige, each challenge start/completion, each
achievement and the final income. Exits 1 on an invalid definition, printing every problem with its path. The
same input always prints the same report.

| Option | Default | Meaning |
|---|---|---|
| `--days` | `3` | Game time to simulate. |
| `--prestige-at` | never | Prestige a layer once its gain is at least this multiple of what is held. |
| `--play-challenges` / `--no-play-challenges` | on | Start and complete incomplete challenges. |

## studio

Scriptable level editing — the same operations the graphical studio performs,
so an agent can edit levels without opening a UI.

| Subcommand | Does |
|---|---|
| `validate` | Validate all levels in a project against the component schemas. |
| `add-entity` / `remove-entity` / `move-entity` | Entity edits (`add-entity` fills schema defaults). |
| `set-field` | Set one field of one component (creates the component if absent). |
| `set-layer` | Set an entity\'s draw-order `zIndex`. |
| `paint-tile` / `fill-region` | Edit a `tileMap` (tile id `0` erases). |
| `import-tmx` / `export-tmx` | Convert a Tiled `.tmx` map to a level file and back. |
| `save-prefab` / `place-prefab` | Save an entity as `prefabs/<name>.json`; place a prefab into a level. |
| `diff` | What differs between two level files, by entity and component (`--json`, `--exit-code`). |
| `lock` / `unlock` | Claim / release a level in a shared folder (advisory `<level>.lock`; exit 1 if someone else has it). |
| `merge` | Three-way merge `<base> <ours> <theirs>` by entity and component; exits 1 on conflict. |
| `export-levels` | Rewrite level files in canonical form (validated first). |
| `project-manifest` | Write or update `project.json`. |

### Merging level files in git

Level JSON merges badly line by line (a moved entity and an edited health bar collide on a line
neighbour). `studio merge` merges by entity and component instead, and writes the result over
**ours** the way a git merge driver must:

```gitattributes
# .gitattributes
*.level.json merge=level
```

```bash
git config merge.level.name "zarvan level merge"
git config merge.level.driver "zarvan studio merge %O %A %B"
```

Entities are matched by `name`; give the ones that matter a name. Where both sides changed the same
component differently, ours is kept and the exit code is 1, so git marks the file conflicted.
''',

  'reference/transports.md': '''# Calling operations (CLI · MCP · REST · JSON-RPC)

<!-- Generated by `dart run tool/gen_api_docs.dart --transports` in packages/zarvan_tools. Do not edit. -->

Operations are reachable four ways when their required runtime is available. Flutter-dependent operations use the configured `zarvan` CLI child process. Full parameter tables: [operations reference](operations.md). Walkthrough: [tutorial 6](../tutorials/06-agent-api.md).

## Example: `level.list`

List the project\'s level files with their entity count and lock state.

### CLI

```bash
zarvan level list
zarvan level list --json
```

### MCP (stdio or `POST /mcp`)

```json
{
  "jsonrpc": "2.0",
  "id": 1,
  "method": "tools/call",
  "params": {
    "name": "level.list",
    "arguments": {}
  }
}
```

### REST

```bash
curl -H "Authorization: Bearer \$TOKEN" -X POST http://127.0.0.1:7421/v1/level/list
```

### JSON-RPC

```bash
curl -H "Authorization: Bearer \$TOKEN" -H \'Content-Type: application/json\' -d \'{"jsonrpc":"2.0","id":1,"method":"level.list","params":{}}\' http://127.0.0.1:7421/rpc
```

## Catalogue size

This registry has **123** operations. The API serves all of them over MCP/HTTP when the configured `zarvan` CLI and Flutter SDK are available. CLI-backed operations (`game.build`, `project.create`, `project.upgrade`, `release.build`) run as child processes.

''',

  'reference/cheatsheet.md': '''# Cheat sheet

One page of the calls you\'ll use most. Each section links to the full story.

## Worlds, entities, components

```dart
final world = World(width: 800, height: 600, seed: 1);
registerCoreComponents(world);                 // + registerFlutterComponents / registerPlatformerComponents
final e = world.spawnWith([Position(10, 20)]); // or world.spawn() / world.spawnAt(x, y)
world.setComponent(e, Velocity(5, 0));
world.getComponent<Position>(e);               // Position? (null if absent)
world.hasComponent<Position>(e);
world.removeComponent<Velocity>(e);
world.destroy(e);
world.addSystem(MySystem());                   // order = phase, then registration order
world.step(1 / 60);                            // run all systems, flush events
world.systemOrder;                             // [\'orders\', \'turn\', …]
world.toJson();                                // inspect serialized state
world.checkPatch(json);                        // validate without applying
world.applyPatch(json, strict: true);           // update existing entities
world.save();    world.load(data);             // whole world incl. the random stream
```

Shortest start: `GameBuilder.create(width: 320, height: 240, fixedStep: 1 / 60)`.

→ [Writing games with less code](../concepts/authoring.md) · [ECS](../concepts/ecs.md) · [content as data](../concepts/content-as-data.md)

## Iterating a component store

```dart
final store = world.componentsOf<Position>();
for (var i = 0; i < store.length; i++) {
  final entity = store.entityAt(i);
  final pos = store.denseAt(i);
}
```

## Events

```dart
world.events.on<UnitDamagedEvent>((e) => …);
world.events.emit(MyEvent());
```

→ [Events reference](events.md)

## Platformer in five lines

```dart
registerPlatformerComponents(world);
final player = spawnPlayer(world, x: 100, y: 100, input: input, maxHealth: 100);
spawnEnemy(world, x: 400, y: 400, behaviorId: \'patrol\', maxHealth: 20);
installPlatformerSystems(world, player: player, behaviors: behaviors);
spawnHealthHudBar(world, source: player, x: 20, y: 20, width: 200, height: 20);
```

→ [Tutorial 1](../tutorials/01-hello-world.md) · [Platformer concepts](../concepts/platformer.md)

## Turn-based strategy in eight lines

```dart
final nav = GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1);
installStrategySystems(world, navigator: nav, cellSize: 48,
    aiTeams: {\'blue\': AggressiveAI()}, fog: false);
final u = spawnStrategyUnit(world, team: \'red\', col: 1, row: 6, cellSize: 48);
startTurnBasedGame(world, [\'red\', \'blue\']);       // after spawning
GridTapController(48).handleTap(world, worldPosition);   // in Scene.handleTap
submitOrder(world, u, MoveOrder(3, 4));           // or AttackOrder(enemyId)
endTurn(world);
```

→ [Tutorial 2](../tutorials/02-turn-based-strategy.md) · [Concepts](../concepts/turn-based-strategy.md)

## Turn-based quick reference

| I want to… | Call |
|---|---|
| Whose turn is it? | `turnStateOf(world)!.activeTeam` |
| Round number | `turnStateOf(world)!.round` |
| Who won? | `turnStateOf(world)!.winner` (null while playing) |
| Spend points | `trySpendActionPoints(world, unit, cost)` |
| Order a unit | `submitOrder(world, unit, MoveOrder(c, r))` |
| Cheapest path | `nav.findPath(from, to, blocked: …)` |
| Move-range cells | `nav.reachable(from, budget, blocked: …)` |
| Select / box-select | `selectAtCell` · `selectInBox` |
| Command the selection | `commandSelected(world, col, row)` |
| Can team see unit? | `canSee(world, team, entity)` |
| Chebyshev distance | `GridPosition.chebyshev(other)` |
| Run an AI turn | pass `aiTeams: {\'blue\': MyAI()}` |

## Default numbers

| Thing | Default |
|---|---|
| `spawnStrategyUnit` hp / attack / defense / action points | 10 / 3 / 0 / 3 |
| `OrderSystem` move cost / attack cost / attack range | 1 / 1 / 1 |
| `installCombat` damage | `max(1, attack − defense)` |
| Event cascade limit per flush | 20 rounds |
| `EngineView.fixedTimestepSeconds` | `null` (variable `dt`); typical opt-in value `1 / 60` |

## CLI

```bash
zarvan create my_game --template strategy_game
zarvan upgrade --ref main
zarvan lint assets/levels/main.level.json --playable
```

→ [CLI reference](cli.md)
''',

};
