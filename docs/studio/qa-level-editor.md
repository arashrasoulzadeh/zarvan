# Manual QA checklist — level editor (docs/studio/design.md 3.15)

Run through this by hand on each target OS before a release. `flutter
test` already covers the logic; this catches what only a real window,
real file dialogs, and real input devices can — rendering glitches,
platform-specific key/shortcut handling, and file-picker behavior.

Each row is `[ ]` until someone actually runs it on that OS and checks
it off with their name and date. A box checked from reading the code or
from the automated test suite doesn't count — this file exists because
those don't catch everything.

## Setup

- [ ] `flutter run -d macos` (or `-d windows` / `-d linux`) builds and
  launches without errors.
- [ ] The configured Find shortcut focuses the Home project search; entering a
  path and pressing Enter opens that project.
- [ ] The project-open screen's native folder picker opens and returns a
  path.
- [ ] Opening a project missing `pubspec.yaml` or `assets/levels` shows
  the expected error instead of a crash.

## Level editing

- [ ] Change a level tool binding in Settings, save, reopen the level, and confirm
  both the shortcut action and its tooltip use the saved binding.
- [ ] Open a level, switch to Explorer and a package-owned page, then return to the
  level and confirm its selection, unsaved state, and editor keyboard focus return.
- [ ] Scene roles take precedence over shared physics components: a Player with
  `platformBody` stays in Player, an Enemy stays in Enemies, and terrain and
  remaining platform bodies land in Terrain and Platforms respectively.
- [ ] Each tool (select, move, paint tile, erase tile, fill, place
  entity) does what its name says when clicked on the canvas.
- [ ] Sprite body hit-testing follows its rotated bounds; dragging from the
  body preserves the grab point, and dragging a resize handle is one undo step.
- [ ] Shift-click toggles objects; dragging empty canvas space selects a region,
  and Shift-drag adds its visible, unlocked objects to the selection.
- [ ] Dragging a selected group moves every visible, unlocked member together;
  Undo restores all positions.
- [ ] Undo/redo (buttons and keyboard shortcuts) step through edits one
  at a time, including a multi-cell paint drag as a single undo step.
- [ ] Cmd/Ctrl+D duplicates the unlocked selection as one undoable edit and
  selects the copies; undo restores the originals' selection and redo restores
  the copies' selection. Undo after Delete restores the deleted selection too.
- [ ] Undo after placing an entity or prefab restores the previous selection;
  redo selects the created entity or prefab objects again.
- [ ] Arrow keys nudge unlocked selected objects by one grid step, Shift+arrows
  nudge ten steps, and one Undo restores the whole group.
- [ ] Cmd/Ctrl+A selects visible unlocked entities; hidden layers and locked
  entities remain unselected.
- [ ] Save as prefab captures the whole selected group and retains relative
  positions when the prefab is stamped.
- [ ] Escape cancels a move, resize, marquee, or tile stroke and restores the
  prior selection; cancelled tile strokes leave no document edit. Escape while
  idle clears selection.
- [ ] The grid toggle and snap-to-grid toggle visibly change canvas
  behavior.
- [ ] Pan moves the view without editing the level; zoom buttons keep the
  viewport center stable; **Fit** centers the complete canvas.
- [ ] Resize and collapse the Scene/Assets and Inspector panes in both English
  and Persian; drag handles and expand/collapse arrows follow the active layout
  direction and keep the canvas centered between the panes.
- [ ] Open the editor in a compact project window and confirm the lower dock
  scales down with the window while its preview tile leaves the console readable.
- [ ] The entity palette lists components with schemas and placing one
  gives it the schema's default field values.
- [ ] The inspector shows every component on the selected entity, and
  editing a field (one of each: number, bool, enum) changes the
  document and is undoable.
- [ ] An invalid field value shows its error under the field and does
  **not** change the document.
- [ ] The validation panel updates live as the level changes, and
  clicking an issue focuses the right entity.
- [ ] Save writes the file; closing and reopening shows the saved
  state.
- [ ] Autosave writes to `.studio/autosave`, not the level file itself.

## Package-owned pages

- [ ] On the Ads page, edit a unit ID and confirm Studio reports unsaved changes;
  pressing the configured Save shortcut writes `.env` and clears the dirty state.
- [ ] With no form edits, press the configured Save shortcut and confirm it does
  not create or rewrite `.env`.
- [ ] Change `.env` outside Studio after opening the Ads page; saving must ask for
  a reload and preserve the external file contents.

## Code editor (Phase 3B)

- [ ] Opening a `.dart` file shows syntax highlighting and the gutter's
  line numbers line up with the text.
- [ ] Typing a few characters of a known symbol offers completions;
  accepting one inserts it correctly.
- [ ] Cmd/Ctrl+K (hover), Shift+F12 (references), F2 (rename), and
  Ctrl/Cmd+. (quick fixes) each do something sensible on a real symbol.
- [ ] Cmd/Ctrl+F and Cmd/Ctrl+H open find and find-and-replace; a
  replace-all actually replaces every match.
- [ ] Typing `(`, `[`, `{`, or a quote auto-closes it; typing the
  closer again types through it instead of duplicating it.
- [ ] Pressing Enter after `{` indents the new line one level; pressing
  Enter between `{}` splits it onto three lines.

## Play-test

- [ ] The play-test button launches the game in a separate window on
  the current level and returns control to the studio on exit.

## Platform-specific things to watch for

- **macOS**: the native file picker and macOS keyboard shortcuts
  (Cmd, not Ctrl) throughout the code editor.
- **Windows**: path separators in any displayed/typed path; Ctrl-based
  shortcuts.
- **Linux**: whichever file picker Flutter resolves to on the test
  distro; font rendering in the code editor and canvas entity labels.

## Run log

| Date | OS | Run by | Result |
|------|----|--------|--------|
| 2026-10-16 | macOS (this dev machine) | automated session, this repo | Setup and Level editing sections exercised live while building the features in this session (project open, all six tools, undo/redo, grid/snap, palette, inspector incl. bool/enum/error cases, validation panel, save, autosave) and the Code editor section (highlighting, completions, hover/references/rename/quick-fixes, find/replace, auto-close, auto-indent) — all worked as expected. Play-test was *not* run live this session (its blocker, the generated-game `v0.1.0` ref, was fixed and verified via `zarvan create` + `pub get` + `flutter analyze`, but the play-test button itself, which launches a second Flutter window, was not clicked). **Windows and Linux have not been run at all** — no access to either OS from this session. |

Until a Windows and a Linux run are recorded above with their own date
and result, this checklist is **not** satisfied for those platforms —
only macOS.
