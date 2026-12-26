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

## Build a game from the CLI

```bash
zarvan build web --project-dir ../my_game --release
zarvan build android --project-dir ../my_game --release
```

The command resolves Flutter dependencies, runs the optional project pipeline,
then compiles the target. Android selects an App Bundle. Set
`gameBuild.defaultTarget` in the pipeline YAML to build without a positional
target. The YAML must also contain `pipeline.steps`, which may be an empty map.
See the [CLI reference](../reference/cli.md#build) for targets and options.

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
    `zarvan_tools` itself ships `CommandStepHandler` (`uses: command`) with no Flutter or `zarvan_core` dependency. The CLI registers `zarvan.flutter`, `zarvan.assets.validate`, `zarvan.assets.pack`, and `zarvan.assets.remote-manifest` alongside `command`. Platform builds and `zarvan build-release` use the same `PipelineRunner` for dependencies, preparation, compilation and installation where applicable.

## Flutter steps and build tracing

Use `zarvan build web --release --verbose` to forward Flutter's verbose logging.
Flutter output is streamed into the console, JSONL events and build history.
When Flutter is silent, a heartbeat is emitted about every 15 seconds. The
progress percentage counts completed steps and can remain at 75% during compilation.
Verbose output may contain paths or command arguments, so review logs before sharing.


`zarvan build <platform> --json` runs dependency resolution, the configured
project pipeline and compilation under one run ID. `build-install` also
records installation, and `build-release --json` records release preparation
and platform builds. Flutter stdout and stderr become `stepLog` events.
Lifecycle events include the step ID, run ID and sequence. The CLI persists
events in `.zarvan/build/runs.jsonl`. Use `zarvan build --history --json` to
inspect previous runs. Platform builds explicitly resolve dependencies before
passing `--no-pub` to compilation.
For a cached offline dependency resolution, run
`zarvan build web --release --offline`. Missing cached packages still cause
the dependency step to fail.

For custom Flutter commands inside a project pipeline, use the built-in handler.

```yaml
version: 1
pipeline:
  steps:
    compile_web:
      uses: zarvan.flutter
      with:
        args: [build, web, --release, --no-pub]
```

This example compiles explicitly when running `zarvan build` without a platform.
When using `zarvan build web`, compilation is already added automatically.
The handler accepts `pub get`, `build` and `install`. Custom build steps
require `--no-pub`. Declare a `pub get` prerequisite when dependencies need
refreshing. Direct Flutter executables
in `command` steps are rejected. Agents should use the engine commands or
`game.build` and `release.build` operations. Trusted shell commands and
external processes remain outside this enforcement boundary. Avoid printing
secrets, since subprocess output is recorded in the build log.

Named resources prevent conflicting steps from running at the same time within
one pipeline run. For example, give two steps `resources: [flutter-sdk]` to
serialize work that modifies the same SDK while unrelated steps can still run
in parallel. Names are case-sensitive, non-empty, trimmed and unique per step.
All requested resources are acquired together; a failed step releases them.
These are scheduler locks, not filesystem or cross-process locks. Resource
names do not change the content-cache key.

## Console output

The default `--console=auto` displays a progress bar and colored step results
on an interactive terminal. Redirected output, CI and dumb terminals use
one line per event with fields such as `event`, `run`, `seq`, `time`,
`step`, `progress` and `message`. String values use JSON quoting. Errors and
subprocess stderr go to stderr. Terminal control sequences are removed from
human-readable subprocess messages.

```bash
zarvan build web --release --console=plain
zarvan build web --release --ascii --no-color
zarvan build web --release --json > build-events.jsonl
```

`--console=plain` forces line-oriented output even on a terminal.
`--console=pretty` enables the interactive display in CI when stdout is a
capable terminal. It still uses plain records for pipes and `TERM=dumb`.
`--no-color` and `NO_COLOR` disable colors. Interactive progress can still
use cursor control. `--ascii` selects ASCII symbols for the display.
The same options work with `build-flutter`, `build-install` and
`build-release`. Use `--json` for the versioned event protocol or
`--json-summary` for a single summary for a configured pipeline. JSON events preserve the original
subprocess messages and remain on stdout.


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
- [Package README](../../packages/zarvan_tools/README.md) and [active build-pipeline backlog](../../TODO.md#build-pipeline-and-remote-execution)

## Build assistance for agents

```bash
zarvan build web --plan --json
zarvan build web --preflight --json
zarvan build --plan --json --target package
zarvan build --diagnose=RUN_ID --json
zarvan build --compare=RUN_A --against=RUN_B --json
zarvan build --resume=FAILED_RUN_ID --json
```

Planning and preflight return one versioned JSON object and never run build
handlers. Planning hashes declared inputs and probes local cache manifests where
possible. It defers dependent steps and tool-version queries until execution.
The critical-path estimate uses historical step durations and can be absent.
Preflight checks executable availability, the project pubspec, host compatibility
and SDK constraints when Flutter reports its versions. It cannot certify
signing or complete platform toolchains. Mobile signing requires manual verification.

Failure events include a `diagnostic` with a stable code, retryability and
suggested actions. Event streams may include `estimatedRemainingMs` when
historical durations are available for the remaining work. Estimates are
approximate and omit external Flutter compilation time. Comparison reports
include per-step durations, cache outcomes and artifact digest changes.

Resume runs the current pipeline with caching enabled. Previously successful
steps must restore a verified cache entry or fail with
`RESUME_CACHE_UNAVAILABLE`. Declare inputs and outputs for reusable,
side-effect-free steps. Unfinished steps run normally. Resume does not restore
external side effects or guarantee that unrelated work has not started before
a missing cache entry is discovered.

## Cache correctness and resource limits

```yaml
version: 1
pipeline:
  maxParallel: 4
  resourceLimits:
    memoryUnits: 4
  steps:
    validate:
      uses: command
      inputs: [assets, zarvan.assets.yaml]
      outputs: [build/validation.txt]
      cacheEnv: [BUILD_VARIANT]
      cacheTools: [dart]
      resourceCosts: {memoryUnits: 1}
      with:
        command: dart
        args: [tool/validate_assets.dart]
```

Cache keys include the Dart runtime, host OS, declared inputs, options,
dependency outputs, named environment values and the output of `--version` for
each declared trusted tool. Version queries run during execution and time out
after ten seconds. An unavailable tool disables caching for that step. Declare
all relevant tools and environment variables for reproducible results. Avoid
caching commands with external side effects. Existing exclusive `resources`
locks continue to work alongside capacity limits.

Use `--cache-dir=/trusted/shared/cache` to share a filesystem cache between
trusted CI workers. Entries are content-addressed, verified on restore and
published without replacing existing entries. This directory must be protected
from untrusted writers. Cache hashes provide integrity checks, not publisher
authentication. Coordinate pruning with active workers. Remove corrupted
entries through trusted cache maintenance before retrying.

Asset packs reuse unchanged per-pack archives using content fingerprints and
verify the existing archive before reuse. Set `incremental: false` in the
`zarvan.assets.pack` step's `with` mapping to disable this optimization.

## Benchmark cold and incremental builds

From `packages/zarvan_tools`, run

```bash
dart run tool/build_pipeline_benchmark.dart 100
```

The benchmark prints JSON timings and execution counts for cold, unchanged and
single-input-change builds. It checks the expected execution counts and uses
a temporary project. Results depend on the machine and filesystem.

## Trusted build service

Run a service for a host-owned project with a `zarvan.build.yaml`:

```bash
export ZARVAN_BUILD_TOKEN="$(openssl rand -hex 32)"
zarvan build-server --project-dir /srv/game --state-dir /srv/zarvan-builds
```

The token must contain at least 32 characters. Keep it secret and enter it
in Studio under **Project tools → Build service**. The service listens on
`127.0.0.1:7422` by default. For remote access, configure an authenticated
TLS reverse proxy and use its HTTPS origin in Studio. The proxy must forward
the Authorization header and restrict access to trusted users.

Each run copies the project into a separate state directory and executes its
configured pipeline. The service accepts no client-supplied commands or
project paths. It is intended for trusted projects and operators. A build
can execute arbitrary code with the service account's permissions. Separate
directories do not provide an operating-system sandbox. Use a dedicated
account or an isolated build host, protect the state directory and avoid
putting secrets in logs. Project symlinks are rejected.

The API requires a bearer token. `POST /runs` starts a run,
`GET /runs` lists history, `GET /runs/{id}/events?offset=0` returns up to
500 events with a `nextOffset`. `GET /runs/{id}/stream` replays and streams
JSON Lines events until the run ends. `POST /runs/{id}/cancel` requests
cancellation. `GET /runs/{id}/artifacts/{index}` downloads a retained file.
Studio verifies its SHA-256 digest and limits downloads to 256 MiB. Directory
artifacts are listed in history and cannot be downloaded through this API.
Only one build runs at a time. The service retains the 20 most recent runs.
A run is cancelled after 100,000 live events to bound memory use.

Cancellation terminates subprocess trees on Windows with `taskkill` and on
Unix using a process-table snapshot. Detached processes and processes created
after the snapshot may survive. If process inspection is unavailable, only
the direct child can be stopped. Custom handlers must cooperate with cancellation.

## Real game benchmarks

Measure a disposable copy of a project with an installed CLI:

```bash
python3 tool/benchmark_game_build.py --project path/to/game --target web --offline
python3 tool/benchmark_game_build.py --project path/to/game --offline --change-file lib/main.dart
```

The script measures release builds with a fresh project copy, then an unchanged
build. The optional third run appends a newline to the specified Dart file in
the copy. It reports wall time and step summaries as JSON. The original
project is not modified. The Flutter SDK and package cache may be shared
between runs. Local override paths are resolved relative to the original
project. The script rejects symlinks.

### Recorded example

On macOS arm64 with Flutter 3.50.2 and Dart 3.14.2, one offline
`adad_bazi` web release benchmark on a disposable copy took 83.1 s cold,
52.0 s unchanged and 51.3 s after a Dart source change. Flutter compilation
accounted for about 65.8 s, 43.8 s and 43.8 s respectively. Asset packing
fell from 3.0 s to 0.4 s and 0.3 s through its incremental path.
This was a single run with other tests active, so timings are indicative.

## Profiles, plugins and lifecycle hooks

Select a named profile with `zarvan build web --build-profile ci --release`.
Profiles are mappings under the top-level `profiles` key and recursively
override `pipeline` settings. Lists are replaced. Set `pipeline.profile` for a
default. Use `--build-profile` with `zarvan build --dry-run` to inspect the
resolved graph. `--profile` still selects Flutter's profiling build mode.

```yaml
version: 1
pipeline:
  maxParallel: 3
  plugins:
    analyze@1:
      uses: zarvan.quality
      with: {tool: flutter, check: analyze}
  hooks:
    before: [announce]
    onFailure: [failed]
    finally: [cleanup]
  steps:
    announce: {uses: zarvan.notify, with: {message: Build starting}}
    analyze: {uses: analyze@1}
    test:
      uses: zarvan.quality
      needs: [analyze]
      with: {tool: flutter, check: test}
    variant:
      uses: zarvan.flutter
      needs: [test]
      matrix: {target: [web, apk]}
      resources: [flutter-sdk]
      with:
        args: [build, '${matrix.target}', --release, --no-pub]
    failed: {uses: zarvan.notify, with: {message: Build failed}}
    cleanup: {uses: command, with: {command: dart, args: [run, tool/cleanup.dart]}}
profiles:
  ci:
    maxParallel: 2
```

This example runs explicit Flutter builds with `zarvan build --build-profile ci`.
Resolve Flutter dependencies first or add a `zarvan.flutter` step with
`args: [pub, get]` as a prerequisite. Platform builds such as `zarvan build web`
also append their own compilation step. Replace the cleanup command with a
project script. Matrix axes accept nonempty lists of simple strings, with at
most 64 combinations. Expanded IDs use `variant__target_web` and
`variant__target_apk`. A dependency on `variant` waits for every combination.
Use resource locks when builds share mutable files.

Plugins in YAML are versioned aliases for registered handlers. The step's
`with` mapping overrides plugin defaults. New executable handler code must be
registered by the trusted Dart host. YAML does not load arbitrary Dart code.
Unknown handlers and plugin cycles fail validation.

Hook lists refer to ordinary step IDs without `needs`. `before` runs in order
before the graph, `after` runs after success, `onFailure` runs after a failed
step, and `finally` runs after the other phases, including on cancellation.
Cleanup receives an independent cancellation token and can have a timeout.
Use `when` with a boolean or one structured condition. Supported keys are
`profile`, `platform`, `env`, `output`, `all`, `any` and `not`. An output
condition requires a direct dependency, for example
`when: {output: {step: inspect, key: ready, equals: true}}`. An environment
condition compares strings, for example `when: {env: {CI: 'true'}}`.
A skipped step succeeds with `outputs.skipped: true`, allowing dependents to
continue. Platform conditions use the Flutter target name and are unset for
platform-free runs.

## Built-in quality and delivery modules

Use `zarvan build --capabilities` to discover registered step types. The
following options go in each step's `with` mapping.

| Handler | Options |
|---|---|
| `zarvan.quality` | `tool: dart` or `flutter`, `check: analyze` or `test`, optional string `args` |
| `zarvan.coverage` | `report` LCOV path, `minimum` percentage from 0 to 100 |
| `zarvan.benchmark` | `baseline` and `current` JSON paths with `metrics` maps, `maxRegressionPercent` for lower-is-better metrics |
| `zarvan.archive` | `source` file or directory and `output` ZIP path |
| `zarvan.artifact.manifest` | `files` list and `output` JSON path for sizes and SHA-256 hashes |
| `zarvan.notify` | `message`, optional HTTPS `url`, `allowedHosts` and `tokenSecret` |
| `zarvan.deploy.http` | `file`, HTTPS `url`, `allowedHosts`, optional `tokenSecret`; uploads with PUT, up to 64 MiB |
| `zarvan.deploy.command` | `provider` of `web`, `appstore` or `cdn`, trusted `command`, `args` and optional `secretEnv` |

Benchmark files use `{"metrics":{"durationMs":100}}`. LCOV checks count
unique source lines with at least one hit. They do not establish completeness
of the report. Archive and manifest paths are project-relative and reject links.

Network delivery and deployment commands require the host environment variable
`ZARVAN_ALLOW_DEPLOY=1`. HTTP delivery requires an explicitly allowlisted HTTPS
host and rejects redirects, URL credentials and query strings. Configure a
trusted provider CLI for store, hosting or CDN deployment commands. Review
its arguments and obtain authorization before enabling delivery.

Declare secret aliases under `pipeline.secrets`, for example
`deploy_token: ZARVAN_DEPLOY_TOKEN`. Use `tokenSecret: deploy_token` for HTTP or
`secretEnv: {TOKEN: deploy_token}` for command steps. Values are read from the
host environment and known values are redacted from event messages. Cache is
disabled for runs declaring secrets. Trusted subprocesses can still access the
host environment and may transform secrets before logging them. Keep secrets
out of YAML, arguments, artifacts and benchmark files.

## Build operations and release infrastructure

The following commands emit JSON and return nonzero on failure unless noted.
Paths passed to `--output` and `--artifact` are project-relative.

```bash
zarvan build-ops lock --tool dart=dart --tool flutter=flutter
zarvan build --doctor
zarvan build web --release
zarvan build --profile-report --run-id RUN_ID
zarvan build --explain-cache compile --json
zarvan build-ops provenance --artifact build/web --tool flutter=flutter --output evidence/provenance.json
zarvan build-ops sbom --output evidence/sbom.json
zarvan build-ops reproduce --platform web --release --artifact build/web
zarvan build --verify-reproducible --first ./first.zip --second ./second.zip
zarvan build --watch web
```

The lock command writes exact first-line tool versions to
`zarvan.toolchain.lock.json`. Builds enforce the lock when present. Override a
tool executable with `ZARVAN_TOOL_DART`, `ZARVAN_TOOL_FLUTTER` or the
corresponding uppercase tool name. Add native tools with repeated `--tool`
options when creating the lock. Commit the lockfile with the project.

The profiler uses recorded durations and the current configured DAG. It
reports the dependency critical path and cache outcomes. Resource contention,
older configurations and generated platform steps can make the estimate differ
from elapsed wall time. Watch polls declared inputs plus the project config,
`lib` and pubspec files, and uses the normal cache for incremental work.
Stop it with Ctrl+C.

Reproduction builds two temporary source copies with the pipeline cache disabled.
Platform builds resolve dependencies offline. Known delivery, signing, worker, device and plugin steps are rejected during
reproduction. Trusted command steps can still have external effects.
The copies exclude Git metadata,
build outputs, tool state and links are rejected. Projects requiring Git metadata,
external path dependencies or symlinks may need a self-contained fixture.
Directory comparisons hash sorted file paths and contents and ignore metadata
such as timestamps and empty directories. The two-file verification command
compares existing artifacts and does not build them. Provenance is unsigned
and is not an attestation of publisher identity. The SBOM lists resolved Dart
packages from the lockfile, including development dependencies. Native
dependencies need separate inventories.

### Pipeline evidence, signing and device tests

```yaml
pipeline:
  steps:
    sbom:
      uses: zarvan.sbom
      with: {output: evidence/sbom.json}
    device:
      uses: zarvan.device-test
      with: {device: emulator-5554, test: integration_test/smoke_test.dart}
    provenance:
      uses: zarvan.provenance
      needs: [sbom, device]
      with:
        artifacts: [build/game.zip]
        toolchain: {flutter: flutter, dart: dart}
        output: evidence/provenance.json
    sign:
      uses: zarvan.sign
      needs: [provenance]
      with:
        platform: android
        command: apksigner
        args: [verify, build/app.apk]
```

Device tests require an available Flutter device and an integration test in the
project. Signing commands are trusted external tools and require
`ZARVAN_ALLOW_SIGNING=1`. Configure the actual signing command for the
platform, including secure credential access. The example verifies an existing
Android signature. Use platform-native signing and verification in production.
The runner never caches signing, device tests, remote workers or delivery steps.

### Trusted executable plugins

```bash
zarvan build plugins install --registry /trusted/plugins.json --name mycheck@1 --executable /trusted/bin/mycheck
export ZARVAN_PLUGIN_REGISTRY=/trusted/plugins.json
zarvan build plugins list --registry /trusted/plugins.json
zarvan build plugins inspect --registry /trusted/plugins.json --name mycheck@1
```

A step can use `uses: mycheck@1`. The registry pins the executable's SHA-256
and protocol version. Installation records an already obtained local executable.
Review and protect both the registry and executable. Plugins run with the
host's permissions and environment. The executable receives
`--zarvan-plugin-v1` and one JSON request on stdin with `version`, `step`,
`options` and `dependencies`. Emit JSON lines containing `{"log":"..."}`
or a final `{"outputs":{...}}`, then exit zero. A changed executable is
rejected until explicitly reinstalled. Plugin results are not cached.

### Remote cache and workers

```bash
# On the trusted cache host, use a securely provisioned token of at least 32 characters.
zarvan build-ops cache-serve --directory /srv/zarvan-cache --port 7423
# On a trusted worker, after configuring the same token:
export ZARVAN_REMOTE_CACHE_URL=https://cache.example.org
zarvan build web --release
```

Set `ZARVAN_REMOTE_CACHE_TOKEN` securely on both hosts. The service binds to
loopback. Use an authenticated TLS reverse proxy for remote access. The client
accepts HTTPS or loopback HTTP, verifies transport digests and uses the local
cache's output validation. Remote errors become misses. Cache writers must be
trusted because they can supply build outputs. Payloads are limited to 128 MiB.
Protect and monitor disk usage on the service host.

A `zarvan.worker` step delegates to an existing authenticated
`zarvan build-server` with a preconfigured project. The worker must report the
requested clean Git revision. The worker executes its own configured pipeline,
and can return named retained file artifacts after SHA-256 verification.

```yaml
pipeline:
  secrets: {worker: ZARVAN_WORKER_TOKEN}
  steps:
    remote:
      uses: zarvan.worker
      with:
        url: https://worker.example.org
        revision: 0123456789abcdef0123456789abcdef01234567
        tokenSecret: worker
        artifacts: {build/game.zip: downloads/game.zip}
```

Provide HTTPS or loopback HTTP and the same bearer token configured on the
worker. Worker projects and credentials must be provisioned by their owner.
Multiple independent worker steps can run in parallel. This uses fixed,
trusted worker pipelines and does not provision machines or transmit source.
Only file artifacts are downloadable. Remote cancellation is best effort.

### Release promotion and rollback

```bash
zarvan release record --project-dir . --file build/game.zip
zarvan release promote ARTIFACT_SHA256 --env staging
zarvan release rollback --env staging
```

The local release store copies and verifies artifacts by digest under
`.zarvan/releases`. Environment pointers track the previous artifact for
rollback. These commands update local records. To perform a provider operation,
use `zarvan.release.promote` or `zarvan.release.rollback` with the same
`provider`, `command`, `args` and optional `secretEnv` options as
`zarvan.deploy.command`. The trusted provider CLI must support the requested
operation and requires `ZARVAN_ALLOW_DEPLOY=1`. Configure its arguments to
select the exact verified artifact and environment. Provider-side rollback
support and authorization remain the operator's responsibility.

For a local Dart package plugin, declare `version` and the following metadata
in its pubspec, resolve its dependencies, then install it with
`zarvan build plugins install --registry PATH --name check@1 --package-dir PATH_TO_PACKAGE`.

```yaml
name: check_plugin
version: 1.2.0
zarvan_plugin:
  protocol: 1
  executable: bin/check.dart
```

The installer compiles the trusted package locally and pins the resulting
executable digest. The requested plugin major must match the package major.
No packages are fetched from a registry automatically.
