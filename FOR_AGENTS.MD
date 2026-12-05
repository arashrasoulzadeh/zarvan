# ZARVAN repository map for agents

Use this page to find the authoritative docs, packages, systems, and source areas before changing the repository. It is an index, not a replacement for package READMEs, API docs, manifests, tests, or the engineering rules in [AGENTS.md](AGENTS.md) and [CLAUDE.md](CLAUDE.md). When guidance conflicts, current source, package manifests, and tests take precedence over this index.

## First stop by task

| Task | Start with |
|---|---|
| Understand the engine shape and dependency boundaries | [Architecture](ARCHITECTURE.md), [package guide](docs/packages.md), then the affected `pubspec.yaml` files |
| Change engine code | [AGENTS.md](AGENTS.md), [engineering conventions](CLAUDE.md), [contributing and validation](CONTRIBUTING.md) |
| Find a public Dart API | [API reference](docs/api-reference.md), then the package README and public `lib/*.dart` exports |
| Change ECS, simulation, physics, or shared gameplay rules | [Core package README](packages/zarvan_core/README.md), [ECS concept](docs/concepts/ecs.md), relevant `packages/zarvan_core/lib/src/` area and tests |
| Change rendering, app shell, input, audio, or Flutter integration | [rendering concept](docs/concepts/rendering.md), [Flutter package README](packages/zarvan_flutter/README.md), `packages/zarvan_rendering/`, `packages/zarvan_flutter/` |
| Change a genre or feature package | Its package README, public exports, implementation, tests, and downstream dependents (see [package guide](docs/packages.md)) |
| Change operations, agent transports, or tool discovery | [Agent hub](docs/agents.md), [operations](docs/reference/operations.md), [transports](docs/reference/transports.md), `zarvan_core` operations and `zarvan_api` |
| Create or edit custom project code/configuration/assets through an agent | `project.read_file`, `project.write_file`, `project.write_binary`, `project.patch_file`, and `project.delete_file`; see the [agent hub](docs/agents.md) |
| Change Studio | [Studio documentation](docs/packages/zarvan_studio.md), [Studio README](packages/zarvan_studio/README.md), then `packages/zarvan_studio/` |
| Update docs or examples | [Documentation conventions](docs/contributing-docs.md), [MkDocs nav](mkdocs.yml), relevant page and source examples |
| Find intended versus shipped work | [TODO](TODO.md), [changelog](CHANGELOG.md), [ADRs](docs/adr/) |

## Repository map

### Top-level engine and project guidance

- [AGENTS.md](AGENTS.md) — mandatory rules and workflow for coding agents.
- [CLAUDE.md](CLAUDE.md) — engineering conventions and implementation lessons.
- [GEMINI.md](GEMINI.md) — Gemini CLI and Antigravity entrypoint and Gemini-specific reminders.
- [CONTRIBUTING.md](CONTRIBUTING.md) — setup, validation, and contribution flow.
- [ARCHITECTURE.md](ARCHITECTURE.md) — package responsibilities and runtime flow.
- [TODO.md](TODO.md), [REMAINING.md](REMAINING.md), [CHANGELOG.md](CHANGELOG.md) — plans and completed work.
- [tool/site_nav.yaml](tool/site_nav.yaml) — unified bilingual website navigation manifest (100% EN + FA parity).
- `tool/` — repository maintenance, validation scripts, and the unified AI-native website builder (`tool/build_site.py`, `tool/site_assets/`, `tool/install_hooks.sh`).
- `.githooks/` — versioned Git hooks (including `pre-push` bilingual website & style check).

### Packages and source roots

Each package's manifest defines its real dependencies. Public imports come from `lib/<package>.dart`; `lib/src/` is implementation detail for consumers.

| Package | Source / role | Main reference |
|---|---|---|
| `zarvan_core` | `packages/zarvan_core/lib/` — pure-Dart ECS, deterministic simulation, shared gameplay systems, content, schemas integration, and operation registry | [README](packages/zarvan_core/README.md), [package docs](docs/packages/zarvan_core.md) |
| `zarvan_physics` | `packages/zarvan_physics/lib/` — reusable 2D collision, movement, pathfinding, raycast, spatial, and tile systems | [README](packages/zarvan_physics/README.md), [package docs](docs/packages/zarvan_physics.md) |
| `zarvan_rendering` | `packages/zarvan_rendering/` — render-facing components and systems, renderer, camera, passes, lighting, effects, shaders, and render assets | [Rendering concept](docs/concepts/rendering.md) |
| `zarvan_schema` | `packages/zarvan_schema/lib/` — component schemas and validation | [README](packages/zarvan_schema/README.md), [package docs](docs/packages/zarvan_schema.md) |
| `zarvan_database` | `packages/zarvan_database/lib/` — JSON document storage, indexes, transactions, migrations, encryption | [README](packages/zarvan_database/README.md), [package docs](docs/packages/zarvan_database.md) |
| `zarvan_flutter` | `packages/zarvan_flutter/lib/` — Flutter shell, scene lifecycle, input, audio, persistence, and startup orchestration | [README](packages/zarvan_flutter/README.md), [package docs](docs/packages/zarvan_flutter.md) |
| `zarvan_platformer` | `packages/zarvan_platformer/lib/` — platformer movement, collision, combat, and AI | [README](packages/zarvan_platformer/README.md), [package docs](docs/packages/zarvan_platformer.md) |
| `zarvan_strategy` | `packages/zarvan_strategy/lib/` — turn-based strategy setup; shared rules are in core | [README](packages/zarvan_strategy/README.md), [package docs](docs/packages/zarvan_strategy.md) |
| `zarvan_idle` | `packages/zarvan_idle/lib/` — idle-game app/runtime integration; shared simulation rules are in core | [README](packages/zarvan_idle/README.md), [package docs](docs/packages/zarvan_idle.md) |
| `zarvan_quiz` | `packages/zarvan_quiz/lib/` — quiz game integration; shared rules are in core | [README](packages/zarvan_quiz/README.md), [package docs](docs/packages/zarvan_quiz.md) |
| `zarvan_achievements` | `packages/zarvan_achievements/lib/` — validated catalogs and progression tracking | [README](packages/zarvan_achievements/README.md), [package docs](docs/packages/zarvan_achievements.md) |
| `zarvan_api` | `packages/zarvan_api/lib/` — MCP, HTTP, and JSON-RPC surfaces for engine operations | [README](packages/zarvan_api/README.md), [package docs](docs/packages/zarvan_api.md) |
| `zarvan_cli` | `packages/zarvan_cli/` — `zarvan` CLI, scaffolding, validation, packing, and operation commands | [README](packages/zarvan_cli/README.md), [package docs](docs/packages/zarvan_cli.md) |
| `zarvan_build` | `packages/zarvan_build/lib/` — pure-Dart build graph, scheduler, command step, and run events | [README](packages/zarvan_build/README.md), [package docs](docs/packages/zarvan_build.md) |
| `zarvan_assets` | `packages/zarvan_assets/lib/` — pure-Dart indexed asset containers, manifests, and deterministic pack builder | [README](packages/zarvan_assets/README.md), [asset packs](docs/concepts/zarvan-assets.md) |
| `zarvan_studio` | `packages/zarvan_studio/` — Flutter desktop authoring app, shared UI, extension API, and built-in Ads setup page; public entrypoints are `lib/zarvan_studio.dart`, `lib/studio_ui.dart`, and `lib/studio_extensions.dart` | [README](packages/zarvan_studio/README.md), [package docs](docs/packages/zarvan_studio.md) |
| `zarvan_eye` | `packages/zarvan_eye/lib/` — analytics client | [README](packages/zarvan_eye/README.md), [package docs](docs/packages/zarvan_eye.md) |
| `zarvan_ads` | `packages/zarvan_ads/lib/` — optional mobile ads runtime integration | [README](packages/zarvan_ads/README.md), [package docs](docs/packages/zarvan_ads.md) |

The [package guide](docs/packages.md) includes the dependency diagram. Check actual manifests before editing dependency edges. Do not infer dependencies from this summary.

### Core systems and libraries

Core public libraries are exported from `packages/zarvan_core/lib/zarvan_core*.dart`. Feature libraries are grouped under `packages/zarvan_core/lib/src/`; inspect the relevant public barrel before importing or changing an internal file.

| Area | Source directory | Useful docs |
|---|---|---|
| ECS, world, entities, components, systems, deterministic random, replay | `src/ecs/` | [ECS](docs/concepts/ecs.md), [components reference](docs/reference/components.md), [events](docs/reference/events.md) |
| Shared world and tile data | `src/world/` | [Architecture](docs/concepts/architecture.md), [platformer](docs/concepts/platformer.md) |
| Physics, movement, collision, pathfinding, raycasting, spatial systems | `packages/zarvan_physics/lib/src/physics/` | [Physics package](docs/packages/zarvan_physics.md), [platformer](docs/concepts/platformer.md) |
| Turn-based strategy: turns, orders, combat, fog, navigation, economy | `src/turn/` | [Turn-based strategy](docs/concepts/turn-based-strategy.md), [real-time strategy](docs/concepts/realtime-strategy.md) |
| AI behaviors and state machines | `src/ai/`, plus `Behavior` and `Action` APIs in `src/ecs/` | [AI](docs/concepts/ai.md), [agent API](docs/concepts/agent-api.md) |
| Idle and quiz simulation/data rules | `src/idle/`, `src/quiz/` | [Idle games](docs/concepts/idle-games.md), [quiz games](docs/concepts/quiz-games.md) |
| Content, levels, dialogue, localization, and schemas | `src/content/`, `src/validation/` | [Authoring](docs/concepts/authoring.md), [content as data](docs/concepts/content-as-data.md), [dialogue](docs/concepts/dialogue.md), [localization](docs/concepts/localization.md) |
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

`tool/build_site.py --strict` builds the unified bilingual website (landing page + all English and Persian pages) from `landing/index.html`, `docs/`, and `tool/site_nav.yaml`. Generated `site/` output, `llms.txt`, `llms-full.txt`, `agent-docs/`, `search-index.json`, and `sitemap.xml` are build products; update source docs and `tool/build_site.py` instead of hand-editing generated output. See [docs contributing](docs/contributing-docs.md).

## Keep this index current

After any change that adds, removes, renames, or reorganizes a package, public library, major system/source area, documentation section, or repository workflow, update this file in the same change. Update the matching README, architecture/package docs, MkDocs navigation, or landing links as needed. Do not update it for routine implementation edits that do not change navigation or repository structure.

