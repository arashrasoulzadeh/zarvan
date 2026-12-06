---
title: "Studio status and open work"
description: "Current ZARVAN Studio user workflows, shipped vs open capabilities, quick links, and how to run Studio tests."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_STUDIO · SHIPPED VS OPEN WORK</p>

# Studio status and open work

ZARVAN Studio is the desktop application for editing game content (`macOS`, `Windows`, and `Linux`). This page separates current shipped workflows from historical design proposals and remaining work tracked in `TODO.md`.
</div>

## Quick links

| Need | Read |
|---|---|
| Use the editor | [Studio user guide](user-guide.md) |
| Create a level | [Build your first level](first-level.md) |
| Edit JSON snapshots | [Database Editor guide](database-editor.md) |
| Build &amp; package desktop binaries | [Desktop apps &amp; ZARVAN Studio](../desktop-apps.md) |
| Review UX rework model | [Studio UX rework](rework.md) |
| Understand implementation decisions | [Technical design and delivered phases](design.md) |
| Find unfinished tasks | [Repository TODO](../../TODO.md) |
| Automate an edit | [Agent operator tutorial](../tutorials/06-agent-api.md) |
| Verify current implementation | [Studio package](../packages/zarvan_studio.md) |

## Shipped vs open capabilities

| Area | Shipped now | Open / remaining work |
|---|---|---|
| Desktop shell &amp; project wizard | Multi-window runner (`desktop_multi_window`), Home &amp; recent projects grid, shared Studio UI themes/controls, bundled self-contained `zarvan` CLI &amp; starter templates in release scripts (`macOS`, `Windows`, `Linux`). | Desktop-install verification of the bundled-CLI wizard across packaged builds; complete manual platform QA checklists (`macOS`, `Windows`, `Linux`). |
| Level editor &amp; canvas | Tile paint/erase/fill/stamp, entity place/select/move/resize/duplicate/nudge, grid snap, Scene hierarchy groups, layer visibility/lock, advisory `.lock` files, `.studio/autosave/` recovery. | Broader canvas usability review and the timed 10-minute new-user build + play-test verification (`design.md` §1.6). |
| Schema-driven inspector | Typed controls from `zarvan_core/schemas.dart` (scalars, lists, objects, discriminator variants), sprite picker, and `StudioPlugins` per-field overrides (`'<component>.<field>'`). | Package-specific schema declarations for remaining arbitrary/dynamic component payloads. |
| Graphs &amp; animation clips | Node graph editor (`dialogue`, behavior tree, state machine) with bounded Undo/Redo, entry-node selection, `Graph.validate`; clip editor with frame regions, pivots, loop state, and frame events. | Broader UX rework polish across secondary editor screens. |
| Code editor (IDE) | Syntax highlighting, folding, find/replace, background project search (`Cmd/Ctrl+Shift+F`), Dart LSP (completions, diagnostics, hover, go-to-definition, references, `F2` rename, quick fixes), Git status marks, `flutter pub get`, terminal drawer. | Built-in Dart debugger (explicitly outside Phase 3B). |
| Preview &amp; Play-test | Embedded `EngineView` Preview with profiler, `GameConfig` reload, and `PreviewSetupContext` plugin hooks; separate-process `Run game` (`PLAYTEST_LEVEL`, hot reload, `.studio/playtest.log` diagnostics). | Broader host-game integration testing and remaining platform-specific diagnostic source mappings. |
| Integrated tools &amp; extensions | **Database Editor** (collection browser, JSON editor, flushed temp-file saves with backup), **Asset Viewer** (`.zarvanasset` entries, atlas crops, SHA-256), Studio extension API, and built-in Ads setup page. | Broader extension integrations beyond the built-in Ads page. |
| Updates &amp; distribution | `Bootstrapper` client with Ed25519 signed `manifest.json` + SHA-256 verification (disabled unless `updates` is configured in `~/.zarvan/studio_prefs.json`). | Official signed release/update server (client-side only until configured). |

## Run Studio analysis and tests

`zarvan_studio` requires Dart `^3.10.8` and runs its own Flutter analyzer and widget/golden test suite under `packages/zarvan_studio/`:

```bash
cd packages/zarvan_studio
flutter pub get
flutter analyze --fatal-infos
flutter test
```

To run targeted tests while iterating on a specific subsystem (such as level editing, canvas goldens, or plugin extension hooks):

```bash
cd packages/zarvan_studio
flutter test test/level_editor_test.dart
flutter test test/level_canvas_golden_test.dart
flutter test test/studio_plugins_test.dart
```

!!! note "Historical design vs shipped API"
    The [technical design](design.md) records historical proposals as well as shipped work. Use the [user guide](user-guide.md) and source for current behavior, and the [repository TODO](../../TODO.md) for the live backlog. Do not treat unchecked design proposals as implemented APIs.

## Next steps

- [Desktop apps &amp; ZARVAN Studio](../desktop-apps.md) — macOS/Windows/Linux run &amp; release commands, `.zarvanasset`, and `zarvan db` CLI snippets
- [Studio user guide](user-guide.md) — full editor manual
- [Build your first level](first-level.md) — build the exact same level in Studio and from `zarvan studio` CLI
- [`zarvan_studio` package guide](../packages/zarvan_studio.md) — `ZarvanStudioApp` and `StudioPlugin` integration examples
