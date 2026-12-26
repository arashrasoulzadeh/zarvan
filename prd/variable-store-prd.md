---
title: "Variable store PRD"
description: "Product requirements for scoped gameplay variables, runtime control and Studio editing."
---

# PRD for the variable store

## Status

Implemented for the first release. The requirements below describe the
accepted scope. Studio edits the same level data consumed by the runtime.
The [Studio guide](../docs/studio/user-guide.md) describes the authoring workflow
and [benchmarks](../docs/benchmarks.md) record measured local results.

## Implementation decisions

- Definitions, rules, hook bindings and entity overrides are stored in level JSON.
  Stable IDs preserve references through display-name changes.
- Game values live in `GameState.variables`. Scene and entity values live in
  world snapshots. Fresh levels initialize defaults. Pass game state to
  `SaveGame.save` and `SaveGame.load` for game-wide continuity.
- Writes and notifications are synchronous in simulation order. Batches commit
  before callbacks run. Callback writes are queued and bounded. Restoring a
  snapshot establishes the trigger baseline without firing rules.
- Named signals are delivered at event flush. Trigger zones produce a signal
  on contact entry when the trigger-zone integration is installed.
- Hook factories are trusted Dart registrations with typed parameter schemas.
  Studio supplies the built-in clamp hook and accepts a custom registry.
  Agent discovery includes registered schemas. Preview reports when hooks
  prevent predicting the final value.
- Values and rules refer to stable IDs. Changing a type can require a save
  migration through the existing versioned save API. Graph and AI state remain
  separate.

## Problem

Creators need shared, inspectable state for progression, counters, switches and other game rules. Today `GameState.data` carries free form data across scenes, AI memory serves individual behaviors, and graph variables belong to a graph. These mechanisms do not give creators one declared set of gameplay variables with type checks and a Studio workflow.

## Goal

Let a creator declare a variable, change it through gameplay logic, inspect its current value in Studio, and restore it with the appropriate game or scene state. The same definitions and validation should be usable from Dart and authoring tools.

## Users and scenarios

- A level designer declares a game integer `coins` and adds a pickup action that increases it. A door condition checks that it is at least 10.
- A designer declares a scene integer `waveNumber` that starts at zero when the scene starts fresh.
- A designer gives each enemy an entity boolean `isAlert`. AI reads its value and an action changes it for that entity.
- A developer reads and writes declared values from Dart using the same scope and type rules.

## Scope and lifetime

| Scope | Owner | Initialization and persistence |
|---|---|---|
| Game | Running game | Initialize from defaults for a new game. Carry across scene changes and include in game saves. |
| Scene | Current scene instance | Initialize from defaults on a fresh scene load. Include in a scene snapshot when one is saved and restore when that snapshot is loaded. |
| Entity | Entity instance | Initialize from its definition or authored instance override. Include with the entity in scene snapshots and restore with that entity. Remove on destruction. |

Reentering a scene starts fresh unless the game explicitly restores a snapshot. Prefab instances must not share mutable values. Entity references in saved data must use the existing snapshot identity and remapping rules. The implementation must confirm how those rules apply before exposing entity references in variable values.

## Requirements

### Definitions and values

- Declare a name, scope, type and default value. Support `bool`, `int`, `double` and `string` in the first release.
- Names must be unique within the owning scope or entity definition. References identify the scope and stable definition ID, plus the target entity for entity variables.
- Validate defaults, writes and action operands against the declared type. Reject invalid writes without changing the prior value and surface a useful error in authoring tools.
- Use explicit numeric conversions where needed. Define and document whether integer values may be assigned to doubles. The proposed default is to allow that conversion and reject fractional values for integers.
- Support entity instance overrides of defaults. Clearing an override restores the declared default.
- Keep definitions separate from runtime values so editing a live value does not silently change project defaults.
- Assign stable IDs to definitions. References and saved values use IDs so display names can change safely. Show a preview of references when renaming and update displayed names on confirmation.
- Initialize runtime storage from the predefined registry. Create entity values on spawn and release them on destruction. Release scene values on unload and game values when the game ends. This cleanup follows ownership and does not depend on Dart garbage collection timing.
- Allow per entity overrides in Studio. Keep live editing limited to playtest in the first release.

### Runtime control

- Provide reads, writes and existence checks through a public Dart API. Address variables by scope and ID, with an entity target where required. Provide name lookup for authoring and convenience.
- Provide actions for setting values, incrementing or decrementing numbers, and toggling booleans. Reject operations on incompatible types.
- Provide conditions for equality and inequality, numeric comparisons, and boolean checks. Make these available to existing trigger and action workflows where applicable.
- Apply writes at a documented deterministic point in the simulation. Define ordering for multiple writes in one tick and expose the resulting value to subsequent systems consistently.
- Emit change notifications for actual value changes with scope, name, target when applicable, and old and new values. Avoid recursive notification loops by documenting when listeners run.
- Expose read and write operations through the existing operation registry for tools and agents, with validation and clear errors for missing definitions or targets.

### Hooks, listeners and triggers

- Support multiple extensible before and after hooks per variable. Trusted Dart code can register custom hooks for game specific behavior. Studio can select registered hooks and configure their parameters when a schema is available.
- Before hooks may inspect, transform or reject a proposed value. Validate the final value against its declared type before writing. A rejected write leaves storage unchanged and emits no change event.
- After hooks receive the committed old and new values and may request other actions. They cannot undo the original write by rejecting it. Report hook errors with the variable and hook identity.
- Listeners subscribe to changes for a variable or scope and receive a subscription handle. Release subscriptions explicitly or when their owner is disposed. Equal values do not produce change notifications.
- Triggers evaluate conditions after a committed change and can run configured actions. By default, fire when a condition changes from false to true, and rearm when it becomes false. Define initial evaluation so loading a save does not accidentally fire triggers.
- Run hooks and notifications in a documented deterministic order. Queue writes requested during notification and process them in order at the defined simulation boundary. Detect cycles or excessive chained writes and report them without hanging the simulation.
- Custom hooks are trusted runtime code and can perform arbitrary game logic. Deterministic games must keep hook behavior deterministic. Only registered, serializable hook identifiers and parameters belong in authored data.

### Runtime performance

- Resolve names and stable IDs when loading definitions. Use compact runtime handles for repeated access and keep stable IDs in project files and saves. Rebuild handles on load.
- Choose storage suited to each type using profiling. Avoid JSON parsing and repeated name resolution in the gameplay hot path. Measure typed arrays against simpler storage before adopting them.
- Index triggers by their declared dependencies. Evaluate only affected triggers after changes. Allow custom triggers to declare dependencies or explicitly opt into broader evaluation.
- Skip hook and listener dispatch when none are registered. Queue writes requested during notifications in deterministic order and bound chained processing. Report the chain when a limit is reached.
- Keep runtime bookkeeping separate from optional playtest history. Disable history and editor inspection overhead in normal gameplay.

### Constraints, batches and permissions

- Support numeric bounds and optional string length limits in definitions. Validate after before hooks and show constraints in Studio and agent schemas.
- Support atomic batches of writes. Validate all targets and proposed values before committing any. Publish changes in a defined order after the whole batch commits.
- Define hook behavior for batches. Before hooks must not perform irreversible side effects during validation. After hooks run only on a successful commit. Report unsupported hooks before attempting an atomic batch.
- Allow definitions to restrict writes to specified actions or systems. Enforce restrictions at the shared write API and return a structured reason on denial. Treat caller identity as trusted runtime context, not a string supplied by the caller.

### Reusable definitions

- Let entity templates declare reusable sets of variables. Each instance holds independent values and may override defaults.
- Show inherited definitions and overrides in Studio. Validate duplicate IDs and names when templates are combined.

### Studio

- Provide a variable panel to create, inspect, rename and edit definitions by scope. Show type and default fields with validation feedback.
- Let creators select declared variables in action and condition editors. Filter operations and inputs by type.
- Show live values during playtest and allow explicit changes to runtime values. Stop or reset playtest without altering authored defaults.
- Support undo and redo for authored changes. Warn about references affected by renaming or deleting a definition and show where they occur before the edit is applied.
- Provide a dependency inspector showing known readers, writers, triggers, hooks and listeners for the selected variable. Show its default and live value. Mark references from custom code as unknown when they cannot be indexed.
- Provide a bounded playtest timeline with tick, variable ID, target, old and new values and source. Let creators trace a trigger or action back to the change that caused it.

### Agent access

- Expose definition listing, value reads, validation, change preview and authorized writes through the operation registry. Include batch preview and application where supported.
- Return structured errors with variable ID, scope, target, expected type and allowed operations. Include registered hook names and parameter schemas in discovery.
- Preview must not mutate values or run hooks with side effects. If custom hook results cannot be predicted safely, report that limitation in the preview.
- Make playtest access explicit. Deployed game access follows the host's authorization and write permissions. Include source and correlation IDs in change records when available.

### Persistence and compatibility

- Serialize game values with game saves and scene and entity values with their scene snapshots. Preserve existing save behavior when no variables are declared.
- Restore values by definition and scope. Use defaults for missing values in older saves. Report incompatible values and provide a migration path for renamed or changed definitions.
- Preserve existing `GameState.data`, `AIState.memory` and graph local variables. Define how game variable storage integrates with `GameState` without collisions or implicit migration of arbitrary keys.
- Make the save and load behavior explicit when a game uses `SaveGame` without passing a game state or without restoring a scene snapshot.

### Integration boundaries

- Keep the storage and validation in pure Dart. Studio and Flutter consume the public API without introducing Flutter dependencies into simulation.
- Reuse existing command, operation and schema conventions where appropriate. Determine the exact write mechanism from the world system ordering before implementation.
- Graph variables remain local to their graph. Any future access to gameplay variables from graphs must use explicit references.

## Example workflow

1. Declare game variable `coins` as `int` with default `0`.
2. Configure a pickup to increment `coins` by `1`.
3. Configure a door to open when `coins` is at least `10`.
4. Playtest, inspect the live value, and change it to `10` to check the door.
5. Save and reload the game. The value is restored. Ending playtest leaves the authored default at `0`.

## Acceptance criteria

- Two entity instances initialized from one definition can hold different values without affecting each other.
- A game variable survives a scene change and a save/load cycle. A scene variable resets on a fresh load and is restored from a scene snapshot.
- Invalid defaults, missing targets and incompatible writes produce actionable errors and do not corrupt values.
- Repeated runs with the same initial state and inputs produce the same variable values and change order.
- A creator can configure the pickup and door example in Studio, playtest it, save the project, and reopen it with the same definitions and references.
- Renaming or deleting a referenced variable identifies affected references. Authored edits can be undone.
- Existing projects and saves without variable definitions continue to load.

## Success measures

The pickup and door workflow can be authored and verified without custom Dart. Measure completion and errors in a creator playtest. Track whether creators can identify and fix a type error from the Studio message. Establish numeric targets after the first usability session.

### Performance and acceptance

Benchmark on target platforms against equivalent existing game logic and a simple store baseline. Record CPU time, allocation and memory use, and median and tail tick times. Establish release budgets from baseline measurements before claiming a speed improvement.

| Workload | Measure |
|---|---|
| 10,000 reads per tick | CPU time and allocations |
| 1,000 writes per tick | Write latency and tick time |
| 1,000 triggers | Dispatch time for one changed dependency and for widespread changes |
| 10,000 entity instances | Memory use and spawn and destruction cost |
| Long listener chains | Worst tick time and limit reporting |

Acceptance includes the following outcomes.

- Unaffected triggers do not run, and variables without hooks avoid hook dispatch.
- Failed batches leave all values unchanged and emit no change notifications. Successful batches expose the complete committed state to listeners.
- Denied writes and invalid constraints produce structured errors. Template instances remain independent.
- Studio identifies indexed references and displays the cause of a playtest change. An agent can discover definitions, validate a write and preview its effects without changing state.
- Benchmark results and remaining performance limits are documented for each measured platform.

## Outside the first release

Collections, object references, computed variables, expression languages, multiplayer replication and automatic migration of arbitrary existing game state keys are outside the first release. Existing graph variables and AI memory retain their current behavior.

## Delivery phases

The phases describe delivery boundaries for the first release. Performance measurements and deterministic behavior checks begin with core storage and continue through each phase.

| Phase | Deliverable | Exit evidence |
|---|---|---|
| 1. Core storage | Registry, stable IDs, typed values, scopes, defaults and lifecycle cleanup | Independent entity values and repeatable reads and writes |
| 2. Runtime logic | Actions, conditions, hooks, listeners, triggers and cycle protection | A change activates only relevant triggers and chained writes terminate predictably |
| 3. Advanced control | Atomic batches, constraints, permissions and reusable definitions | Failed batches leave state unchanged and denied writes report a reason |
| 4. Persistence | Game saves, scene snapshots, migration and compatibility | Scope values survive the appropriate restore paths and older saves load |
| 5. Studio and agents | Editor, dependency inspector, playtest timeline and discoverable operations | The coin and door workflow can be authored in Studio and inspected by an agent |
| 6. Performance | Platform benchmarks, profiling, regression budgets and optimization | Publish measured results against baselines and document remaining limits |

## Additional coding and performance recommendations

- Keep one shared write path for validation, permissions, hooks and notifications. Use it from Dart, actions and agent operations so behavior stays consistent.
- Keep project IDs separate from runtime handles. Validate handle generation or ownership after entity destruction to prevent stale references from reaching a reused slot.
- Avoid allocations on frequent reads where profiling shows a benefit. Reuse bounded queues where safe and cap diagnostic buffers. Measure memory after repeated scene loads and entity churn.
- Keep serialization and editor metadata outside frequent simulation paths. Use versioned, deterministic serialization for saves and migration.
- Use a small public API with documented ownership and error behavior. Keep storage internals private and test behavior through public interfaces.
- Add deterministic replay and property based checks for write ordering, batch failure, type conversion and subscription cleanup. Include regression cases for bugs found during playtest.
- Track benchmark regressions on stable runners with platform specific budgets. Investigate noisy measurements before treating them as release failures.
- Keep custom hooks synchronous within the simulation contract. Route external work through host integration and apply results at an explicit simulation boundary.

## Compatibility and validation

Older levels and saves without variable data retain their existing behavior.
Use the save version and migration callback when changing a persisted type or
removing a definition. Run the core, physics, Flutter save and Studio widget
tests after changes. Run the variable benchmark on each target platform before
setting a release budget. Creator usability sessions and measurements on other
platforms remain to be collected.
