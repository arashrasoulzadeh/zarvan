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
│ Project / document breadcrumb     Save state     Preview   Run game   Menu │
├──────┬──────────────────┬────────────────────────────┬─────────────────────┤
│ Work │ Project explorer │ Open document tabs         │ Context inspector   │
│ areas│ tree and filter  │ Level / graph / clip / code │ Selection details   │
│      │                  │                            │                     │
├──────┴──────────────────┴────────────────────────────┴─────────────────────┤
│ Problems / Output / Terminal                                      Status   │
└────────────────────────────────────────────────────────────────────────────┘
```

The workspace has four predictable regions:

1. **Project header:** project and document breadcrumbs, dirty/saved state, and
   a small set of named primary actions. Preview and Run game have distinct
   labels and descriptions.
2. **Work areas and explorer:** a narrow, labeled switcher for Explorer, Assets,
   Problems, Search, and Source Control. The explorer remains available when a
   work area opens; auxiliary areas use their own pane or the bottom panel.
3. **Document area:** tabs keep open levels, graphs, clips, and code in context.
   Each editor owns its task-specific tools while sharing save state, navigation,
   diagnostics, and shortcuts.
4. **Context inspector and bottom panel:** the inspector follows the current
   selection. Problems, build/play-test output, and terminal output can be
   opened without replacing the document or project tree.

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

The first workspace pass keeps the project explorer visible while Assets,
Problems, Search, or Source Control are open in a lower panel. Project documents
open in tabs and retain their mounted editor state while switching. The project
header now uses labeled primary actions and a Tools menu. The project entry
screen now explains the existing `zarvan create` starter workflow, scrolls on
short windows, identifies missing recent-project folders, and lets users remove
stale entries without changing project files. Its Create Project wizard offers
the four CLI starter templates and opens the generated project; the installed
CLI remains responsible for generation and package setup. Making the CLI
available to desktop installs and adding guided setup remain open work. The level editor has a
separate labeled action bar for preview, game launch, save/history, and canvas
visibility controls, with explicit Pan mode and zoom/fit controls over the
canvas. In-Studio project creation, guided setup, and remaining editor workflow
improvements still need the larger changes described above. The level editor's
palette and inspector now resize from draggable dividers, can collapse to narrow rails,
and preserve their width when reopened. Inspector content scrolls as a single
panel so every component stays reachable in compact layouts; saved brushes can
be scrolled into view when the panel is short.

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
