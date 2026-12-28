---
title: "A graphite desktop workspace and inline Dart debugger for ZARVAN Studio"
description: "Inside ZARVAN Studio's graphite and violet desktop theme, recent project cover cards, responsive level header, and shared inline Dart DAP debugger."
date: "2026-12-27"
---

# A graphite desktop workspace and inline Dart debugger for ZARVAN Studio

Desktop authoring tools are open for hours at a time. Contrast, visual hierarchy, and how quickly you can reach **Save**, **Preview**, and **Run** matter far more than decorative chrome. The updated ZARVAN Studio workspace focuses on a calmer graphite and violet palette, clearer navigation, and fewer trips outside the editor when debugging.

## Project covers and clearer starting points

Opening Studio now displays recent projects as cover cards instead of a plain list of folder paths. To give any project custom artwork on the home screen, drop a PNG image at:

```text
.studio/preview.png
```

When switching between multiple games, prototypes, or test projects, visual thumbnails cut down misclicks immediately.

## Level workspace layout that adapts to window size

The refreshed level workspace keeps the project explorer visible while pulling the most common actions into a single header bar:

- **Breadcrumb navigation** showing the active scene or file
- **Explicit save state** so unsaved edits are never ambiguous
- **One-click Preview and Run** controls

Scene and asset controls live inside the expandable **Palette** rail. On wide desktop monitors, toolbar items show full text labels; on compact laptop windows, the layout collapses gracefully while keeping **tooltips and accessible names** intact so screen readers and keyboard users never lose context.

## Shared inline Dart debugging

Earlier versions made it easy to author levels in Studio but still pushed you toward an external IDE for stepping through Dart gameplay code. Studio now includes an inline Dart debugger (backed by DAP) with breakpoints shared across project files:

1. **Launch** a Dart entrypoint directly from Studio, or **attach** to an already running Dart VM service.
2. **Pause on breakpoints** placed in any project file.
3. **Inspect stack frames and local variables** inside the editor without losing your scene context.

Paired with live preview tweaks and the built-in profiler panel, this keeps day-to-day authoring, debugging, and inspection inside one desktop window.

For setup details, shortcuts, and debugger limits, check the [Studio user guide](../../docs/studio/user-guide.md) and [desktop design notes](../../docs/studio/design.md).

## Quick checklist for trying it

- Drop a `.studio/preview.png` cover image into each active project so the home screen stays scannable.
- Place breakpoints in any Dart file under the project root and use **Launch** or **Attach** to inspect stack frames without leaving Studio.
