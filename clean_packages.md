# ZARVAN package structure proposal

## Recommendation

The original 19-package layout created too many package-level choices and links for one engine. The branch had 16 packages after the Studio consolidation; the Physics and Rendering extractions add `zarvan_physics` and `zarvan_rendering`, bringing the current package count to 18. Consolidate the remaining structure into **9 packages**, while keeping physics and rendering as explicit packages of their own.

This proposal describes the 9-package target. The Studio consolidation and the first Physics and Rendering extractions are implemented on this branch. The remaining package merges and renames are proposed and still need package, API, and downstream migration work.

## Before → after

| Starting packages / source areas | Proposed package | Change |
|---|---|---|
| `zarvan_core`, `zarvan_schema`, `zarvan_database`, `zarvan_assets` | `zarvan_core` | Merge engine runtime, component schemas, storage, content data, and asset archives into one pure-Dart package. Keep them as separate internal libraries. |
| `zarvan_core/lib/src/physics/` | `zarvan_physics` | **Separate package.** Move generic collision, movement, tile, navigation, raycast, and physics code out of the engine runtime. Depends on `zarvan_core`. |
| Rendering areas in `zarvan_core` and `zarvan_flutter` | `zarvan_rendering` | **Separate package.** Own all render-facing components and systems, cameras, drawing, render pipelines, effects, lighting, shaders, and render assets. Depends on core and physics data; contains the Flutter rendering implementation. |
| Remaining `zarvan_flutter` | `zarvan_flutter` | Keep game/scene lifecycle, input, audio, platform services, and startup orchestration. Depend on core, gameplay, and rendering. It must not own renderers or rendering effects. |
| `zarvan_platformer`, `zarvan_strategy`, `zarvan_idle`, `zarvan_quiz`, `zarvan_achievements` | `zarvan_gameplay` | Merge genre and progression rules into one pure-Dart package with focused feature libraries. Platformer-specific collision policy remains here; generic physics lives in `zarvan_physics`. |
| `zarvan_api`, `zarvan_cli`, `zarvan_build` | `zarvan_tools` | Merge CLI, remote transports, operation handlers, and build orchestration into one pure-Dart tools package. Keep the `zarvan` executable. |
| `zarvan_studio`, `zarvan_studio_api`, `zarvan_ui`, `zarvan_ads_studio` | `zarvan_studio` | **Merge all Studio packages.** Put the app, UI kit, extension contracts, and Ads settings screen in Studio libraries. Ads runtime remains in `zarvan_ads`. |
| `zarvan_ads` | `zarvan_ads` | Keep as an optional game-service integration, separate from Studio configuration UI. |
| `zarvan_eye` | `zarvan_eye` | Keep as a standalone analytics client without engine dependencies. |

**Target count: 9 packages, down from 18 currently (19 before the Studio merge).** Packages correspond to real dependency/runtime boundaries: engine, physics, rendering, gameplay, Flutter shell, tools, Studio, ads, analytics.

## Target dependency graph

Arrows point from a dependency to the package that uses it.

```mermaid
flowchart TD
  core[zarvan_core<br/>ECS + content/data]
  physics[zarvan_physics<br/>physics + collision]
  gameplay[zarvan_gameplay<br/>genre rules]
  rendering[zarvan_rendering<br/>rendering implementation]
  flutter[zarvan_flutter<br/>app shell + platform adapters]
  tools[zarvan_tools<br/>CLI + API + build]
  studio[zarvan_studio<br/>desktop authoring app]
  ads[zarvan_ads]
  eye[zarvan_eye]

  core --> physics
  core --> gameplay
  physics --> gameplay
  core --> rendering
  physics --> rendering
  core --> flutter
  gameplay --> flutter
  rendering --> flutter
  core --> tools
  gameplay --> tools
  core --> studio
  physics --> studio
  gameplay --> studio
  rendering --> studio
  flutter --> studio
```

This target has **15 package edges**. Physics and rendering are reusable boundaries; Studio is the only composition root that depends on all game-facing layers. Ads and Eye stay optional leaves. The tools package remains Flutter-free.

## Package responsibilities and public libraries

Keep the code organized inside each package. A domain can have a separate library without becoming a separate package.

```text
zarvan_core/lib/
  zarvan_core.dart
  ecs.dart
  content.dart                 # levels, dialogue, localization, graphs
  schemas.dart
  database.dart
  assets.dart
  src/ecs/...
  src/content/...
  src/storage/...
  src/assets/...

zarvan_physics/lib/
  zarvan_physics.dart
  collision.dart
  movement.dart
  tile_map.dart
  navigation.dart

zarvan_rendering/lib/
  zarvan_rendering.dart
  render_pipeline.dart
  camera.dart
  effects.dart
  lighting.dart
  src/components/...
  src/systems/...
  shaders/...

zarvan_gameplay/lib/
  zarvan_gameplay.dart
  platformer.dart
  strategy.dart
  idle.dart
  quiz.dart
  achievements.dart

zarvan_flutter/lib/
  zarvan_flutter.dart
  scenes.dart
  input.dart
  audio.dart
  platform_services.dart

zarvan_tools/lib/
  zarvan_tools.dart
  cli.dart
  api.dart
  build.dart
  operations.dart

zarvan_studio/lib/
  zarvan_studio.dart
  extensions.dart
  ui.dart
  ads_settings.dart
  src/...
```

Use focused public libraries for imports and keep `src/` private to each package. Do not import another package's `src/` files.

## Boundary rules

### Engine core

- `zarvan_core` owns entities, components, systems, world state, deterministic time/randomness, serialization, content documents, schemas, storage, and asset formats.
- Keep `zarvan_core` pure Dart. Do not put generic physics or drawing implementation in it.
- Keep `TileMap` and other shared world data in core only if they are plain data contracts. Put collision, movement, and resolution behavior in `zarvan_physics`.

### Physics

- `zarvan_physics` owns reusable 2D collision and movement behavior, spatial queries used by physics, tile/platform collision primitives, and generic path/raycast systems.
- Genre packages own policy that uses physics. For example, platformer-specific jump/gravity tuning and character controls are gameplay rules; the collision solver they call is physics.
- Physics must not depend on rendering, Flutter widgets, or Studio.

### Rendering and Flutter shell

- `zarvan_rendering` owns all rendering-related components, systems, renderers, render passes, effects, lighting, shaders, render assets, and camera behavior. Keep the implementation Flutter-backed if required. `zarvan_core` must not retain rendering components or systems just because they are plain Dart; move them with their render responsibility and keep ECS primitives generic.
- `zarvan_flutter` owns game/scene lifecycle, input, audio, platform adapters, persistence wiring, and game startup. It composes the renderer through public `zarvan_rendering` APIs; rendering code must not import Flutter-shell internals. Put narrow input or lifecycle ports at the composition seam when needed.
- `zarvan_flutter` owns app/scene lifecycle, input, audio, platform adapters, persistence wiring, and game startup. It depends on rendering rather than owning rendering implementation.
- Keep simulation and gameplay policy independent from both packages.

### Gameplay and tools

- `zarvan_gameplay` owns genre policy and progression: platformer, strategy, idle, quiz, and achievements. Its libraries share one engine/physics dependency instead of depending on each other.
- Keep gameplay rules pure Dart. Flutter-facing widgets and render adapters belong in `zarvan_flutter` or `zarvan_rendering`.
- `zarvan_tools` owns operation handlers and delivery adapters for CLI, MCP/HTTP/JSON-RPC, and build orchestration. CLI and API call the same handlers; they do not duplicate behavior.
- Tools may depend on core and gameplay, but never on Flutter, rendering implementation, or Studio.

### Studio, ads, and analytics

- `zarvan_studio` owns its desktop UI kit, extension contracts, app, and package-specific Studio pages. The current separate `zarvan_studio_api`, `zarvan_ui`, and `zarvan_ads_studio` packages are unnecessary if Studio is the only extension host.
- Keep the Ads settings page in Studio; keep ad delivery, consent, and vendor SDKs in `zarvan_ads`.
- `zarvan_ads` and `zarvan_eye` remain optional integrations. Neither should become a required dependency of core, gameplay, tools, or the Flutter shell.

## SOLID, DRY, and DDD

- **Bounded contexts first, package boundaries second.** Physics and rendering warrant packages because they are substantial systems with independent dependencies. ECS/content/storage can remain separate internal libraries in one engine package. Genres can remain separate libraries in one gameplay package.
- **Single responsibility applies at every level.** Classes, systems, libraries, and packages each have one reason to change. A package is not required for every focused library.
- **Dependencies point inward.** Engine → physics/gameplay → Flutter/tools/Studio. Rendering depends on engine data and physics data; gameplay may use physics; rendering never owns physics rules.
- **Keep interfaces small at real integration seams.** Platform storage, ads providers, and Studio extension points get narrow interfaces. Do not wrap every internal library boundary in an interface.
- **Share rules once.** CLI, API, Studio, and game runtime use the same domain behavior. Extract duplicated algorithms only when they have the same meaning and must change together.
- **Do not create a `common` or `utils` package.** Put shared code in its owning domain package and expose it through a named library.
- **Preserve deterministic simulation.** No wall-clock reads in engine or gameplay rules; keep fixed-step ordering and seeded randomness intact.

## Naming

Use plain English domain names with the `zarvan_` prefix. This keeps package names readable in Dart imports, dependency manifests, documentation, and agent-generated code.

| Current package | Recommended name | What it would own | Naming note |
|---|---|---|---|
| `zarvan_core` | `zarvan_core` | ECS, entities, world state, content/data foundation | Keep the established name; `zarvan_world` is a possible alternative but less clear for the engine's broader content and tool APIs. |
| `zarvan_physics` | `zarvan_physics` | 2D movement, collision, spatial queries | Directly names the domain. |
| `zarvan_rendering` | `zarvan_rendering` | Draw pipeline, effects, lighting | Directly names the rendering boundary. |
| `zarvan_gameplay` | `zarvan_gameplay` | Platformer, strategy, idle, quiz, achievements | Clear umbrella for genre rules. |
| `zarvan_flutter` | `zarvan_flutter` | Flutter app and platform shell | Keeps the technology boundary visible. |
| `zarvan_tools` | `zarvan_tools` | CLI, API transports, build tooling | Clear umbrella for developer and agent tools. |
| `zarvan_studio` | `zarvan_studio` | Desktop editor, UI, extensions | One name for the whole Studio product. |
| `zarvan_ads` | `zarvan_ads` | Optional ads integrations | Keep the service obvious to game developers. |
| `zarvan_eye` | **`zarvan_analytics`** | Analytics client | More discoverable than the product-style name `eye`. |

Recommended set: **`zarvan_core`, `zarvan_physics`, `zarvan_rendering`, `zarvan_gameplay`, `zarvan_flutter`, `zarvan_tools`, `zarvan_studio`, `zarvan_ads`, `zarvan_analytics`**. Keep the executable named `zarvan`.

Use English domain terms only in package identifiers. The `zarvan_` prefix carries the brand; names should describe what a package does without requiring historical or mythological knowledge. Apply renames with the structural package changes, not as a separate rename-only migration.

## Migration order

1. Inventory public exports, imports, generated projects, templates, tests, and package dependency edges. Record the current manifest graph before moving code.
2. [x] Extract physics from core into `zarvan_physics`; leave shared world/TileMap data in core where rendering and gameplay both need the contract.
3. [x] Extract render-facing components and systems from `zarvan_core`, then renderers, camera, effects, shaders, and render assets from `zarvan_flutter` into `zarvan_rendering`. Leave scene lifecycle, input, audio, and platform integration in `zarvan_flutter`; use public ports for any renderer-to-shell interaction.
4. Consolidate genre packages into `zarvan_gameplay`. Keep genre libraries distinct and move Flutter-specific widgets to the Flutter/rendering packages.
5. Consolidate API, CLI, operations, and build orchestration into `zarvan_tools` with focused public libraries.
6. Merge the Studio app, Studio API, UI package, and Ads Studio page into `zarvan_studio`. Keep Ads runtime integrations in `zarvan_ads`.
7. Update manifests, self-referencing Git dependencies, local overrides, templates, generated projects, package READMEs, architecture/package docs, Studio's bundled docs, and `FOR_AGENTS.MD` together.
8. Remove superseded packages after consumers migrate. If external users need a transition, provide short-lived deprecated forwarding packages for one release; do not keep them indefinitely.

Preserve behavior, JSON formats, operation names, deterministic outputs, and self-referencing Git dependency rules while migrating. Follow the repository's existing tests, analyzer, benchmark, and generated-doc workflows for code changes.

## Completion criteria

- The repository has the 9 target packages and no permanent forwarding packages.
- The manifest graph matches the 15 target edges and remains acyclic.
- `zarvan_core`, `zarvan_physics`, and `zarvan_gameplay` contain no Flutter dependency.
- Rendering implementation can be adopted independently from scene/app lifecycle.
- CLI and API use the same operations; Studio uses the same content, physics, and gameplay behavior as games.
- Studio-only UI and extension contracts live in `zarvan_studio`; game packages do not depend on Studio.
- Each package has a clear purpose, public imports, dependency policy, and behavior tests.

## Trade-offs to verify

- `zarvan_core` will carry more pure-Dart dependencies when database, schemas, and asset archives are combined. Confirm that one engine dependency is worth the larger install surface.
- `zarvan_rendering` needs a Flutter SDK dependency if its implementation uses Flutter. It must still avoid app lifecycle and platform services so consumers can use rendering without the full shell.
- Studio becomes a larger package, but removes three Studio-only package edges and makes the desktop product easier to consume.
- `zarvan_gameplay` becomes wider, while feature libraries preserve readable imports and remove genre-to-genre package edges.
- Keep asset archives inside core only if engine, Flutter, tools, and Studio share their types. If asset tooling later has an independent release/consumer need, extract it as a single package based on evidence.
