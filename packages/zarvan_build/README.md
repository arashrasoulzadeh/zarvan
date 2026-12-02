# zarvan_build

Pure-Dart pipeline graph, YAML configuration model, bounded-concurrency runner,
structured step events, and a local process-command handler for ZARVAN game
projects. It has no Flutter or runtime-engine dependency, so a CLI or future
build service can supply its own step handlers and event consumer.

The `command` handler is available through `zarvan build`; custom hosts can
register additional handlers. `zarvan build-release` uses the same runner for
its preflight, atlas preparation, Android, and iOS steps. The tests cover graph
validation and scheduling, failure policies, process logs, cache restoration,
artifact events, and the release step sequence.

## Configuration

```yaml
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
      outputs: []
    report:
      uses: command
      needs: [validate]
      with:
        command: dart
        args: [--version]
      onFailure: continue
```

`needs` names prerequisite step IDs. The runner starts ready steps up to
`maxParallel`. `onFailure` is `stop` or `continue`; a failed step blocks its
dependents, while independent work can continue under the latter policy.
`inputs` and `outputs` are project-relative paths. `FilePipelineCache` uses
their content hashes and step options to skip unchanged work and restore
declared outputs. The CLI enables it for `zarvan build`; a step without both
input and output declarations runs normally. Successful declared outputs emit
artifact events with size and SHA-256 metadata.

## Dart API

```dart
final config = PipelineConfig.fromYaml(configText);
final result = await PipelineRunner(
  projectDirectory: projectRoot,
  handlers: const [CommandStepHandler()],
  cache: FilePipelineCache(projectDirectory: projectRoot),
  eventLogFile: '.zarvan/build/runs.jsonl',
).run(config, onEvent: consumeEvent);
```

Register additional `PipelineStepHandler` implementations by their `type`.
Each handler receives its step configuration and outputs from direct
dependencies, and can emit progress or log events. The command handler streams
stdout and stderr separately and returns a failed step for a nonzero exit code.
When set, `eventLogFile` appends correlated JSONL events for each run. Cache
entries live under `.zarvan/cache/build` by default; only declared outputs are
restored from the cache.

For a CLI build, use `--json` to stream those structured events to stdout. The
runner also adds `overallProgress` to each event; a step can report fractional
progress through `PipelineStepContext.reportProgress`.
