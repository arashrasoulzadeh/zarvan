# Repository guide for AI coding agents

ZARVAN is a Dart 2D game engine with a Flutter application shell. This file is for agents modifying the engine repository, not agents playing a game or editing a game project.

## Start here

Read [FOR_AGENTS.MD](FOR_AGENTS.MD) for task-based navigation,
[ENGINE_SYSTEMS.md](ENGINE_SYSTEMS.md) for mechanics, systems, ownership and
related tests/docs, and [agent-index/README.md](agent-index/README.md) for the
complete generated per-package repository inventory. Load only relevant
shards, then read the current source, public exports, manifests and tests.

| Task | Read first |
|---|---|
| Understand the engine and package boundaries | [Architecture](ARCHITECTURE.md), [package map](docs/packages.md) |
| Find any mechanic, system, source, shader, test, fixture, documentation page, or asset | [Engine systems map](ENGINE_SYSTEMS.md), [100% file inventory](agent-index/README.md) |
| Modify the engine | [Engineering conventions](CLAUDE.md), [local setup and validation](CONTRIBUTING.md) |
| Use the public Dart API | [Developer guide](docs/guides/for-developers.md), [API reference](docs/api-reference.md) |
| Drive a game or author content via tools | [Agent hub](docs/agents.md), [operations](docs/reference/operations.md), [transports](docs/reference/transports.md) |
| Add documentation | [Documentation conventions](docs/contributing-docs.md) |
| Understand planned versus shipped work | [TODO](TODO.md), [changelog](CHANGELOG.md), [ADRs](docs/adr/) |

## Non-negotiable rules

- Keep the engine 2D; do not introduce another game engine. Keep simulation independent of Flutter. Preserve the package dependency DAG; consult package manifests for exact dependencies.
- Keep ignored local sample games (`test_game/`, `examples/`) out of commits.
- Preserve self-referencing Git dependencies in manifests and use local `pubspec_overrides.yaml` for monorepo work. Check actual refs, not historical prose.
- Import public package libraries; `lib/src/` is implementation detail for consumers.
- Build games through `zarvan build <platform> --json` or the `game.build`
  operation. Use `release.build` or `zarvan build-release --json` for signed
  releases. Inspect `--plan` or `--preflight` when appropriate.
  Do not invoke Flutter build, dependency resolution or install directly.
  Define custom Flutter steps with `uses: zarvan.flutter` in the project
  pipeline so their output, failures and timings share the build run ID.
  Read the pipeline events or `zarvan build --history --json` to diagnose runs.
- Register serializable components, provide JSON conversion and schema definitions where appropriate, and test registration and behavior.
- Preserve deterministic simulation: fixed timestep, seeded randomness, explicit system ordering. Do not introduce wall-clock reads into simulation rules.
- Follow the public API documentation and testing requirements in CLAUDE.md. Preserve unrelated changes and do not work through TODO.md unless asked.
- **Single active backlog:** `TODO.md` is the only remaining-work / task-plan file. Put new and deferred tasks there; remove completed items after their required acceptance checks and record shipped changes in `CHANGELOG.md`. Do not create parallel TODO, cleanup, remaining, or issue-audit lists. The agent-inventory check rejects additional `TODO.md` files and checked-off entries in the canonical backlog. Keep actual design/QA procedures and benchmark records separate as documentation, linked from the backlog where necessary.
- When shipping a major user-facing engine update (new public capability, notable behavior/performance change, platform support, compatibility or security change), publish an editorial post alongside its docs: add matching English and Persian Markdown files under `blog/en/` and `blog/fa/`. Minor fixes and documentation-only corrections do not need a post. The site builder uses these files to update the Blog page and homepage cards.
- Do not commit or push without authorization; report checks actually run and any that could not be completed.

## Mandatory 100% agent-reference coverage

- **No undocumented or undiscoverable engine capability.** Every tracked
  repository path must be indexed, including all mechanics and systems,
  internal/public libraries, components, operation/schema contracts, docs
  (EN and FA), tests, integration/coverage artifacts, benchmarks, tooling,
  shaders, native runners, assets, generated and bundled files. The generated
  index is exhaustive by path; it is not proof of passing tests or 100% line
  coverage.
- Before changing behavior, locate it in `ENGINE_SYSTEMS.md` and the relevant
  inventory shard. When adding, removing, renaming or changing a capability,
  API, system, mechanic, component, operation, schema, package boundary,
  test suite, or documentation area, review/update the semantic map, task
  map, owning package README/API docs, references and regression tests in the
  **same change**. If existing navigation is still accurate, verify it;
  never rely solely on a generated file list to document behavior.
- Whenever paths are added, deleted or renamed, stage intended path changes,
  run `python3 tool/update_agent_index.py`, stage `agent-index/`, and run
  `python3 tool/update_agent_index.py --check`. Run the check for every change
  before declaring work complete, even if no paths changed. Do not edit the
  generated shards by hand. The always-on `agent-inventory` CI workflow fails
  on any missing, stale or extra entry. Keep ignored/untracked local games and
  build outputs out of the committed map.
- All agent entrypoints (Claude, Codex, Gemini, repo docs) obey this rule;
  `AGENTS.md` is canonical. Existing source and manifests outrank stale prose.
  Report the index check and actual tests run separately; never claim coverage
  of unverified runtime behavior. If a check cannot run, report that explicitly.

## Workflow

1. Read the relevant package README, public exports, implementation and nearby tests. Source and manifests take precedence over stale prose.
2. Identify affected packages and downstream dependents. Make the smallest change that satisfies the task.
3. Add a regression or behavior test for code changes. Update the systems map, applicable docs and generated references in the same change; verify the complete agent inventory per the rule above.
4. Run affected package tests and analysis (see CONTRIBUTING.md); for docs install `tool/site_requirements.txt` and run `python tool/build_site.py --strict --check` plus the documentation tests in CONTRIBUTING.md. Verify examples against actual signatures.
5. Report changed files, validation results, limitations and any unresolved work.

For an external agent using MCP, begin with `engine.capabilities`, `engine.operations` and `engine.operation`. Use the live registry rather than inventing arguments. Runtime Dart behaviors are trusted code, not a security sandbox; see [agent API](docs/concepts/agent-api.md).
