# Studio UX rework

This document sets the interaction model for the Studio rework. The intent is
to make project work, level editing, and engine preview feel like one coherent
tool while keeping the engine's data and behavior as the source of truth. It is
the design brief for the ordered Studio work in [TODO.md](../../TODO.md).

## Audit of the current experience

- The project toolbar puts assets, graph creation, git, package retrieval,
  terminal, problems, and search into a row of icons. Users must recognize each
  icon or discover its tooltip.
- Assets, git, problems, search, and the project tree occupy the same left-hand
  panel. Opening one replaces the previous panel, hiding project context.
- The project window tracks one open path. Opening another file replaces the
  editor, so moving between related level, graph, and code files costs repeated
  navigation.
- The level toolbar places preview, external run, device selection, diff, save,
  undo/redo, view toggles, and delete in one crowded app bar. Preview and Run
  game are separate workflows but are visually easy to confuse.
- The level canvas, palette, brushes, and inspector use fixed-width columns.
  Canvas space can be squeezed by side panels, while canvas navigation and
  zoom are not presented as a primary workflow.
- The static edit canvas and runtime preview are different render paths. The
  editor view is useful for precise data editing, but differences from the
  engine preview need to be visible and explainable.

## Target workspace

```text
┌────────────────────────────────────────────────────────────────────────────┐
│ Home  ◇ ZARVAN   Project / document breadcrumb   Saved   Preview  Run  Menu │
├───────────────────────┬──────────────────────────────┬─────────────────────┤
│ Project Explorer      │ Open document tabs           │ Context inspector   │
│ Files and levels      │ Level / graph / clip / code  │ Selection details   │
│ Package-owned pages   │                              │                     │
├───────────────────────┴──────────────────────────────┴─────────────────────┤
│ Problems / Output / Terminal                                      Status   │
└────────────────────────────────────────────────────────────────────────────┘
```

The open-project workspace has no Studio-wide Home, Projects, Engine,
Documentation, or Settings sidebar. Each project opens centered in its own
native window at about two-thirds of the available screen; the Home window
remains open behind it. Its compact Home action brings that existing window
forward without closing or replacing the project workspace. The workspace has
four predictable regions:

1. **Project header:** a small Home action, ZARVAN branding, project and
   document breadcrumbs, dirty/saved state, and a small set of named primary
   actions. Preview and Run game have distinct labels and descriptions.
2. **Project Explorer:** project files and levels stay reachable beside most
   open documents. In the level editor, its Scene/Assets panel takes the left
   side; the project file tree opens on demand from the level header. Files and
   package-owned tools have separate views, so package pages do not crowd the
   project file tree. Host packages can register their own project pages and
   provide the page UI their feature needs. Assets,
   Problems, Search, and Source Control use the lower panel or project tools
   without restoring a global Studio navigation sidebar.
3. **Document area:** tabs keep open levels, graphs, clips, and code in context.
   Each editor owns its task-specific tools while sharing save state, navigation,
   diagnostics, and shortcuts.
4. **Context inspector and bottom panel:** the inspector follows the current
   selection. Problems, build/play-test output, and terminal output can be
   opened without replacing the document or project tree. In the level editor,
   the Console, Events, and Preview dock can be resized vertically.

Panels should be collapsible and resizable, with sensible minimum widths. On a
small window, the inspector can move to a drawer and the work-area labels can
collapse to icons while retaining tooltips and accessible names.

## Level editing flow

1. Open a level from the project explorer or a problem/search result. The file
   opens in a document tab; the breadcrumb and tab show its relative path and
   dirty state.
2. Keep the main editing canvas central. Place the palette and reusable brushes
   in a collapsible left panel; keep the schema-driven inspector on the right.
3. Show the active tool, its shortcut, and its relevant options together. Keep
   canvas navigation (pan, zoom, fit) separate from edit tools so users do not
   accidentally alter level data while navigating.
4. Keep undo, redo, and save visible in a labeled edit toolbar. Disable them
   when unavailable and explain why, including file locks and unsaved conflicts.
5. Use **Preview** for the engine-backed in-Studio simulation and **Run game**
   for launching the project's own app. Show their target, unsaved-data
   behavior, progress, logs, stop action, and return path explicitly.
6. Route validation findings to the affected document and field. A finding
   should explain the engine rule and offer a safe next action where possible.

## Engine integration contract

- Engine schemas define component fields and defaults; Studio provides controls
  for those schemas rather than maintaining a parallel component model.
- Applications can import `package:zarvan_studio/zarvan_studio.dart`, register
  `StudioPlugin`s, and launch `ZarvanStudioApp`. The barrel exports the plugin API
  for custom component schemas and field overrides, inspector fields, graph node kinds, and staged Preview
  setup. Preview callbacks register runtime component types before loading a level,
  then add systems before or after the built-in platformer pack.
  The shared runtime settings let the host provide the scene camera, follow
  target/rig, viewport, day/night and rendering options, the game's input
  controller and shake intensity, live post-processing, per-tick scene hook,
  and world-space pointer handlers.
- Mutations use the engine's undoable command model. Saved files remain native
  engine JSON and can be read or edited by CLI and agent operations.
- Validation uses the same engine validator as CLI and headless workflows.
- Preview uses the engine's runtime systems, rendering, assets, and system
  ordering. Any Studio adapter is a thin bridge, with compatibility tests at
  the engine/Studio boundary.
- Reusable data logic stays in the lowest suitable engine package. Engine
  packages never import Studio.
- Extensions have an explicit supported contract for schemas, inspector
  controls, graph nodes, and preview systems. Unsupported content should be
  reported rather than silently hidden or rewritten.

## Rework sequence

1. Redesign the workspace and its information hierarchy before adding more
   isolated toolbar features.
2. Apply the shared shell to project navigation and document tabs.
3. Rework the level editor within that shell, including palette, canvas,
   inspector, preview, and diagnostics.
4. Bring graph, clip, and code editors into the shared navigation, document
   state, command, and feedback model.
5. Run the manual platform checklist and a first-user usability session; feed
   observed friction back into the design before calling the rework complete.

## Implementation progress

The workspace keeps the project explorer visible while Assets, Problems,
Search, or Source Control are open in a lower panel. Project documents open in
tabs and retain their mounted editor state while switching. The project header
uses a compact Home action, ZARVAN logo, labeled primary actions, and a Tools
menu. The project entry
screen keeps New/Open actions in one compact header and recent projects in a
responsive grid of short entries instead of large preview cards. It identifies
missing recent-project folders and lets users remove stale entries without
changing project files. Its Create Project wizard offers
the four CLI starter templates and opens the generated project; the installed
CLI remains responsible for generation and package setup. Desktop release
scripts now bundle the self-contained CLI and starter templates; desktop
installation verification and broader guided setup remain open work. The
level editor has a compact action bar for save state, Undo/Redo, Run game,
Preview, grid visibility and size, save, pan, zoom, and fit. Home actions,
Settings selectors, the level action bar, and the Explorer Files/Packages
selector use the shared `zarvan_ui` component renderer, so desktop styling and
host overrides follow one component contract. The editing tools use compact
icon buttons with tooltips. Its left panel groups the scene by component role above a searchable
image and atlas thumbnail tray; the full asset browser remains available in the
Assets tab.
The Console and configured trigger-event list sit beside a live Preview thumbnail
in the lower dock; drag its top handle to resize it, and Preview can expand to fill
that dock. Validation issues collapse into a summary above Console output rather
than reserving a permanent side column. Less common view and
diagnostic actions are grouped in a menu. Canvas zoom controls preserve the
viewport center, and Fit centers the full canvas after scaling it into view.
Graph, Code, and Clip primary actions use the same shared button and status
components as the level editor. Clip frame, pivot, and event forms use shared
fields, with Preview actions using the same selected-state icon buttons.
In-Studio project creation, guided setup, and remaining editor workflow
improvements still need the larger changes described above. The level editor's
palette and inspector now resize from draggable dividers, can collapse to narrow rails,
and preserve their width when reopened. Inspector content scrolls as a single
panel so every component stays reachable in compact layouts; saved brushes can
be scrolled into view when the panel is short. On windows narrower than 900
logical pixels the inspector moves into a right-side drawer, and field-focused
diagnostics open it automatically. The level header now shows a
project/Levels/file breadcrumb, and
the Scene hierarchy and Console/Events/Preview tabs use the shared component
renderer alongside the action toolbar.
The Scene/Assets selector and its asset-tray search now use the same shared
component renderer. Panel collapse/expand, Inspector drawer and Asset Browser
actions use the shared icon controls.

The Project Explorer tree can be resized or collapsed to a narrow rail, preserving
document space on smaller windows. The **Engine workspace** in the project Tools
menu presents packages as compact rows with bundled docs and shared search and
layer filters. Dependency status, content checks, and staged run/build actions
sit under one collapsed Project tools section. The Create Project wizard
searches common Dart CLI locations and offers guided install instructions when
the generator is missing. The terminal command is staged for review and is never
executed by opening the Engine page.

Project document tabs now hold image atlases and `.zarvanasset` archives as well
as levels, graphs, clips and code. Editable screens report their dirty state to
the tabs, and closing a dirty tab or leaving the project asks before discarding
changes.

The open-project workspace no longer reserves space for Studio-wide navigation.
The standalone desktop runner opens each project in a native window while
keeping the Home window alive. Its compact Home action brings that existing
window forward and preserves the project workspace. Files and package tools now
have separate Explorer views. Duplicate project-action and Create Level menus
were removed from the Explorer header; the workspace toolbar is their single
entry point. Its Explorer status reflects dirty open documents instead of always
claiming the project is saved. An active document adds its relative path to the
header breadcrumb and reports Saved, Unsaved changes, or Changed on disk; the
Explorer also surfaces conflicts from any open document. Host plugins can
register project pages that appear under **Packages** and render their own UI in the workspace; the extension
API passes project context and shared document, terminal, and problems actions.
The project landing page keeps levels in a compact responsive grid and collapses
folder shortcuts under **Project files**, so the left file tree remains the main
navigation surface.
The Packages selector opens a package's page immediately when exactly one page
is available; with multiple pages, the content area prompts for a choice. Package
destinations use the shared `zarvan_ui` row component.
When a level document is active by itself, the workspace hides its duplicate
project header, tab strip, and file tree so the Scene/Assets panel leads the
editing view. A folder action in the level breadcrumb opens the project tree on
demand; opening more than one document restores the tab strip.
The document strip appears when multiple documents are open. A single document
uses its own editor header, and the project breadcrumb returns to Explorer.
The standalone Studio registers the Ads companion, which adds its own settings
page to every project and guides setup when `zarvan_ads` is missing. The Engine workspace documents the
Studio extension API and Ads page alongside runtime packages. Game packages can
also give a built-in component field a project-specific schema without replacing
the rest of the component definition.

## Acceptance checks

- A first-time user can locate a level, understand the available tools, make an
  edit, undo it, save it, and open Preview without relying on hidden tooltips.
- A user can keep related documents open and switch among them without losing
  selection, edit state, or project context.
- Opening Assets, Problems, Search, or Source Control does not hide the project
  explorer or the open document.
- Preview findings and level validation lead to the relevant file/entity and
  do not require manual searching.
- A sample Studio-authored level loads unchanged in the engine and through the
  headless CLI validation path.
- The revised first-user flow meets the ten-minute build-and-play-test metric in
  [Studio design](design.md#16-success-metrics).
