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
   responsive grid of short, text-first entries with compact hover rows instead
   of raised cards.
   The level editor now follows the reference workspace more closely: a scene
   tree and image tray on the left, a centered canvas and inspector, compact
   tool/navigation bars, and a Console/Events/Preview dock. Full first-user
   review and the remaining editor screens still need attention. The Level
   editor keeps a single ZARVAN brand in the active header and adds aligned
   spacing around the Scene/Assets rail, canvas, dock, and Inspector. Asset Viewer localizes
   archive, entry, preview, and integrity details in English and Persian,
   reflows its three-pane layout for compact windows, and now frames its panes
   with the shared Studio surface. Database Editor now uses the same rounded
   shared frames for its collection, document, and JSON panes. The Clip
   Editor follows the active RTL/LTR direction, and package-owned Ads settings
   use a responsive one/two-column form. Preview's built-in movement buttons
   and texture status, brush prompts, diagnostic dialogs, and level-difference
   summaries also follow the selected language. Home actions,
   Settings selectors, level actions, and the Explorer Files/Packages selector
   now use the shared `zarvan_ui` renderer rather than separate button styling.
   Settings keeps a full-width section picker on compact project windows instead
   of squeezing the preferences form beside a narrow navigation rail, and settings
   writes now recover from interrupted file replacement.
   The Engine workspace presents its package list in a centered, width-limited
   responsive grid with four columns on wide windows, and groups project setup,
   checks, and run/build controls in one collapsed section with a compact
   selector that keeps just one project tool panel visible at a time. Engine
   package and contributed-page tiles now share the reusable `catalogCard` UI,
   including a warning badge for setup pages whose owner package is not declared.
   The Graph Inspector now resizes and collapses on wide windows and moves into
   a right-side drawer in compact windows, matching the level editor's panel
   behavior. Graph canvas and Inspector now use the same compact shared frames,
   rounded corners, and outer pane spacing as the Level Editor; Inspector resize
   and collapse controls follow RTL direction. The Clip editor
   stacks its preview below the editing controls in
   compact windows and wraps duration, loop, region, and pivot controls to keep
   the narrow layout usable. The clip list, editing form, and preview now sit in
   matching shared rounded frames with consistent outer spacing.
   Graph editing now offers bounded Undo/Redo for node creation, deletion,
   movement, connections, imports, and inspector parameter changes.
   The Graph Inspector can also designate a selected node as the graph entry.
   Graph list and object parameters open an editable JSON dialog and participate
   in the same undo history.
   The level editor now shows its project/level path and uses shared components
   for the Scene hierarchy and lower-dock tabs. Graph, Code, and Clip primary
   toolbar actions now use shared controls as well. Graph Inspector fields now
   use the shared form renderer and reset correctly when selection changes.
   Clip frame, pivot, and event inputs plus Preview actions now use shared
   fields and selected-state controls. Graph recovery/import actions and the
   Code editor's find/replace bar and confirmation dialogs now use shared
   controls too.
   Documentation navigation and Engine workspace problem/build-guide actions now
   use the same shared component renderer. Documentation navigation and article
   panes now use matching shared frames and consistent spacing.
   Project-opening and verified-download actions now share it as well; the
   download decision control keeps its empty-selection behavior.
   Inspector enumeration selectors, structured-value actions, and the nested
   list/object editor's add, reorder, remove, and apply controls now use shared
   UI components.
   The component palette's search and the full project asset browser's close
   action now use the same renderer too.
   Code outline, quick-fix, and hover panels plus its rename/settings dialogs now
   use shared buttons, fields, and toggles. The code editor keeps its specialized
   syntax surface inside a rounded shared frame. It now has a dedicated IDE shell
   with file breadcrumbs, explicit save/analyze/search actions, saved/conflict
   state, a persistent Outline sidebar, and a cursor/analyzer status bar. Problems, References,
   Quick fixes, and Hover share one selectable bottom dock so
   opening several helpers does not repeatedly shrink the code surface. Its
   panel picker and selected content now use separate shared frames.
   Project-name completions load their local symbol catalog in a background
   isolate, syntax token colors adapt to light or dark Studio themes, and Dart
   tabs share a project language server with per-document open/close state. The
   gutter marks error and warning lines and keeps the code column LTR in RTL UI.
   Closed language-server streams fail pending requests and switch the editor
   back to local completions. Problems, References, and Quick Fixes share a
   closable, resizable bottom dock that preserves its results when hidden.
   Level disk-conflict and recovery banners, add-item/play-test dialogs, and Clip
   recovery actions now use the same shared components.
   The level editor now gives the scene/assets rail and inspector the mockup's
   wider proportions, puts editing tools in the canvas header, and sizes the
   lower preview from the available workspace width. Asset thumbnails now use
   the denser four-column tray, scene rows stay compact, and Inspector exposes
   entity visibility and lock state at the top of the selected object. It groups
   coordinate/size pairs and changes the selected renderable's draw order from
   the Inspector as one undoable edit; a multi-selection now applies Layer
   changes as one group and exposes mixed draw-order state.
   Scene group names, unnamed entity labels, and visibility/lock tooltips now
   follow the selected language. Group visibility and lock changes are each one
   undoable editor action and do not dirty level JSON.
   The Console/Events/Preview dock now stays under the canvas between full-height
   Scene/Assets and Inspector rails, matching the reference's three-column frame.
   Preview switches, Inspector booleans, Engine actions, Bootstrap decisions,
   and compact project actions now use the shared renderer. The Inspector also
   exposes editable entity names and the selected renderable's draw order.
   Scene/Assets, canvas, Inspector, and lower-dock frames now share the `zarvan_ui`
   surface renderer; dock height and preview-tile width adapt to the project
   window so smaller windows retain more canvas and console space.
   Level Editor commands and tool bindings now use the user-configurable Settings
   map, and their toolbar/tooltips expose the active bindings.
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
   unexpected generator errors return to the dialog, and a running generation can
   be stopped while preserving its partial files for review or cleanup. macOS,
   Windows, and Linux
   release scripts now bundle a self-contained ZARVAN CLI with its starter
   templates; the standalone app discovers it for creation and terminal commands.
   CLI discovery, launch, and timeout guidance now follows the active language
   while keeping the install command and underlying error visible. Desktop-install
   verification remains outstanding.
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
   their screens and navigation. The Engine workspace surfaces a package's
   registered page alongside its declared dependency, so package tools are
   reachable from project navigation and a dynamic Engine project-tool grid
   with their own icon, title, description, and package owner. Engine has a
   dedicated Project tools filter for finding contributed pages. Engine and
   Explorer sort those pages consistently by package and localized title.
   Setup pages that opt into missing-dependency visibility now also appear in
   Engine Project tools before installation, and the Packages navigation marks
   them as Setup.
   The project Packages
   view groups pages under collapsible package sections. External `pubspec.yaml`
   edits now refresh package-page availability and Engine dependency status even
   when no document is open; package pages can listen for manifest revisions to
   refresh their own dependency controls. Open documents now
   cycle with configurable shortcuts, and the active tab closes with the
   configured close-document action. Broader selection and navigation review
   remains.
   Explorer and package pages now keep open document editors mounted in the
   background and expose their tabs while those workspace views are open. The
   project header includes unsaved document state while a package page is active.
   The project header now shows the active document path and its saved, dirty, or
   external-conflict state; Explorer surfaces conflicts from open tabs.
   Project-wide search now debounces keystrokes and scans project files in a
   background isolate rather than blocking the workspace on every character. A
   fixed open-documents menu keeps every open file reachable when its tab scrolls
   out of view, and shows active, dirty, and external-conflict state.
   Go-to-definition and reference navigation now activate an existing code tab
   and move its caret in place, preserving the editor buffer and its dirty state.
   Project tree entries are cached across workspace rebuilds, refreshed after
   Studio creates or saves files, and can be refreshed manually for external edits.
   The Explorer landing view now centers its level catalogue in a 1320-pixel
   frame and expands to four columns on wide windows while keeping level details
   visible in the adjacent inspector.
   Project toolbar creation actions now share one menu, and inline project search
   collapses to a Search action on narrower windows to reduce crowding.
   The open-documents menu can close other tabs or the full set in one action,
   listing dirty documents in a single confirmation before it discards edits.
4. [ ] Rework the level canvas workflow: make pan/zoom, tool selection, tile and
   entity placement, layers, and selection status discoverable and consistent.
   The tool bar now uses compact icon controls with tooltips and exposes Stamp
   when a brush is selected; hidden entities cannot be selected, and the status
   line explains the active tool. Pan, zoom and Fit now sit in the top action
   bar. Wide windows place the breadcrumb, save state, edit actions, canvas
   navigation, and grid controls on that same row. A Scene hierarchy and image
   tray occupy the left panel, while the Console, Events and Preview live in a
   lower dock. Scene groups now classify Player and Enemy roles before the
   shared `platformBody`, so characters stay out of Platforms; group headers
   toggle visibility and locking for every entity in the group. The canvas now
   renders atlas-backed sprites, parallax
   layers, and tile-map regions with selection handles. Zoom controls now
   preserve the viewport center; Fit can zoom below the normal 25% floor when a
   large canvas needs it, and centers the full canvas. Newly opened levels start
   fitted and centered in the available viewport, and mouse-wheel zoom stays
   anchored under the pointer. On compact desktop windows,
   the inspector moves into a right-side drawer; opening a diagnostic on a field
   opens that drawer automatically. Validation issues now collapse above Console
   output instead of taking a fixed side column from the log and preview. Canvas
   selection hit-tests sprite bounds and tile-map areas, including sprite rotation
   and draw order. The Scene hierarchy searches entity names, list indices,
   components, and group names; group visibility and locking still affect all
   members while filtered. Empty levels and searches without matches show
   explicit guidance; hierarchy rows build on demand for larger levels. Select
   and Move drags preserve the initial grab point, and
   sprite handles resize as one undoable edit. Shift-click supports multi-select,
   empty-space drags select a region, selected objects move as one undoable group,
   and Delete removes the selection in one undo step. Hover cursors cue resize,
   move, marquee, and placement behavior. Cmd/Ctrl+D and the level action menu
   duplicate unlocked selections as one undoable edit; Undo/Redo also restore
   the corresponding selection. Place and prefab-stamp Undo/Redo now keep their
   selection in sync as well. Arrow-key nudges move an unlocked selection by one
   grid step (ten with Shift) as a single undoable edit. Escape cancels active
   canvas gestures and restores the previous selection, or clears selection
   while idle; cancelled tile strokes revert their applied cells. Save and
   autosave wait until active gestures finish. Cmd/Ctrl+A selects visible,
   unlocked entities. Saving a prefab from a selection captures the whole group
   with relative placement. Broader canvas review remains.
5. [ ] Finish the schema-driven inspector experience, including structured,
   undoable editors for list and object fields and field-level validation
   messages. List fields now edit typed scalar items separately and support
   reorder/add/remove; object fields edit typed scalar properties separately and
   support rename/add/remove. The Inspector now shows schema-declared numeric
   ranges and list item-count limits next to their fields before edits. List
   editors disable Add at the schema maximum and Remove at the schema minimum.
   Optional fields distinguish unset values from explicit `null`, and expose
   undoable set/clear actions; text controls refresh when the selected entity
   changes.
   Numeric and vector parse errors now follow the selected Studio language. Nested
   structures now support recursive list-item,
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
   palette/inspector/validation; custom field editors also receive the raw
   stored value and key-presence state so optional unset and explicit `null`
   remain distinct. It offers staged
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
   source location. Kotlin Android, Java, MSVC/clang-cl, and .NET compiler
   locations now link to their source files; native GCC/Clang/Swift locations,
   fatal-error summaries, and source-linked note lines are also recognized.
   CMake configuration diagnostics now link to the reported `CMakeLists.txt`
   or `.cmake` line. Gradle task failures and
   dependency-resolution, network, and cause lines remain visible as actionable
   build diagnostics without source locations; Gradle build-script line
   references open their project file. Broader source mapping and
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
   outside the project using the current platform's path separator.
   Code, graph, and clip saves share flushed temporary-file replacement with
   cleanup on failure. Clip save failures now use the localized editor error.
   Code, graph, and clip recovery checkpoint at two-second intervals during
   continuous editing and surface snapshot write failures without crashing.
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
   Graph save and export use flushed temporary files; filesystem failures stay in
   the editor as localized diagnostics, and failed saves leave the document dirty
   with its recovery draft intact.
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
