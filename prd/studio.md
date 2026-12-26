# Studio product requirements

### 1.1 Problem

Games built on `zarvan_core`/`zarvan_flutter`/`zarvan_gameplay` are
authored today by hand-writing JSON (`Level`, `TileMap`, `World` patches)
and Dart (`Scene.populate`, behaviors). That works for an AI agent and
for a developer who knows the format, but it is slow for level design,
hard to review visually, and gives no feedback until the game is run.

### 1.2 Goals

1. A designer can build a playable level (tiles, entities, triggers,
   dialogue hooks) without writing Dart.
2. Every edit is reversible and every saved file is the same JSON the
   runtime loads — no separate "editor format".
3. Logic that today needs code (dialogue flow, cutscenes, AI, quest
   state) can be authored as a graph, and the graph runs on the engine's
   existing systems.
4. Play-test is one click: the level in the editor launches in the
   engine and returns to the editor on exit.
5. AI agents keep first-class access: every studio action has an
   equivalent JSON/CLI operation, so an agent can do what a human does.

### 1.3 Non-goals

- No 3D. The engine is 2D-only by project decision.
- No replacing Flutter as the shell. The studio is a Flutter app.
- No new game engine dependency (no Flame, Unity, Godot).
- No real-time multi-user collaboration in v1.
- No custom scripting language in v1. Logic is graphs or Dart.
- No marketplace/asset store in v1.

### 1.4 Users

| User | Needs |
|---|---|
| Level designer | Paint tiles, place entities, set triggers, undo, play-test |
| Gameplay programmer | Define component schemas, custom nodes, write Dart systems |
| Narrative/designer | Build dialogue and cutscene graphs without code |
| AI agent (Claude, etc.) | Read/write the same JSON through CLI and the agent API |

### 1.5 Core requirements

**Platform requirement (decided by the project owner):** the studio is a
desktop application, cross-platform across **macOS, Windows, and Linux**.
All three are required targets from phase 3 onward, each built and tested in
CI. Web is optional and view-only; it is not a substitute for a desktop build.

**Must have (v1):**
- Open/create a project folder created by `zarvan create`.
- Level editor: tile paint/erase/fill, entity placement, select/move/delete,
  layers, grid snap.
- Property inspector for every registered component, driven by schema.
- Undo/redo for every edit.
- Save to level JSON; load round-trips unchanged (byte-stable for
  unchanged data).
- Play-test a level in the engine and return.
- Validation panel (missing atlas, unknown component, unreachable exit).

**Should have (v2):**
- Visual graph editor for dialogue, cutscenes, and quests, executing on
  the existing `DialogueRunner`/`CinematicSystem`.
- Asset browser with atlas preview and sprite picking.
- Prefab/brush library.
- Tiled (`.tmx`) import/export in both directions.

**Could have (later):**
- Behavior-tree and FSM editing in the same studio (migrate
  `bt_editor_web` in).
- Live reload of assets and levels into a running game.
- Collaboration via shared project folder + git-aware merges.
- Profiler view (frame time, entity counts) fed from the engine.

### 1.6 Success metrics

- A new level with 1 tilemap, 10 entities, and 1 trigger is built and
  play-tested in under 10 minutes by a new user.
- 100% of studio-saved levels load in the engine without a converter.
- Every studio action has a CLI/JSON equivalent (checked by a test list).
- Undo/redo covers 100% of mutating editor commands (checked by a test
  that enumerates command types).

### 1.7 Constraints

- Dependency DAG stays one-way: `zarvan_core` → `zarvan_flutter` →
  `zarvan_gameplay` → `studio`. Nothing in the engine may import the
  studio.
- Studio UI logic lives in the studio package; reusable data logic
  (schema, command model, graph model) lives in `zarvan_core` so the CLI
  and agents can use it without Flutter.
- Follows the repo's conventions (CLAUDE.md): doc comments on every
  public symbol, a test for every behavior, commit per completed item.

---
