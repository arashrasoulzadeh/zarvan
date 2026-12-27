# Studio user guide

ZARVAN Studio is the desktop editor for projects made with `zarvan create`. It
edits the same JSON files the engine loads and the CLI and agents edit, so anything you
do here can also be done (and checked) from the command line.

!!! note "Running it"
    The studio is a Flutter app in `packages/zarvan_studio`. From a checkout of this
    repository, run `flutter run -d macos` there. It is not distributed as an installer
    yet.

## Open a project

Start the studio and choose a project folder. A project has a `pubspec.yaml`
and game content such as `assets/levels`, `assets/idle_game.json`, or
`assets/game_config.json`. The project opens in **Project Explorer**. It lists
the project's levels and files;
choose a level to enter its focused editor. The level's Scene and Assets panel
takes the left side while editing; use the folder control in the level header to
show the project tree when you need another file, or select the project name in
the level breadcrumb to return to Explorer. Other documents keep the
Project Explorer available at the left:

- levels appear in a centered, width-limited grid with compact previews and tile-map
  dimensions; wide windows show up to four columns;
  open one from its grid entry and use the details pane to duplicate it;
- idle-game projects open their `idle_game.json` setup directly from the landing
  page. Empty level projects can open `game_config.json` or create their first level;
- expand **Project files** when you need its folder shortcuts; the project tree stays
  available on the left;
- files git sees as changed carry a mark - M, A, D, R, ? or ! - and so do the folders
  that contain them; generated and hidden folders are left out;
- drag the divider beside Project Explorer to resize it, or collapse it to a narrow
  rail to give the open document more room;
- a level opens in the level editor, a graph in the graph editor, Dart and JSON in
  the code editor, and images in an image view.
- When more than one document is open, tabs let you switch among levels, graphs,
  clips, code, images, atlases and `.zarvanasset` archives without losing editor
  state. A single document uses its editor header; the project name returns to
  Explorer. A dot marks unsaved documents; closing a dirty tab or leaving the
  project asks before discarding edits.
  Use Ctrl+Tab and Ctrl+Shift+Tab to move between open documents; Cmd/Ctrl+W
  closes the active document. These bindings can be changed in Settings →
  Shortcuts. The open-documents menu at the end of the tab row lists every open
  file with its active, unsaved, or external-change state. The same menu can close
  other tabs or all tabs together; Studio lists dirty documents before confirming
  a bulk close.
- The **Explorer** tab and package-owned pages share the same project session.
  Switching between them keeps open editors mounted, so their selection and
  unsaved state are still there when you return. The project header reports
  unsaved edits even while a package page is open. Visited package pages also keep
  their own UI state and dirty status while you move between tools; discarding an
  edited page resets that page when you return to it. The Packages list marks
  each page that still has unsaved changes.

### Projects without levels

Open **Project workspace** from the project header or Explorer. Its Content
tab lists files by type across the project. Open a file in the existing editor
or choose the tree icon for structured JSON editing. Close an already-open
document before editing its JSON tree. The tree supports undo, redo, path/value
search, scalar replacement and optional local schema checks. Schema checks
cover types, required properties, enums, numeric bounds and array items.
Game-specific validators may enforce additional rules.

The Dependencies tab shows incoming and outgoing links resolved from Dart
import/export/part directives and JSON strings that name existing project
files. Select a node to explore its links. External packages and dynamic
references are not included. Refresh after changing files outside Studio.

The Assets tab imports a file into a chosen folder under `assets/` without
overwriting existing files. Scan references to find missing `assets/` paths
in project JSON, then select an existing replacement and confirm the repair.
Close affected open documents before repairing them.

The Build tab runs the local ZARVAN CLI for a plan, preflight or build and
shows structured events and output. Choose a platform and mode or use the
configured pipeline. The separate Build service tool remains available for
trusted remote workers.

The Run tab starts a Flutter or Dart entry point without requiring a level.
Choose the entry point and, for Flutter, a device ID. Output appears in the
panel. Stop the process before closing the workspace if you want to inspect
its final output.


Open the folder containing `pubspec.yaml` and `assets/`. A levels directory is
optional. Expand **Project files → Files** and open any JSON file to edit its
content. Studio opens engine level documents in the level editor and other JSON
files in the text editor. JSON keys, strings and values are highlighted.
Open **Outline** to navigate nested properties in the current buffer, and use
find to highlight matching text. The outline shows up to 2,000 properties. Studio validates JSON syntax as you type.
Click the problem count in the status bar to see the error and jump to its
location. Syntax checks do not validate game-specific schemas. You can save
an incomplete document when needed.
Place the cursor on a property or value and choose **Copy JSON Pointer** from
the editor menu to copy its RFC 6901 path. Array indices start at zero. The root
pointer is an empty string. The document must contain valid JSON. Use
**Go to JSON Pointer** to jump to a value by its path. Leave the field empty to
jump to the root. The status bar shows the current JSON path as clickable
breadcrumbs. Select any ancestor to jump to that value.
Use **Format document** in the editor menu or
`Shift+Alt+F` to validate and indent JSON. Invalid JSON remains unchanged and
the editor displays the parse error. Save with `Cmd/Ctrl+S`.

Game-specific JSON formats remain editable as text. Their runtime validation
and relationships depend on the game’s own loaders.

The Home screen keeps **New project** and **Open project** beside its heading and
shows recent projects in a responsive grid of cover cards. Add a
`.studio/preview.png` file to a project to display its cover. Missing or unreadable
covers use a placeholder. Each card shows the folder name and path. A missing
folder is marked so it can be removed from recents.
Opening a project shows a progress panel while Studio checks the selected folder
and resolves the game project root.

Studio opens in a centered window sized to about two-thirds of the usable display
area on macOS, Windows, and Linux; it does not start maximized or fullscreen.
An open project uses a centered desktop window at about two-thirds of the
available screen, without Studio's global navigation rail. The Home button in
the project header brings the Home screen forward while keeping the project
open. The project explorer has a **Files / Packages** menu so
package tools do not get mixed into the file tree. Packages can contribute their
own focused project pages; each page is built by its package and can provide
its own navigation and settings, and can hide itself for projects where it does
not apply. A setup page can also opt into appearing before its dependency is
installed. Selecting Packages opens its only available page directly; if several
pages apply, choose one from the package list, grouped by owner package. Groups
can be collapsed to keep large extension lists compact. The package-list search
filters pages by title, description, owner package, plugin, or page ID. The open
project has no Studio-wide Home, Projects, Engine, Documentation, or Settings
sidebar.

The **Documentation** page on Home bundles the manuals for offline reading. Use its
search field to find pages or terms; Markdown links move between bundled pages and
jump to in-page headings, while web links open in your browser. Wide Markdown
tables scroll horizontally within their own viewport. The article wraps to its
available width, with wide tables and code blocks contained in their own scroll
areas.

### Engine workspace

Choose **Engine workspace** from the project **Tools** menu to see the engine
package catalogue in a centered, width-limited responsive grid that adds a fourth
column on wide windows; search or filter packages and open their bundled
documentation. Package groups and package-owned pages start collapsed; open a
group to browse its cards without making the first view a long stack. Project
setup, content checks, and run/build actions
are grouped under **Project tools** to keep the package list in view. A compact
selector switches between dependencies, checks, and run/build, showing only the
selected project tool panel. The project panel shows
ZARVAN dependencies declared in `pubspec.yaml` and whether
those packages appear in `.dart_tool/package_config.json`. **Get packages** runs
`flutter pub get` and refreshes that view; unresolved package names are shown
individually. Projects without direct ZARVAN dependencies are identified without
an unresolved status. It reads YAML structure directly, and shows a manifest
error when `pubspec.yaml` cannot be parsed. When an installed package registers
a project-specific Studio page, its shortcut appears under **Package tools** and
opens that package's own workspace for the current project. Engine cards label
setup pages when their package has not yet been added to the project.

**Project content checks** validates the project's levels and graphs with the same
checks used by the Problems panel. The level and graph counts refresh with the
checks. Refresh after changing files outside Studio; open a finding to jump to its
file, or choose **View all** for the full list.

**Run & build** prepares `flutter run` or `zarvan build --json` in the project
terminal. The command is not run until you review it and press Run. Build is
available when the project has a `zarvan.build.yaml` pipeline; the adjacent link
opens that file or the build guide.

After a command reports compiler locations or structured build-step failures, the
terminal shows a diagnostics button. Choose a file diagnostic to open that file at
its reported line and column. Dart, Kotlin Android, Java, MSVC/clang-cl, and
.NET compiler locations are linked when the tool reports a source position. Android
Gradle and CMake configuration errors open the reported build-script line;
CMake's indented explanation is kept with the diagnostic.
Gradle task failures and their dependency-resolution, network, or exception
causes also appear in the diagnostic list when they do not include a source
location. When Gradle reports a build-script line, that diagnostic opens the
script in the project editor.

### Creating a project when the CLI is missing

Desktop releases bundle the ZARVAN CLI and its starter templates, so the
Create Project wizard can work without a separate CLI install. It also searches
`PATH`, the Dart Pub Cache bin folder, and `ZARVAN_CLI_PATH` for `zarvan`. If it
cannot find the CLI, use
**Copy install command** in the error panel to install it in a terminal. Set the
executable path in **Settings → General**, then retry. The same section can point
to the Flutter SDK folder; the error panel's **Configure CLI and Flutter paths**
shortcut opens that section without closing the project wizard. Studio uses the
SDK for project creation, Get Packages, and
terminal commands when a desktop launch does not inherit your shell's `PATH`. If
no SDK folder is set, Studio checks a project's `.fvm/flutter_sdk`, `FLUTTER_ROOT`,
common Flutter installation folders, and `PATH` entries ending in `bin`. The
**CLI guide** link in the dialog has the install instructions. The starter
selector describes each template before creation: platformer, top-down movement
and pickups, turn-based strategy, or an idle game. Studio stops before invoking
the generator if a file or folder with the project name already exists in the
selected parent directory. While the CLI runs, the dialog streams its latest
output so long project creation does not look idle. The dialog keeps the latest
8 KB visible and still shows the full output when creation fails. Stop can cancel
the generator; Studio preserves files already written and reports the partial
project folder so you can remove it before retrying with the same name.
Stopping a Studio command also terminates its discoverable child processes.
Processes that detached before stopping may need to be closed separately. Set
**Organization / bundle ID** to the reverse-domain identifier for your game
(for example, `com.example`); Studio passes it to `zarvan create --org` for
mobile package identifiers.

The project toolbar has project search, an **Assets** toggle, a **New graph**
menu, a **Problems** panel, and a **Tools** menu for the Engine workspace, Git
changes, package retrieval, and the terminal. Assets, Problems,
Search, and Git use the lower panel while the project explorer remains visible.
Use the Explorer's refresh button to pick up files created outside Studio.
Project search is also available with `Cmd/Ctrl+Shift+F`; results update after a
short pause while the file scan runs in the background. In the standalone
desktop app, each project opens in its own native window. The Home window stays
open; use the compact Home button in the project toolbar to bring it forward
without closing the project.

## Edit a level

![The studio with a level open: scene and assets on the left, framed canvas and inspector across the workspace, with a lower preview dock](../img/studio-level-editor.png)

*(Entity names on the canvas show as plain bars in this picture because it is rendered by the test harness, which has no text font for custom painting.)*


Open a level JSON file. The editor keeps the scene hierarchy and asset tray on the
left, the canvas in the center, and the selected object's inspector on the right.
Project assets are indexed in the background; the asset tray shows its loading
state and any indexing error while the level remains open.
The header breadcrumb shows the project, level folders, and current level.
Beside it, a status badge shows whether the level is saved, has unsaved edits,
or changed outside Studio.
The lower dock shows Console or configured trigger events beside a live Preview
thumbnail; choose Preview to expand the game view. Start Preview from the workspace or dock
header and pause it while running; the thumbnail remains unobstructed.
The dock has its own frame below the canvas so the two workspace regions
remain visually distinct. The toolbar above the canvas picks what a click or drag does. On wide
windows it shows tool names. Hover over a tool to see its shortcut. On compact
windows the tools use icons with accessible names. Expand the **Palette** rail
to show Scene and Assets beside the canvas:

The Scene tree groups entities into folders such as Camera, Terrain, Platforms,
Player, Enemies, and Objects based on their components. These folders are an editor
view over the level's existing entity list; they do not rewrite the saved JSON.
Use the Scene search to find entities by name, list number, or component. Matching
groups expand while searching; group visibility and lock controls still affect all
members, not only the filtered rows.
Drag the short handle at the top edge of the lower dock to give Console, Events,
or Preview more or less vertical space.

In Console, the collapsed Problems summary sits above the output log. Expand it
to review validation issues; it no longer takes a permanent side column from the
log and preview.

| Tool | What it does |
|---|---|
| Select | Click a sprite or tile-map area to select it and see its components in the inspector. Drag empty space to select a region; Shift-click toggles an object, and Shift-drag on empty space adds a region. Drag a selected object to move the group; with one sprite selected, drag its handles to resize. Each gesture is one undo step. |
| Move | Drag any entity from the point you grab it. A multi-selection moves together. With **Snap to grid** on, the group lands on grid points. |
| Paint | Click or drag over tiles to write the current tile id. One drag is one undo step. |
| Erase | Same, writing the empty tile. |
| Fill | Fill the connected region under the click with the current tile id. |
| Place | Add a new entity at the click, with the component chosen in the palette. |
| Stamp | Choose a tile pattern or prefab in the palette, then click the canvas to place it. |

The top action bar keeps **Preview**, **Run game**, **Undo**, **Redo**, grid, save,
and canvas navigation within reach. Use **Pan** to drag the view instead of editing
level data. The zoom percentage opens direct presets from 25% to 250%; **Fit**
returns to a centered view. Both controls are beside pan and zoom. The more menu
holds less common actions such as snap, visibility, changes,
diagnostics, and delete. The title shows when the level has unsaved changes; going
back to the saved state clears it. Scroll over the canvas to zoom around the
pointer; the initial view fits and centers the level.
With an object or group selected, choose **Duplicate selected** from the more menu,
or press **Cmd+D** on macOS / **Ctrl+D** elsewhere. Copies move by one grid step
(16 world units when snapping is off), get a unique “Copy” name, and become the new
selection. Locked objects are skipped.
When multiple objects are selected, the Inspector's Layer control shows a mixed
value when their draw orders differ. Choosing a layer updates every selected
renderable in one Undo step; locked or non-renderable objects are left alone.
Arrow keys nudge the selected unlocked objects by one grid step; hold Shift for
ten steps. A group nudge is one Undo step.
Press **Cmd+A** on macOS or **Ctrl+A** elsewhere to select all visible, unlocked
objects. Hidden layers and locked objects stay out of the selection.
Press **Escape** during a canvas gesture to cancel it and restore the selection
from before the gesture; with no gesture active, Escape clears the current
selection. Cancelling a tile-paint stroke restores its cells and leaves no
partial edit in the undo history.

Dirty levels are backed up under `.studio/autosave/`; nested level folders are mirrored there so
same-named levels do not overwrite each other's drafts. When a saved level is opened and a different
recovery draft exists, Studio offers **Compare**, **Restore draft**, or **Discard draft**. Restoring
keeps the on-disk level as the saved baseline, so the recovered version remains marked unsaved until
you save it. An older basename-only draft is restored only when Studio can identify its level
unambiguously.

Code, graph, and animation-clip editors also keep delayed recovery snapshots under
`.studio/autosave/documents/`. Snapshots checkpoint every two seconds during continued editing;
if Studio cannot write one, the editor shows the recovery error. If an editor closes with unsaved
changes, reopening that file offers **Restore** or **Discard**. A restored buffer remains unsaved
against the on-disk version. Saving the document removes its recovery snapshot. Clip snapshots also
retain the current form inputs and selection, including values that have not yet been applied to the
clip model.

### Animation clips

The clip editor keeps frame regions, pivots, loop state, and frame events in the
runtime's animation JSON format. **Undo** and **Redo** restore clip edits and the
matching frame selection; their keyboard bindings follow the Level Editor Undo
and Redo entries in Settings. Frame duration text edits are grouped into one
history step while you type. Saving preserves the file's original single-clip,
map, or `{clips: [...]}` shape.

The dock status line describes the active tool and shows the selected entity. Hidden
entities cannot be selected until they are shown again in the Scene hierarchy. The
Scene panel's **Add** button opens the component palette; the brush button beside the
tool picker opens tile patterns and prefab brushes. Search the image tray to find
project images and atlas sheets; use the **Assets** tab for audio, data files, and prefabs.
Stamp is available when a tile pattern or prefab is selected.

### The inspector

The selected entity name can be changed at the top of the Inspector. Press Enter
to update the level; the rename participates in Undo and Redo and is saved in
the level's ordinary `name` field.

The **Layer** selector controls render order for every selected component that
declares an integer `zIndex`. Its Background, World, and Foreground presets use
`-100`, `0`, and `100`; changing the selector is one undoable edit. For a custom
draw order, edit the component's `zIndex` field directly. Scene tree groups such
as Terrain and Enemies organize entities by type and do not change render order.

Select an entity and the right-hand panel lists its components. Each field is edited with
a control that matches its type (switch, dropdown, number, text), and a bad value is
refused with a message instead of being written. The fields come from the same schemas the
validator and `docs/reference/components.md` use, so they cannot drift.

List and object fields have an **Edit** action. Lists show one value per item and support adding,
removing, and reordering items. Objects show one property per row, so keys can be renamed and
properties added or removed without rewriting the whole object. Choose each value's JSON type;
booleans use a switch, numbers and strings use direct inputs, and nested lists or objects use JSON.
Apply checks value syntax and the field's schema before changing the entity; the edit is undoable
like other inspector edits.

Optional fields show whether their value is unset or explicitly `null`. Use the
edit action to create a schema-shaped value, or the clear action to store
`null`; both changes follow the same schema checks and undo history.

On a `sprite` component, the Inspector shows a crisp thumbnail of the selected atlas
region and its atlas ID. **Pick sprite** opens the project's sprite-sheet grid;
choosing a sprite updates `atlasId` and `region` together as one undo step. Those
two IDs are edited through the picker so the Inspector does not expose duplicate
free-text controls for the same selection.

### Problems

The validation list shows every problem in the level as you edit, using the same checks
as `zarvan studio validate`: unknown components, wrong field types, and — when the
project declares its sprite sheets — sprites and atlases that do not exist. Clicking a
problem selects the entity it is about. In the project-wide Problems panel, choosing an
issue opens its level or graph and selects its entity or node when the diagnostic has one. Schema
findings also scroll the inspector to the affected component and field. The
project-wide scan runs in the background when the panel opens; use its Refresh
button after changing project files outside Studio.

### Sharing a project folder

When several people edit one project in a shared or synced folder, the studio takes an
**advisory lock** on a level while it is open (`<level>.lock` next to it, naming `user@host` and
the time). If someone else holds it you get a banner, saving is switched off so nobody overwrites
the other's work, and you can **Take over** (when their editor crashed). A lock older than two
hours counts as abandoned. `zarvan studio lock` / `unlock` do the same from the command line.

If a level is saved while you have it open, Studio notices within a couple of seconds: with no
unsaved edits it reloads and tells you; with unsaved edits, saving is disabled until you reload
the disk version or explicitly keep your edits. Other open project files, graphs, and clips follow
the same conflict rule; a warning appears on their tab, and a clean document reloads automatically.

The lock is advisory (nothing stops a tool that ignores it) and meant for shared folders. With
git, use `studio merge` as a merge driver instead (see the [CLI reference](../reference/cli.md)),
and keep `*.lock` out of version control.

## Assets, prefabs and brushes

The **asset browser** lists the project's sprite sheets (with how many sprites each has),
and its images, audio, data files and prefabs. Opening a sheet shows every sprite with
the name a level refers to it by.

Sprite sheets are *declared* in `assets/studio_atlases.json`:

```json
{ "atlases": { "hero": { "image": "assets/hero.png", "manifest": "assets/hero.json" } } }
```

Undeclared sheets are still listed, but they are not offered in the sprite picker and
levels are not checked against them.

**Brushes** (opened from the layer icon beside the tool picker) are reusable across
levels and are saved in `assets/studio_brushes.json`:

- **New tile brush** asks for a name and a pattern: one row per line, ids separated by spaces
  or commas, `_` to leave a cell alone, `0` to erase. Clicking a brush switches to the stamp
  tool; a click on the canvas stamps the pattern with its top-left on the clicked tile, as a
  single undo step.
- **Save as prefab** turns the selected objects into one `prefabs/<name>.json` group
  and adds a prefab brush. Their relative positions are kept when stamping the group.

The command line has the same operations: `zarvan studio save-prefab`,
`place-prefab`, `export-tmx` and `import-tmx`.

## Graphs

Dialogue/cutscene graphs, behavior trees and state machines are edited on one canvas:
drag to pan, scroll, or choose a direct zoom preset between 25% and 250%. Each type has its own node kinds and
its own validation, and behavior trees and state machines export to the engine's JSON in
`assets/ai/`. Problems in graphs appear in the same project-wide problems list as level
problems. Use the graph toolbar to add or delete nodes and to undo or redo node movement,
connections, imports, and parameter edits. Select a node and choose **Set as entry** in the
Inspector to change the graph's starting node. List and object parameters open a JSON
editor; apply a valid array or object to update the node.

## Play-test

Choose **Preview** in the level action bar or lower dock to run the level in the engine,
inside the studio, using the platformer systems and the same `EngineView` renderer as a game.
It reads `assets/game_config.json` for the world size, background, frame cap, fixed step, lighting,
and debug overlays, and pauses with the app when `pauseOnBackground` is enabled.
Studio hosts can register a Preview extension to supply game-specific camera, viewport, and
per-tick scene behavior. Each time Preview starts or resumes, it reloads the project's
configuration and sprite atlases so edits take effect. When the preview widget is reused
for a different project, it also loads that project's settings and atlases before
rendering the new level.
Arrow keys or A/D move, Space or W jumps, and
on-screen buttons do the same. **Fit width** scales the whole level into view, **Textures** draws
declared sprite sheets, and **Profiler** shows live simulation timings: the step cost, the entity
count, a sparkline of recent step times and the slowest systems. Pressing play always rebuilds
the world from the level as it is now, saved or not.

### Live preview and inspection

Live reload applies field edits on uniquely named entities when their component
sets remain unchanged. Structural edits and variable-program changes restart
the preview. Turn live reload off to hold the current world, then use Restart
preview to apply the document. Declared atlas files are checked periodically
while live reload is enabled.

Use Inspect runtime to browse live entities, edit component JSON and inspect
or change runtime variables. Runtime changes do not save to the level.
Capture performance records Flutter frame, build and raster durations, process
RSS, engine system timings and renderer metrics. Export saves a JSON report.
Raster duration is not a hardware GPU utilization measurement.

### Run game

The **Run game** button (rocket icon, shown for levels that belong to a project) starts your
project's own game as a separate process on the level you are editing, saved or not. The studio
writes the level to `assets/levels/playtest.level.json` (never listed as one of your levels) and
runs `flutter run -d macos` with `--dart-define=PLAYTEST_LEVEL=...` and
`--dart-define=ASSET_DIR=<project>/assets`. The game's output goes to `.studio/playtest.log`.
The toolbar and level tab show when launch is starting, running, stopping, stopped, exited,
or has failed.
**Stop game** asks Flutter to quit the app first, then force-stops Flutter if it does not exit
promptly.

The generated game template reads the level from disk in this mode and **restarts its scene when
the level file is saved**, so you can leave the game running while you edit. A game not built from
the template needs to do the same (`AssetHotReloader` and `CallbackAssetHandler` in
`zarvan_flutter`). The device is `macos` for now, and `flutter` must be on the PATH of the app.
The level toolbar exposes **Play-test output** and **Play-test diagnostics** as output arrives.
Compiler locations and Dart runtime stack frames from the project package can be opened at their
source line. The diagnostics list also shows recognized unhandled exception and compiler error
summaries when a message has no file location; the complete stdout and stderr transcript remains in
`.studio/playtest.log`.

## Code editor

### Dart debugger

Click the bug icon in a Dart editor to open the inline debugger. Click a line
number's breakpoint gutter to toggle a breakpoint. Breakpoints are shared
across the project and saved in `.studio/breakpoints.json`. A filled marker
means the adapter verified the breakpoint.

Choose a Dart entry point and **Start**, or select **Attach to running VM**
and enter its VM service URI. The configured Dart SDK supplies the adapter.
While paused, use Continue, Pause and the step controls, select a stack frame
to inspect its variables, or open its source in a project tab. Expand a
variable to inspect its children. The output pane shows program and adapter
messages. Only one debugger can own a project's breakpoints at a time.

**Stop** terminates a program launched by Studio. **Disconnect** leaves an
attached VM running. Closing the debugger also stops a launched program or
disconnects an attached VM. Save source changes before launching if the
program should use them from disk.

Dart and JSON files open in a built-in editor with syntax colouring, find and replace, and
Dart language-server features (completion, diagnostics, go to definition, rename with `F2`)
when a Dart SDK is found.
Use the Undo and Redo controls in the editor header, or the platform's standard text-editing
shortcuts, to move through edits such as typing, formatting, and local refactors.
Use **Quick Open** or `Cmd/Ctrl+P` to search Dart files by name or path, and
`Cmd/Ctrl+/` to comment or uncomment the current line or selection. The editor
header also exposes Go to Line, formatting, analysis, outline, and settings
actions. The analyzer indicator shows when the language server is starting,
connected, or unavailable.
Use the view menu to switch between **Code**, **Flow**, and **Code + Flow**. The
default **Code + Flow** view pairs the editor with an immediate project-and-engine
overview. Click the project or a resolved `zarvan_*` engine package to load its
graph on demand. Choose **Script dependencies** to see links between Dart files
from imports, exports and part directives. Click a file card or its dependency
link to open the source. Package imports resolve from the project’s
`.dart_tool/package_config.json` after **Get packages**. The graph shows files
within the selected project or engine group. Choose **Functions** for the
function graph. Function cards show source location, known analysis
status, control-flow steps, and links to called functions. Filter by current file,
project, or engine, or search by function or file name. Click a card to open its
source and a call link to open the called function. `Ctrl/Cmd+Space` opens the completion list, including
member completions, and accepting a language-server completion applies its
replacement and import edits together.
When a rename or quick fix updates another open, clean code tab, Studio refreshes its buffer and
saved state in place. Save or resolve a dirty/conflicted tab before applying a project-wide edit.
Use the cursor position at the bottom or `Cmd/Ctrl+G` to go to a line. Click a reference to
activate its project tab; existing unsaved code stays in its buffer. The editor also offers
references (`Shift+F12`), hover details (`Cmd/Ctrl+K`), and quick fixes (`Cmd/Ctrl+.`).

Blocks fold: with the Dart language server running, a chevron appears in the gutter beside each foldable block.
Click it to collapse the block down to its first line (the file is not changed, only hidden) and again to expand.
Typing, or moving the cursor into hidden code, expands everything so you never edit what you cannot see.

Choose **Get packages** in the project toolbar to run `flutter pub get` in the project and read its output.

## Settings

Per-user settings live outside any project, in `~/.zarvan/`:

- **Keyboard shortcuts** — `studio_prefs.json`:

    ```json
    { "shortcuts": { "save": "mod+k", "searchProject": "mod+shift+p" }, "locale": "fr" }
    ```

    `save` applies in project files, the Database Editor, and the Level, Graph, Clip, and Code
    editors; `find` focuses the Home project search or bundled-documentation search,
    or opens the code editor's find control; `replace` and `searchProject` control
    code and project actions. Level
    actions include `levelUndo`, `levelRedo`, `levelDuplicate`, `levelDelete`, `levelSelectAll`,
    `levelToggleGrid`, `levelCancel`, `levelNudgeLeft/Right/Up/Down`, and `levelSelectTool`,
    `levelMoveTool`, `levelPaintTool`, `levelEraseTool`, `levelFillTool`, `levelPlaceTool` and
    `levelStampTool`. Choose **Reset defaults** to restore the Studio bindings. `mod` means
    Command on macOS and Control elsewhere; `cmd`, `ctrl`, `alt`
    and `shift` can be combined with a letter, digit, or named key. Single-key bindings such as
    `v`, `left`, `delete` and `escape` are also supported for tool, navigation, and selection
    actions. Save, search, undo, redo, duplicate, select-all, and grid commands require `mod`,
    `cmd`, or `ctrl` so they do not capture ordinary text input. A binding that cannot be read just
    turns that shortcut off. Saved Level Editor bindings drive canvas actions and
    tooltips, including undo, redo, save, grid, delete, duplicate, and the tool picker.
    Graph Editor also uses the configured `levelUndo`, `levelRedo`, and `levelDelete`
    bindings for its node history and selected node.
    Tooltips format modifiers for the current desktop platform (for example, `⌘⇧Z`
    on macOS and `Ctrl+Shift+Z` on Windows/Linux).
- **Default project folder** — choose a directory used to prefill the Create Project wizard.
- **ZARVAN CLI executable** — optionally set the full path used by Create Project.
- **Flutter SDK** — optionally pin the SDK folder used by Create Project, Get Packages, the Dart language server, and
  terminal commands. Without a pinned path Studio searches the project FVM SDK, common install
  folders, `FLUTTER_ROOT`, and Flutter's `bin` on `PATH`; it adds the selected `bin` folder to
  child command `PATH`.
  The language server prefers an explicit `DART_SDK` environment setting, then
  the selected Flutter SDK and the project SDK.
- **Appearance** — choose System, Dark, or Light theme. Changes apply after saving.
- **Language** — `locale` above, plus `locales/<code>.json` containing `{"key": "text"}`.
  Keys are the ones in `StudioStrings` (`packages/zarvan_studio/lib/src/prefs/strings.dart`);
  Persian ships with Studio, and user catalogs can override it or add other languages.
  Anything not translated stays English. Home, Settings, documentation chrome, and the
  project window are translatable; document body content keeps its bundled language.
- **Shortcut validation** — unsupported bindings and conflicts are shown beside their fields.
  A changed invalid shortcut must be corrected before saving; existing invalid bindings do not
  prevent unrelated settings from being saved.
- **Leaving with edits** — Settings offers Save and leave, Discard and leave, or Keep editing
  when preferences or shortcuts have unsaved changes.
- Preferences are written through a flushed temporary file; if Studio was interrupted while
  replacing the settings file, it restores the previous backup when the file is next opened.

## Updates and downloads

The **Updates** button on the open-project screen shows what a release server offers: templates,
packs, studio versions. For each item you see its size and whether it is new or an update, and
choose **Accept**, **Later** or **Skip**. Nothing downloads until you accept it and press
**Install accepted**. Each file's SHA-256 must match the signed release list before it replaces
the installed copy; a bad or interrupted download leaves the old version in place and shows a
**Retry**. **Skip** is remembered for that exact version, and a newer version asks again.

If the server cannot be reached the window says so and the studio keeps working with what is
already downloaded, so existing projects always open. A release list that is unsigned or signed
with the wrong key offers nothing and says why.

This is off until you configure it: with no server and key, the studio makes no network requests.
Open **Settings → Updates** to enter the manifest URL and publisher public key. Both values are
required, and **Save settings** validates that the key is Base64 for exactly 32 Ed25519 bytes.
The same values can be edited directly in `~/.zarvan/studio_prefs.json`:

```json
{ "updates": { "manifestUrl": "https://example.com/studio/manifest.json",
               "publicKey": "<base64 of the publisher's 32-byte Ed25519 key>" } }
```

The signature is fetched from `<manifestUrl>.sig` (base64). Downloads are cached in
`~/.zarvan/cache`. There is no official release server yet; this is the client side.

## Doing the same from the command line

Every studio action has a CLI equivalent, which is what makes the editor agent-friendly:
`zarvan studio validate`, `add-entity`, `remove-entity`, `set-field`, `move-entity`,
`set-layer`, `paint-tile`, `fill-region`, `import-tmx`, `export-tmx`, `export-levels`,
`save-prefab`, `place-prefab` and `project-manifest`. Run `zarvan studio --help` for
the arguments.

## Variables and rules

Open **More actions → Variables and rules** in the level toolbar. Add definitions for game,
scene or entity scope, choose a type and default, and optionally set bounds
or allowed writer IDs. Entity definitions belong to a named template.
Select an entity and use **More actions → Entity variables** to bind its template and set
instance overrides. The editor shows references before changes and blocks
deletion while a definition is referenced. Apply commits the edit to undo
history. Use the import control to reuse game definitions from other levels
under `assets/levels`.

For a pickup, declare game integer `Coins` with default zero. Give the
pickup a Position, Collider and TriggerZone with trigger ID `coin.touch`.
Create a rule with that signal and an increment action of one on Coins.
The signal fires on contact entry. The level needs a CollisionSystem, which
the default platformer preview installs. A rule without a signal fires when
its conditions change from false to true. For example, check Coins >= 10
and set a declared scene boolean `DoorOpen` to true. Game systems can read
DoorOpen to open the door.

The Hooks section configures registered hooks such as numeric clamp.
Hook availability depends on the trusted registry supplied by the host. A Studio host can register additional schemas and factories through `StudioPlugin.variableHooks`. The same hook IDs must be registered by the game.
During playtest, open **Inspect variables** to edit live values and inspect
dependencies and the bounded change history. History records the tick,
source and causal change IDs when available. Stop or restart playtest to
discard live edits. Custom Dart references cannot be indexed automatically.

[Gameplay variables](../concepts/variables.md)

## Build service

Open **Project tools → Build service** to connect to a trusted ZARVAN build
service. Enter its origin and bearer token, then select **Connect**. Start or
cancel a run, select a history entry to inspect events, and select a file
artifact to save a checksum-verified copy. The token stays in memory for the
dialog session. The service must already be running with a host-owned project.
See the [build service guide](../tools/build.md#trusted-build-service) for setup
and security requirements.
