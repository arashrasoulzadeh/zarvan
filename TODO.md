# TODO — ZARVAN

This is the single active backlog for unfinished and proposed work. Remove an
item once its implementation **and required acceptance checks** are complete;
record shipped changes in [CHANGELOG.md](CHANGELOG.md). Do not recreate
separate TODO, remaining-work, cleanup, or issue-audit lists. Historical
design decisions, benchmark evidence and reusable QA procedures remain in
their respective documentation; the outstanding actions are tracked here.

Do not implement an item, alter public dependencies, publish a release or
start work on a consumer game without the owner's authorization. Use
[ENGINE_SYSTEMS.md](ENGINE_SYSTEMS.md) and the [complete agent inventory](agent-index/README.md)
to find the relevant source, tests and docs. Keep the 100% agent-reference
and executable-line coverage rules in [AGENTS.md](AGENTS.md) and
[CONTRIBUTING.md](CONTRIBUTING.md).

## Engine performance and rendering

- [ ] Evaluate the direct `ImageFilter.shader` route on **iOS Impeller**
  (Android Impeller Vulkan was measured on Samsung SM-S731B on 27 Dec 2026:
  direct `ImageFilter.shader` was 1.4×–2.4× slower than the 1.6 MP capped
  snapshot route, so the snapshot path is kept; see
  [post-processing limitations](docs/concepts/post-processing.md#limits-and-what-is-next)).
- [ ] Verify remaining real-device GPU/shadow/post-FX behavior, fallback
  correctness and rendering performance on **iOS** and desktop targets
  (Android SM-S731B 130-case profile and post-FX comparison are recorded in
  [benchmarks](docs/benchmarks.md) and
  [post-processing](docs/concepts/post-processing.md)); capture comparable
  Windows/Linux desktop baselines where missing.
- [ ] Evaluate additional post-FX: depth of field, motion blur, and localized
  shockwave/heat-haze distortion (distinct from the shipped CRT curvature).
  Define visual, accessibility and performance requirements before implementing;
  verify supported backends and compatibility fallbacks. See
  [post-processing limitations](docs/concepts/post-processing.md).
- [ ] Add optional Y-sort depth ordering for top-down and isometric scenes in
  [`engine_view.dart`](packages/zarvan_rendering/lib/src/rendering/engine_view.dart)
  alongside integer `zIndex` sorting (`sprite.dart`).
- [ ] Add camera rotation support to
  [`camera.dart`](packages/zarvan_rendering/lib/src/rendering/camera.dart) and
  [`camera_rig.dart`](packages/zarvan_rendering/lib/src/rendering/camera_rig.dart)
  (currently `x`, `y`, and `zoom` only), including viewport and culling transforms.
- [ ] Add render-to-texture / sub-viewport targets, grouped compositing layers
  (opacity/shader applied once over a subtree of entities), and per-entity or
  polygon/alpha-texture masking beyond the global scene `ClipShape` in
  [`clip_shape.dart`](packages/zarvan_rendering/lib/src/rendering/clip_shape.dart)
  and [`engine_view.dart`](packages/zarvan_rendering/lib/src/rendering/engine_view.dart).
- [ ] Add a per-entity/per-sprite custom shader/material pipeline beyond
  `tintArgb` and `normalAtlasId` (current `ShaderEffect` renders into a separate
  rect via [`shader_effect.dart`](packages/zarvan_rendering/lib/src/rendering/shader_effect.dart)).
- [ ] Expand 2D lighting beyond point/cone tilemap lights in
  [`light2d.dart`](packages/zarvan_rendering/lib/src/rendering/light2d.dart),
  [`gpu_light_shader.dart`](packages/zarvan_rendering/lib/src/rendering/gpu_light_shader.dart),
  [`ambient_lighting_shader.dart`](packages/zarvan_rendering/lib/src/rendering/ambient_lighting_shader.dart),
  and `packages/zarvan_rendering/shaders/light_shadow.frag`: directional lights,
  specular maps/lighting, arbitrary polygon occluders, true soft-shadow penumbra
  (beyond `MaskFilter.blur`), and raising or tiling past the 32-segment GPU
  shadow and 32-light single-pass caps.
- [ ] Expand particle rendering beyond CPU entities using the single 8×8 circle
  [`particle_dot_texture.dart`](packages/zarvan_rendering/lib/src/rendering/particle_dot_texture.dart):
  custom sprite/atlas textures, lifetime color ramps, trails, sub-emitters, and
  optional GPU particle simulation
  ([`particle.dart`](packages/zarvan_rendering/lib/src/rendering/particle.dart),
  [`particle_emitter.dart`](packages/zarvan_rendering/lib/src/rendering/particle_emitter.dart),
  [`particle_system.dart`](packages/zarvan_rendering/lib/src/rendering/particle_system.dart)).
- [ ] Expand 2D vector/geometry primitives in
  [`shape.dart`](packages/zarvan_rendering/lib/src/rendering/shape.dart) and
  [`shape_painter.dart`](packages/zarvan_rendering/lib/src/rendering/shape_painter.dart):
  arbitrary filled/stroked polygons, textured/UV polygons, cubic Bézier / general
  path curves, and standalone textured lines beyond the current 5 `ShapeKind`
  primitives (`circle`, `roundedRect`, `ring`, `diamond`, quadratic `ribbon`).
- [ ] Add property/transform keyframe animation tracks with easing curves,
  animation blending/blend spaces, and skeletal/bone/IK animation (plus optional
  external skeletal format import) beyond frame-by-frame sprite clips and
  frozen-frame crossfade in
  [`animation.dart`](packages/zarvan_rendering/lib/src/rendering/animation.dart),
  [`animation_system.dart`](packages/zarvan_rendering/lib/src/rendering/animation_system.dart),
  and [`animation_transition.dart`](packages/zarvan_rendering/lib/src/rendering/animation_transition.dart).
- [ ] Add isometric and hexagonal tilemap rendering alongside orthogonal chunks
  in [`static_tile_map_cache.dart`](packages/zarvan_rendering/lib/src/rendering/static_tile_map_cache.dart)
  and [`engine_view.dart`](packages/zarvan_rendering/lib/src/rendering/engine_view.dart).

## 2D physics, tilemaps, navigation, and AI

- [ ] Add additional collision shapes beyond circle-circle in
  [`collider.dart`](packages/zarvan_core/lib/src/world/collider.dart) and
  [`collision_system.dart`](packages/zarvan_physics/lib/src/physics/collision_system.dart)
  (and beyond AABB/top-surface ramp helpers in
  `packages/zarvan_gameplay/lib/src/platformer/physics/`): capsules, rotated
  rectangles (OBB), convex/concave polygons, segments/chains, compound shapes,
  and entity-vs-entity AABB collision.
- [ ] Expand [`rigid_body_2d.dart`](packages/zarvan_physics/lib/src/physics/rigid_body_2d.dart)
  beyond standalone circular bodies with horizontal bounds only: ECS world
  integration (so `WorldSnapshot`/`RollbackSession` cover it), non-circular
  shapes, floor/ceiling and `TileMap` collision, explicit kinematic bodies,
  collision layers/masks, per-body friction/material properties, persistent
  contact manifolds with warm-starting, sleeping/islands, and continuous
  collision detection (CCD).
- [ ] Expand [`joint.dart`](packages/zarvan_physics/lib/src/physics/joint.dart)
  beyond `spring`, `rope`, and `rod`: hinge/revolute, prismatic/slider, weld,
  wheel, gear, and pulley joints with angular limits and motors.
- [ ] Add tearing/breaking, world/collider collision, and an ECS wrapper system
  for [`verlet_rope.dart`](packages/zarvan_physics/lib/src/physics/verlet_rope.dart),
  plus optional ECS force-field components for general `Position`/`Velocity`
  entities.
- [ ] Extend spatial queries in
  [`raycast.dart`](packages/zarvan_physics/lib/src/physics/raycast.dart) and
  [`world_spatial.dart`](packages/zarvan_physics/lib/src/physics/world_spatial.dart):
  hit normals, multi-hit / raycast-all, shape casts (circle/box/capsule sweep),
  raycasts against `PlatformBody` and `RigidBody2D`, and AABB/polygon overlap
  queries.
- [ ] Wire `CollisionBroadphaseJob` / `PackedBroadphaseJob` / `PathfindingJob`
  ([`collision_job.dart`](packages/zarvan_physics/lib/src/physics/collision_job.dart))
  as opt-in execution paths in `CollisionSystem` where beneficial.
- [ ] Expand [`tile_map.dart`](packages/zarvan_core/lib/src/world/tile_map.dart)
  and [`autotile.dart`](packages/zarvan_core/lib/src/world/autotile.dart):
  isometric/hexagonal/half-offset coordinate layouts, 8-bit / 47-tile blob and
  Wang/corner/edge autotiling (beyond the current 4-bit orthogonal mask),
  alternative tiles with flip/rotate flags, per-tile light-occlusion overrides
  separate from `solidTileIds`, scene-collection tiles, and per-tile animation
  FPS.
- [ ] Add continuous/noise and sampling generators to
  [`procedural_generation.dart`](packages/zarvan_physics/lib/src/physics/procedural_generation.dart)
  (beyond BSP, Cellular Automata, and WFC): Perlin/Simplex/OpenSimplex noise,
  Poisson-disc sampling, Voronoi, drunkard's walk, and maze generation.
- [ ] Add polygon navigation meshes (beyond grid A* in
  [`pathfinding.dart`](packages/zarvan_physics/lib/src/physics/pathfinding.dart),
  [`grid_navigation.dart`](packages/zarvan_core/lib/src/turn/grid_navigation.dart),
  and [`flow_field.dart`](packages/zarvan_core/lib/src/turn/flow_field.dart)),
  velocity-obstacle multi-agent avoidance (RVO/ORCA), off-mesh navigation links,
  dynamic navigation obstacles, and a built-in vision cone / FOV perception
  component.

## Audio, input, and media

- [ ] Replace the hardcoded 3-bus audio enum (`effects`, `ui`, `voice` in
  [`audio_manager.dart`](packages/zarvan_flutter/lib/src/audio/audio_manager.dart))
  with configurable nested audio buses and real DSP effects (EQ, compressor,
  pitch shift, low-pass filter, limiter, delay, reverb playback).
- [ ] Add interactive/beat-synced music support (BPM clock, beat callbacks,
  stem/layer mixing, quantized transitions) in
  [`audio_manager.dart`](packages/zarvan_flutter/lib/src/audio/audio_manager.dart)
  and [`game_audio.dart`](packages/zarvan_flutter/lib/src/audio/game_audio.dart).
- [ ] Extend [`input.dart`](packages/zarvan_flutter/lib/src/input/input.dart)
  and [`input_facade.dart`](packages/zarvan_flutter/lib/src/input/input_facade.dart)
  to unify mouse button/wheel bindings with keyboard and gamepad actions, and
  add a general-purpose action input buffer (currently buffering/coyote time is
  platformer-specific).
- [ ] Bundle a compact binary wire transport option (and browser WebSocket
  `NetEndpoint` helper) alongside the existing JSON transports in
  `packages/zarvan_core/lib/src/net/` (`udp_transport.dart`, `state_sync.dart`,
  `rollback_session.dart`).
- [ ] Implement real platform video playback and texture rendering in
  [`video_scene.dart`](packages/zarvan_flutter/lib/src/logic/video_scene.dart)
  (currently a placeholder `Future.delayed(100ms)` with a hardcoded 30s duration).

## Engine bugs, stubs, and unwired paths

- [ ] Fix normal-mapping shader mismatch and dead warmup shader:
  `packages/zarvan_rendering/shaders/normal_mapping.frag` is warmed up in
  [`engine_warmup.dart`](packages/zarvan_rendering/lib/src/rendering/engine_warmup.dart)
  but never called; `_paintNormalMappedSprite` in
  [`engine_view.dart`](packages/zarvan_rendering/lib/src/rendering/engine_view.dart)
  uploads `light.screenPos`/`light.screenRadius` (screen px) while
  `packages/zarvan_rendering/shaders/normal_mapping_combined.frag` compares
  against `fragWorldPos` (world units), approximates sprite size using viewport
  `uSize`, and multiplies `normal.xy` by `uSpriteScale` instead of inverse scale.
- [ ] Stop [`engine_view.dart`](packages/zarvan_rendering/lib/src/rendering/engine_view.dart)
  from silently skipping
  [`backdrop_blur.dart`](packages/zarvan_rendering/lib/src/rendering/backdrop_blur.dart)
  when `ambientBrightness < _ambientBrightnessSkipThreshold` (`_paintZBanded`
  bypasses `_paintItems`).
- [ ] Wire or remove silently dropped audio DSP parameters:
  `AudioManager._play()` in
  [`audio_manager.dart`](packages/zarvan_flutter/lib/src/audio/audio_manager.dart)
  accepts `pitch`, `lowPassFrequency`, and `reverbSend` from
  `playAdvancedPositionalSound` without applying them to `AudioPlayer`;
  [`reverb_zone.dart`](packages/zarvan_flutter/lib/src/audio/reverb_zone.dart)
  (`ReverbZoneManager`) is not read by `AudioManager` or any audio system; and
  `AttenuationModel.custom` falls through to `falloff = 1.0`.
- [ ] Fix gamepad integration gaps and stubs:
  [`gamepad_vibration_haptics.dart`](packages/zarvan_flutter/lib/src/input/gamepad_vibration_haptics.dart)
  `_setVibration` is a `Future.delayed(10ms)` stub;
  [`gamepad_manager.dart`](packages/zarvan_flutter/lib/src/input/gamepad_manager.dart)
  `onGamepadConnected` constructs a detached `GamepadController(input: InputController())`
  instead of using `this.input`; `GamepadRemapManager.startGamepadRebind` never
  assigns the captured `buttonId`, and `saveGamepadBindings`/`loadGamepadBindings`
  are empty stubs; no platform gamepad plugin dependency is bundled in
  `packages/zarvan_flutter/pubspec.yaml`.
- [ ] Fix non-deterministic shuffling in `BTRandomSelector` and
  `BTRandomSequence` in
  [`behavior_tree.dart`](packages/zarvan_core/lib/src/ai/behavior_tree.dart)
  (currently calls unseeded `List.shuffle()` instead of `DeterministicRandom`).
- [ ] Wire or remove the unused `movingPlatforms` parameter in
  [`platformer_pathfinding.dart`](packages/zarvan_gameplay/lib/src/platformer/physics/platformer_pathfinding.dart)
  `PlatformerPathfinder.findPath`.

## Strategy gameplay

- [ ] Design and, once authorized, implement first-class timed RTS research:
  spend team resources, enforce prerequisites, progress deterministically, and
  grant technologies on completion. Cover rejected/duplicate requests, save and
  rollback, events and unit tests; preserve existing `grantTech` and producer
  contracts. See [RTS tech trees](docs/concepts/realtime-strategy.md#tech-trees).

## Idle polish

- [ ] Run idle gameplay performance and lifecycle checks on actual devices;
  exercise offline progression, return/resume and cloud-save conflict/
  recovery flows end-to-end.
- [ ] Complete or verify a real cloud-save walkthrough and device localization/
  RTL review for the existing idle menus, research and progression screens;
  fix only demonstrated gaps.

## Build pipeline and remote execution

- [ ] Add further reusable built-in validation, release or packaging step
  types when concrete pipelines require them; keep the versioned registry,
  deterministic cache semantics and existing CLI behavior.
  See [build pipeline documentation](docs/tools/build.md).

## Studio


### Usability and desktop acceptance

- [ ] Run a first-user usability session: create a project, build a level
  containing a tilemap, ten entities and a trigger, and play-test it in
  under ten minutes. Record friction and address verified issues, including
  guided missing-tool/SDK setup, tool-settings retry and error recovery.
- [ ] Run the complete [manual level-editor QA procedure](docs/studio/qa-level-editor.md)
  on macOS, including separate play-test window lifecycle and packaged
  Create Project wizard / bundled CLI setup.
- [ ] Run the same manual procedure on Windows, including packaged installer,
  project creation, native file dialogs and play-test.
- [ ] Run the same manual procedure on Linux, including packaged installer,
  project creation, native file dialogs and play-test.
- [ ] Configure the Studio release server and publish a signed update
  manifest after authorization; verify installation, signing, download,
  integrity checks and update behavior on each desktop target. Keep updates
  disabled unless configured.

### Deferred IDE capability

- [ ] Finish hardening the existing Studio Dart DAP debugger
  ([`packages/zarvan_studio/lib/src/debug/`](packages/zarvan_studio/lib/src/debug/)):
  `dap_codec.dart`, `dap_session.dart`, `dart_adapter.dart`, `breakpoints.dart`,
  and modal `debug_panel.dart` are already wired into
  [`code_editor_screen.dart`](packages/zarvan_studio/lib/src/code/code_editor_screen.dart)
  (launch/attach, stack frames, scopes/variables, step/continue/pause).
  Remaining gaps: docked panel instead of modal dialog, multi-file and live
  breakpoint sync while running/paused, conditional breakpoints, watch
  expressions, debug console/REPL, and automatic jump/highlight on stopped line.
  See [Studio status](docs/studio/studio.md) and [design](docs/studio/design.md).

### Additional 2D authoring editors

- [ ] Add canvas rotation gizmos, rulers, alignment guides, and entity-edge
  snapping in
  [`level_canvas.dart`](packages/zarvan_studio/lib/src/level/level_canvas.dart)
  and [`level_editor.dart`](packages/zarvan_studio/lib/src/level/level_editor.dart)
  (currently sprite resize handles and grid snap only; rotation is inspector-only).
- [ ] Add an arbitrary parent/child scene hierarchy tree in
  [`scene_panel.dart`](packages/zarvan_studio/lib/src/level/scene_panel.dart)
  (currently fixed category groups: `Camera`, `Player`, `Terrain`, `Platforms`,
  `Enemies`, `Objects`).
- [ ] Add interactive authoring editors for polygon/collision vertices,
  trigger-zone drawing, paths/curves, tilemap autotile/terrain bitmask rules
  (`showAutoTileBitmask` in
  [`preview_view.dart`](packages/zarvan_studio/lib/src/preview/preview_view.dart)
  is currently a read-only overlay), visual tile-pattern painting
  ([`tile_pattern.dart`](packages/zarvan_studio/lib/src/assets/tile_pattern.dart)
  is text-based), sprite atlas packing GUI
  ([`atlas_view.dart`](packages/zarvan_studio/lib/src/assets/atlas_view.dart)
  is viewer/picker only), visual shader graphs
  ([`graph_editor.dart`](packages/zarvan_studio/lib/src/graph/graph_editor.dart)
  currently handles dialogue/behavior tree/state machine), visual particle
  emitters, audio bus mixing, bone/IK rigging, and property/curve keyframe
  timelines beyond sprite frames in
  [`clip_editor_screen.dart`](packages/zarvan_studio/lib/src/animation/clip_editor_screen.dart).

## Repository validation and technical debt

The validation infrastructure is already present. The [historical audit evidence](https://github.com/arashrasoulzadeh/zarvan/blob/1b2489c33ea78fbf5c0859a3ff6d639efc4734d0/be_resolved.md) is retained in Git history, not as a second backlog. The following items track
outstanding evidence, coverage gaps and follow-up review, not work to recreate
the existing workflows. See the [full validation workflow](.github/workflows/full_validation.yml),
[coverage tool](tool/coverage.sh) and [contributor validation guide](CONTRIBUTING.md#full-validation-and-coverage).

- [ ] **TST-001 / TST-006 — Complete full-matrix validation and coverage.**
  Run all nine packages at one revision with minimum-supported and pinned
  current SDKs; record exact SDKs, analyzer/format/test results and per-package
  coverage artifacts. Resolve uncovered lines and platform/SDK failures
  without lowering the existing 100% line target, suppressing analyzer infos,
  silently raising manifest minimums or ignoring missing production sources.
- [ ] **TST-002 — Verify coverage provenance and executable-line completeness.**
  Retain raw VM versus LCOV checks, source hashes and malformed/truncated/
  stale report regressions; establish independent instrumentable-line
  evidence for Flutter and separate evidence for browser/native-only code.
  Do not equate sealed collector records with every executable line.
- [ ] **TST-004 — Finish integration verification.** `zarvan_rendering` (3/3)
  and `zarvan_flutter` (2/2) passed on Samsung SM-S731B (Android 17) via a
  temporary Flutter 3.50.2 runner, and `zarvan_tools` CLI integration (3/3)
  passed on macOS. Still to run: `zarvan_gameplay` platformer integration
  suite (blocked locally on offline pub auth for `share_plus`), plus browser
  and remaining desktop/iOS runs with machine-readable reports.
- [ ] **TST-005 — Finish external-consumer validation.** Generate each of the
  four templates outside the monorepo without local overrides; verify
  published Git lockfile refs, analyze/test/build, actual upgrade behavior
  and WebP/asset transformation end-to-end.
- [ ] **TST-008 — Audit conditional, skipped and flaky tests.** Collect complete
  machine-readable reports for all packages and platforms. Map every skip,
  restriction, retry, quarantine and unexplained result to its test, reason
  and replacement coverage; resolve or explicitly justify it.
- [ ] **TST-009 — Audit scripts and native tooling.** Map each command, input,
  output, side effect, cleanup and error path to a test. Confirm Python,
  JavaScript/browser, Bash/ShellCheck, Dart and native packaging checks in
  isolated fixtures and real installer runs as appropriate.
- [ ] **TST-010 — Complete the source/behavior audit.** Inspect every package's
  public contracts, implementation, tests, benchmarks, Showcase and platform
  code for untested behavior, errors, determinism, lifecycle, persistence and
  concurrency. Run representative benchmarks and investigate branch/mutation
  coverage and device-only behavior; record concrete findings and reproducing
  regressions rather than claiming success from the file inventory.
- [ ] Verify analytics durable-store ordering, crash/restart recovery, and
  server event-ID deduplication / retry semantics with actual failure cases.
- [ ] Audit dependency usage and public/API ownership using real call sites:
  Core authoring versus runtime operations, generic Flutter helpers, and
  idle wave-combat versus general platformer logic. Verify direct dependencies,
  acyclic ownership, consumer imports, external template compatibility and
  docs/test registration. Preserve the current nine-package structure; only
  consider further extraction when an independent consumer and actual
  boundary defect justify it and the owner authorizes it.

## Engine publication (requires authorization)

- [ ] Prepare and verify pub.dev release readiness for all nine packages:
  validate metadata, dry-run publication in dependency order, plan consistent
  version dependencies and self-referencing Git ref migration, and validate
  generated external consumers. Do not remove `publish_to: none`, publish,
  tag or push a release until explicitly authorized. Follow the
  [engine release checklist](docs/engine-releasing.md).

## Shaer consumer-game QA (separate project)

These issues belong to the Shaer game, not automatically to the ZARVAN engine.
Verify against that consumer project and its target devices before touching
engine code. Their completion is not established by this repository.

- [ ] Visually review the Endless and Race game screens, lives, and the
  continue-with-ad offer.
- [ ] Investigate the 120 Hz device running at 115–120 fps despite
  `maxFps: 60`; confirm battery-friendly 60 fps behavior on-device.
- [ ] Fix long four-line poems overlapping the lower-left blossom when
  reproduced.
- [ ] Re-measure first-open and back-navigation lag in the poet dialog.
- [ ] Verify the armed-hint gold glow and author-label guard on-device.
- [ ] Review accessibility: larger poem-text option and contrast of
  cream-on-lapis labels.
- [ ] Check Persian digits and RTL layout on every screen.
