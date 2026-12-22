# ZARVAN repository map for agents

Use this page to find the authoritative docs, packages, systems, and source areas before changing the repository. It is an index, not a replacement for package READMEs, API docs, manifests, tests, or the engineering rules in [AGENTS.md](AGENTS.md) and [CLAUDE.md](CLAUDE.md). When guidance conflicts, current source, package manifests, and tests take precedence over this index.

## First stop by task

| Task | Start with |
|---|---|
| Understand the engine shape and dependency boundaries | [Architecture](ARCHITECTURE.md), [package guide](docs/packages.md), then the affected `pubspec.yaml` files |
| Change engine code | [AGENTS.md](AGENTS.md), [engineering conventions](CLAUDE.md), [contributing and validation](CONTRIBUTING.md) |
| Find a public Dart API | [API reference](docs/api-reference.md), then the package README and public `lib/*.dart` exports |
| Change ECS, simulation, physics, or shared gameplay rules | [Core](packages/zarvan_core/README.md) for shared systems, [Gameplay](packages/zarvan_gameplay/README.md) for genre rules, [ECS concept](docs/concepts/ecs.md), relevant source and tests |
| Change rendering, app shell, input, audio, or Flutter integration | [rendering concept](docs/concepts/rendering.md), [Flutter package README](packages/zarvan_flutter/README.md), `packages/zarvan_rendering/`, `packages/zarvan_flutter/` |
| Change a genre or feature package | Its package README, public exports, implementation, tests, and downstream dependents (see [package guide](docs/packages.md)) |
| Change operations, agent transports, or tool discovery | [Agent hub](docs/agents.md), [operations](docs/reference/operations.md), [transports](docs/reference/transports.md), `zarvan_core` operations and `zarvan_tools` |
| Create or edit custom project code/configuration/assets through an agent | `project.read_file`, `project.write_file`, `project.write_binary`, `project.patch_file`, and `project.delete_file`; see the [agent hub](docs/agents.md) |
| Change Studio | [Studio documentation](docs/packages/zarvan_studio.md), [Studio README](packages/zarvan_studio/README.md), then `packages/zarvan_studio/` |
| Update docs or examples | [Documentation conventions](docs/contributing-docs.md), [Site navigation](tool/site_nav.yaml), relevant page and source examples |
| Find intended versus shipped work | [TODO](TODO.md), [changelog](CHANGELOG.md), [ADRs](docs/adr/) |

## Repository map

### Top-level engine and project guidance

- [AGENTS.md](AGENTS.md) — mandatory rules and workflow for coding agents.
- [CLAUDE.md](CLAUDE.md) — engineering conventions and implementation lessons.
- [GEMINI.md](GEMINI.md) — Gemini CLI and Antigravity entrypoint and Gemini-specific reminders.
- [CONTRIBUTING.md](CONTRIBUTING.md) — setup, validation, and contribution flow.
- [Makefile](Makefile) — build and launch the Studio desktop app from the repository root.
- [ARCHITECTURE.md](ARCHITECTURE.md) — package responsibilities and runtime flow.
- [TODO.md](TODO.md), [REMAINING.md](REMAINING.md), [CHANGELOG.md](CHANGELOG.md) — plans and completed work.
- [tool/site_nav.yaml](tool/site_nav.yaml) — unified bilingual website navigation manifest (100% EN + FA parity).
- `blog/en/` and `blog/fa/` — paired editorial posts, separate from technical docs and rendered by `tool/build_site.py` into `/blog/` plus landing-page cards.
- `tool/` — repository maintenance, validation scripts, the benchmark runner (`tool/run_benchmarks.py`), dependency-free runtime chart/data generator (`tool/gen_runtime_benchmark_charts.py`), FluidSynth + FFmpeg audio synthesizer (`tool/audio_synth.py`), plus the unified AI-native website builder (`tool/build_site.py`, `tool/build_api_docs.py`, `tool/site_assets/`, `tool/install_hooks.sh`).
- `.githooks/` — versioned Git hooks (including `pre-push` bilingual website & style check).

### Packages and source roots

Each package's manifest defines its real dependencies. Public imports use the documented library entrypoints; `lib/src/` is implementation detail for consumers.

| Package | Source / role | Main reference |
|---|---|---|
| `zarvan_core` | `packages/zarvan_core/lib/` — pure-Dart ECS, simulation, content, schemas, storage, assets, operation registry | [README](packages/zarvan_core/README.md), [guide](docs/packages/zarvan_core.md) |
| `zarvan_physics` | `packages/zarvan_physics/lib/` — reusable 2D collision, movement, navigation, and spatial queries | [README](packages/zarvan_physics/README.md), [guide](docs/packages/zarvan_physics.md) |
| `zarvan_rendering` | `packages/zarvan_rendering/lib/` — renderer, cameras, render systems, effects, lighting, and shaders | [Rendering concept](docs/concepts/rendering.md) |
| `zarvan_flutter` | `packages/zarvan_flutter/lib/` — Flutter shell, scene lifecycle, input, audio, persistence, and platform services | [README](packages/zarvan_flutter/README.md), [guide](docs/packages/zarvan_flutter.md) |
| `zarvan_gameplay` | `packages/zarvan_gameplay/lib/` — feature libraries for platformer, strategy, idle, quiz, match-3, factory puzzles, and achievements | [README](packages/zarvan_gameplay/README.md), [guide](docs/packages/zarvan_gameplay.md) |
| `zarvan_tools` | `packages/zarvan_tools/` — CLI, API transports, shared operation handlers, and build pipeline | [README](packages/zarvan_tools/README.md), [guide](docs/packages/zarvan_tools.md) |
| `zarvan_studio` | `packages/zarvan_studio/` — desktop editor, UI, extensions, and project tools | [README](packages/zarvan_studio/README.md), [guide](docs/packages/zarvan_studio.md) |
| `zarvan_ads` | `packages/zarvan_ads/lib/` — optional ads runtime integration | [README](packages/zarvan_ads/README.md), [guide](docs/packages/zarvan_ads.md) |
| `zarvan_analytics` | `packages/zarvan_analytics/lib/` — optional analytics client | [README](packages/zarvan_analytics/README.md), [guide](docs/packages/zarvan_analytics.md) |

The [package guide](docs/packages.md) includes the dependency diagram. Check actual manifests before editing dependency edges. Do not infer dependencies from this summary.

### Core systems and libraries

Core public libraries are exported from `packages/zarvan_core/lib/zarvan_core*.dart`. Gameplay feature libraries are exported from `packages/zarvan_gameplay/lib/*.dart`. Inspect the relevant public barrel before importing or changing an internal file.

| Area | Source directory | Useful docs |
|---|---|---|
| ECS, world, entities, components, systems, deterministic random, replay | `src/ecs/` | [ECS](docs/concepts/ecs.md), [components reference](docs/reference/components.md), [events](docs/reference/events.md) |
| Shared world and tile data | `src/world/` | [Architecture](docs/concepts/architecture.md), [platformer](docs/concepts/platformer.md) |
| Physics, movement, collision, pathfinding, raycasting, spatial systems | `packages/zarvan_physics/lib/src/physics/` | [Physics package](docs/packages/zarvan_physics.md), [platformer](docs/concepts/platformer.md) |
| Turn-based strategy: turns, orders, combat, fog, navigation, economy | `src/turn/` | [Turn-based strategy](docs/concepts/turn-based-strategy.md), [real-time strategy](docs/concepts/realtime-strategy.md) |
| AI behaviors and state machines | `src/ai/`, plus `Behavior` and `Action` APIs in `src/ecs/` | [AI](docs/concepts/ai.md), [agent API](docs/concepts/agent-api.md) |
| Idle and quiz simulation/data rules | `src/idle/`, `src/quiz/` | [Idle games](docs/concepts/idle-games.md), [quiz games](docs/concepts/quiz-games.md) |
| Content, levels, dialogue, localization, calendar dates, text formatting, and schemas | `src/content/`, `src/validation/` | [Authoring](docs/concepts/authoring.md), [content as data](docs/concepts/content-as-data.md), [dialogue](docs/concepts/dialogue.md), [localization](docs/concepts/localization.md), [Core README](packages/zarvan_core/README.md) |
| Lightweight performance and audio telemetry counters | `src/diagnostics/` | [Core README](packages/zarvan_core/README.md) |
| Operation registry, safety, file operations, generated docs | `src/ops/` | [Agent hub](docs/agents.md), [operations](docs/reference/operations.md), [operation extension guide](docs/guides/extending-operations.md) |
| Networking and rollback | `src/net/` | [Networking](docs/concepts/networking.md) |
| Atomic saves and file locking | `src/io/` | [Content as data](docs/concepts/content-as-data.md), [save/load examples](docs/examples/README.md) |
| Render-facing systems, effects, and shaders | `packages/zarvan_rendering/lib/` | [Rendering](docs/concepts/rendering.md), [effects](docs/concepts/effects.md), [performance](docs/concepts/performance.md) |
| UI helpers and triggers | `src/ui/` | Package README and [API reference](docs/api-reference.md) |
| Graph models and validation | `src/graph/` | [Dialogue](docs/concepts/dialogue.md), [Studio docs](docs/packages/zarvan_studio.md) |
| Commands and shared command model | `src/command/` | [Command model ADR](docs/adr/0002-command-model-in-engine-core.md) |
| Asset distribution and bundles | `src/distribution/` | [Build-time asset optimisation](docs/concepts/build-time-assets.md) |
| Headless test and golden helpers | `src/testing/` | [Core README testing section](packages/zarvan_core/README.md#testing) |

This list groups common areas; it is not an exhaustive source inventory. Use `rg --files packages/zarvan_core/lib` to find current files and the public export files to locate supported APIs.

### Documentation, examples, and design records

- `docs/guides/` — role-based guides for users, developers, and AI agents.
- `docs/concepts/` — design and subsystem explanations.
- `docs/reference/` — component, event, operation, transport, CLI, and glossary references.
- `docs/packages/` — package descriptions; package source READMEs remain the detailed API guides.
- [Desktop apps](docs/desktop-apps.md) — Studio and its integrated Database Editor and Asset Viewer guides.
- `docs/tutorials/` and `docs/examples/` — end-to-end tutorials and focused recipes.
- `docs/studio/` — Studio user, design, and implementation planning docs.
- `docs/adr/` — accepted architectural decisions.
- `docs/fa/` — Persian translations; English technical docs are the canonical full references.
- `docs/README.md` — documentation site's landing page; `landing/index.html` — separate marketing landing page.
- `packages/*/test/` — package behavior and regression tests; check nearby tests before changing behavior.

`tool/build_site.py --strict` builds the unified bilingual website (landing page + English and Persian technical docs + paired editorial blog) from `landing/index.html`, `docs/`, `blog/`, and `tool/site_nav.yaml`. Generated `site/` output, `llms.txt`, `llms-full.txt`, `agent-docs/`, `search-index.json`, and `sitemap.xml` are build products; update source docs, blog Markdown, and `tool/build_site.py` instead of hand-editing generated output. For a major user-facing engine update, add paired `blog/en/` and `blog/fa/` posts with the docs; minor fixes and docs-only edits do not need a post. Validate without changing generated output with `python tool/build_site.py --strict --check` after installing `tool/site_requirements.txt`. `tool/build_api_docs.py` builds required API pages, rejects warnings, and verifies all nine indexes; use the SDK groups described in [CONTRIBUTING.md](CONTRIBUTING.md). See [docs contributing](docs/contributing-docs.md).

## Keep this index current

After any change that adds, removes, renames, or reorganizes a package, public library, major system/source area, documentation section, or repository workflow, update this file in the same change. Update the matching README, architecture/package docs, MkDocs navigation, or landing links as needed. Do not update it for routine implementation edits that do not change navigation or repository structure.


### Full repository validation

Use `.github/workflows/full_validation.yml` and `tool/coverage.sh` for the nine-package minimum/current SDK matrix, explicit integration suites, external Git template checks and source/test/script inventory. See [CONTRIBUTING.md](CONTRIBUTING.md) for collection provenance and limits; never mark an item verified based only on a queued job or a line-count report.
