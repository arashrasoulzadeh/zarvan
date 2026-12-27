# Studio UX rework

This document sets the interaction model for the Studio rework. The intent is
to make project work, level editing, and engine preview feel like one coherent
tool while keeping the engine's data and behavior as the source of truth. It is
the design brief for the ordered Studio work in [TODO.md](https://github.com/arashrasoulzadeh/zarvan/blob/main/TODO.md).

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

## Graphite workspace

Studio defaults to the dark graphite theme with violet selection and action
colors. Inter is used for interface text and JetBrains Mono for code. The
bundled fonts include their license notices. System and Light remain available
in Appearance settings.

Home presents recent projects as responsive cover cards. A project can provide
a `.studio/preview.png` image. Missing or unreadable covers show the Studio
placeholder. The card still opens the project and its remove action only
removes the recent entry.

The level workspace opens with Project Explorer visible. The document header
keeps the breadcrumb, save state, Preview, and Run actions together. The
Scene/Assets palette can be expanded from its narrow rail. Editing tools show
labels on wide windows and retain tooltips and accessible names on compact
windows. The inspector follows the selected entity.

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
   open documents. In the level editor, the project tree is visible by default and the
   Scene/Assets panel can be expanded alongside the canvas. Files and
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
responsive grid of short, text-first hover rows instead of large preview cards.
It identifies
missing recent-project folders and lets users remove stale entries without
changing project files. Its Create Project wizard offers
the four CLI starter templates and opens the generated project; the installed
CLI remains responsible for generation and package setup. Desktop release
scripts now bundle the self-contained CLI and starter templates; desktop
installation verification and broader guided setup remain open work. The
level editor has a compact action bar for save state, Undo/Redo, Run game,
Preview, grid visibility and size, save, pan, zoom, and fit. Home actions,
Settings selectors, the level action bar, and the Explorer Files/Packages
selector use the shared Studio UI component renderer, so desktop styling and
host overrides follow one component contract. The editing tools use compact
icon buttons with tooltips. Its left panel groups the scene by component role above a searchable
image and atlas thumbnail tray; the full asset browser remains available in the
Assets tab. The editor keeps a single ZARVAN brand in the visible workspace
header, balances the Scene tree and thumbnail tray vertically, and uses an even
outer inset and consistent gaps around the rail, canvas, bottom dock, and
Inspector. Matching subtle corner radii make those borders read as one aligned
editor workspace.
The Console and configured trigger-event list sit beside a live Preview thumbnail
in the lower dock; drag its top handle to resize it, and Preview can expand to fill
that dock. Its initial height follows the project window, and resizing respects
the available editor height while preserving a minimum canvas area. The thumbnail
gives the console more room when the dock is narrow. Validation issues collapse
into a summary above Console output
rather than reserving a permanent side column. Less common view and
diagnostic actions are grouped in a menu. Header, inspector drawer, pane controls,
and dock tabs follow the active layout direction. Scene indentation, Graph and
Code panels, Clip controls, Documentation labels, Settings actions, and database
pagination do too. The editor palette and project rails also put their separators
on the active edge. Canvas zoom controls preserve the viewport center, and Fit
centers the full canvas after scaling it into view.
The Code Editor now has its own IDE workspace: a file-path header groups save,
analysis, search, settings, and document state; the center editor keeps its
line-number and folding gutter; an optional right-side Outline stays open while
editing; and the bottom status bar reports analyzer state, diagnostics, selection,
cursor position, language, and encoding. Problems, References, and Quick fixes
remain in a separate bottom dock. The editor uses the available width for code
and hides the Outline when the workspace is narrow. The gutter marks lines with
diagnostics and remains on the left of the LTR code surface in RTL layouts. Local project-name
completions index Dart files and level entities in a background isolate so
large projects do not delay opening a file. Open Dart tabs share one project
language server and release their document state when tabs close. If the server
exits, pending requests fail promptly and the editor falls back to local
completions with an offline status. The Problems/References/Quick Fixes dock has
a drag handle for resizing and a close action that preserves its results.
Graph, Code, and Clip primary actions use the same shared button and status
components as the level editor. Clip frame, pivot, and event forms use shared
fields, with Preview actions using the same selected-state icon buttons.
Clip edits now have a bounded undo/redo history that follows the user's editor
shortcut bindings, restores the matching clip and frame selection, and groups
frame-duration typing into one history step.
The Clip Editor header, clip list, editing form, and preview now use rounded
shared surfaces with even outer spacing, matching the other Studio workspaces.
The Graph Editor canvas and resizable Inspector use the same compact shared
surface and rounded frame as the Level Editor, including the collapsed Inspector
rail. Inspector resize direction and collapse/expand arrows follow the active
left-to-right or right-to-left layout.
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
Pane collapse arrows, header spacing, and resize directions follow the active
RTL or LTR layout.
Schema-driven Inspector fields show their numeric ranges and list item-count
limits beside the controls before an edit is committed. Structured list editors
disable Add and Remove when the schema's maximum and minimum item counts are met,
and number or vector parse errors follow the selected language.

Level Editor shortcuts now come from the same per-user Settings map as project
and code actions. Tool selection, selection operations, nudging, grid visibility,
cancel, undo, redo, and save can be rebound; toolbar and tool-picker hints read
the saved bindings.

Canvas hit-testing follows rendered sprite bounds and the tile-map rectangle,
including sprite rotation and draw order. Select and Move drags preserve the
grab point; Shift-click adds or removes scene objects from the selection, and a
drag across empty space selects a region. Shift-drag adds its visible, unlocked
members, and a group drag moves them as one undoable operation. A single selected
sprite's handles resize it as one undoable operation. Autosave and explicit save
wait until the active gesture ends. The canvas pointer cursor cues resize, move,
marquee, and placement actions on hover. The more menu and Cmd/Ctrl+D duplicate
selected unlocked objects as one command; Undo and Redo restore the matching
selection when duplicating or deleting. Creating entities and stamping prefabs
also restore the prior selection on Undo and select the created objects on Redo.
Saving a prefab from a multi-selection captures the full group and preserves
the objects' relative positions.
Arrow keys nudge unlocked selections by one grid step (ten with Shift). Escape
cancels active canvas gestures, restores the prior selection, and reverts
in-progress tile strokes; Escape clears selection when the canvas is idle.
Cmd/Ctrl+A selects all entities on visible layers, skipping hidden and locked
objects.

The Project Explorer tree can be resized or collapsed to a narrow rail, preserving
document space on smaller windows. The **Engine workspace** in the project Tools
menu presents packages as a responsive card grid with bundled docs and shared
search and group filters. Dependency status, content checks, and staged run/build
actions sit under one collapsed Project tools section. The page uses compact
shared surfaces for its project tools and tighter package tiles, avoiding a
stack of oversized rounded cards. A compact section selector shows only one
dependency, checks, or run/build panel at a time. Engine content is centered and
capped at 1480 logical pixels, with package grids expanding to four columns only
on wide windows so entries remain compact. Package-page availability and Engine
dependency state refresh when `pubspec.yaml` changes outside Studio, even when
no document is open. Package pages can listen for manifest changes to refresh
their own dependency-specific controls. The Create Project wizard
searches common Dart CLI locations and offers guided install instructions when
the generator is missing. The terminal command is staged for review and is never
executed by opening the Engine page. Saving `pubspec.yaml` refreshes the Engine's
dependency list and package-page availability without requiring **Get packages**.

The Explorer loads level summaries, project folders, and manifest details
asynchronously and keeps the overview between ordinary workspace rebuilds. It
refreshes the overview after level saves, project file refreshes, and returning
from another project view, so typing in search does not reread each level file.
An empty project also offers a responsive Create level action in the workspace.

Project document tabs now hold image atlases and `.zarvanasset` archives as well
as levels, graphs, clips and code. Editable screens report their dirty state to
the tabs, and closing a dirty tab or leaving the project asks before discarding
changes. The open-documents menu can close other tabs or close the whole set;
when any of those tabs are dirty, one confirmation lists the documents before
discarding their changes.

The open-project workspace no longer reserves space for Studio-wide navigation.
The standalone desktop runner opens each project in a native window while
keeping the Home window alive. Its compact Home action brings that existing
window forward and preserves the project workspace. The Level Editor keeps the
ZARVAN logo beside its Home focus action and level breadcrumb. Files and package tools now
have separate Explorer views. Duplicate project-action and Create Level menus
were removed from the Explorer header; the workspace toolbar is their single
entry point. Level and graph creation now share one menu, and the inline search
field appears only in the Explorer on wide windows; document workspaces keep a
compact Search action to preserve room for their active file path and status.
Below 1300 logical pixels the Explorer also uses the compact Search action. The
Explorer status reflects dirty open documents instead of always
claiming the project is saved. An active document adds its relative path to the
header breadcrumb and reports Saved, Unsaved changes, or Changed on disk; the
Explorer also surfaces conflicts from any open document. Host plugins can
register project pages that appear under **Packages** and render their own UI in the workspace; the extension
API passes project context and shared document, terminal, and problems actions,
plus a save-request listenable so each page handles Save with its own workflow.
The project landing page keeps levels in a centered, width-limited responsive
grid with four columns on wide windows and collapses folder shortcuts under
**Project files**, so the left file tree remains the main navigation surface.
Idle projects now show a focused setup card that opens `assets/idle_game.json`
and links to Engine tools instead of presenting an irrelevant empty-level prompt.
Empty level projects can open `assets/game_config.json` from their create-level
prompt.
Levels render through the same scroll viewport as the landing page, keeping large
projects virtualized instead of laying out every preview at once.
The Packages selector opens a package's page immediately when exactly one page
is available; with multiple pages, the content area prompts for a choice. Package
destinations use the shared Studio UI row component and are grouped under
collapsible owner-package sections; the active or single package group starts open.
Explorer and package pages now keep the open-document stack mounted. Their views
show document tabs when documents are open, and the project header includes
unsaved document state while a package page is active.
When a level document is active by itself, the workspace hides its duplicate
project header, tab strip, and file tree so the Scene/Assets panel leads the
editing view. A folder action in the level breadcrumb opens the project tree on
demand; opening more than one document restores the tab strip.
The document strip appears when multiple documents are open. A single document
uses its own editor header, and the project breadcrumb returns to Explorer.
The standalone Studio runner registers the built-in Ads setup page in every
project and guides setup when `zarvan_ads` is missing. The Engine workspace
documents the Studio extension API and Ads page alongside runtime packages.
The page remains available before the optional Ads dependency is installed.
Game packages can also give a built-in component field a project-specific schema without replacing
the rest of the component definition.
When a package contributes a project page, its Engine package entry opens that
page directly and uses the page's icon, localized title, and description; the
documentation remains the destination when the page is not available in the
current project. A page that is already open stays mounted while the project
manifest changes, so dependency edits cannot hide its unsaved work before the
user saves or leaves the page.
The Engine workspace has a separate responsive grid for registered project
pages, generated from the active package contributions instead of a static
per-package catalog entry. Each card uses the page's icon, localized title,
description, and owner package. Package page titles, owners, and descriptions
also participate in the Engine search and visible-entry count. A dedicated
Project tools filter brings contributed pages into focus. Engine cards and
Explorer navigation sort pages by package and localized title. Engine content is
centered and capped at 1480 logical pixels, with package grids expanding to four
columns only on wide windows so individual entries remain compact.

The standalone Database Editor adapts its header and navigation columns to the
window width. In compact windows, collection and document navigation share a
top strip while the document editor keeps the lower workspace. Its actions,
statuses, empty states, and dialogs use Studio's English and Persian catalogs.
Collection, document, and JSON panes use shared rounded frames and consistent
spacing in both compact and wide layouts.
The Asset Viewer also localizes archive and entry details, moves its metadata
panel below the list and preview when the window is compact, and uses shared
rounded frames with consistent spacing around its list, preview, and metadata.
The level editor now uses flatter, connected workspace frames around the
scene/assets rail, canvas, inspector, and lower dock, with its ZARVAN brand next
to the Home focus action. The Animation Clip Editor
follows the active RTL/LTR direction and localizes its undo/redo shortcuts. The
package-owned Ads page lays out provider settings in two columns on wide windows
and one column on compact windows, with a localized page heading. Preview's
default touch controls and texture status follow the selected language too.
Brush prompts, level-difference summaries, and command diagnostic dialogs now
use the same English/Persian catalogs as the rest of the editor. Documentation
categories and external-link errors are localized in the reader, and Markdown
tables and code blocks retain their own horizontal scrolling. Its navigation and
article panes now use shared rounded frames and consistent spacing, while compact
windows place the page picker above the framed article. Generic pipeline
failures and package-resolution startup errors now use localized messages while
keeping the underlying error detail visible. Project creation translates CLI
discovery, launch, and timeout guidance while preserving install instructions.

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
  [Studio design](https://github.com/arashrasoulzadeh/zarvan/blob/main/prd/studio.md#16-success-metrics).
