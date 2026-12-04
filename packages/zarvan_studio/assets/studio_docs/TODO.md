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

## Studio

### UX, usability, and engine fit

Rework is the first Studio task. Start by revisiting the full workflow and
information architecture; use that work to refine the follow-up items below.

1. [ ] **Rework Studio's UI/UX and usability first.** Audit the experience from
   opening a project through editing and running a game; redesign the workspace
   around clear user tasks, consistent layouts, visible state, and engine-native
   concepts. The initial audit and target interaction model are in
   [Studio UX rework](docs/studio/rework.md); use that as the basis for the
   implementation and revise it as usability findings come in. Home and project
   windows now open centered at about two-thirds of the usable display area on
   all three native targets, without maximizing or entering fullscreen. The Home
   screen keeps New/Open actions in a compact header and recent projects in a
   responsive grid of short entries instead of large artwork cards.
   The level editor now follows the reference workspace more closely: a scene
   tree and image tray on the left, a centered canvas and inspector, compact
   tool/navigation bars, and a Console/Events/Preview dock. Full first-user
   review and the remaining editor screens still need attention. Home actions,
   Settings selectors, level actions, and the Explorer Files/Packages selector
   now use the shared `zarvan_ui` renderer rather than separate button styling.
   The Engine workspace now keeps its package list in compact rows and groups
   project setup, checks, and run/build controls in one collapsed section.
   The level editor now shows its project/level path and uses shared components
   for the Scene hierarchy and lower-dock tabs. Graph, Code, and Clip primary
   toolbar actions now use shared controls as well. Graph Inspector fields now
   use the shared form renderer and reset correctly when selection changes.
   Clip frame, pivot, and event inputs plus Preview actions now use shared
   fields and selected-state controls. Graph recovery/import actions and the
   Code editor's find/replace bar and confirmation dialogs now use shared
   controls too.
   Documentation navigation and Engine workspace problem/build-guide actions now
   use the same shared component renderer.
   Project-opening and verified-download actions now share it as well; the
   download decision control keeps its empty-selection behavior.
   Inspector enumeration selectors, structured-value actions, and the nested
   list/object editor's add, reorder, remove, and apply controls now use shared
   UI components.
   The component palette's search and the full project asset browser's close
   action now use the same renderer too.
   Code outline, quick-fix, and hover panels plus its rename/settings dialogs now
   use shared buttons, fields, and toggles. The code editor's text surface stays
   specialized for syntax highlighting and navigation.
   Level disk-conflict and recovery banners, add-item/play-test dialogs, and Clip
   recovery actions now use the same shared components.
   The level editor now gives the scene/assets rail and inspector the mockup's
   wider proportions, puts editing tools in the canvas header, and sizes the
   lower preview from the available workspace width. Asset thumbnails now use
   the denser four-column tray, scene rows stay compact, and Inspector exposes
   entity visibility and lock state at the top of the selected object. It groups
   coordinate/size pairs and changes the selected renderable's draw order from
   the Inspector as one undoable edit.
   The selected entity name can also be edited at the top of the Inspector;
   name changes participate in Undo and Redo.
   The Console/Events/Preview dock now stays under the canvas between full-height
   Scene/Assets and Inspector rails, matching the reference's three-column frame.
   Preview switches, Inspector booleans, Engine actions, Bootstrap decisions,
   and compact project actions now use the shared renderer. The Inspector also
   exposes editable entity names and the entity's engine-backed render order.
2. [ ] Make the project-creation wizard work reliably in desktop installs by
   bundling or locating the ZARVAN CLI, then add guided setup. The wizard now
   offers all four starter templates and opens the generated project; opening
   and returning through recents have responsive layout and stale-entry cleanup.
   The wizard now searches PATH, Dart Pub Cache bin folders, and
   `ZARVAN_CLI_PATH`, and offers an install command and CLI guide on failure.
   Discovery uses the environment passed to the generator, and the dialog can
   retry after installation without restarting Studio.
   Settings can now pin the CLI executable and Flutter SDK folder; Create Project,
   Get Packages, and the project terminal inherit those paths. If not pinned, Studio
   searches a project FVM SDK, `FLUTTER_ROOT`, common install folders, and Flutter
   `bin` entries in `PATH`. Native folder-picker
   callbacks are safe if their screen closes, command output is decoded as UTF-8,
   and unexpected generator errors return to the dialog. macOS, Windows, and Linux
   release scripts now bundle a self-contained ZARVAN CLI with its starter
   templates; the standalone app discovers it for creation and terminal commands.
   Desktop-install verification remains outstanding.
3. [ ] Unify navigation across levels, graphs, animation clips, assets, and code;
   make open documents, selection, unsaved state, and project-wide search easy to
   understand and reach. Project tabs now include atlas and `.zarvanasset` views,
   show dirty state for editable documents, and confirm before discarding a dirty
   tab or leaving the project. The Project Explorer now resizes from a divider and
   collapses to a narrow rail. Open projects use the workspace without Studio's
   global navigation sidebar; projects open in separate desktop windows, and the
   compact ZARVAN-branded Home action brings the still-open Home window forward.
   Host plugins can add
   their own project pages alongside project files, so package features can own
   their screens and navigation. Broader selection and navigation review remains.
   The project header now shows the active document path and its saved, dirty, or
   external-conflict state; Explorer surfaces conflicts from open tabs.
   Project-wide search now debounces keystrokes and scans project files in a
   background isolate rather than blocking the workspace on every character.
   Project tree entries are cached across workspace rebuilds, refreshed after
   Studio creates or saves files, and can be refreshed manually for external edits.
4. [ ] Rework the level canvas workflow: make pan/zoom, tool selection, tile and
   entity placement, layers, and selection status discoverable and consistent.
   The tool bar now uses compact icon controls with tooltips and exposes Stamp
   when a brush is selected; hidden entities cannot be selected, and the status
   line explains the active tool. Pan, zoom and Fit now sit in the top action
   bar. Wide windows place the breadcrumb, save state, edit actions, canvas
   navigation, and grid controls on that same row. A Scene hierarchy and image
   tray occupy the left panel, while the Console, Events and Preview live in a
   lower dock. Scene group headers now toggle visibility and locking for every
   entity in the group. The canvas now renders atlas-backed sprites, parallax
   layers, and tile-map regions with selection handles. Zoom controls now
   preserve the viewport center; Fit can zoom below the normal 25% floor when a
   large canvas needs it, and centers the full canvas. On compact desktop windows,
   the inspector moves into a right-side drawer; opening a diagnostic on a field
   opens that drawer automatically. Validation issues now collapse above Console
   output instead of taking a fixed side column from the log and preview; broader
   canvas review remains.
5. [ ] Finish the schema-driven inspector experience, including structured,
   undoable editors for list and object fields and field-level validation
   messages. List fields now edit typed scalar items separately and support
   reorder/add/remove; object fields edit typed scalar properties separately and
   support rename/add/remove. Nested structures now support recursive list-item,
   fixed-property, and dynamic-map schemas, with typed nested editors and
   path-specific validation, including sibling-list and grid-size constraints.
   Animation clips, frame offsets/events, and the
   movement/jump animation sets use the structured schema. Core schemas now also
   describe tilemap arrays/maps, inventory counts, turn teams, fog-of-war cell
   lists, status effects, objective/flag scores, and economy maps with their
   concrete item/value types; producer templates are maps of component objects.
   Idle schemas now describe big-number maps and
   common reward, milestone, and season-pass entries; Flutter schemas cover
   input bindings, Sprite clips, transition settings, and shader arrays, while
   Platformer combo curves use numeric item schemas. Dialogue nodes/choices,
   spawner waves, entity tags, and the built-in idle wave-combat data now have
   typed nested schemas. Strategy orders and idle generator cost curves select
   their structured fields through a `type` discriminator; list schemas can set
   item-count bounds, used for non-empty table cost prices. Arbitrary game
   payloads and other genuinely dynamic component data still need package-specific
   shape declarations. See phase 3.8 in
   [Studio design](docs/studio/design.md).
6. [ ] Make the editor preview reliably match the engine's runtime rendering,
   component behavior, assets, and system order; keep any Studio-only preview
   adapters thin and covered by compatibility checks. Preview drawing and frame
   stepping now use the engine's `EngineView`, runtime painter, loaded atlas
   registry, profiler, and the project's `GameConfig` world bounds, background,
   frame cap, fixed step, lighting, and debug overlays. Preview now pauses on
   app background when `pauseOnBackground` is enabled. The public preview extension
   context now lets hosts supply a scene camera, follow target/rig, viewport,
   ambient/day-night lighting, input bindings/target, camera shake and rendering
   options, live post-processing, a per-tick hook, and world-space pointer
   handlers. Reusing the preview for a different project
   now reloads its `GameConfig` and atlases, ignores out-of-order async atlas loads,
   releases decoded images when atlases are replaced or the preview is disposed,
   and clears held actions when the preview loses focus.
   Preview reloads `game_config.json` and the atlas catalog on each start/resume
   so project configuration and sprite edits take effect without reopening the
   preview widget.
   Preview extensions can replace the default touch-action buttons with the
   game's own labeled actions.
   The Studio package guide now includes a host plug-in example that registers
   components, places systems on both sides of the standard pack, and supplies
   camera and per-tick behavior. Wiring a specific game host and broader
   compatibility verification remain.
7. [ ] Define and document the supported path for engine and game extensions:
   custom component schemas, inspector controls, graph nodes, and preview systems
   should integrate without duplicating engine data models or adding a reverse
   dependency from the engine to Studio. The public `zarvan_studio.dart` entry
   point now exports `ZarvanStudioApp` and the extension API; the desktop runner
   uses the same app root, and a host can register plugins before launch. The
   API merges plugin component schemas and per-field overrides into the
   palette/inspector/validation and offers staged
   Preview component/system setup plus runtime camera, viewport, lighting,
   input, pointer, and tick hooks;
   the `zarvan_ads_studio` companion package now owns its Ads settings page and
   the standalone host registers it. The Engine workspace lists the extension
   API and Ads companion. The Packages section groups tools under their owner
   package and shows per-page descriptions. Package pages report unsaved state
   to Studio, which confirms before switching pages or leaving the project. The
   Ads page detects external `.env` edits and offers reload, with temporary-file
   saves and backup recovery; broader integrations remain.
8. [ ] Unify validation, build, and play-test feedback into actionable
   diagnostics that identify the affected file/field and offer a direct route to
   the relevant editor. Project-wide level/graph problems now open the affected
   document and select the entity or node identified by the issue; build and
   play-test diagnostics share a presentation. Schema issues now scroll the
   inspector to the affected component and field. Diagnostics now include
   recognized unhandled exception and compiler error summaries even without a
   source location. Kotlin Android, Java, and MSVC/clang-cl compiler locations
   now link to their source files; native GCC/Clang/Swift fatal errors and
   source-linked note lines are also recognized. Broader source mapping and
   other platform-specific formats remain to improve.
   Project-wide checks also include missing level sprite/atlas references, matching
   the level editor's asset-reference validator. Project terminal output now extracts
   compiler file locations and structured pipeline failures into clickable diagnostics;
   separate-process play-test output uses the same diagnostic list, links project
   compiler/runtime stack locations to source files, and remains logged under
   `.studio/playtest.log`. Flutter verbose elapsed-time prefixes are stripped
   before compiler or structured pipeline locations are parsed. Both legacy and
   current `dart analyze` human-readable location formats are recognized.
9. [ ] Make save, autosave recovery, external file changes, edit conflicts, and
   play-test lifecycle states consistent and visible across all editor screens.
   The project workspace now reloads clean open files when they change on disk,
   and marks dirty code, graph, and clip tabs as conflicted while blocking saves
   until reload or explicit overwrite. Levels keep their own conflict controls
   and now offer compare/restore/discard for a differing autosave draft; code,
   graph, and clip editors now offer restore/discard from ignored project-local
   snapshots. Code, graph and clip saves recheck the current file stamp immediately
   before writing; a clean stale editor reloads and a dirty one enters conflict,
   covering the async format-on-save window. Recovery snapshots reject paths
   outside the project using the current platform's path separator. The clip
   editor now flushes a temporary file before replacing its source. Code, graph,
   and clip recovery now checkpoint at two-second intervals during continuous
   editing and surface snapshot write failures without crashing the editor.
   Level autosaves now mirror nested level folders to prevent basename collisions
   while keeping root-level paths and uniquely identifiable legacy snapshots.
   The asset/archive viewer is read-only; play-test lifecycle
   now exposes starting/running/stopping/stopped/exited/failed states in the
   level toolbar and its document tab, and
   requests a graceful Flutter shutdown before its forced timeout. Cancelled
   starts remain in Stopping until the late process
   is reaped, while stale process output is drained without truncating the active
   run's log. `flutter pub get` now decodes output as UTF-8 and waits for the
   killed process and streams after timeout; broader lifecycle review remains.
   The Database Editor now tracks unapplied JSON drafts as unsaved, confirms
   before replacing an open snapshot or leaving, detects external source changes,
   and writes through a flushed temporary file with backup restoration.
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
