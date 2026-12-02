# zarvan_build

`zarvan_build` is a pure-Dart package for declarative ZARVAN game build
pipelines. It models steps as a dependency graph, validates the graph before
execution, runs independent ready steps up to a configured concurrency limit,
and emits structured progress and log events.

The package provides a YAML configuration parser, an extensible
`PipelineStepHandler` contract, a local `command` step, and `PipelineRunner`.
The package does not depend on Flutter or `zarvan_core`; CLI and future server
hosts register their own build steps and consume the same event model.

See the package [README](../../packages/zarvan_build/README.md) for a
configuration example. The build-pipeline roadmap is in
[`todo_builder.md`](../../todo_builder.md).

The current first phase establishes graph execution, custom commands, and
routes the existing `zarvan build-release` stages through the runner. The
`zarvan build` host enables content-addressed caching for steps declaring both
`inputs` and `outputs`, reports output artifact hashes, and appends JSONL run
events under `.zarvan/build/runs.jsonl`. Generic Flutter and asset-pack handlers
for project-defined pipelines are follow-up work.
