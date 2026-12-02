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
   implementation and revise it as usability findings come in.
2. [ ] Make the project-creation wizard work reliably in desktop installs by
   bundling or locating the ZARVAN CLI, then add guided setup. The wizard now
   offers all four starter templates and opens the generated project; opening
   and returning through recents have responsive layout and stale-entry cleanup.
3. [ ] Unify navigation across levels, graphs, animation clips, assets, and code;
   make open documents, selection, unsaved state, and project-wide search easy to
   understand and reach.
4. [ ] Rework the level canvas workflow: make pan/zoom, tool selection, tile and
   entity placement, layers, and selection status discoverable and consistent.
5. [ ] Finish the schema-driven inspector experience, including structured,
   undoable editors for list and object fields and field-level validation
   messages. See phase 3.8 in [Studio design](docs/studio/design.md).
6. [ ] Make the editor preview reliably match the engine's runtime rendering,
   component behavior, assets, and system order; keep any Studio-only preview
   adapters thin and covered by compatibility checks.
7. [ ] Define and document the supported path for engine and game extensions:
   custom component schemas, inspector controls, graph nodes, and preview systems
   should integrate without duplicating engine data models or adding a reverse
   dependency from the engine to Studio.
8. [ ] Unify validation, build, and play-test feedback into actionable
   diagnostics that identify the affected file/field and offer a direct route to
   the relevant editor.
9. [ ] Make save, autosave recovery, external file changes, edit conflicts, and
   play-test lifecycle states consistent and visible across all editor screens.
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
