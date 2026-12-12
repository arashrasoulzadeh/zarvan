# ZARVAN Build Pipeline Roadmap

## Goals

- Run game-project builds through a versioned, configurable dependency graph.
- Schedule independent steps concurrently, while respecting declared dependencies and resource limits.
- Report step state, progress, logs, cache use, and outputs in a form a CLI or future server panel can consume.
- Allow project owners to add command steps and define failure behavior.
- Preserve existing `zarvan build-release` behavior while migrating it onto the pipeline.

## Phase 1 — Pipeline foundation (complete)

- [x] Add a pure-Dart `zarvan_tools` package, independent of Flutter and game runtime packages.
- [x] Define a versioned YAML configuration model for pipelines, steps, dependencies, concurrency, and failure policy.
- [x] Validate unique step IDs, registered step types, missing dependencies, and dependency cycles before execution.
- [x] Implement a bounded-concurrency DAG scheduler. A step becomes ready only after its dependencies succeed.
- [x] Support pipeline-level and step-level `stop` / `continue` failure policies.
- [x] Emit structured pipeline and step lifecycle, progress, log, and failure events.
- [x] Provide a generic command step with argument arrays, working directory, environment, declared inputs/outputs, and streamed logs.
- [x] Keep step execution replaceable so local CLI and a future server executor can share the graph model.
- [x] Add an opt-in content-addressed file cache, artifact metadata events, and JSONL run-event persistence.
- [x] Add a `zarvan build` project command for configured command steps.
- [x] Route the legacy `build-release` flow through the runner while preserving its flags and release plans.
- [x] Migrate the current release steps and document their pipeline status and logs.
- [x] Add behavior tests and CI coverage for config validation, scheduling, process events, caching, release step ordering, and failure handling.

## Phase 2 — ZARVAN asset packs

- [x] Add a project asset manifest with stable scene IDs, a shared-assets section, and per-scene asset declarations.
- [x] Add a generic `.zarvanasset` container with a versioned header, indexed entries, aligned offsets, sizes, and hashes.
- [x] Support per-entry zlib compression and selective reads without decompressing every entry.
- [x] Add pipeline steps to validate manifest ownership/references and build shared and per-scene packs. Asset transcoding and atlas orchestration remain separate build steps.
- [x] Build a pack catalog/index and validate missing references, duplicate ownership, per-entry integrity, and format compatibility.
- [x] Make pack output deterministic and avoid rewriting unchanged packs; generated `assets/packs/` cannot be declared as input.
- [x] Add a runtime asset source in `zarvan_flutter` that loads shared and scene packs while preserving loose-asset fallback for existing projects.
- [x] Add remote manifests, range/chunk downloads, persistent local caching on native targets, integrity checks, and update support using the same hashes; web targets can inject IndexedDB cache storage.
- [x] Add a dry-run migration command that inventories existing assets and proposes a shared manifest while leaving original assets intact. Scene ownership still needs human review.
- [x] Deliver a reusable prompt that invokes the migration command on older game projects (`docs/guides/zarvan-assets-migration-prompt.md`).

## Phase 3 — Build observability and remote execution

- [x] Stabilize the structured event protocol and artifact references for external consumers (versioned JSON, per-run sequence, typed artifact metadata; downloads remain separate).
- [x] Add cancellation, timeouts, retry policy, resource locks, and executor capability reporting (cooperative deadlines/cancellation; per-run resource locks).
- [ ] Implement a server-side executor that can run the same pipeline graph and stream events to a build panel.
- [ ] Add persisted run history and downloadable build artifacts.

## Phase 4 — Pipeline ergonomics

- [x] Add pipeline inspection and dry-run output showing the resolved graph and parallel-ready steps (conservative possible batches).
- [x] Add cache controls, targeted step reruns, and cache miss/bypass diagnostics (invalid entries share the generic miss diagnostic).
- [ ] Add built-in release, validation, and packaging step types as they become necessary.
