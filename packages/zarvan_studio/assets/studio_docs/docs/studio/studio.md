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
| Find unfinished tasks | [Repository TODO](https://github.com/arashrasoulzadeh/zarvan/blob/main/TODO.md) |
| Automate an edit | [Agent operator tutorial](../tutorials/06-agent-api.md) |
| Verify current implementation | [Studio package](../packages/zarvan_studio.md) |

## Shipped vs open capabilities

| Area | Shipped now | Open / remaining work |
|---|---|---|
| Desktop shell &amp; project wizard | Multi-window runner (`desktop_multi_window`), Home &amp; recent projects grid, shared Studio UI themes/controls, bundled self-contained `zarvan` CLI &amp; starter templates in release scripts (`macOS`, `Windows`, `Linux`), upfront CLI + Flutter SDK preflight checks with live tool-settings retry. | Cross-OS packaged installer checks and manual platform QA checklists (`macOS`, `Windows`, `Linux`). |
| Level editor &amp; canvas | Tile paint/erase/fill/stamp with active Tile ID picker, entity place/select/move/resize/duplicate/nudge, grid snap, Scene hierarchy groups, layer visibility/lock, zoom-scaled handles, advisory `.lock` files, pre-write conflict checks, `.studio/autosave/` recovery. | Timed 10-minute new-user build + play-test verification (`design.md` §1.6). |
| Schema-driven inspector | Typed controls from `zarvan_core/schemas.dart` (scalars, lists, objects, discriminator variants, Factory Puzzle components), working optional-field Set/Clear, finite-number checks, sprite picker, and `StudioPlugins` per-field overrides (`'<component>.<field>'`). | Game-specific payload overrides supplied by individual game hosts via `StudioPlugin.fieldSchemas`. |
| Graphs &amp; animation clips | Node graph editor (`dialogue`, behavior tree, state machine) with bounded Undo/Redo, entry-node selection, `Graph.validate`, nested-path recovery/export; clip editor with frame regions, pivots, loop state, and frame events. | — |
| Code editor (IDE) | Syntax highlighting, folding, find/replace, background project search (`Cmd/Ctrl+Shift+F`), Dart LSP (completions, diagnostics, hover, go-to-definition, references, `F2` rename, quick fixes), in-place navigation for all open text buffers, Git status marks, `flutter pub get`, terminal drawer. | Dart debugger supports launch, attach, project breakpoints, stepping, stack and variable inspection. Cross-platform manual sign-off remains open. |
| Preview &amp; Play-test | Embedded `EngineView` Preview with profiler, `GameConfig` &amp; packed-atlas reload, full core/physics/idle/platformer/wave-combat/factory-puzzle component registration, platformer-pack opt-out, and `PreviewSetupContext` hooks; separate-process `Run game` (`PLAYTEST_LEVEL`, atomic snapshot writes, `.studio/playtest.log` + Xcode/linker/CocoaPods/Pub/Gradle/CMake diagnostics). | Manual live play-test sign-off across macOS, Windows, and Linux. |
| Integrated tools &amp; extensions | **Database Editor** (collection browser, JSON editor, Reload/Overwrite conflict banner, flushed temp-file saves with backup), **Asset Viewer** (`.zarvanasset` entries, atlas crops, SHA-256), Studio extension API with eager schema validation &amp; project-aware `FieldEditorContext`, built-in Ads setup page, and synced offline docs. | Optional additional host/package project pages as new integrations are added. |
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
    The [technical design](design.md) records historical proposals as well as shipped work. Use the [user guide](user-guide.md) and source for current behavior, and the [repository TODO](https://github.com/arashrasoulzadeh/zarvan/blob/main/TODO.md) for the live backlog. Do not treat unchecked design proposals as implemented APIs.

## Next steps

- [Desktop apps &amp; ZARVAN Studio](../desktop-apps.md) — macOS/Windows/Linux run &amp; release commands, `.zarvanasset`, and `zarvan db` CLI snippets
- [Studio user guide](user-guide.md) — full editor manual
- [Build your first level](first-level.md) — build the exact same level in Studio and from `zarvan studio` CLI
- [`zarvan_studio` package guide](../packages/zarvan_studio.md) — `ZarvanStudioApp` and `StudioPlugin` integration examples
