---
title: "Live preview inspection, asset repair, and local builds in ZARVAN Studio"
description: "Inspect running ECS worlds, tweak entity fields without restarting, repair broken JSON asset paths, and capture frame timings directly inside ZARVAN Studio."
date: "2026-12-26"
---

# Live preview inspection, asset repair, and local builds in ZARVAN Studio

Restarting a full game build just to nudge a collider offset or fix a mistyped sprite path wastes hours over the course of a project. ZARVAN Studio focuses on shortening that feedback loop by pairing its embedded preview with targeted live edits, runtime diagnostics, and local build controls.

## Live field edits vs. structural restarts

When live reload is enabled, Studio applies component field updates directly to **uniquely named entities** inside the running preview world. Tweaking a position, tint, speed, or scale takes effect immediately without losing your place in the level.

Structural edits still trigger a full preview restart, and that boundary is intentional:

- **Applied live:** scalar and field updates on existing, uniquely named entities.
- **Restarts preview:** spawning or destroying entities, swapping component sets, or changing system wiring.
- **Watched automatically:** declared sprite atlases are checked for on-disk changes while live reload is active so art updates show up quickly.

Keeping this rule predictable avoids half-initialized worlds where a restarted system disagrees with stale entity state.

## Inspecting entities, variables, and frame timings

The preview inspector exposes runtime entities, component values, and scoped variables without requiring print debugging. When a scene feels sluggish, you can capture a performance snapshot straight from Studio and export it as JSON containing:

- Flutter UI and raster frame timings (`FrameTiming`)
- Process memory usage (`RSS`)
- Engine-side simulation and render timings (`FrameStats`)

One important caveat: **raster timing measures how long the Flutter raster thread spent building and submitting the frame, not raw GPU utilization percentage**. On mobile devices with Impeller Vulkan, thermal throttling and clock scaling also affect single captures, so always compare P95 alongside the median on representative hardware.

## Asset import, confirmed path repair, and builds

Studio's Project workspace connects everyday authoring chores directly to the underlying project files:

- **Asset import:** bring new images, audio, and JSON files into the project tree cleanly.
- **Confirmed JSON path repair:** locate broken asset paths referenced inside JSON data and apply fixes only after you confirm the proposed replacements.
- **Local build controls:** run build plans (`--plan`), preflight checks (`--preflight`), and full platform builds without dropping out to a separate terminal window.

Every build executed from Studio goes through the same `zarvan build` pipeline used by the CLI and agents, so logs, timings, and failure diagnostics share one run ID.

See the [Studio user guide](../../docs/studio/user-guide.md) for current limits and usage details, and the [build pipeline guide](../../docs/tools/build.md) for configuring custom steps.

## Summary: live vs. restart

| Change type | Behavior during preview |
|---|---|
| Scalar/field edit on a uniquely named entity | Applied immediately without restart |
| Declared sprite atlas updated on disk | Watched and refreshed automatically |
| Spawn/destroy entity or change component set | Triggers a clean full preview restart |
