---
title: "zarvan_tools"
description: "Pure-Dart configurable build pipeline runner with dependency graph validation, bounded parallelism, content-addressed caching, and JSONL events."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">PURE DART · ZERO FLUTTER · BUILD DAG RUNNER</p>

# Build pipeline

`zarvan_tools` is ZARVAN's pure-Dart declarative build-pipeline engine. It parses versioned `zarvan.build.yaml` graphs, validates step IDs, dependencies, and cycles before running, schedules independent ready steps up to `maxParallel`, restores unchanged outputs from a content-addressed cache, and emits structured JSONL progress, log, and artifact events.

**Runtime:** Pure Dart (`sdk: ^3.9.0`) · **Audience:** tool builders, CLI/CI hosts · **Internal dependencies:** none (`crypto`, `path`, `yaml` only)
</div>

## Install and import

Not published on pub.dev yet (pre-1.0). Depend on it via Git in `pubspec.yaml`:

```yaml
dependencies:
  zarvan_tools:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_tools
      ref: main
```

```dart
import 'package:zarvan_tools/build.dart';
```

## Quick start: run a pipeline in Dart

```dart
import 'package:zarvan_tools/build.dart';

const configYaml = '''
version: 1
pipeline:
  maxParallel: 3
  onFailure: stop
  steps:
    validate:
      uses: command
      with:
        command: dart
        args: [--version]
    report:
      uses: command
      needs: [validate]
      with:
        command: dart
        args: [--version]
      onFailure: continue
''';

Future<void> main() async {
  final config = PipelineConfig.fromYaml(configYaml);
  final result = await PipelineRunner(
    projectDirectory: '.',
    handlers: const [CommandStepHandler()],
    cache: FilePipelineCache(projectDirectory: '.'),
    eventLogFile: '.zarvan/build/runs.jsonl',
  ).run(
    config,
    onEvent: (event) {
      print('${event.kind.name} (${event.stepId ?? 'pipeline'})');
    },
  );

  print('Run ${result.runId} succeeded: ${result.succeeded}');
}
```

## Verbose Flutter builds

Use `zarvan build web --release --verbose` to forward Flutter's verbose output.
Silent Flutter commands emit a heartbeat about every 15 seconds. The progress
percentage counts completed steps and can stay at 75% during compilation.
Review verbose logs for sensitive arguments before sharing them.

## Pipeline YAML schema (`zarvan.build.yaml`)

```yaml
version: 1
pipeline:
  maxParallel: 4
  onFailure: stop        # "stop" (default) or "continue"
  steps:
    validate_assets:
      uses: zarvan.assets.validate
      with:
        manifest: zarvan.assets.yaml
    pack_assets:
      uses: zarvan.assets.pack
      needs: [validate_assets]
      inputs:
        - zarvan.assets.yaml
        - assets/i18n/en.json
      outputs:
        - assets/packs
      with:
        manifest: zarvan.assets.yaml
        outputDirectory: assets/packs
    analyze_code:
      uses: command
      with:
        command: dart
        args: [analyze, --fatal-infos]
        cwd: .
        env:
          CI: "true"
      onFailure: continue
```

| Field | Scope | Meaning |
|---|---|---|
| `version` | Top level | Must be `1` (defaults to `1` if omitted). |
| `pipeline.maxParallel` | Pipeline | Positive integer cap on concurrently running ready steps (default `4`). |
| `pipeline.onFailure` | Pipeline / Step | `stop` (halt new scheduling on failure) or `continue` (run independent branches while blocking dependents). |
| `steps.<id>.uses` | Step | Registered `PipelineStepHandler.type` (e.g. `command`, or host-registered handlers). |
| `steps.<id>.needs` | Step | List of prerequisite step IDs that must reach `succeeded`. |
| `steps.<id>.maxAttempts` | Step | Total handler attempts including the first (positive integer, default `1`). |
| `steps.<id>.retryDelaySeconds` | Step | Fixed non-negative delay between attempts (default `0`). |
| `steps.<id>.timeoutSeconds` | Step | Optional positive integer deadline for handler execution; cancellation is cooperative. |
| `steps.<id>.resources` | Step | Optional list of exclusive resource names held throughout the step, including cache and artifact operations. |
| `steps.<id>.inputs` | Step | Project-relative files or directories hashed for `FilePipelineCache`. |
| `steps.<id>.outputs` | Step | Project-relative files or directories cached, restored on hit, and emitted as `artifactPublished` events. |
| `steps.<id>.with` | Step | Arbitrary YAML mapping passed to the handler via `context.step.options`. |

!!! note "Host-specific step handlers"
    `zarvan_tools` itself ships `CommandStepHandler` (`uses: command`) with no Flutter or `zarvan_core` dependency. The `zarvan build` CLI host registers `zarvan.assets.validate`, `zarvan.assets.pack`, and `zarvan.assets.remote-manifest` alongside `command`; `zarvan build-release` routes `release.preflight`, `release.assets`, and platform builds through the same `PipelineRunner`.

Named resources prevent conflicting steps from running at the same time within
one pipeline run. For example, give two steps `resources: [flutter-sdk]` to
serialize work that modifies the same SDK while unrelated steps can still run
in parallel. Names are case-sensitive, non-empty, trimmed and unique per step.
All requested resources are acquired together; a failed step releases them.
These are scheduler locks, not filesystem or cross-process locks. Resource
names do not change the content-cache key.

## Extending with a custom `PipelineStepHandler`

Custom hosts or build servers implement `PipelineStepHandler` and pass it to `PipelineRunner`:

```dart
class PrintSummaryHandler implements PipelineStepHandler {
  const PrintSummaryHandler();

  @override
  String get type => 'custom.summary';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    context.reportProgress(0.5, 'Reading dependency outputs');
    final upstream = context.dependencyOutputs['validate'];
    context.log('Upstream outputs: $upstream');
    context.reportProgress(1.0, 'Done');
    return const StepResult(outputs: {'summaryReady': true});
  }
}
```

## Key exported APIs

| Symbol | Role | Key members |
|---|---|---|
| `PipelineConfig` | Parsed version-1 pipeline definition | `version`, `maxParallel`, `onFailure`, `steps`, `PipelineConfig.fromYaml(source)` |
| `PipelineStepConfig` | Single DAG node configuration | `id`, `uses`, `needs`, `inputs`, `outputs`, `resources`, `options`, `onFailure`, `timeout`, `maxAttempts`, `retryDelay`, `PipelineStepConfig.fromMap(id, map)` |
| `FailurePolicy` | Failure handling policy enum | `stop`, `continueOnError` (maps to YAML `'continue'`) |
| `PipelineExecutorCapabilities` | Read-only executor discovery | `stepTypes`, `supportsStepType(type)`, `cacheEnabled`, `eventPersistenceEnabled`, `toJson()` |
| `FilePipelineArtifactStore` | Opt-in local retained artifacts | `retain(runId, stepId, output)`, `export(reference, destination)` |
| `PipelineHistory` / `PipelineHistoryRun` | Read-only persisted run history | `read(file)`, `runs`, `invalidLines`, `find(runId)`, `toJson()` |
| `PipelineInspection` | Validated graph and possible parallel batches | `config`, `batches`, `toJson()` |
| `PipelineRunner` | Validates DAG, schedules ready steps, writes JSONL | `run(config, {runId, onEvent, cancellation, targets, rerunSteps, useCache})`, `inspect(config, {targets})`, `capabilities`, `projectDirectory`, `cache`, `eventLogFile` |
| `PipelineStepHandler` | Contract for step executors | `type`, `run(PipelineStepContext context)` |
| `PipelineStepContext` | Runtime context handed to a step | `projectDirectory`, `step`, `dependencyOutputs`, `emit`, `cancellation`, `log(message)`, `reportProgress(fraction, [message])` |
| `CommandStepHandler` | Built-in `command` step executor (`runInShell: false`) | Supports `with.command`, `with.args`, `with.cwd`, `with.env`; streams `stdout`/`stderr` separately |
| `PipelineCache` / `FilePipelineCache` | Content-addressed step cache interface & local implementation | `keyFor(step, dependencyOutputs)`, `restore(step, key)`, `store(step, key, outputs)` (default `.zarvan/cache/build`) |
| `PipelineArtifactReference` | Correlated artifact metadata | `runId`, `stepId`, `path`, `size`, `sha256`, `kind`, `toJson()` |
| `PipelineEvent` | Structured run/step event with `overallProgress` | `runId`, `kind`, `stepId`, `timestamp`, `message`, `progress`, `exitCode`, `stream`, `artifactPath`, `artifactSize`, `artifactSha256`, `cacheKey`, `overallProgress`, `sequence`, `artifactKind`, `artifactReference`, `fromJson()`, `toJson()` |
| `PipelineEventKind` | Lifecycle and output event kinds | `pipelineStarted`, `pipelineSucceeded`, `pipelineFailed`, `stepStarted`, `stepProgress`, `stepLog`, `stepSucceeded`, `stepCacheHit`, `artifactPublished`, `stepFailed`, `stepBlocked` |
| `PipelineResult` / `PipelineStepResult` | Final execution status and outputs | `runId`, `steps`, `succeeded`, `cancelled`, `state` (`PipelineStepState`), `outputs`, `error`, `exitCode` |

## Retained artifacts

Embedded hosts can opt into `FilePipelineArtifactStore(projectDirectory: root)`
by passing it as `PipelineRunner(artifactStore: store, ...)`. The runner copies
declared file and directory outputs before emitting artifact metadata, including
outputs restored from cache. Retention errors fail the publishing step. The
reference describes the staged copy rather than a later read of the mutable
workspace. `await store.export(reference, destination)` verifies the retained
bytes and staged export before publishing to a new path; the parent must exist.

Storage defaults to `.zarvan/build/artifacts`, uses a digest of the complete
reference as its directory key, and never uses run IDs or declared paths as
store lookup paths. Links and paths overlapping the store are rejected.
Directory digests cover regular file paths and bytes (not empty directories,
permissions or timestamps). Copies preserve empty directories but do not
promise metadata preservation. Retention is disabled by default; there is
no automatic eviction. The store assumes trusted, stable local filesystem
paths and no concurrent hostile modifications. It is not a sandbox or
authorization mechanism. A remote host must authorize requests and isolate
workspaces. For CLI builds, use `zarvan build --retain-artifacts`. Find run IDs and
artifact paths with `zarvan build --history --json`, then export a retained
artifact without running the build again:

```bash
zarvan build --export-artifact build/game.zip --run-id RUN_ID \
  --artifact-step package --destination ./saved-game.zip
```

The destination is relative to the invoking working directory, not the
project root. Choose a new path with an existing parent. Use canonical
filesystem paths where system directories are symbolic links (for example
on macOS). Builds without retention still report metadata, but export fails
if no retained copy exists. HTTP download integration remains a follow-up.

## Persisted build history

`zarvan build --history` lists recorded local runs. Add `--json` for a
versioned summary or `--run-id RUN_ID --json` for one run with its events.
The API `PipelineHistory.read(File(...))` reads existing JSONL, including
legacy events, without loading pipeline configuration or executing work.
It groups events by unique run ID in file order and reports recorded
success, failure or incomplete status, observed step states and artifact
references. Incomplete means no terminal event was recorded; it does not
prove a process is still running. Cancelled runs are recorded as failed in
the current event protocol. Malformed or uncorrelated lines are reported
by line number. Missing history is empty; no files are created.

The reader streams lines but retains events in memory. It does not impose
retention limits, repair log corruption, deduplicate events or store artifact
bytes; historical artifact metadata does not imply the file still exists.

## Pipeline inspection and dry run

Use `runner.inspect(config)` or `zarvan build --dry-run` to validate the
same dependency graph used by execution without starting handlers, restoring
cache entries or writing run events. Add `--json` for one versioned JSON
object describing steps, dependencies, declared inputs/outputs, resources,
resolved failure policies and retry/timeout settings. Handler options are
omitted to avoid exposing potentially sensitive configuration values.

The reported batches are a conservative, deterministic possible schedule
assuming all steps succeed and each batch finishes together. They respect
configuration order, dependencies, resource conflicts and `maxParallel`.
Actual execution may overlap batches when individual steps finish early.
Dry run validates graph structure and registered handler types, not SDK
availability, handler-specific options, input existence or cache hits.

## Executor capabilities

Use `runner.capabilities` or run `zarvan build --capabilities` to discover
the local executor's registered step types and configured features without
reading a pipeline YAML file or executing any work. The CLI writes a single
version-1 JSON object (not run-event JSONL), including the host platform,
supported pipeline config versions, sorted step types, and scheduler features.
The report distinguishes configured cache/event persistence from the general
ability to emit structured events and artifact metadata. Cancellation and
timeouts are cooperative, and locks are scoped to one run. Registered step
types do not guarantee that SDKs, external commands or credentials exist, or
that custom handlers implement prompt cancellation. This is capability
discovery, not a remote executor or a dependency preflight.

## Cancellation

Pass a `PipelineCancellation` to `PipelineRunner.run(config, cancellation: token)`
and call `token.cancel()` from the host when a run should stop. Pending steps
become blocked, active handlers receive the shared token through their context,
and the runner waits for active work to settle before releasing resources.
Custom handlers should use `context.cancellation.throwIfCancelled()` at safe
checkpoints or await `whenCancelled` during cancellable work.

The built-in command handler terminates its direct child process on cancellation
and waits for process exit and output streams to finish. This does not guarantee
termination of an entire descendant process tree. Cache and artifact operations
already in progress can finish; a cancelled handler is not cached as successful.
The result exposes `cancelled`; cancelled runs use the existing failed/blocked
event categories with cancellation messages, preserving event-enum compatibility.
The standalone `zarvan build` command handles Ctrl-C (SIGINT), and SIGTERM
on non-Windows platforms, by requesting cooperative cancellation. A cancelled
run returns exit code `130` after the active handlers settle and JSONL events
are flushed. Embedded callers of `BuildCommand.runForProject` may provide
their own cancellation token. This does not yet cover the separate Flutter
compilation/install processes or the legacy release command.

## Step timeouts

Set `timeoutSeconds: 300` on a YAML step or pass `timeout: Duration(...)`
to `PipelineStepConfig`. The deadline starts when the handler executes, not
while waiting for resources, dependencies or cache restoration. A timeout
signals that handler's cancellation token, waits for it to settle, and records
a `TimeoutException` as a step failure. Normal failure policy applies;
independent steps can continue under `onFailure: continue`. Locks remain held
until the handler settles. A handler that ignores cancellation can overrun its
deadline; this is not a hard execution limit for arbitrary custom code. The
built-in command handler terminates its direct child, with the same process-tree
limitations as run cancellation. Cache hits do not execute a timed handler.

## Retry policy

Set `maxAttempts: 3` and optionally `retryDelaySeconds: 2` on a step
to allow up to three handler attempts. Retries are disabled by default.
Only enable retries for handlers that can safely repeat work after a partial
failure; the runner does not roll back files or external side effects.
Each attempt receives a one-based `context.attempt` and a fresh configured
timeout. Cancellation is not retried and interrupts a pending retry delay.
The step retains its execution slot and exclusive resources across attempts
and delays. A failed attempt emits a log and resets step progress; the final
failure policy applies only when attempts are exhausted. Cache lookup occurs
before attempts and only a successful handler result is eligible for caching.
A cache hit skips retries entirely.

## Versioned event protocol

`PipelineEvent.toJson()` emits protocol `version: 1` and the existing event
fields. Runner-generated events carry a one-based `sequence` within each run,
assigned in emission order, including events from parallel steps. Use
`(runId, sequence)` to order or deduplicate events within a run. Hosts must
choose unique run IDs when aggregating multiple executors. Historical logs
without version or sequence remain readable via `PipelineEvent.fromJson`;
unknown additional fields are ignored and unsupported versions or malformed
known fields are rejected. A legacy event has no reliable sequence number.

Artifact events include `artifactKind` (`file` or `directory`) in addition to
the existing path, size and digest. `event.artifactReference` exposes the
correlated run ID, step ID, path, size, digest and optional kind. File digests
hash the file bytes; directory digests hash the JSON list of sorted relative
file paths and their individual SHA-256 digests. Directory sizes sum the file
sizes. These are publication-time metadata, not immutable retained copies,
download URLs, or authorization to access the filesystem. Artifact storage
and download resolution are separate executor responsibilities.

## Cache controls and targeted builds

Use `zarvan build --no-cache` to skip both cache reads and writes for the
current run. `--target package` runs only the named target and its transitive
prerequisites. Repeat the flag for multiple targets; dry-run inspection also
accepts targets. The full graph is validated before selection.

`--rerun-step compile` bypasses cache reads for the selected step and all
its downstream dependents in the chosen graph, while still storing successful
results. Other selected steps keep their normal cache behavior. Combine
`--target package --rerun-step compile` to rebuild only the package closure,
forcing compile and the relevant dependents. Unknown or excluded rerun IDs
are rejected before execution. The Dart API exposes `targets`, `rerunSteps`
and `useCache` on `PipelineRunner.run`; inspection accepts `targets`.

Cache misses and bypasses emit log diagnostics. A missing or invalid entry
is reported as a miss; the generic cache interface does not distinguish every
underlying validation failure. No persistent cache entries are deleted by
these flags.

## Content caching and JSONL event stream

When a step declares **both** non-empty `inputs` and non-empty `outputs`, `FilePipelineCache` hashes:

- Step `id`, `uses`, sorted `options` (`with`), and `outputs`
- Direct `dependencyOutputs`
- Every input file or directory tree under `projectDirectory`

On a cache hit, `PipelineRunner` restores the cached files/directories, skips execution, and emits `stepCacheHit` plus `artifactPublished` events. Every run appends one JSON object per line to `eventLogFile` (`.zarvan/build/runs.jsonl` under `zarvan build`):

```json
{"runId":"local-1733356800","kind":"pipelineStarted","stepId":null,"timestamp":"2026-12-05T00:00:00.000Z","overallProgress":0.0}
{"runId":"local-1733356800","kind":"stepStarted","stepId":"pack_assets","timestamp":"2026-12-05T00:00:00.010Z","overallProgress":0.0}
{"runId":"local-1733356800","kind":"artifactPublished","stepId":"pack_assets","timestamp":"2026-12-05T00:00:00.120Z","artifactPath":"assets/packs/shared.zarvanasset","artifactSize":2048,"artifactSha256":"...","overallProgress":0.5}
{"runId":"local-1733356800","kind":"pipelineSucceeded","stepId":null,"timestamp":"2026-12-05T00:00:00.125Z","overallProgress":1.0}
```

!!! warning "No shell interpolation in `command` steps"
    `CommandStepHandler` spawns processes with `runInShell: false`. Pass the executable in `with.command` and each argument as a separate string in `with.args`; shell operators like `&&`, pipes, or globs are not parsed by a shell.

## Agent-friendly CLI, summaries, and maintenance

`zarvan build` adds compact output, inspection, and cache maintenance flags:

- `--json-summary` — emit a single compact JSON object at the end of the run (`version`, `runId`, `status`, `exitCode`, `durationMs`, per-step `state`/`durationMs`/`cacheStatus`/`cacheReason`/`exitCode`/`errorTail`, and `artifacts`) instead of streaming every `stepLog` line.
- `--no-color` — disable ANSI colors in terminal output (also honors `NO_COLOR`).
- `--dry-run --format=mermaid|dot` — export the validated dependency graph in Mermaid or Graphviz DOT format. Text and JSON `--dry-run` reports also probe the local cache when `--cache` is enabled.
- `--schema` — print the JSON Schema for `zarvan.build.yaml`.
- `--explain <stepId>` — inspect a single step's resolved config, dependencies, cache probe outcome, and last recorded run state.
- `--prune-cache` — evict expired or excess entries from `.zarvan/cache/build` using `--cache-max-age-days` and `--cache-max-bytes`.
- `--history` filters — combine `--latest`, `--limit <N>`, `--status <succeeded|failed|incomplete>`, and `--step <id>` to narrow history queries.

In human output mode, `zarvan build` prints an end-of-run summary table with step status, duration, cache outcome, and artifact sizes, plus the last stderr lines for any failed step. When `--json` or `--json-summary` is set, argument validation errors are also emitted as structured JSON (`type: "error"`, `code`, `message`, `hint`, `exitCode`).

`PipelineEvent` adds optional `durationMs`, `cacheStatus`, and `cacheReason` fields in protocol version `1`. `PipelineRunner.run` also accepts optional `stepDurationHints` (loaded automatically by `zarvan build` from prior runs) to schedule ready steps longest-critical-path first. `FilePipelineCache` uses streaming SHA-256 hashing, single-pass copy+hash on `store()`, bounded concurrent input hashing, and an in-memory `(size, modifiedMicros)` stat fast-path.

## Next steps

- [`zarvan_tools`](../packages/zarvan_tools.md) and [CLI reference (`build`)](../reference/cli.md#build) — running `zarvan build --json` and `zarvan build-release`
- [`zarvan_core/assets.dart`](../core/assets.md) and [ZARVAN asset packs](../concepts/zarvan-assets.md) — configuring `zarvan.assets.*` steps
- [Package README](../../packages/zarvan_tools/README.md) and [active build-pipeline backlog](https://github.com/arashrasoulzadeh/zarvan/blob/main/TODO.md#build-pipeline-and-remote-execution)

## Profiles, plugins and lifecycle hooks

Select a named profile with `--build-profile ci`. Top-level `profiles` entries
recursively override `pipeline` settings. `pipeline.plugins` defines versioned
aliases for registered handlers. A step's `with` values override plugin defaults.
`pipeline.hooks` accepts ordered lists of step IDs without `needs` for `before`,
`after`, `onFailure` and `finally`. Cleanup runs after cancellation as well.

Use `when` with `profile`, `platform`, `env`, `output`, `all`, `any` or `not`.
Skipped steps succeed with `outputs.skipped: true`. A `matrix` mapping expands
one step per combination, up to 64. Use `${matrix.target}` in step values.
See the [build guide](https://meetarash.ir/zarvan/tools/build/) for examples.

Built-in modules include `zarvan.quality`, `zarvan.coverage`, `zarvan.benchmark`,
`zarvan.archive`, `zarvan.artifact.manifest`, `zarvan.notify`,
`zarvan.deploy.http` and `zarvan.deploy.command`. Deployment requires
`ZARVAN_ALLOW_DEPLOY=1`. HTTPS delivery also requires `allowedHosts`.
Declare environment secret aliases in `pipeline.secrets` and use `tokenSecret`
or `secretEnv` to pass them to trusted handlers. Runs with secrets disable cache.
