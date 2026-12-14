# TODO

Open and proposed work only. Completed work belongs in [CHANGELOG.md](CHANGELOG.md).
For Studio, the detailed manual test cases remain in the [level editor QA
checklist](docs/studio/qa-level-editor.md); this file tracks the unfinished
Studio work at a project level.

## Engine

### Core and runtime

- [x] Add the local `.zarvanasset` container, shared/per-scene pack builder,
  runtime loading with loose-asset fallback, remote range downloads with
  content-addressed caching, and dry-run manifest proposal. See the [build pipeline roadmap](todo_builder.md).
- [ ] Add asynchronous, level-scoped asset streaming with progress, cancellation,
  and explicit release of unused assets.
- [ ] Add a Web Worker implementation for CPU-heavy asset work; native Flutter
  targets already use the platform worker abstraction with Dart isolates.
- [ ] Add runtime input action contexts so a game can switch bindings for
  gameplay, menus, dialogue, and other modes. Keyboard and gamepad remapping
  and persistence are already available.

### Performance roadmap (from P0 baseline)

See [P0/P1 Performance Baseline & Optimization Roadmap](docs/performance-baseline.md)
and the machine-readable baselines under `docs/data/p0_baseline_*.json` and
`docs/data/p1_baseline_*.json`.

- [x] **P1-1 (Critical)**: Fix `CollisionSystem` mixed-radius cell-size blowup
  (two-tier broad-phase: 42.43 ms → 1.64 ms AOT / 44.46 ms → 1.87 ms Android SM-S731B).
- [x] **P1-2 (Critical)**: Replace `PathfindingJob`'s $O(V^2)$ linear frontier
  scan with a deterministic binary min-heap + typed arrays (31.10 ms → 1.64 ms AOT / 29.02 ms → 1.68 ms Android).
- [x] **P1-3 (High)**: Make `ArchetypeManager` truly lazy and skip empty stores
  in `World.destroy` / `serializeEntity` (24.37 ms → 3.51 ms AOT / 30.24 ms → 3.70 ms Android at 10k).
- [x] **P1-4 (High)**: Replace `WorldSnapshot` double `jsonDecode(jsonEncode)`
  round-trips and key-sorted stringification with direct structural deep copy
  and equality (28.76 ms → 4.30 ms AOT / 27.46 ms → 3.83 ms Android restore at 5k).
- [x] **P1-5 (High)**: Reuse collected lights across `paint()` and `_drawLighting()`
  in `EngineView` (-43% mobile UI shadow cost), dispose `_combinedTextureCache` and
  `Picture`, and resolve Windows multi-return shader warnings in `orb.frag`,
  `normal_mapping.frag`, `normal_mapping_combined.frag`, and `post_fx.frag`.
- [x] **P1-6 (High)**: Back `WorldView` queries with direct zero-`sync*` iterators
  (0.363 ms → 0.009 ms AOT at 10k, 40.3× faster).
- [x] **P2 (safe batch)**: Optimized `SpatialHash` active-bucket iteration &
  constant neighbor offsets, deferred `raycastEntities` `sqrt`/allocation,
  switched `JobSystem` to a persistent `ReceivePort`, pooled `_SpriteBatch`
  typed buffers (`_SpriteBatchPool`), and migrated particle dots to `drawRawAtlas`.
- [ ] **P2 (remaining)**: Add dirty-entity delta JSON export (`toDeltaJson`) and
  typed-data `CollisionBroadphaseJob` via `TransferableTypedData`.

## Studio

### UX, usability, and engine fit

Rework is the first Studio task. Start by revisiting the full workflow and
information architecture; use that work to refine the follow-up items below.

1. [x] **Rework Studio's UI/UX and usability first.** Completed across Home,
   Explorer, Level Editor, Graph Editor, Clip Editor, Code Editor, Asset Viewer,
   Database Editor, Documentation, Settings, Engine Workspace, and Ads pages
   (see [Studio UX rework](docs/studio/rework.md) and [CHANGELOG.md](CHANGELOG.md)).
   Engine Workspace now deduplicates dependency chips and widget keys, includes
   `Factory puzzle`, localizes Physics/Rendering/Factory Puzzle descriptions and
   manifest errors, and links synced bundled docs (`assets/studio_docs/`).
   RTL collapse/expand arrows, LTR JSON/code surfaces, and language-aware
   documentation directionality are aligned across all editors.
2. [x] **Make the project-creation wizard work reliably in desktop installs.**
   Desktop release scripts bundle the self-contained ZARVAN CLI and starter
   templates; the wizard discovers bundled, configured, and PATH CLIs, re-reads
   `StudioToolPaths` on every attempt so in-dialog Settings updates take effect
   immediately, shows upfront CLI + Flutter SDK preflight status with guided
   setup actions, and supports cancellable generation with localized errors.
   Cross-OS packaged installer checks remain tracked under Platform QA below.
3. [x] **Unify navigation across levels, graphs, animation clips, assets, and code.**
   Open documents stay mounted in tabs with active/dirty/conflict state across
   tabs, Open Documents menu, file tree, and Explorer headers (including level
   disk conflicts). In-place line jumps preserve dirty buffers for all open text
   files, atlas tabs confirm before leaving dirty package pages, `Cmd/Ctrl+W`
   guards Engine Workspace, RTL Explorer dragging is aligned, project search
   re-runs non-empty queries on reopen, and project switches reset tab state.
4. [x] **Rework the level canvas workflow.**
   Includes pan/zoom/fit, compact tool bar with active Tile ID picker for Paint
   Tile and Fill, Scene hierarchy groups with visibility/lock, zoom-scaled
   sprite resize handles and marker pick radii, min-scale center stability,
   synchronized Undo/Redo selection transitions, grid-snapped drag previews,
   key-repeat arrow nudges, clean Escape/cancel reversion (including legend
   tile-map flatten), and hidden-layer edit guards.
5. [x] **Finish the schema-driven inspector experience.**
   Covers typed scalar/list/object/discriminator editors, working optional-field
   Set/Clear controls, dynamic-map schema initialization, finite-number
   validation (`NaN`/`Infinity` rejection), sibling-merged multi-field
   validation, entity-keyed draft state, `StudioPlugins` per-field schema
   overrides for custom payloads, and all built-in component schemas including
   the 10 Factory Puzzle components in `zarvan_core/schemas.dart`.
6. [x] **Make the editor preview reliably match runtime rendering and setup.**
   Uses `EngineView`, runtime painter, loaded `AtlasCatalog` + `GameConfig`
   packed atlases, profiler, and `GameConfig` stepping/lighting/background
   settings. Registers core, physics, idle, Flutter, platformer, wave-combat,
   and factory-puzzle components in `PreviewWorld.of`, supports opting out of
   default platformer systems via `PreviewRuntimeSettings.installDefaultPlatformerSystems`,
   and releases `InputController` actions on focus/background loss.
7. [x] **Define and document the supported path for engine and game extensions.**
   `zarvan_studio.dart` exports `ZarvanStudioApp` and the `StudioPlugin` API
   (schemas, per-field overrides, custom field editors with `projectRoot` and
   `atlasRegions`, graph node kinds, project pages, and staged Preview hooks)
   with eager `fieldSchemas` validation at registration time and the built-in
   Ads setup page.
8. [x] **Unify validation, build, and play-test feedback into actionable diagnostics.**
   Project Problems, `ValidationPanel`, terminal output, and play-test logs
   route directly to the affected file, line, entity, component, and nested
   field (including extended sprite/atlas asset references). Diagnostics strip
   `flutter:`/`I/flutter` prefixes, parse Dart/Flutter/Xcode/clang/ld/CocoaPods/
   Pub/CMake/Gradle/Kotlin(`.kt`/`.kts`)/Java/MSVC/.NET failures, cache parsed
   output and `package_config.json`, and deduplicate pipeline step errors.
9. [x] **Make save, autosave recovery, external file changes, edit conflicts, and play-test lifecycle states consistent.**
   Pre-write disk-stamp checks guard code, graph, clip, level, and database
   saves; atomic temporary-file writes are shared across editors and play-test
   snapshots; explicit Discard and Reload actions clear recovery drafts instead
   of resurrecting them on dispose; unreadable/malformed code and graph files
   report localized errors instead of crashing; nested graphs resolve recovery
   and exports under `projectRoot`; `DatabaseEditorScreen` offers Reload and
   Overwrite conflict recovery banners; and `PlayTest` exposes full lifecycle
   phases with `dispose()`.
10. [ ] Verify the redesign with a new-user usability run: create a project,
    build a level with a tilemap, ten entities, and a trigger, then play-test it
    in under ten minutes (Studio design §1.6). Record findings and update this
    checklist from the results.

### Platform QA and releases

- [ ] Run the complete manual QA checklist on macOS, including launching a
  play-test in its separate game window and confirming it returns to Studio.
- [ ] Run the complete manual QA checklist on Windows and record the result.
- [ ] Run the complete manual QA checklist on Linux and record the result.
- [ ] Set up the release server and publish a signed update manifest so Studio's
  already-implemented update client can receive real releases. Updates currently
  have no official server and remain off unless configured.

## Tracking notes

- Review this file when a feature ships; remove its completed item and record
  the delivered change in `CHANGELOG.md`.
- Keep detailed manual steps in `docs/studio/qa-level-editor.md`; link them here
  instead of duplicating the checklist.
