# Changelog

## Unreleased

- Add `AdaptiveResolutionScaler` to `zarvan_core` (pure Dart EMA-based
  offscreen shader resolution scaler that ignores spikes above `maxSampleMs`)
  along with opt-in `GameConfig.adaptiveShaderResolution` (`false` by default)
  and `GameConfig.adaptiveShaderMinScale` (`0.65` by default) in
  `zarvan_flutter`, with unit tests and JSON serialization coverage.

- Harden Studio's language-server and debugger transport lifecycle: reject
  malformed or disconnected connections, release input subscriptions, time out
  unanswered language requests, and ignore replies after disposal. Add protocol
  regression tests, an explicit minimum-SDK test job, macOS subprocess tests,
  and actionable CI test failure diagnostics.

- Optimize sprite/shape batching in `EngineView` (dual-slot untinted/tinted
  `_ZSpriteBatchGroup` cache, post-cull z-group lookup, shared `Paint()`,
  consecutive single-image `drawRawAtlas` coalescing, chunked `ui.Vertices`
  caching on `_ShapeBucket` with `asUint32List` bit-level fingerprinting, and
  `_maxVertsPerChunk = 65532` — verified on Samsung SM S731B, 141-case Profile
  AOT suite — **`52 / 83` `144 FPS Lock`**):
  - `unity2d.rts_army.20k_units_selection`: `120 → 144 FPS Lock` (UI P95 `8.07 → 6.74 ms`).
  - `algo.render.fixed_step_interp.20k`: `60 → 144 FPS Lock` (UI P95 `4.89 → 4.42 ms`, GPU P95 `3.17 → 1.95 ms`).
  - `mobile.render.day_night_flicker_tint`: `60 → 144 FPS Lock` (GPU P95 `9.22 → 3.04 ms`).
  - `mobile.stress.alpha_overdraw.10x_fullscreen`: `60 → 144 FPS Lock` (GPU P95 `11.18 → 2.67 ms`).
  - `mobile.stress.shader_fx_multi.postfx_chain`: `60 → 144 FPS Lock` (GPU P95 `7.60 → 2.93 ms`).
  - `unity2d.shapes_100k_mixed`: `30 → 60 FPS` (UI median `18.55 → 8.70 ms`, `-53.1%`; GPU P95 `12.96 → 7.61 ms`, `-41.3%`).
  - `mobile.ultra.shapes_150k_mixed`: UI median `35.57 → 20.34 ms` (`-42.8%`), UI P95 `38.89 → 22.51 ms` (`-42.1%`), GPU P95 `90.16 → 83.56 ms`.
  - `mobile.ultra.shape_hell.45k_mixed`: UI median `7.55 → 4.03 ms` (`-46.6%`), GPU P95 `7.86 → 4.80 ms` (`-38.9%`).
  - `algo.render.vertex_throughput.80k_tris`: UI median `6.62 → 4.26 ms` (`-35.6%`).

- Streamline `_collectSpriteItems` to a single pass (`_ZSpriteBatchGroup`),
  tighten 6-segment circle/ring LOD (`r <= 4.5`), and reuse `_expiredScratch`
  in `ParticleSystem._age` (verified on Samsung SM S731B, 141-case Profile AOT
  suite — **`47 / 83` `144 FPS Lock`**):
  - `mobile.ultra.sprites.75k`: `30 → 144 FPS Lock` (UI `11.96 → 5.89 ms`, `-50.8%`).
  - `algo.render.frustum_cull.50k_98pct`: `60 → 144 FPS Lock` (UI `7.57 → 3.98 ms`, `-47.4%`).
  - `mobile.ultra.sprites.150k_mixed_z`: UI `29.58 → 16.30 ms` (`-44.9%`).
  - `unity2d.sprites_250k_static`: `0 → 30 FPS` (UI `34.86 → 20.64 ms`, `-40.8%`).
  - `mobile.ultra.sprites.150k`: `30 → 60 FPS` (UI `23.54 → 13.98 ms`, `-40.6%`).
  - `unity2d.sprites_250k_moving`: `0 → 30 FPS` (UI `36.60 → 23.43 ms`, `-36.0%`).
  - `mobile.stress.lighting_64_halfres`: **`144 FPS Lock`** (UI `3.98 ms`, GPU `2.20 ms`, `0/60` jank).
  - `algo.render.frame_pacing_soak.180f`: **`144 FPS Lock`** (UI `4.09 ms`, GPU `0.65 ms`, `0/240` jank).
  - `mobile.ultra.shapes_150k_mixed`: GPU `108.26 → 88.41 ms` (`-18.3%`), UI `38.67 → 35.57 ms` (`-8.0%`).

- Add binary snapshot/delta codecs, particle/GPU-light pooling, shape LOD, and
  extended 141-case SM S731B benchmarks (`42 / 83` `144 FPS Lock`, `9 / 83`
  `120 FPS Lock`):
  - **Binary snapshots & saves (`zarvan_core`):** add `WorldSnapshot.toBytes()`
    / `fromBytes()`, `WorldDelta.toBytes()` / `fromBytes()`, `World.saveBytes()`
    / `loadBytes()` with an interned string table (`mobile.ecs.binary_snapshot_delta.20k`:
    **36.48 ms**, `5.7×` faster than JSON `save_load_20k` at `208.68 ms`).
    Avoid intermediate `WorldSnapshot` capture in `World.save()`, record
    allocations in `World.load()`, and full-entity re-serialization via
    `reg.store.has(id)`.
  - **Lighting (`zarvan_rendering`):** add opt-in
    `EngineView.autoHalfResLighting` (drops ambient mask to `0.5×` when > 8
    lights are active; `mobile.stress.lighting_64_halfres`: **120 FPS Lock**,
    GPU `5.11 ms`, `0/60` jank vs `23.86 ms` / `53/54` jank at full res). Pool
    `_gpuCellScratch` and inline screen-space projection in
    `_gpuLightSegmentsFor` (`mobile.brutal.lighting_64_gpu_shadows` UI
    `9.41 → 3.88 ms`).
  - **Particles & shapes (`zarvan_rendering`):** reuse force scratch lists in
    `ParticleSystem._applyForces`; pool `particleIndicesByZ` /
    `particlePositionsByZ` and inline scalar projection in
    `_collectParticleItems`; add 8-segment indexed LOD for medium circles/rings
    (`r <= 5.5`) in `_ShapeBatch` (`mobile.ultra.shape_hell.45k_mixed`:
    **120 FPS Lock**, GPU `4.14 ms`, P95 `4.26 ms`).
  - **Benchmark suite (`zarvan_flutter`):** extend warmup (`≥ 30` frames) and
    sample windows (`1.5×`), add `mobile.ecs.binary_snapshot_delta.20k`,
    `mobile.stress.lighting_64_halfres`, and `mobile.ultra.shapes_150k_mixed`
    (`docs/data/android_sm_s731b_2026-12-28.json`).

- Optimize rendering, lighting, snapshot, and broadphase hot paths (verified on
  physical Samsung SM-S731B, 138-case Flutter Profile AOT suite;
  `docs/data/android_sm_s731b_2026-12-28.json`, `144 FPS Lock`: `35 → 41 / 81`):
  - **Shapes (`zarvan_rendering`):** replace `_collectShapeItems` per-frame
    record/`Offset` allocations with pooled flat `_ShapeBucket` buffers and
    convert `_ShapeBatch` to a unified indexed vertex buffer preserving painter's
    order (circles `36 → 13` verts, rings `72 → 24`, outlined quads/diamonds
    `24 → 8`). `unity2d.shapes_100k_mixed`: `0 → 30 FPS` (UI
    `37.99 → 18.65 ms`, `-50.9%`; GPU `22.41 → 11.58 ms`, `-48.3%`);
    `mobile.ultra.shape_hell.45k_mixed`: `30 → 60 FPS` (UI `15.65 → 7.15 ms`,
    `-54.3%`; GPU `10.23 → 5.91 ms`, `-42.2%`; `dRSS +86.9 → +27.9 MB`).
  - **Sprites & interpolation (`zarvan_rendering`):** guard `_prevPositions`
    lookups in `_collectSpriteItems` and `_interpolated` when interpolation is
    inactive, and skip `_effectiveSpriteRenderScale` when LOD and scale are at
    defaults (`mobile.render.sprites.batched.n10000` GPU P95
    `1.51 → 0.89 ms`).
  - **Snapshots (`zarvan_core`):** avoid redundant outer entity/component map
    cloning in `WorldSnapshot.capture` via `_copyNestedValuesInPlace`
    (`mobile.ecs.snapshot.capture_20.n5000`: `9.207 → 7.482 ms`, `-18.7%`;
    `algo.net.snapshot_delta_roundtrip.10k`: `16.044 → 13.953 ms`, `-13.0%`).
  - **Lighting (`zarvan_rendering`):** add `EngineView.lightingResolutionScale`
    (default `1.0` for exact parity; `0.5` = 4× fewer darkness-mask pixels),
    switch `_drawGpuLight` from `drawRect` to `drawCircle` (-27% corner
    fragments), track `_lastGpuSegmentCount` to skip redundant zero-uniform
    writes, and fast-path unoccluded `segmentCount == 0` GPU lights to a radial
    gradient (`mobile.render.lighting.gpu_shadows_8` UI `2.13 → 1.84 ms`, GPU
    `2.33 → 2.12 ms`; `mobile.brutal.lighting_64_gpu_shadows` GPU
    `29.67 → 27.85 ms`).
  - **Broadphase (`zarvan_physics`):** replace `List<List<EntityId>>` buckets
    in `SpatialHash` with flat `Int32List` intrusive linked lists for O(1)
    `clear()` and zero per-cell heap allocations
    (`algo.physics.broadphase_hash.100k`: `22.954 → 17.195 ms`, `-25.1%`;
    `mobile.stress.physics_isolate_broadphase.50k`: `12.368 → 9.890 ms`,
    `-20.0%`; `mobile.physics.collision.dense.n5000`: `1.041 → 0.826 ms`,
    `-20.7%`; `mobile.ultra.physics_cpu.150k_bodies`: `233.175 → 195.612 ms`,
    `-16.1%`).

- Migrate `showcase_web` (`main.dart`, `showcase_audio.dart`,
  `showcase_agent_bridge.dart`) from legacy `dart:html` / `dart:js_util` /
  `dart:web_audio` to `package:web` + `dart:js_interop` for clean WebAssembly
  compatibility.

- Add `O(1)` `Int8List(256)` lookup table for `autotileBlob47Index`, zero-copy
  `BinaryWriter.toBytesView()`, and reusable `ClipShape` list/map buffers in
  `EngineView`.

- Optimize `NavMesh2D.findPath` with a deterministic binary min-heap and add
  `maxNeighborDist` early-out pruning to `computeRvoVelocity` in `zarvan_physics`.
- Add safe P3 pure-Dart foundations:
  - `BinaryWriter` / `BinaryReader` compact little-endian codec in
    `zarvan_core` (`binary_codec.dart`).
  - `EaseCurve`, `FloatKeyframe`, `FloatKeyframeTrack`, and `TransformTrack`
    in `zarvan_rendering` (`keyframe_track.dart`).
  - `MusicStem` and `StemMixer` (beat-quantized transitions over `BeatClock`)
    in `zarvan_flutter` (`stem_mixer.dart`).

- Optimize P2 rendering and physics hot paths (verified on Samsung SM-S731B,
  138-case Profile suite):
  - Cache `ImageShader`, identity matrix, and scratch `Path` in `paintShape`
    (`mobile.p2.bezier_textured_shapes.100`: median `0.276 → 0.168 ms`,
    mean `9.723 → 0.205 ms`, P95 `42.897 → 0.336 ms`, `-99.2%`).
  - Cache world-space segments in `LightOccluder2D.toWorldSegments`
    (`mobile.p2.light_occluders_material.64`: median `0.022 → 0.018 ms`,
    mean `0.328 → 0.021 ms`, P95 `0.085 → 0.020 ms`, `-76.5%`).
  - Replace `List.removeAt(0)` with an `O(1)` ring-buffer write index
    (`trailWriteIndex`) for `Particle` trails
    (`mobile.p2.particles_ramps_trails.500`: median `0.049 → 0.039 ms`, `-20.4%`).
  - Reuse pooled `_jobIds`/`_jobPositions` arrays in `CollisionSystem` and
    `_activeManifoldKeys` set in `RigidBodyWorld2D`.
- Add agent-friendly automation bridge (`window.zarvanShowcase`), synced DOM
  state (`#zarvan-showcase-state` + `data-zarvan-*`), and URL deep-link params
  to `showcase_web`.
- Add all 8 P2 benchmarks (`mobile.p2.*`) to `mobile_profile_benchmark.dart`.

- Add P2 Batch C lighting & sprite material contracts in `zarvan_rendering`:
  - Added `LightKind` (`point`, `cone`, `directional`), `directionX`/`directionY`,
    `specularIntensity`, `specularAtlasId`, `penumbraWidth`, and
    `LightOccluder2D` in `light2d.dart`.
  - Added `SpriteMaterial` component (`shaderAssetId`, ordered float uniforms,
    `specularAtlasId`, `blendModeName`, `applyUniforms`) in
    `sprite_material.dart`.

- Add P2 Batch B rendering & tilemap features:
  - Added `ShapeKind.cubicBezier`, `ShapeKind.texturedPolygon`, `Shape.uvs`,
    `Shape.textureAssetId`, and optional `texture` support in `paintShape`.
  - Added `autotileBitmask8`, `autotileBlob47Index`, `encodeTileAlternative`/
    `decodeTileAlternative`, `TileMapLayout`, `tileToWorldCoords`, and
    `worldToTileCoords` in `autotile.dart`.
  - Added `colorRamp`/`resolvedColorArgb`, `textureAssetId`/`textureRegion`,
    breadcrumb trails (`trailEnabled`/`trailLength`/`trailPoints`), and
    `subEmitterOnDeath` in `Particle`, `ParticleEmitter`, and `ParticleSystem`.

- Add P2 Batch A physics/AI features in `zarvan_physics`:
  - Extended `JointKind` (`hinge`, `prismatic`, `weld`, `wheel`, `gear`,
    `pulley`) with limits, motors, ratios, and pulley lengths.
  - Added `VerletRopeSystem`, `ForceFieldComponent`, and `ForceFieldSystem`.
  - Added `NavMesh2D` (polygon A*, off-mesh links, dynamic obstacle toggles)
    and deterministic `computeRvoVelocity` multi-agent avoidance.
  - Added opt-in `usePackedBroadphaseJob` / `packedJobThreshold` execution
    path in `CollisionSystem`.

- Wire `SnapshotExtension` into `WorldSnapshot` and `RollbackSession` in
  `zarvan_core`, and add `RigidBodyWorldSnapshotExtension` in `zarvan_physics`
  for deterministic rollback/resync of `RigidBodyWorld2D`.
- Extend `EngineView.ySort` ordering to `Text`, `HudBar`, `ShaderEffect`,
  `NineSliceSprite`, and `AnimationTransition` draw items.
- Implement live `EngineView` draw paths for `ClipShape` polygons
  (`clipShapeToPath`), per-entity scoped masks (`targetEntityId`), and
  alpha-texture masks (`maskTextureAssetId`).

- Add an inline Dart debugger with project-wide persistent breakpoints,
  source navigation, stepping, variable inspection, launch and attach.

- Stop Studio-owned command descendants when cancelling project creation,
  terminal commands, package retrieval and project runs.

- Refresh Studio with a graphite and violet desktop theme, bundled typography,
  project cover cards, and a shared level workspace header with Preview and Run.

- Benchmark direct `ImageFilter.shader` against `ShaderPostProcessed` (1.6 MP snapshot cap) on Android Impeller Vulkan (Samsung SM-S731B, Flutter 3.50.2). Direct `ImageFilter.shader` ran 1.4×–2.4× slower (raster jumped from < 1 ms to 10–14 ms), so the existing snapshot route is retained; update EN/FA post-processing docs, raw benchmark JSON, and `TODO.md`.
- Verify `zarvan_rendering` (3/3) and `zarvan_flutter` (2/2) integration suites on Samsung SM-S731B (Android 17) and `zarvan_tools` CLI integration (3/3) on macOS.

- Skip sorting already ordered draw items and reuse sprite source radii for consecutive atlas regions. Add rendering benchmarks and regression tests.

- Visit selected live IDs directly for sparse snapshots while preserving insertion order.
- Report recycled IDs as removals and replacements in delta exports, and start a full baseline when switching worlds.

- Add opt-in adaptive entity synchronization, filtered agent snapshots,
  VM allocation profiling and engine ticker activity diagnostics.

- Skip the live-entity membership scan for stable delta exports and reuse
  mirrored sprite buffers across frames. Add observation and rendering
  benchmarks with an opt-in performance regression gate.

- Spatially filter large sparse conveyor and teleporter workloads while
  preserving dense visitation order and scan fallbacks.

- Add toolchain locks, profiling, reproducibility checks, provenance and Dart
  SBOM reports, watch mode, trusted plugins, remote caching and workers,
  signing and device hooks, and release promotion and rollback.

- Add build profiles, versioned plugin aliases, lifecycle hooks, conditions, matrices, quality gates, packaging, notifications and opt-in deployment handlers.

- Stream periodic heartbeats during silent Flutter builds and add `zarvan build --verbose` to forward Flutter diagnostic output.

- Add a loopback build service for trusted projects and a Studio panel for
  live events, cancellation, history and verified file downloads.
- Terminate build process trees on cancellation, check Flutter SDK constraints
  in preflight and classify package authentication and disk-space failures.
- Add a disposable real-game build benchmark and cross-platform pipeline CI.

- Show clickable JSON Pointer breadcrumbs in the Studio editor status bar.

- Add **Go to JSON Pointer** in Studio to navigate directly to a JSON value,
  with feedback for invalid or missing paths.

- Add Studio's **Copy JSON Pointer** action for nested JSON properties and
  array elements, including RFC 6901 escaping.

- Validate JSON syntax while editing in Studio, with inline errors and
  navigable problem locations.

- Highlight JSON syntax and search matches in Studio, and add a live property
  outline for navigating nested JSON documents.

- Add a Dart script dependency view with import, export and part links, and
  format and validate ordinary JSON documents in the Studio editor.
- Isolate temporary files for atomic saves and support recovery snapshots for
  deeply nested project paths.

- Use the selected Flutter SDK and project FVM installation for Studio's Dart
  language server, including Windows executable discovery. Release the server
  process after failed initialization or shutdown.
- Preserve Unicode across terminal output chunks and limit retained terminal
  transcripts to 256 Ki UTF-16 code units.

- Add interactive build progress and line-oriented console records with
  terminal detection, ASCII and color controls across build commands.
- Add `zarvan build <platform> --offline` to resolve Flutter dependencies
  from the local cache through the logged build pipeline.

- Trace Flutter dependency resolution, compilation, installation and signed
  releases in one build run. Add the `zarvan.flutter` step and agent
  `game.build` operation with structured events and persisted history.

- Add agent build plans, preflight, structured diagnostics, historical estimates,
  verified resume and run comparison. Support toolchain-aware cache keys,
  resource capacities, incremental asset packs and trusted shared filesystem
  caches, with a cold/warm build benchmark.

- Build games with `zarvan build <platform>`, including optional pipeline preparation and a configurable default target.

- Ship scoped variable authoring in Studio with typed definitions, reusable
  entity templates, rules, signals, configurable hooks and live inspection.
  Game values persist across scenes and saves, and scene and entity values
  restore from snapshots. Agent operations support discovery and atomic batches.

- Audit all tracked Markdown documents against current code and tests; move
  overlooked proposed RTS research, post-FX, build cancellation and Studio
  debugging work into the canonical `TODO.md`. Correct stale transport,
  authentication and multi-cell footprint documentation in both languages and
  the Studio offline copies.

- Consolidate open repository work into the single `TODO.md` backlog. Remove
  retired planning/audit files and completed checklist entries; retain genuine
  verification gaps, fix documentation links, and regenerate the Agent inventory.

- Require complete repository-agent navigation: a mechanics and systems map,
  generated per-package inventory of every tracked path (including tests and
  docs), and an always-on CI drift check. Keep Claude, Codex, Gemini, and the
  bilingual agent guides synchronized without conflating file inventory or
  runtime test coverage.

- Add opt-in sprite raster quality controls to `GameConfig` and `EngineView`:
  `spriteRenderScale` and automatic world-space sprite LOD. Keep near-viewport
  layers at authored size so fitted full-screen backgrounds do not collapse or
  expose empty borders when LOD is enabled.

- Extend `zarvan_flutter`'s `SplashConfig` with full-screen background artwork,
  content alignment, configurable progress-track colors and dimensions, and an
  optional percentage label and app-version line for branded loading screens;
  fade the initial loading screen smoothly into the first scene.

- Deliver safe P2-B performance optimizations across rendering, physics, gameplay,
  and core serialization (bringing cumulative P0 → P2 Desktop AOT CPU improvement
  across 106 common benchmarks to **-68.0% / 3.12× faster**):
  - `EngineView` (`zarvan_rendering`): batch visible uniform-scale `TileMap` atlas
    tiles per layer via `_SpriteBatchPool` + `canvas.drawRawAtlas` (`TileMap 128x128`
    uncached CPU paint: 0.282 ms → **0.102 ms, -63.8% / 2.76× faster**, outperforming
    `StaticTileMapCache` at 0.161 ms).
  - `TeleporterSystem`, `ConveyorZoneSystem`, `JointSystem`, `PushableSystem`
    (`zarvan_physics`) and `FactoryPartSpawnerSystem`/`FactoryPartRoutingSystem`
    (`zarvan_gameplay`): eliminated per-tick temporary list/map allocations and
    hoisted invariant loop lookups (`PushableSystem` 50×2,000: 0.707 ms → **0.599 ms**,
    **-40.3%** vs P0; `Factory` 1,000 parts: **0.070 ms/tick**).
  - `WorldDeltaExporter` (`zarvan_core`): added opt-in incremental JSON exporter
    with `dirtyEntities` fast path and `World.applyPatch`-compatible output (10,000
    entities, 5% dirty: 24.203 ms / 1.39 MB → **1.200 ms / 70 KB, -95.0% / 20.2× faster**).
  - `PackedBroadphaseJob` (`zarvan_physics`): added `TransferableTypedData`-backed
    broadphase job alongside `CollisionBroadphaseJob` with identical deterministic
    pair ordering (`n=5,000`, 76,835 pairs over `JobSystem`: 10.863 ms → **2.081 ms,
    -80.8% / 5.22× faster**).

- Deliver safe P2 performance optimizations across physics, concurrency, and rendering
  (bringing cumulative P0 → P2 CPU improvement to **-67.6% / 3.08× faster** on macOS
  M1 Pro AOT and **-82.6% / 5.76× faster** on Android SM-S731B Profile AOT):
  - `SpatialHash` (`zarvan_physics`): iterate parallel `_activeKeys`/`_activeBuckets`
    without `MapEntry` allocations, precompute `_invCellSize`, and use constant
    neighbor key offsets (`SpatialHash` 10k: **-32.3%**; dense 5k collision on
    Android: **-34.1%**; mixed-radius 2k on Android: **44.46 ms → 1.38 ms, 32.2× faster**).
  - `raycastEntities` (`zarvan_physics`): defer `sqrt` and allocate `RaycastHit`
    once per ray (`10k` entities: **-18.5%**).
  - `JobSystem` (`zarvan_core`): reuse one persistent `ReceivePort` per pool
    instead of creating/closing a `ReceivePort` per dispatch (`PathfindingJob`
    batch=32 on 4 workers: **-37.1%** on top of P1).
  - `EngineView` (`zarvan_rendering`): pool `_SpriteBatch` typed buffers across
    frames (`_SpriteBatchPool`) and batch dot particles via `drawRawAtlas`
    instead of `drawAtlas` (5k culled sprites CPU paint **-43.8%**; 10k sprites
    Android paint **-31.1%**; 50 particle emitters Android paint **-23%** vs P0).

- Deliver P1 performance optimizations across ECS, physics, snapshots, and rendering
  (cutting total CPU benchmark time by **65.3% / 2.88×** on macOS M1 Pro AOT and
  **83.5% / 6.08×** on Android SM-S731B Profile AOT):
  - `CollisionSystem` (`zarvan_physics`): added deterministic two-tier broad-phase
    for mixed-radius colliders (`1x r=200 + 2,000x r=4`: 42.43 ms → 1.64 ms AOT,
    **26.0× faster**; 44.46 ms → 1.87 ms Android, **23.7× faster**).
  - `PathfindingJob` (`zarvan_physics`): replaced $O(V^2)$ linear frontier scan with
    a deterministic `(f, tileKey)` binary min-heap and flat typed arrays (128×128:
    31.10 ms → 1.64 ms AOT, **18.9× faster**; 29.02 ms → 1.68 ms Android, **17.3× faster**).
  - `ComponentRegistry` & `World.destroy` (`zarvan_core`): made `ArchetypeManager`
    truly lazy with pending-entity sync and skipped empty stores during destroy and
    serialization (10k spawn+destroy: 24.37 ms → 3.51 ms AOT, **6.9× faster**;
    30.24 ms → 3.70 ms Android, **8.2× faster**).
  - `WorldSnapshot` (`zarvan_core`): replaced double `jsonDecode(jsonEncode)` and
    key-sorted stringification with direct structural deep copy and equality (5k
    restore: 28.76 ms → 4.30 ms AOT, **6.7× faster**; 27.46 ms → 3.83 ms Android,
    **7.2× faster**).
  - `WorldView` (`zarvan_core`): replaced `sync*` generators in `entitiesWith`,
    `entitiesWithAll`, and `entitiesWithinRadius` with direct iterators (10k:
    0.363 ms → 0.009 ms AOT, **40.3× faster**).
  - `EngineView` & shaders (`zarvan_rendering`): reused collected light render info
    across `paint()` and `_drawLighting()` (8-light 48-ray CPU shadows on Android:
    UI median 2.32 ms → 1.32 ms, **-43%**), disposed `_combinedTextureCache` and
    `Picture`, and eliminated multi-return `main()` Windows shader warnings in
    `orb.frag`, `post_fx.frag`, `normal_mapping.frag`, and `normal_mapping_combined.frag`.

- Establish P0 performance engineering and benchmark infrastructure:
  - Added pure-Dart, `dart:io`-free benchmark harness (`package:zarvan_core/benchmark.dart`)
    with `BenchmarkStats` (mean/median/min/max/p95/p99/stdDev/ops-per-sec),
    `FrameBudget` (30/60/90/120/144 FPS), `BenchmarkEnvironment`, JSON/CSV/Markdown
    exporters, and `BenchmarkComparator` with configurable regression thresholds.
  - Extended `WorldProfiler` (reused `Stopwatch` instances, optional `trackComponentCounts`,
    `recordQuery`/`queryReport`, `recordMetric`, `stepPercentiles`), `FrameStats.toJson`,
    and `FrameTimingMonitor.toJson`.
  - Added reproducible benchmark suites for ECS (up to 1,000,000 entities), physics,
    memory/data-layout, isolate concurrency, rendering stress scenes, and all 6
    real-world gameplay workloads, plus P0-I determinism regression tests in
    `zarvan_core` and `zarvan_physics`.
  - Added unified runner (`tool/run_benchmarks.py`, supporting `--mode=smoke|full`,
    `--aot`, and `--compare`), CI workflow (`.github/workflows/benchmarks.yml`),
    machine-readable baseline datasets (`docs/data/p0_baseline_*.json`), and
    bilingual baseline documentation (`docs/performance-baseline.md`,
    `docs/fa/performance-baseline.md`).

- Correct API documentation references across rendering, physics, Flutter, Tools,
  Gameplay and Studio, and require zero Dartdoc warnings before publication.
  Contributor validation commands now match the unified site builder and CI.

- CI requires API documentation for all nine packages before Pages publication,
  uses a compatible newer Flutter SDK for Gameplay and Studio, runs the real
  WebP tests with `cwebp`, registers Core's regression tag, and explicitly
  delegates incremental macOS assembly to Flutter.

- Build targets select prerequisite closures, forced reruns bypass downstream
  cached results, and `--no-cache` disables reads and writes for a run.

- Embedded build hosts can opt into retained file and directory artifacts
  with integrity-checked export from a local store.

- Build history can be read from persisted JSONL through a public API and
  `zarvan build --history`, with run summaries, step state and artifact metadata.

- Build graph inspection and `zarvan build --dry-run` report validated
  dependencies, resolved policies and possible resource-aware parallel batches.

- Build events now carry a versioned JSON protocol, per-run sequence numbers
  and typed artifact references, with a reader compatible with legacy logs.

- Web asset verification and decompression use browser workers when supported,
  with bounded decoded output, limited concurrency and inline fallback.

- Runtime input contexts switch keyboard and gamepad bindings between modes,
  preserve per-mode remaps and clear stale pressed/axis state on activation.

- Build executors expose a versioned capability report through the runner API
  and `zarvan build --capabilities`, without loading or running a pipeline.

- The standalone build CLI forwards interrupt and termination signals into
  pipeline cancellation and flushes run events before returning code 130.

- Build steps support opt-in retries with a fixed delay, per-attempt deadlines
  and cancellation-aware waiting while retaining exclusive resources.

- Build steps support cooperative execution deadlines, retaining resource locks
  until timed-out handlers settle and honoring normal failure policy.

- Build pipeline hosts can request cooperative cancellation, block pending
  work and terminate a command step's direct child before releasing resources.

- Build pipeline steps support named, run-scoped exclusive resources while
  unrelated ready steps continue in parallel.

- Remote scene archives now support last-owner release, cancellation cleanup
  and opt-in GameRunner ownership for fresh custom bundle views.

- Local scene asset archives now release on the last scene owner's exit,
  while suspended scenes, overlays and preload-all keep their archives.

- Local asset pack views share preload retention, retry failed archive opens,
  support explicit release, and check cancellation between pack reads.

- Remote HTTP full-pack fallback buffers are released after active pack reads,
  including failed downloads, so retries use fresh responses.

- Remote asset pack clients retain only in-flight chunk requests and expose
  explicit archive release while preserving verified cached chunks.

- Remote asset bundles track concurrent scene preparations independently,
  report cached-pack progress, and support cooperative cancellation and release.

- Added `make build` and `make run` shortcuts for local Studio development.

- Studio reduces external-file polling in inactive windows and checks immediately
  on resume, without changing autosave or conflict resolution.

- Studio reuses unchanged preview textures on restart and shares concurrent
  project asset scans, while explicit refreshes and failed reads remain retryable.

- Studio canvas reads entity positions directly and reuses tile-layer paints,
  avoiding repeated geometry parsing and per-tile paint allocation.

- Studio suspends inactive document and package-page tickers and pauses hidden
  embedded previews while retaining the editor state.
- Studio caches unchanged level-file classifications using file metadata,
  avoiding repeated JSON reads and decoding during workspace rebuilds.

- Studio preview profiler refreshes only its overlay on simulation ticks,
  avoiding redundant level geometry, toolbar, and engine view rebuilds.

- Completed the remaining engineering work across `zarvan_studio` (`TODO.md`
  Studio items 1–9):
  - **Engine Workspace, Docs & Localization:** Fixed duplicate widget keys and
    dependency chips in `EngineWorkspaceScreen`, added the `Factory puzzle`
    module and missing localizations, synced `assets/studio_docs/` and
    `index.json` (fixing Physics, Rendering, and Factory Puzzle doc links and
    removing stale orphan entries), corrected article LTR/RTL directionality in
    `DocumentationScreen` and JSON editors, fixed right-pane RTL collapse/expand
    arrows in `LevelScreen`, and cleaned up method-channel disposal in
    `StudioHomeScreen`.
  - **Project-Creation Wizard:** Re-reads `StudioToolPaths` on every creation
    attempt so Settings updates take effect immediately on retry, added upfront
    ZARVAN CLI + Flutter SDK preflight checks (`inspectCreateProjectTools`) with
    direct tool-settings navigation, and added dedicated Flutter SDK missing
    guidance.
  - **Unified Navigation:** Preserves dirty buffers on in-place line jumps for
    all open text documents (not only `.dart`), enforces unsaved-page checks
    when opening atlas tabs, surfaces level external-change conflicts in tabs,
    file tree, and workspace headers, guards `Cmd/Ctrl+W` when Engine Workspace
    is active, fixes RTL Explorer resize direction, re-runs non-empty project
    searches on reopen, exposes `Create level` consistently, and resets open
    tabs when switching projects.
  - **Level Canvas Workflow:** Fixed `LevelEditor.undo()` / `redo()` selection
    synchronization with `_SelectionTransitionCommand`, added an active Tile ID
    picker for Paint Tile and Fill (`availableTileIds`), hid resize handles on
    locked and non-sprite entities, fixed min-scale resize center drift, scaled
    handle and marker hit radii with viewport zoom, respected hidden tile layers,
    reverted legend-flatten commands when cancelling a stroke via Escape,
    enabled key-repeat nudging, snapped entity drag previews, and cancelled
    aborted canvas drags cleanly.
  - **Schema-Driven Inspector & Core Schemas:** Moved the 10 Factory Puzzle
    component schemas into `zarvan_core/schemas.dart` (`allComponentSchemas`),
    rejected non-finite (`NaN`/`Infinity`) numbers in `FieldSchema` and
    `parseFieldText`, fixed optional-field Set/Clear buttons passing the display
    label instead of the schema field name, fixed dynamic-map entry
    initialization in `_StructuredFieldDialog`, validated `setFields` against
    merged sibling values, cleared stale field errors on entity change, and
    keyed text rows by entity identity.
  - **Preview Fidelity & Extensions:** Registered physics, idle, wave-combat,
    and factory-puzzle components in `PreviewWorld.of`, added
    `PreviewRuntimeSettings.installDefaultPlatformerSystems` opt-out, loaded
    `GameConfig` packed atlases in `PreviewView`, cleared `InputController`
    actions on focus/background loss, validated plugin `fieldSchemas` eagerly
    in `StudioPlugins.register`, and exposed `projectRoot` and `atlasRegions` on
    `FieldEditorContext`.
  - **Unified Diagnostics & Lifecycle/Recovery:** Expanded `checkAssetReferences`
    to all sprite/atlas components, fixed `fieldNamedByLevelIssue` for nested
    list/object paths and asset fields, wired `ValidationPanel` clicks to focus
    and scroll Inspector fields, cached parsed diagnostics and
    `package_config.json`, added Xcode/linker/CocoaPods/Pub/`.kts` and `flutter:`
    prefix diagnostic parsing, prevented discarded/reloaded tabs from
    resurrecting recovery drafts on dispose, added pre-write disk-stamp conflict
    checks to `LevelScreen._save()`, unified `LevelSaver` onto
    `writeTextAtomically`, guarded unreadable/malformed files in
    `GraphCanvasScreen`/`CodeEditorScreen`, passed `projectRoot` to nested
    graphs, added Reload/Overwrite conflict recovery banners to
    `DatabaseEditorScreen`, and made `PlayTest` snapshot writes atomic with
    explicit `dispose()`.

- Expanded `zarvan_gameplay` factory puzzles with timed glitches, seeded glitch
  scheduling, repair actions, surge windows, belt speed effects, scrap bonuses,
  between-wave upgrades, focused behavior tests, and an English/Persian
  gameplay guide.

- Added the `zarvan_gameplay/factory_puzzle.dart` feature library with
  serializable conveyor nodes, route switches, timed part spawning, robot
  recipes, wave scoring state, typed events, and ordered routing/assembly
  systems for casual factory-puzzle games.
- Added `zarvan build-flutter` and `zarvan build-install` for streamed Flutter
  builds across engine packages and game projects; CI now routes compiled web
  and desktop targets through the CLI.
- Updated the Showcase to import text components through the public Flutter
  package API, fixing the docs deployment after the package migration.
- Consolidated the Studio UI toolkit, extension contracts, and Ads setup page
  into `zarvan_studio`. `zarvan_ads` remains an optional runtime integration.
- Updated package maps, API references, bundled Studio help, and both website
  languages to reflect the 16-package tree after the Studio consolidation.
- Shared desktop tooltips now use a high-contrast inverse background, bold
  text, and consistent spacing, width, and display timing.
- The Create Project error panel now opens CLI and Flutter path settings directly,
  keeping the wizard open so a corrected tool path can be retried immediately.
- Project generation can now be stopped from its wizard; the CLI process is reaped
  while partial project files remain available for deliberate cleanup.
- Build diagnostics now link MSBuild/Roslyn errors in C#, F#, and Visual Basic
  source files to their reported line and column.
- The open-documents menu can close other tabs or the whole set, with one
  confirmation that lists dirty documents before discarding their edits.
- The Dart editor now selects syntax colors for the active light or dark theme,
  and its text starts at the top edge aligned with the line-number gutter.
  The gutter marks diagnostic lines and exposes the finding on hover; the code
  surface keeps its line numbers on the left in RTL layouts.
  Project-name completions now scan in a background isolate instead of delaying
  the first editor frame. Code tabs in one project now share one Dart analysis
  server and release their open-file state when each document closes. If the
  analyzer exits, pending requests finish with an error and the editor returns
  to local completions instead of presenting a connected status indefinitely.
  Analyzer failures now leave the Analyze action usable, and format-on-save only
  runs for Dart files; a formatting failure no longer blocks saving the source.
  Cross-file rename and quick-fix edits now check open-document versions, keep
  the current buffer unchanged when confirmation is cancelled, and roll back
  earlier writes if a later file cannot be updated.
  Go-to-definition and reference navigation now activate existing project
  document tabs and move their caret without remounting or discarding a dirty
  code buffer.
  Code navigation also includes a localized Go to Line dialog, reachable from
  the cursor status and Cmd/Ctrl+G; Persian and Arabic numerals are accepted.
  The code editor now has visible Undo/Redo controls backed by Flutter's edit
  history, including changes made by format and refactor operations.
  Its toolbar now collapses secondary actions into a localized menu in compact
  windows and keeps Save, Undo, and Redo accessible.
  Project-wide refactors now synchronize clean open code tabs and their disk
  baselines after related-file writes; dirty or conflicted buffers are protected.
  Build diagnostics now retain CMake's multiline error details and link errors
  and warnings back to the reported `CMakeLists.txt` or `.cmake` line.

- The code editor now has a dedicated IDE workspace with file breadcrumbs,
  visible save and analysis actions, document state, a persistent Outline
  sidebar, and a status bar for analyzer state, diagnostics, selection, cursor,
  language, and encoding. The Outline can stay open beside the editor while
  navigating symbols.
  Its Problems/References/Quick Fixes dock can now be resized and closed without
  discarding its results.

- Level Editor now indexes project assets in a background isolate, keeping the
  canvas responsive while sprite and prefab references are discovered. Loading
  and indexing errors are shown in the Scene/Assets rail.

- Remaining asset-browser, image-preview, profiler, and problem-source labels
  now follow the selected English or Persian Studio language. The code editor's
  unsaved-file prompt and structured boolean labels use the shared translated
  messages as well.
- The shared diagnostic dialog sizes itself to the current project window so
  source-linked errors remain usable in compact layouts.
- The Persian catalog now covers the remaining Home/create-project, Git, and
  level-canvas action labels instead of falling back to English.

- The Sprite picker now localizes its empty state and atlas-loading errors in
  English and Persian, handles empty atlases, and releases stale image loads.

- The Create Project wizard now lets you set the reverse-domain organization ID
  used for generated mobile package identifiers.
- The level workspace now uses a shared 8-pixel outer inset and 8-pixel pane
  gaps, with consistent 8-pixel frame corners and a slightly wider dock gap.
- Inspector component sections now use readable component titles and compact,
  softly filled headers that separate their fields visually.
- Inspector field labels now format engine identifiers into readable names,
  including common acronyms such as ID, HUD, and JSON.
- The level editor zoom percentage now opens direct zoom presets, matching the
  canvas navigation controls in the workspace reference.
- Graph and Clip workspaces now use the same 8-pixel frame corners as the Level
  Editor. Graph canvas zoom now offers the same direct percentage presets.
- Code Editor frames now match the shared 8-pixel corners, and its auxiliary
  dock takes less height so the code surface retains more room.
- The shared desktop surface renderer now draws its border at the same 8-pixel
  radius used by editor workspaces, so the frame geometry is consistent.
- The project toolbar now shows inline search on the Explorer and keeps a compact
  Search action while editing documents, leaving more room for their path and state.
- Sprite components in the Inspector now show a crisp atlas-region thumbnail beside
  the selected region and a direct picker control.
- Choosing a sprite now updates its atlas and region together as one undoable edit.
- Sprite atlas and region IDs now use the picker instead of duplicate free-text fields.
- Inspector headings now use Transform and Collision labels for their engine
  components, with Persian translations.
- The Engine workspace now centers its package catalogue within a 1480-pixel
  content frame, uses compact four-column grids on wide windows, and switches
  between dependency, checks, and run/build panels instead of stacking them.
  Package groups and package-owned pages now start collapsed so the catalogue
  opens as a compact set of browsable sections.
  Content-check counts now load once and refresh with the project checks instead
  of rescanning level and graph paths on every rebuild. Asset indexing and
  project audits now run in isolates; the Assets panel reuses its index until
  the project files are refreshed, and the Problems panel scans on open or when
  refreshed instead of rescanning during every rebuild.
- The Bootstrap updates page now localizes release verification, offline,
  download progress, and installation status messages in English and Persian.
- Project Explorer now recognizes Idle projects and offers direct access to their
  `idle_game.json`; empty level projects can open `game_config.json` or create a level.
- Optional Inspector fields now distinguish missing keys from stored `null`,
  provide undoable set/clear actions, and pass key-presence state to package
  field editors. Text inputs refresh when the selected entity changes.
- Project Explorer now centers its level catalogue within a 1320-pixel content
  frame and uses compact four-column grids on wide windows, while keeping the
  selected-level details pane alongside it.
- Engine package and project-page tiles now use the shared `zarvan_ui` catalog
  card, keeping their frame, icon, description, category, and hover treatment in
  one reusable component. Engine project cards mark setup pages while their
  owner package is missing from the project's manifest. The package-page list
  now has its own search by title, description, owner, plugin, or page ID.
- The level editor header now shows a saved, unsaved, or changed-on-disk status
  badge alongside the level breadcrumbs.
- The level editor's Run Preview action now sits in the dock header instead of
  appearing in both the main toolbar and an overlay on the preview tile.
- Build diagnostics now retain Android Gradle task failures and dependency,
  network, or exception causes even without a source location; Gradle
  build-script positions now open their project files.
- Project Explorer now reads level summaries and folder metadata asynchronously,
  caches the overview between UI updates, and refreshes it after saved level edits
  or returning from another project view. Empty projects now offer a responsive
  Create level action directly in the workspace. Its level grid now uses the
  main scroll viewport, renders cards on demand, and takes less vertical space.
- Graph Editor now uses the shared Studio surface for its canvas and resizable
  Inspector, with matching rounded frames in expanded and collapsed layouts.
  Inspector resize direction and collapse/expand arrows now follow RTL layouts.
- Project package availability and Engine dependency status now refresh when
  `pubspec.yaml` changes outside Studio, including while no document is open.
- Package pages receive a manifest-change listenable; the Ads setup page uses it
  to refresh dependency and asset setup controls in place.
- Level Editor now localizes recovery, asset, device, preview, console, grid,
  tool hints, accessibility labels, and play-test actions in English and Persian;
  its full action bar moves below the breadcrumb on narrower windows, and its
  workspace panes use a flatter, tighter layout.
- The Scene hierarchy now localizes group names, unnamed entity labels, and
  visibility/lock tooltips in Persian. Group visibility and lock changes now
  undo and redo as one scene operation without marking the level data dirty.
- Inspector Layer changes now apply to every selected renderable in one Undo
  step, report mixed selection values, and leave locked entities unchanged.
- The schema-driven Inspector now shows numeric ranges and list item-count
  limits beside fields before users edit them, in English and Persian. Structured
  list editors disable Add and Remove at their schema-defined bounds, and number
  or vector parse errors follow the selected language.
- Code, graph, and clip saves now share flushed temporary-file replacement with
  cleanup on failure. Graph Save/Export failures stay visible without clearing dirty
  state or recovery drafts; Clip save errors are localized.
- Newly opened levels now start fitted and centered in the canvas viewport, and
  mouse-wheel zoom stays anchored beneath the pointer.
- The Scene hierarchy now filters entities by name, list index, component, or
  group and keeps group-wide visibility/lock actions intact while filtering.
  Rows build lazily for larger levels.
- Code Editor now localizes code-fold accessibility labels and the empty hover
  state in Persian. Its Problems, References, Outline, Quick fixes, and Hover
  dock now separates panel navigation and content into matching rounded frames.
  The syntax editor and line-number gutter now sit inside a matching workspace
  frame.
- Database Editor now adapts its header and collection/document layout to the
  available window width, stacking navigation above the editor in compact windows;
  its actions, statuses, empty states, and dialogs now use the English/Persian catalogs.
  Collection, document, and JSON panes now use matching shared frames and
  spacing on both compact and wide layouts.
- Asset Viewer now localizes archive, entry, preview, and integrity details in
  English/Persian and rearranges list, preview, and metadata for compact windows.
  Its list, preview, and metadata panes now use matching shared frames and
  consistent spacing instead of full-height divider rails.
- Animation Clip Editor now follows the active left-to-right or right-to-left
  locale and localizes its undo and redo shortcut tooltips. The clip list,
  editing form, and preview now use matching rounded workspace frames and gaps.
- Studio Preview localizes its default movement controls and texture status.
- Scene brush prompts, command diagnostics, and level change summaries now use
  the English/Persian UI catalogs, including object-count and action labels.
- The offline Documentation reader localizes external-link errors and keeps
  Markdown tables and code blocks horizontally scrollable. Article width now
  follows the available viewport so Markdown content wraps instead of forcing
  the reader beyond its pane; its page selector preserves article space on
  medium-width windows.
- Documentation group names now follow the selected language in both desktop
  navigation and the compact page picker. Desktop navigation and the Markdown
  article now sit in separate shared frames with consistent spacing; compact
  navigation controls use their own framed header above the article.
- Generic build failures and Flutter package-resolution startup errors now use
  localized Studio messages while retaining the underlying error details.
- Project creation now localizes CLI discovery, launch, and timeout guidance
  while preserving command output and install instructions.
- The Create Project dialog now streams the latest CLI output while it creates
  a project, so long generations show activity instead of only a spinner; it
  retains the full output for creation failures.
- The level editor keeps one ZARVAN brand in the active workspace header and
  aligns its Scene/Assets split, canvas, dock, and Inspector with an even outer
  inset, consistent pane gaps, and subtly rounded matching frames, bringing the
  workspace closer to the reference layout.
- The level Inspector now localizes entity, draw-order, and structured JSON
  controls, including list and object editing states, validation messages, and
  right-to-left alignment.
- The Engine package entry now opens a registered package-owned project page
  directly when that page is available in the active game project.
- The level editor sizes its lower dock with the project window and keeps the
  preview tile from taking too much room in the Console and Events views. Dock
  resizing now respects the editor's available height and preserves canvas space.
- Level Editor header, inspector drawer, pane controls, and dock tabs now use
  direction-aware spacing in right-to-left layouts. Scene indentation, Graph and
  Code panels, Clip controls, Documentation labels, Settings actions, and database
  pagination now follow the selected direction as well.
- Package-owned project pages are grouped under collapsible package sections;
  the only package or the active package group opens automatically.
- An open package page stays mounted while its dependency is removed from the
  project manifest, keeping its unsaved state reachable until the user saves or
  explicitly leaves the page.
- A package page availability callback that throws is reported as an extension
  error and only hides that page instead of breaking the project workspace.
- Package pages can opt into appearing before their owner dependency is installed;
  the Ads page now exposes its own dependency setup guidance and can prepare the
  installation command in the project terminal. The Engine workspace also keeps
  those setup pages visible under Project tools while the dependency is missing.
  The Packages navigation marks them as Setup until the dependency is added.
- Engine and Explorer now sort contributed project pages by package and
  localized page title instead of plugin registration order.
- Shared desktop navigation and list-row selection rails now follow the active
  text direction, as do the editor palette, project rails, Markdown quote edge,
  and install action alignment.
- Scene/Assets, canvas, Inspector, and lower dock frames now use the shared
  `zarvan_ui` surface renderer so their fill, border, and corner treatment stay
  consistent with the Studio component theme.
- Project creation actions now share one menu, and the inline project search
  gives way to a dedicated search action on narrower workspace windows.
- Project Explorer now uses localized level, folder, and detail labels, with
  shared preview cards, status badges, surfaces, and metadata rows from
  `zarvan_ui`; its Open level action sits over the preview to keep the grid compact.
- Package-owned Studio pages can build localized navigation titles and
  descriptions; Ads supplies Persian labels through its own extension.
- The Ads project page localizes its heading and lays out provider settings in
  two columns on wide windows, returning to one column on compact windows.
- The Packages section now exposes page contributions whose owner package is
  declared by the project (or that opt into pre-install setup) and refreshes
  availability after manifest edits or `pub get`.
- Package-owned Studio pages can report unsaved edits; Studio protects page
  changes and project exit. The Packages section groups those pages under their
  owning package, shows each page's description and dirty state, and routes the
  configured Save shortcut to the active page's own save workflow.
- Project Explorer caches the file tree between UI updates and adds manual refresh.
- Project-wide search now debounces input and scans files in a background isolate.
- The open-project header now shows the active document path and save/conflict state.
- The open-document external-change banner now uses the English/Persian catalogs
  and includes the changed document name.
- The project terminal's diagnostic tooltip now uses a localized count label.
- Project document tabs can be switched with configurable next/previous
  shortcuts and closed with the configurable close-document shortcut.
- Document-tab close tooltips now show the active close shortcut, and atlas tabs
  use localized tooltip labels.
- Studio Preview reloads project configuration and sprite atlases each time it
  starts or resumes.
- Preview atlas files load asynchronously, and failed decodes release their resources.
- Studio extensions can provide the Preview's on-screen action controls.
- Database Editor now retains the opened path, accepts typed paths, protects
  applied and unapplied edits before replacement or exit, detects external file
  changes, and writes snapshots through a backup-protected replacement flow.
- Studio Settings now offers Save and leave, Discard and leave, or Keep editing
  when navigation is requested with unsaved preference or shortcut changes.
- Studio Settings replaces its narrow side navigation with a section picker on
  compact windows, giving the selected preferences more room.
- Studio preference writes now stage and flush a temporary file before replacing
  the settings file, and recover the last backup if a previous write was interrupted.
- The standalone Studio now exposes the package-owned Ads settings page in every
  project; it provides dependency and `.env` setup guidance when Ads is not
  configured. Package settings use the shared `zarvan_ui` components.
- Ads settings detect external `.env` changes, offer reload before saving, and
  replace the file through a temporary file with backup recovery.
- The Engine workspace now uses a responsive, searchable package grid and keeps
  dependency, validation, and build controls under one expandable section.
- Registered package pages now appear in their own responsive Engine grid with
  their own icon, localized title, description, and package owner. Search and
  the Engine entry count include those project pages. The category selector has
  a dedicated Project tools filter for finding them directly.
- When a package contributes a project page, its Engine entry now uses the
  page's icon, localized title, and description.
- Engine now builds a separate project-tool grid from registered package pages,
  so contributed pages appear without a hard-coded package card.
- Engine project-tool panels now use the shared compact surface treatment, and
  package tiles take less vertical space with tighter spacing.
- Saving `pubspec.yaml` now refreshes Engine dependency status and package
  availability immediately, without requiring Get Packages.
- Offline documentation keeps wide Markdown tables inside a dedicated horizontal
  scroll area instead of overflowing the reader.
- The offline documentation reader loads bundled pages concurrently and indexes
  their search text once per page.
- The Home search field responds to the configured Find shortcut.
- The Engine workspace parses `pubspec.yaml` as YAML and shows manifest errors
  instead of misreporting valid dependency layouts as an empty package list; the
  package filter is labeled by group rather than layer.
- The Engine workspace now names any declared ZARVAN dependencies missing from
  package resolution and avoids marking projects with no direct dependencies as unresolved.
- Desktop release scripts now bundle a self-contained ZARVAN CLI and its
  starter templates; the standalone app discovers it for project creation and terminal commands.
- Level edit tools now sit inside the canvas frame, where the workspace width
  keeps every tool visible on compact project windows.
- The level editor now shows a project and level breadcrumb, and shares UI
  components across the Scene hierarchy and Console/Events/Preview dock tabs.
- On wide project windows, the level editor puts its breadcrumb, save state,
  edit actions, canvas navigation, and grid controls into one toolbar row.
- Scene groups can hide/show or lock/unlock all their entities from the
  hierarchy, while individual entity controls remain available.
- The level editor canvas now previews atlas-backed sprites, parallax layers,
  and tile-map regions, with selection bounds and handles over the artwork.
- The canvas and lower dock now sit in separate framed regions with a clear
  gutter, matching the reference workspace's panel separation.
- Level validation now collapses above Console output instead of reserving a
  permanent side column, giving logs and the preview more room.
- Graph, Code, and Clip primary actions now use the same `zarvan_ui` controls as
  the level editor, including consistent disabled and dirty states.
- `zarvan_ui` text fields now support schema-driven initial values so package
  inspectors can use the shared field renderer without owning controllers;
  numeric keyboard types are shared too. Clip editing now uses common fields,
  list rows, and selected-state actions for frame and preview controls.
- Project Explorer level cards now use a compact grid, while secondary folder
  shortcuts stay collapsed until needed; the level action uses `zarvan_ui`.
- The Packages section opens its sole available package page directly and uses
  shared navigation rows for package-owned destinations.
- Project Explorer keeps Create level in one toolbar location; the level heading
  and empty state no longer repeat the same action. Opening a selected level is
  available on its grid entry, while its details keep the separate Duplicate
  action. Folder shortcuts now use shared `zarvan_ui` surfaces and rows.
- Project Assets and Problems toolbar buttons use shared icon actions and show
  their selected state while the lower panel is open.
- A single open level uses the focused level-editor workspace: its project file
  tree, outer project toolbar, and one-tab strip are hidden while Scene/Assets
  take the left side. The level header can show the project tree on demand and
  returns to Project Explorer from its project breadcrumb; Home brings the
  existing Home window forward without closing the project.
- Document tabs now appear only when multiple documents are open; a single
  document uses its own editor title, while the project name returns to Explorer.
- The level editor's Scene/Assets selector and asset-tray search now use the
  shared `zarvan_ui` segmented and field components. Panel collapse/expand,
  Inspector drawer, and Asset Browser actions use shared icon controls too.
- The Create Project form now uses shared fields, selector and actions. Its
  starter selector locks while generation runs; `zarvan_ui.select` now supports
  enabled state, disabled options and stable keys.
- Added a delayed, blurred loading overlay for slow scene and asset work, plus a
  platform worker abstraction that moves native pack verification and asset
  decompression into Dart isolates.
- Added a per-game `Game.network` / `Scene.network` service that exposes a
  standard `package:http` client and opt-in loading tracking for SDK calls.
- Added the `Core asset library` format package, shared/per-scene `.zarvanasset`
  packs, integrity-checked local and remote runtime loading with loose-asset
  fallback, ranged content-addressed caching, asset pipeline steps, and a
  dry-run migration proposal.
- Added the pure-Dart `zarvan_build` pipeline package and `zarvan build` command,
  including bounded parallel scheduling, command steps, input/output caching,
  artifact hashes, JSONL run events, TTY progress, and a `--json` event stream.
- Routed `zarvan build-release` through the pipeline runner while retaining its
  existing flags and release plans; added behavior coverage for the runner,
  command execution, caching, and release-step ordering.
- `project.create`, `project.upgrade`, and `release.build` are available through MCP,
  REST, and JSON-RPC by delegating to the configured `zarvan` CLI. They return a
  command preview until `apply:true`; executed process effects are outside the
  API undo journal. The generated operation and transport guides now cover all
  registry operations.
- The MCP/CLI project operations can create, patch, replace, and delete project
  text files, plus create or replace binary assets from base64. Writes and
  deletes use diff previews, confirmation, undo, project-path checks, and
  protect credentials and signing keys. CLI confirmation tokens persist across
  invocations through a random key in the ignored `.studio/` directory.
- `zarvan pack-assets` can now pack directory groups into separate PNG or WebP
  atlas pages and emit a page-indexed catalog, with relative region names and
  directory excludes. A configurable hard page limit keeps each texture within
  GPU-friendly dimensions without resizing source images.
- `zarvan build-release` automatically packs grouped atlases when configured in
  `assets/game_config.json`.
- Configured atlas jobs cache each generated group by MD5 source-content hash and
  packing options; unchanged groups are restored without repacking.
- WebP packing quality is configurable; grouped packing uses quality 95 and the
  slower, smaller encoder mode by default.
- `zarvan pack-configured-assets` runs the same configured asset preparation
  step for non-release Flutter build targets.
- `zarvan_flutter` adds `SpriteAtlasCatalog` for on-demand group loading and
  unloading; atlas loaders can decode at a requested pixel size and scale
  regions from manifest dimensions.
- Atlas tier selection keeps the catalog's original tier key, so Web retains
  keys such as `1.0` instead of reconstructing them as `1` and failing lookup.
- `Core schema library` now describes all eight serialized `zarvan_gameplay` wave-combat
  components with typed fields, nested status effects, defaults, and ranges; the
  generated component reference is refreshed in both the repository docs and
  Studio's bundled manual.
- Recursive component schemas now support discriminator-based object variants;
  `orderQueue` exposes structured `move`, `attack`, `defend`, and `overwatch`
  editors and validates each order's own fields. Idle generator cost curves now
  expose their geometric, linear, and table forms as typed editor variants, with
  non-empty table prices enforced by inspectors and JSON Schema. Strategy
  producer templates are validated as maps of component objects.
- Studio plugins can override an individual component field schema to describe
  game-specific payloads without copying the entire built-in component schema.
- Studio command diagnostics now recognize Kotlin Android and Java compiler
  locations, MSVC/clang-cl C and C++ source locations, and GCC/Clang/Swift
  fatal-error and note locations, opening their files from the diagnostics
  panel.
- Studio's level toolbar and project tabs now keep explicit stopped, exited,
  and failed play-test states visible after a game process ends.
- Added a package-owned Ads project page in `zarvan_ads` that edits the
  game's `.env` settings while keeping the Ads UI out of the engine package.
- The level inspector moves into a right-side drawer on compact windows, and
  field-focused diagnostics open it automatically.
- Studio animation-clip saves now flush to a temporary file before replacing
  the source, matching the atomic-save path used by the other project editors.
- Studio level autosaves now mirror nested level folders so same-named levels
  cannot overwrite each other's recovery drafts; unique legacy drafts remain
  recoverable.
- Studio's package guide now shows a staged Preview integration example for
  host-owned components, systems, camera setup, and per-tick behavior.
- Studio Settings now tracks actual unsaved changes, validates changed keyboard
  shortcuts for supported bindings and conflicts, and reports preference-write errors.
- Studio locates Flutter SDKs from a project FVM install, `FLUTTER_ROOT`, common
  desktop install folders, or Flutter `bin` entries in `PATH` when no SDK is pinned.
- Create Project resolves the ZARVAN CLI from its configured process environment
  on each attempt, so installing it from the missing-CLI prompt can be followed
  by an in-place retry without restarting Studio.
- The desktop Studio keeps Home in its own native window and opens projects in
  centered windows at about two-thirds of the usable display; the project Home
  action focuses Home without closing the project.
- The bundled Studio Markdown reader now follows same-page and cross-page heading
  links in offline manuals and keeps article text at a readable width.
- Studio Home now keeps New/Open actions in a compact header and shows recent
  projects in a responsive grid of short, text-first entries. The entries now
  use compact hover rows instead of raised cards, with tighter gaps and 66 px rows.

All notable changes to this project are documented in this file, newest
first. `v0.1.0` is tagged locally (see [TODO.md](TODO.md)) but not yet
pushed to the remote or published to pub.dev — still consumed via the
self-referencing git-dependency pattern documented in each package's
pubspec.yaml.

## [Unreleased]

### Added (zarvan_gameplay)
- `QuizAnalyticsObserver` maps quiz session events to provider-neutral analytics callbacks. `QuizContentRepository` loads a quiz bank and game-supplied stop words from assets.
- `QuizHomeScreen` now draws the Persian game branding procedurally in a fragment shader, with no logo image asset.

### Changed (audio)
- `AudioManager` pauses music and active effects while the app is unfocused, resumes them on focus, and defers new music requests until then.
- Added music fade/crossfade helpers, separate UI/effects/voice buses, priority-based sound replacement at the concurrency limit, and position-following one-shot audio.

### Changed (engine)
- `Shape` and `ShaderEffect` rotate around their centres, so photo cards and their live shader highlights can use fanned layouts.
- Audio players no longer run `audioplayers`' per-frame position updater (`createEnginePlayer`). It woke the app on every display frame while music played, so on a 120 Hz phone Shaer rendered ~120 frames/s under a 30 fps cap. `ShaderPostProcessed` likewise stops its ticker while post-processing is off.
- `maxFps` now lets the ticker sleep between frames when the cap leaves room (30 fps on a 60/120 Hz display) instead of waking at the display rate to skip them; measured on a 120 Hz phone, a 30 fps game was still rendering ~120 frames/s. The frame-spike threshold also scales with the cap.
- With `GameConfig.logFrameTimings`: a `[zarvan:startup]` line breaks the first load into phases (`StartupTimeline`), and the timing line reports `fps=`, the frames actually rendered per second.
- The loading screen now also loads the post-processing shader when `Game.postFx` is on at load time (`EngineWarmup.run(warmPostFx: true)`), so it no longer compiles on the frame it first appears on.
- Battery: a paused `EngineView` (an open dialog or menu) now mutes its ticker, so it schedules no frames instead of waking the CPU every vsync to return early. New `strategy_game` projects start at `maxFps: 30` (a turn-based game looks the same and does about half the work); existing games are unchanged.
- Rendering: shader effects, the post-fx shader and `EngineWarmup` compile ahead of first paint; sprites, shapes and particle dots wholly outside the view are no longer drawn; `SpatialHash` cells no longer alias outside the world width.

### Changed (documentation)
- Rebuilt the MkDocs home as a focused ZARVAN landing page with direct paths to the generated docs, agent hub, tutorials, architecture, and Persian documentation. The full navigation and sidebar remain available on inner documentation pages.

### Changed (Studio)
- The shared `zarvan_ui` contract now includes accessible compact switches, nullable segmented controls, and badged icon actions; Studio's Preview, Inspector, Engine workspace, Bootstrap, Terminal diagnostics, and compact project actions use the same renderer.
- The level Inspector now edits entity names and render draw order through the normal undo history, and its content sits inside the editor's outer frame without a doubled border.
- Inspector list and object fields now edit their items/properties in separate rows with add, remove, reorder or rename actions, while validating before committing the undoable field edit.
- Structured Inspector editors now provide type-aware scalar controls for list items and object properties; nested collections remain editable as JSON.
- Reusing the runtime Preview for another project now reloads its `GameConfig` and sprite atlases, and releases atlas images from the previous project.
- Project Explorer can now be resized from its divider or collapsed to a narrow rail to free space for open documents.
- Studio now has a public `zarvan_studio.dart` entry point that exports its root app and editor extension API for host applications.
- Level canvas zoom controls now keep the viewport center stable, and Fit centers the full canvas in the editor view.
- Code, graph, and clip saves now recheck the on-disk baseline immediately before writing, preventing stale buffers from overwriting changes detected during save.
- Project recovery snapshots now reject out-of-project paths with platform-correct separators, including Windows paths and different-volume paths.
- Run game now reports its starting/running/stopping/failure state in the level toolbar and document tab, and requests a graceful Flutter shutdown before force-stopping a process that does not exit.
- Studio Preview now reads project `GameConfig` for world bounds, background, frame pacing, lighting, and debug overlays, and respects `pauseOnBackground` when the app is inactive.
- Preview extensions can now configure a scene camera and follow target/rig,
  viewport, day/night cycle, game input bindings, camera shake, rendering
  options, live post-processing, world-space pointer callbacks, and per-tick
  scene behavior through staged setup.
- Selecting a schema validation problem now opens its level, selects the affected entity, and scrolls the inspector to the failing field.
- Code, graph, and animation-clip editors now keep delayed recovery snapshots in the ignored `.studio` project data and offer restore/discard when reopening a document with a differing draft.
- Studio's `flutter pub get` runner now decodes UTF-8 output and reaps the process and its streams after a timeout.
- Code, graph, and clip recovery snapshots now checkpoint during sustained editing and report file-system failures inside their editor.
- Began the Studio workspace rework: the project explorer stays visible while Assets, Problems, Search, and Git open in a lower panel; project documents now open in persistent, switchable tabs.
- Replaced the crowded project toolbar icons with labeled primary actions and a Tools menu. The level editor now has a separate, horizontally scrollable action bar with visible labels for preview, game launch, save/history, and canvas visibility, plus explicit pan mode, zoom/fit controls, resizable/collapsible palette and inspector panes, and scrollable brush/inspector content; refreshed its screenshot.
- Improved project entry: first-run guidance points to `zarvan create`, the screen scrolls on short windows, and missing recent folders are labeled and removable without deleting project data.
- Added a Create Project wizard for all four existing starter templates. It delegates generation and package setup to `zarvan create`, then opens the result; desktop CLI discovery remains to be completed.
- Studio Settings can now configure the ZARVAN CLI executable and Flutter SDK folder; project creation, Get Packages, and the project terminal use those paths for desktop launches.

### Added (engine)
- Added `zarvan_gameplay`, a standalone data-driven package with bounded catalog validation, safe progress restoration, and one-time unlock events.
- Platformer projectiles now use swept circle hits between ticks, so fast shots
  cannot pass through a damageable target between discrete collision checks.
- `zarvan_gameplay` rebuilt on the Shaer types (phase 07): `QuizSession`, `QuizLifecycleHost`, `QuizQuestionCard`, `QuizOptions`, `QuizFeedback`, `QuizHud`; `QuizRound.bank`.
- Quiz agent operations for Shaer phase 06: `quiz.validate_bank` (R-VAL report, exits 1 on errors), `quiz.generate`, `quiz.start`/`answer`/`state` over `QuizRound.resume`, and `quiz.simulate` with answer policies; each has a `zarvan quiz` command.
- Quiz progress for Shaer phase 05: `QuizProgress` (stage stars and unlocks, records, daily history and streak, coins with the R-PROG rules), `applyRun(QuizRound)`, and `QuizProgressStore` over `KeyValueStore`. The earlier `QuizProgress` is renamed `SimpleQuizProgress`.
- Quiz game modes for Shaer phase 04: data-defined `StageMode`, `EndlessMode`, `RaceMode`, `DailyMode` (`GameMode.fromJson`) and `QuizRound`, which plays a round in a mode over an immutable `QuizRun`.
- Quiz scoring and run state for Shaer phase 03: `QuizScoring` (the one points formula) and an immutable `QuizRun` with `AnswerResult`/`AnswerRecord`. The earlier mutable `QuizRun`/`AnswerResult` are renamed `SimpleQuizRun`/`SimpleAnswerResult`.
- Quiz question building for Shaer phase 02: `BlankPicker` (tier-aware blank, no repeated words), `Distractors` (staged wrong options per tier), `Question`/`QuestionFactory` (deterministic, JSON round trip) and a one-per-question hint.
- Quiz genre foundations for Shaer phase 01: `SeededRandom` and `seedOf` (mulberry32 and FNV-1a, identical on the VM and in Chrome), `QuizText` (normalize, tokenize, render with a blank), `QuizBank`/`QuizTier`/`QuizAuthor` for the generic bank JSON, and `WordIndex`.
- Added `LoginStreak` and `DailyQuests` to the idle rules (`zarvan_core_idle.dart`): date-keyed login rewards and a seeded daily quest set.
- Added `WaveAutomation` for the wave-combat scene: auto-buy, auto-cast, auto-retry and auto-ascend toggles (`WaveCombatConfig.automation`).
- Added the quiz genre: Flutter-free rules in `zarvan_core` (`zarvan_core_quiz.dart`), the `quiz.*` operations, and the `zarvan_gameplay` package.
- Added Flutter widgets for the UI toolkit models in `zarvan_flutter`: `ModelScrollList`, `ModelTextField`, `GameTabs`, `showGamePopup`, `GameTooltip`.
- Added `zarvan_eye`, a Flutter-free Eye analytics client with session creation, identity enrichment, bounded batching, retries and periodic flushing.
- Wave combat layout and feel: `UpgradeLayout.menu` (all buttons in a paused, framed, fading dialog behind one Upgrades button) and `iconOnly` buttons, `WaveCombatConfig.enemyScale`, `meleeLunge` (`LungeSystem`: melee enemies dash to the hero and back, random stopping distance), `fightDelaySeconds`, and one-at-a-time attacks within a squad.
- Wave combat: player timing (`CombatTimingRules`: tap a wind-up to parry, tap the impact for a timed critical, ultimate meter) and squads (`SquadRule`: extra enemies in a back row, tap to focus, `HeroSkill.hitsAll` and `HeroSkill.ultimate`). Found while building it: entity ids are recycled, so a stale health-bar id destroyed the next enemy; the scene now clears its references when it destroys one.
- `ShaderPostProcessed` snapshots with `toImageSync` and caps the snapshot to `maxPixels` (1.6 megapixels by default, `0` disables the cap), reuses one shader instead of leaking one per frame, and exposes `ShaderPostProcessed.snapshotRatio`. On a 2x display this took shader presets from about 35 ms to about 13 ms per frame (web, Chrome). New page: Post-processing and screen effects, with measurements, graphs, recipes and a random-assets web example.
- Docs: the site opens in dark mode by default (toggle to light), the home page shows how a frame is made, and the rendering page has an end-to-end pipeline (simulation, draw, shell) covering time control, joints, level mechanics, CameraRig, lighting, post-processing, shader effects, the developer console and screen-reader nodes.
- `ShaderPostProcessed` + `ShaderPostFx` (`shaders/post_fx.frag`): one-pass bloom, chromatic aberration, pixelate, CRT (curvature, scanlines, phosphor mask), vignette and grain; `Game.postFx` turns it on in `runGame`. Snapshot-based, so it works on every backend (one frame behind).
- `WorldSemantics` and `semanticTargets`: TalkBack/VoiceOver nodes for `Button` and `Text` entities, active only when assistive navigation is on.
- UI toolkit models: `layoutStack`/`anchorRect` (row, column, anchor layout), `ScrollListModel` (scroll, fling, selection) and `TextInputModel` (caret, limits, filters).
- Level mechanics: `ConveyorZone`, `Teleporter` (with `Teleported` event) and `DestructibleTiles` (hits, rubble, blast radius), with schemas for the studio.
- `PostProcessed` with `ColorGrade` (brightness/contrast/saturation/tint, composed into one filter layer), `Vignette` and `Scanlines`.
- `DevConsole` (pure Dart: commands, history, did-you-mean, completion; built-ins for time scale, spawn, inspect, set, teleport, kill) and the `DevConsoleOverlay` widget in `zarvan_flutter`.
- `Joint` (spring, rope, rod; to an entity or a fixed point; breakable) with `JointSystem` and `JointBroken`; schema in `Core schema library`.
- `CameraRig` (dead-zone, velocity look-ahead, easing, level bounds) via `EngineView(cameraRig:)` and `Camera.clampTo`.
- `World.timeScale`, `World.hitStop` and `RealTimeSystem` (slow motion, pause, hit-stop); `EntityPool` for recycling short-lived entities' components; data-driven `Spawner`/`SpawnedBy` components with `SpawnerSystem` (periodic or wave spawns, caps, totals, scatter radius; schemas in `Core schema library`). `zarvan_gameplay`'s `HitStop` now uses the world's.

- Wave combat: icon buttons (`WaveUiArt.iconsStem`, `HeroUpgrade.icon`, `HeroSkill.icon`) and an optional looping `walk` clip (`FighterMeta.optionalStates`) the hero plays while `WalkPhase` walks; a fighter without a walk sheet is unchanged and no longer probes for one with a failed request.

### Added (wave combat as an idle game)
- Save and offline earnings (`HeroProgressStore`, `PrefsSaveStore`, `OfflineRule`), checkpoints and prestige (`checkpointEvery`, `prestigeBonusPerStar`, an Ascend button), hero skills (`HeroSkill`, `SkillRunner`), loot and gear (`LootTable`, `Gear`), bleed/poison/stun/volley conditions from enemy powers (`Conditions`, `ConditionSystem`), translatable text (`WaveStrings`), run summary and one-time hints. `AutoCombatSystem.damageModifiers` replaces the single `damageMultiplier`. `WaveCombatScene(metaLoader:)` makes whole-scene tests possible; scene-flow tests now cover coin rewards, mid-fight purchases, Retry, checkpoints, Ascend, skills, conditions, loot, hints and offline messages.

### Changed (zarvan_gameplay refactor, behaviour-preserving)
- `WaveCombatScene` shed its inline logic: `HeroLoadout` (hero stats and mid-fight upgrades), `ComboTracker`, `installSceneLights`, `WaveKind` stats and one `registerWaveCombatComponents`. `hit_feedback.dart` is split into components, `HitStop` and the system, and the wind-up tint now stores its own colour instead of a static map. One `spawnWorldText` replaces four copies of text spawning. `CombatStats.copyWith` replaces rebuilding stats by hand (which had dropped the crit fields once). `RandomWaves` has its own file.
- The idle panels each have their own file under `ui/` (`idle_screens.dart` is now a barrel), and `session.dart` is split into `save_store.dart`, `cloud_save_store.dart` and `return_notifier.dart` (still exported from `session.dart`). Public imports are unchanged.

### Added (wave combat, fight depth)
- `EnemyPowers` parsed from sidecar `powers`/`phases` (rage, dodge, first strike), `AutoCombatSystem.windupSeconds` + `AttackWindup`/`FighterDodge` events, attack telegraph (glow and "!"), `HitStop`, damage combo (`comboBonusPerHit`), and randomised waves with elites and a treasure enemy (`RandomWaves`, `WavePlan`).

### Added (wave combat)
- Hero upgrades with coins and a Retry button that keeps them (`HeroUpgrade`, `HeroProgress`, `UpgradeBar`); critical hits (`CombatStats.critChance`, `FighterHit.critical`, level `hero_crit`); an early-game enemy ramp (level `enemy_ramp`); floating damage numbers (`DamageNumberStyle`) and hit feedback (`HitFeedback`: knockback, red flash, shake, critical sparks).

### Added (lighting)
- `WaveCombatConfig.lights`: `SceneLight`s anchored to the hero, the current enemy or a fixed point, with optional flicker (`SceneLightSystem`); off when the anchor has no target.
- `EngineView.autoGpuShadows` / `Game.autoGpuShadows` (on by default): a shadow-casting light draws with the GPU shadow shader on its own when the result matches the CPU one (shader ready, no `Collider(blocksLight)` entities, no one-way blocking, no `shadowSmoothingSeconds`/`openAirFalloffScale`, fewer than 32 nearby tile edges); otherwise it stays on the CPU raycast. `Light2D.useGpuShadows` still forces the GPU path.
- `SunLight` on `WaveCombatConfig.sun`: a small warm light plus scene ambient brightness, for wave-combat games and testing.

### Changed (rendering)
- Sprite batches use typed buffers and `drawRawAtlas` (no per-sprite `RSTransform`/`Rect`/`Color` objects). Mirrored sprites (negative `scaleX`, i.e. facing left) now batch too: one `drawVertices` per image with flipped texture coordinates, no extra texture memory. Pixel tests cover both.
- `WaveCombatGame(viewportFit:)` (default `contain`); `ViewportFit.cover` fills the screen and crops the sides instead of leaving black bars.

### Added (loading and build)
- Splash warm-up: the engine compiles and primes the lighting, GPU-shadow and normal-map shaders a world needs before its first frame (`EngineWarmup`), and scenes get a `warmUp(world)` hook.
- The WebP transformer verifies every conversion pixel-for-pixel (falls back to the PNG otherwise) and uses maximum lossless effort; `zarvan create` templates include it on `assets/images/`, and `zarvan upgrade` pins `zarvan_cli` too.

### Added (build-time assets)
- `zarvan_cli` is a Flutter asset transformer that re-encodes PNGs as lossless WebP during the build (needs `cwebp`; falls back to the original). `zarvan build-release` packs the atlas named by `GameConfig.packedAtlasSource` before building. See `docs/concepts/build-time-assets.md`.

### Changed (rendering)
- Tinted sprites (hit flashes) now batch through `Canvas.drawAtlas` with per-sprite colours instead of one draw call each; verified pixel-identical to the per-sprite path (`tinted_sprite_batch_test.dart`).

### Added (splash screen)
- Every game gets a splash screen by default: ZARVAN logo, a loading progress bar and the engine commit footer. Configure with `Game.splash` / `SplashConfig`; progress is `Game.loadingProgress`. `zarvan build-release` bakes in `ZARVAN_COMMIT`. **Behaviour change:** the default loading screen is no longer a spinner.

### Added (SIMPLER: simpler game authoring in zarvan_core)
- Component access on `World`: `componentsOf<T>()`, `getComponent`, `setComponent` (rejects dead
  entities), `hasComponent`, `removeComponent`.
- `world.query` / `query2` / `query3` joins, `Entity` handles (generation-checked) and `EntityRef`,
  `spawnWith`, `entity()` builder, `spawnAt`, `EntityTags` (`addTag`/`withTag`...).
- Safe mutation: `world.commands` (deferred spawn/set/remove/destroy), `EventBus` subscriptions
  (`on` returns a `Subscription`, `once`), collision helpers that stop with their entity.
- Systems: `setSystemEnabled`, `SystemGroup`, `SystemPhase`, `addSystem(after:)` +
  `validateSystemOrder()`, `FunctionSystem` / `addSystemFn`, `SystemPresets.core`.
- Determinism: `world.random` (`WorldRandom`, snapshot-able), `World(seed:)`, `FixedStepper`,
  `world.after` / `world.every`, serializable `CountdownTimer`, `world.save()` / `world.load()`.
- `GameBuilder.create` / `GameLoop` for one-call setup.
- `package:zarvan_core/zarvan_core_testing.dart`: `GameTester` (headless ticks, `tickUntil`, `component<T>`,
  `record<E>`, canonical `snapshotText`) and `expectGolden`.
- `zarvan project doctor` (`project.doctor`): content problems, layout and `zarvan_*` dependency wiring;
  exits 1 on an error. `world.patch` gained `strict` and `dryRun`; `World.checkPatch`, `World.debug()`.

### Changed
- **Fix:** GPU shadow lights (`Light2D.useGpuShadows`) no longer draw a solid white disc. They now lift the ambient darkness like CPU lights, with tint added only for tinted lights. Reproduced and fixed on a real phone (release build); the "do not enable" warning is gone. Regression test in `gpu_light_shader_test.dart`.
- Tiled import: `tileMapFromTmx` now merges several tilesets, reads external `.tsx` tilesets through `readTileset:`, and inflates zlib/gzip layer data through `decompress:` (the package does no I/O itself). `level.import_tmx` resolves `.tsx` files next to the map; compressed data still needs CSV or uncompressed base64 there.
- **Breaking:** `World.storeOf<T>()` is removed; use `componentsOf<T>()` (same collection). `ComponentRegistry.storeOf` is unchanged. See [the migration guide](docs/migrating-from-storeof.md).
- `EventBus.on` now returns a `Subscription` instead of `void`; a handler added during a flush no
  longer throws `ConcurrentModificationError`.
- `onCollisionBetween` / `onCollisionInvolving` stop automatically when their entity is destroyed.

### Fixed
- `CreditsEntry` has a const constructor, so the `const [CreditsEntry(...)]` lists in the default and strategy
  templates compile; the idle template hides the engine `Text` component where it clashes with Flutter's and
  imports `MemorySaveStore` in its test. All three templates now analyze clean against the current engine.
- `zarvan studio validate` no longer reports `.studio/undo/` journal files as invalid levels.

### Added (sprites, effects, idle combat)
- `SpriteStates` / `SpriteStateSystem` / `playSpriteState` — per-state sprite
  sheets (idle/attack/death) with one-shot return-to-rest, hold states and
  per-frame `frameEvents` cues; registered component `spriteStates` with a schema.
- `sheetPivots` / `PivotTable` / `SpritePivotSystem` — feet pivots measured from
  sheet pixels so characters stop sliding between frames.
- `loadSpriteSheet` / `loadSheetSidecar` / `loadFxClip` — strip sheets laid out
  by a `.json` sidecar (cell/gap/frames).
- `spawnFx` / `FxClip` / `OneShotFxSystem` — fire-and-forget effect sprites
  (component `oneShotFx`).
- `ParallaxScroller` / `ParallaxSpec` — data-driven scrolling layers.
- `ViewportConfig.fitWorld` — the engine sets `Camera.zoom` so the world fills
  the letterboxed rectangle.
- `Text.rtl` — per-text right-to-left override for Persian/Arabic lines.
- `ViewportConfig.fittingWorld(w, h)` — the config for a fixed-size world.
- `zarvan_gameplay`: `WaveUiArt`, `SpriteHealthBar`, `WavePath` (generated UI art for bars, a wave progress path and a
  caption backdrop) and `DialogueCaption` (typewriter caption on `DialogueRunner`). `HudLayout` is now world units.
- `zarvan_gameplay`: `WaveCombatGame.load` (config + level -> `Game`), `HudLayout`
  (configurable HUD positions/colours), `WaveCombatScene` / `WaveCombatConfig`, `WalkPhase`,
  `AutoCombatSystem`, `FighterDeathSystem`, `spawnFighter`, `installCombatFx`,
  `LevelData` (waves, balance, parallax, cues) — a portrait walk-and-fight run
  from data; the Mobarez sample is now a config plus a JSON level.

### Changed
- `zarvan_gameplay`: `MobarezStats` renamed `FighterStats`.
- `Text` wrapped lines follow the component's `align` inside their box
  (previously only the box was aligned).

### Removed
- The unused `ColorblindShader` and `shaders/colorblind.frag` (colour-vision simulation is a colour matrix now).

### Fixed
- Tiled `ParallaxLayer`s no longer show a hairline gap between tiles at
  non-integer zoom (tiles overlap by 1px).
- `component_schema_registration_test` drift: the `sprite` sample was missing
  `tintArgb`.
- Studio opens custom `assets/levels/*.json` (no `entities` list, e.g.
  Mobarez wave defs) in the code editor instead of failing LevelDocument
  load with "missing entities".
- Studio / `project.open` — opening a wrapper folder (e.g. Mobarez repo
  root) resolves a nested `game/` project instead of failing with
  "no pubspec.yaml".

### Added
- Studio recent-projects list on the open screen (`studio_prefs.json`).
- Studio terminal panel — project-root shell (`/bin/sh -c`) with streaming
  output, kill, and injected process starter for tests.
- Studio `ClipPlaytest` — embedded `EngineView` playtest for a clip
  (`AnimationSystem` + atlas) toggled from `ClipEditorScreen`.
- Studio clip event-track timeline — `ClipEventTimeline` shows per-frame
  cue markers (sfx / hitbox / shake / particle) and tap-to-add from the
  draft event fields.
- Studio clip preview + atlas region picker — `ClipPreview` (play /
  onion-skin) and `showSpritePicker` wiring on `ClipEditorScreen` when
  opened with a project root.
- Studio `ClipEditorScreen` — opens AnimationClip JSON from the project
  tree (frames, pivots, frameEvents, save); detected via clip-shaped JSON.
- `animation.read` / `validate` / `set_event` / `set_pivot` /
  `clear_events` ops plus pure-Dart `animation_clip_json` helpers — agent/
  CLI foundation for the visual animation IDE (clip JSON on disk).
- `installAnimationCueSystems` — one-call attach for SFX / shake /
  particle / dialogue sound bridges.
- `PlaySoundEvent` — shared one-shot cue for dialogue VO/choice SFX and
  cinematic `PlaySoundStep` (replaces the private cinematic event and the
  short-lived `DialoguePlaySoundEvent` name).
- `AnimationShakeSystem` / `AnimationParticleSystem` — frame cues `shake`
  and `particle` (camera shake; bumps `ParticleEmitter.burstCount`).
- `DialogueSfxSystem` — plays `PlaySoundEvent` via `AudioManager`.
- Recipe [docs/examples/animation-events.md](docs/examples/animation-events.md).
- `Weapon.meleeHitboxFromAnimation` — opt-in frame-accurate melee: spawn on
  `AnimationFrameEvent` `hitbox_on`, despawn on `hitbox_off` (default keeps
  wall-clock `meleeDurationSeconds`).
- `AnimationSfxSystem` — attaches to `AnimationFrameEvent` `type == 'sfx'`
  and plays via `AudioManager` (`soundIds` map, optional positional).
- `World.deltaTime` — current/last `step` dt for `Action`s that need tick
  length (FSM/BT `_dt` blackboard).
- `AnimationClip.frameEvents` / `AnimationEvent` / `AnimationFrameEvent` —
  data-driven per-frame cues; `AnimationSystem` emits on frame enter
  (opaque `type`/`data` for SFX, hitboxes, etc.).
- `HitFlash` / `HitFlashSystem` / `flashHit` — per-entity damage flash that
  drives `Sprite.tintArgb` (registered in `registerFlutterComponents`).
  `damageEntity` calls `flashHit` when amount > 0; `installPlatformerSystems`
  registers `HitFlashSystem`.
- `Game.viewportConfig` — optional letterbox / aspect fit forwarded to
  `EngineView` (e.g. portrait `9/16` in a wide window).
- `SpriteAtlas.fromStrip` / `fromFullImage` (+ `loadStripFromAssets` /
  `loadFullImageFromAssets`) for single-row `cell`/`gap` sheets and
  full-image backgrounds without a regions manifest.
- `Sprite.tintArgb` — optional modulate tint (hit-flash red, etc.); tinted
  sprites skip atlas batching so a flash stays cheap for neighbors.
- Studio distribution packing scripts for Linux AppDir/AppImage
  (`tool/package_linux.sh` / `verify_appimage_pack.sh`) and Windows portable zip
  with optional WiX MSI hook (`tool/package_windows.sh` /
  `verify_windows_pack.sh`); ubuntu CI runs both verify scripts.
- `fa` in `LocalizationFlutter.initialize`'s default locale list.
- `engine.docs` serves curated markdown from an in-package bundle
  (`kBundledDocs`, regenerate with `dart run tool/gen_bundled_docs.dart`) when
  no `--docs-root` is set (`source: bundled`).
- Idle season pass (`"seasonPass"` / `SeasonPass` / `SeasonPassPanel` /
  `claimSeasonPass`), claimed automatically from `checkAchievements`.
- Idle research tree (`"research"` / `ResearchNode` / `ResearchPanel` /
  `buyResearch`), time warps (`"timeWarps"` / `TimeWarpOffer` / `TimeWarpPanel` /
  `buyTimeWarp` / `timeWarp`), definition `nameKey` + `StringTable.fromFlatLocale`
  (template `assets/i18n/en.json`), and `HttpCloudSaveStore` plus a cloud-save
  walkthrough in the idle guide.
- Idle Material shell: AppBar pause (`showIdlePauseMenu` freezes the economy),
  credits dialog, volume sliders on `IdleSettingsPanel` via `PlayerOptions`,
  `IdleSfx` hooks on buy / upgrade / tap / prestige / golden, `PrestigeShop` /
  `UpgradeList(costResource:)` for gem-cost upgrades, and `schema.idle_game`
  whole-file JSON Schema for `assets/idle_game.json`.

### Fixed
- `DialogueRunner.getCurrentAudioKey` uses `StringTable.locale` (with
  language-prefix fallback) instead of scanning a hard-coded locale list;
  choice/node VO emit `PlaySoundEvent` for games to wire to audio.
- `AnimationSystem` now emits `frameEvents` for the starting frame of a
  freshly attached `AnimationState` (previously only advances after the
  first duration fired cues, so frame-0 SFX/hitbox never ran).
- FSM/BT runners (`StateMachineBehavior`, `BehaviorTreeBehavior`,
  `BehaviorTreeSystem`) now pass the tick's real `dt` into `_dt` instead of
  hardcoding `1/60` (so `BTWait` / `BTCooldown` / `BTTimer` keep correct time
  at non-60Hz fixed steps).
- `EngineView` world/HUD `Text` and `buildMenuButtonAtlas` hard-coded
  `TextDirection.ltr`, so Persian/Arabic never shaped correctly even when the
  locale was RTL — they now follow `LocalizationFlutter.textDirection`.
- `bestPurchase` / the idle balance simulator treated upgrades that cost only a
  non-main currency (e.g. prestige gems) as free coin buys when `cost[coins]`
  was missing — they are priced and gated on their real cost resource now.

### Changed
- Game-dev workflow: `project.open` / CLI project discovery accept idle and strategy
  projects (not only `assets/levels`); strategy template loads
  `assets/levels/skirmish.level.json` so agents can `level.*` / `strategy.simulate_turns`;
  platformer create includes patrol enemy, coin and health HUD; `engine.capabilities`
  reports `docsUrl` / `docsAvailable`. Getting-started points at the agent API loop.
- Platformer/strategy templates: Escape pause menu with settings (volumes,
  colorblind, shake via `PlayerOptions` + `Game.colorblindMode` /
  `screenShakeIntensity`) and credits; `assets/i18n/en.json` stubs.
  `project.manifest` is a first-class write op (`studio project-manifest` adapts it).
  `engine.docs` returns a curated remote index when no local docs root is set.
- Idle template polish: persists number format via `PlayerOptions`, multi-currency
  `resourceIds` header, layered `"prestiges"`, wired `AutoBuySystem` + `whileAway`,
  `onDouble` / `doubleOffline` stub, `LogReturnNotifier`, synergy upgrade sample.
  `Upgrade` gains `bonusPerOwned` / `synergyOf`; `IdleSettingsPanel` exposes decimal-mark
  persistence callbacks.
- Idle create path hardened: durable `FileSaveStore` off-web (`path_provider`), cold-start
  offline dialog, `StatsPanel`, tighter `validateIdleDefinition` (`offline`, currencies,
  `costResource`, `requires`). Docs checklist + Idle polish TODO for remaining depth.
- Idle docs and template: guide has a subsystem checklist; tutorial / getting-started cover
  `idle_game`; template includes challenges + `ChallengePanel` (auto-buyer stays opt-in).
- `zarvan studio` edit verbs (`add-entity`, `remove-entity`, `set-field`, `move-entity`,
  `set-layer`, `paint-tile`, `fill-region`) are thin adapters over `level.*` (undo journal,
  locks, structured errors). Destructive removes auto-confirm so the one-shot CLI UX is
  unchanged; golden stdout/stderr stays the same. `level.paint_tile` /
  `level.fill_region` flatten legend-authored tileMaps first (same as the old studio path).
- `zarvan_studio/tool/package_macos.sh` packs with `diskutil image create` (UDZO; falls back to
  `hdiutil`). `SKIP_FLUTTER_BUILD=1 APP_BUNDLE=…` packs a stand-in; `tool/verify_dmg_pack.sh`
  covers that path in the macOS CI job.
- `zarvan lint --render` is now a thin adapter over `level.lint` with `includeRender` (preview raster
  lives in `zarvan_core` via injected `ImageCodec`); the API returns `pngBase64` instead of writing a file.
- `zarvan pack-assets` is now a thin adapter over the `asset.pack` operation (packing algorithm and
  proposal live in `zarvan_core`); binary atlas PNGs go through `FileChange.afterBytes` so undo works.
- Idle balance simulator (`simulateIdle` / `idle.simulate`): prestiges **every** layer that meets `prestigeAt`
  (higher layers first), skips prestige while a challenge is running, and plays incomplete challenges in
  definition order (`playChallenges`, default true; `idle.simulate` exposes the flag).
- Idle UI: generator / upgrade lists and the prestige / achievement / settings / challenge / golden panels
  rebuild through `ThrottledListenableBuilder` (default 250 ms) so tick-driven updates sit below the
  controller's 10 Hz rate; `IdleController.urgentGeneration` bypasses the throttle for buys and other
  actions. The resource header still follows every tick.

### Added
- Generated transports quick start (`docs/reference/transports.md`): same op via CLI,
  MCP, REST and JSON-RPC (`dart run tool/gen_api_docs.dart --transports`).
- `world.step` and `idle.simulate` report progress (and poll cancellation); `simulateIdle`
  takes an optional `onProgress` callback.
- `asset.pack` reports progress per scale tier and polls cancellation between tiers.
- Request-log levels: `--log-level` / `zarvan_api.yaml` `log.level` / MCP `logging/setLevel`.
  `debug` records redacted args (`Param.secret` → `***`); default `info` stays metadata-only.
  Every line also carries `bytesIn`.
- `i18n.keys` / `i18n.set` operations: game string catalogs at `assets/i18n/<locale>.json` (flat
  key → text). `keys` reports missing locales and `{placeholder}` mismatches; `set` is undoable.
- MCP streamable HTTP: `GET /mcp` with `Accept: text/event-stream` opens an SSE session
  (`Mcp-Session-Id` on `initialize`, `DELETE /mcp` to end); `OpContext.reportProgress` forwards
  `notifications/progress` on that stream (`strategy.simulate_turns` reports turn progress).
- `engine.docs` operation: list or read markdown under a configured docs root (`zarvan_api --docs-root`,
  auto-detects the monorepo `docs/` tree; returns `unsupported` when none is set).
- Cooperative cancellation: `CancellationToken` / `ErrorCode.cancelled`, wired through `OpContext` (Zone-scoped)
  and `notifications/cancelled` on the MCP session so in-flight `tools/call` / JSON-RPC can stop; long
  `strategy.simulate_turns` runs poll the token between steps.
- `strategy.rules` and `strategy.simulate_turns` operations: catalogue of turn-based components/orders/AI, and a
  headless AI skirmish that returns an event log (pure `zarvan_core`, no Flutter).
- MCP `tools/call` emits an `image` content part when operation data includes `pngBase64` (e.g. `level.lint`
  with `includeRender`).
- `level.lint` `includeRender`: optional base64 PNG structural preview of the tileMap (needs `ImageCodec`);
  `renderLevelPreview` + drawing helpers on `ImageCodec` (`fill` / `fillRect` / `fillCircle` / `drawString`).
- `asset.pack` operation: MaxRects atlas packing via an injected `ImageCodec` (no `package:image` in
  core); `ProjectFiles.writeAtomicBytes` / binary undo journal entries for PNG sheets.
- `zarvan_api` injects `PackageImageCodec` (`package:image`) so `asset.pack` and `level.lint` render work
  over MCP/HTTP the same as the CLI.
- `zarvan_api` MCP server over stdio (phase 6, part 1 of `engine_mcp.md`): one tool per non-Flutter operation with JSON Schema, annotations and a detailed description, `tools/call` returning the result envelope, resources for the catalogue and schemas, `--project`, `--read-only`, `--allow/--deny`, `--underscore-tool-names`.
- `zarvan_api --http`: REST (`/v1/<group>/<verb>`), JSON-RPC (`/rpc`), MCP (`/mcp`) and a generated OpenAPI document on one localhost port, behind a bearer token (`.studio/api-token`), with a Host-header check and request size limit.
- `zarvan_api` operations: JSONL request log with rotation (`--log`), result size limit (`--max-result-bytes`) and HTTP rate/concurrency limits (`--requests-per-minute`).
- Operations can no longer write into `.studio/` (API token, undo journal) or `.git/`, whatever `output` path they are given.
- `zarvan_api` project locking: `--allow-open <glob>` limits which folders `project.open` may open, and an HTTP server started with `--project` stays on it (`project.close` is refused too, so closing cannot be used to re-open elsewhere).
- `project.symbols` operation (classes, atlas ids, entity names, components, plus prefix completions); `ProjectSymbols` moved from `zarvan_studio` into `zarvan_core` (re-exported).
- `asset.index` and `asset.atlas_regions` operations. `AssetIndex` and the data half of `AtlasCatalog` moved from `zarvan_studio` into `zarvan_core` (the studio re-exports them; decoding atlases with `dart:ui` stays in the studio as an extension).
- `idle.state` operation (wallet, income and owned counts after a simulated stretch).
- Tutorial 6, "Drive the engine from an AI agent" (MCP client config, the agent workflow, the same calls from the CLI and over HTTP).
- `zarvan_api` hardening: CORS for listed origins (`--allow-origin`), `Idempotency-Key` replay for writes (10 minutes), a delay after repeated failed logins, and an `zarvan_api.yaml` config (unknown keys are errors; flags override the file).
- `project.read_file` operation (UTF-8 text, 1 MiB cap, never the API token) and MCP `project://` resources (info, tree, problems, undo, levels, prefabs, graphs, file).
- `project.problems` operation: levels, graphs and the idle game's problems as one flat list with file and severity.
- `graph.*` operations (list, read, node_kinds, validate, compile, create, add_node, remove_node, connect, disconnect, set_param) over dialogue, behavior-tree and state-machine graphs, working on the graph JSON directly so they need no GUI types.
- Generated operations reference (`docs/reference/operations.md`) for every CLI command, MCP tool, REST route and JSON-RPC method, with a test that fails when it is stale.
- `level.lint` operation (loadability plus the studio's `playable` reachability heuristic).
- `world.build`, `world.step`, `world.snapshot`, `world.patch`, `world.query`, `world.discard`: headless in-memory worlds (max 4, 10 minute idle expiry) an agent can step and inspect without touching files; allowed on read-only servers.
- `level.export_tmx` and `level.import_tmx` operations (Tiled interchange).
- `prefab.list`, `prefab.read`, `prefab.save`, `prefab.place` operations. `project.info` now counts prefabs in `prefabs/` (where the studio saves them), not `assets/prefabs`.
- `idle.best_purchase` operation (the advisor's next purchase, optionally with owned counts).
- `save.encode`, `save.decode`, `save.migrate` operations (shareable save text, version stamping) available from the CLI, MCP, REST and JSON-RPC.
- Level write operations on the registry (phase 4 of `engine_mcp.md`): `level.create`, `add_entity`, `remove_entity` (destructive, confirmation token), `move_entity`, `set_field`, `set_layer`, `add_component`, `remove_component` (destructive), `paint_tile`, `fill_region`, `lock`, `unlock`, `export_canonical`, `merge`. Each validates the edited level before proposing it and is undoable via `undo.undo`.
- `zarvan <group> <verb>` commands generated from the operation registry (`--json`, `--stdin`, `--args`, `--dry-run/--apply/--yes/--confirmation`); hand-written verbs keep precedence.
- Read operations on the registry (phase 3 of `engine_mcp.md`): `project.*` (open, close, info, tree, search, validate, git_status), `level.*` (list, read, validate, diff, lock_status), `schema.*`, `idle.validate/simulate/format_number`, `release.plan`. The project model, tree, search, git status and release planner moved from `zarvan_studio`/`zarvan_cli` into `zarvan_core` (old paths re-export them).
- Operation write safety (phase 2 of `engine_mcp.md`): every write goes through a pipeline that validates the changed files, respects advisory locks, builds a diff, previews destructive changes behind an HMAC confirmation token (bound to the call, the files' content and an expiry), writes atomically with rollback and journals the change in `.studio/undo/` (last 100). `undo.list`, `undo.undo` and `undo.redo` operations.
- Operation registry core (`package:zarvan_core/zarvan_core_ops.dart`, phase 1 of `engine_mcp.md`): typed `Operation`s with a validating, policy-enforcing, write-serializing dispatcher, a uniform result/error envelope with stable error codes, JSON Schema generation, the project path sandbox and the `engine.health/capabilities/operations/operation` operations.
- `packages/zarvan_api` scaffold (phase 0 of [original MCP design (historical)](https://github.com/arashrasoulzadeh/zarvan/blob/1b2489c33ea78fbf5c0859a3ff6d639efc4734d0/engine_mcp.md)): package, CI workflow, version/`--version` smoke tests. The operation registry, CLI parity and the MCP/HTTP server follow in later phases.
- Idle challenges: restricted runs (`noUpgrades`, `noGenerator:<id>`, `incomeMultiplier:<x>`) with a goal and a permanent reward; `Challenge` component, `startChallenge`/`abandonChallenge`/`checkChallenges` (settled by `checkAchievements`), `ChallengeCompletedEvent`, `BuyFailure.challenge`, `"challenges"` in definitions and `ChallengePanel`.
- Idle golden offers end to end: `"golden"` block in definitions (validated with paths), `GoldenOffer` widget and `IdleController.claimGoldenOffer`; the `idle_game` template includes them.
- Idle prestige layers: several `PrestigeRule`s with an `id` (`"prestiges": [...]` in definitions), `resetsCurrencies` for ascensions that wipe lower layers, per-layer bonuses (`prestige:<id>`), `performPrestige`/`prestigeGainNow`/`PrestigePanel(ruleId:)`. Behaviour change: after a prestige the run stats now hold the prestige currency just earned (they used to be empty), which is what lets the next layer be based on it.
- Idle automation: `AutoBuyer` component + `AutoBuySystem` (buys the best-payback affordable purchase on an interval, capped per run), `runAutoBuyer` for offline catch-up, `"autoBuyer"` in definitions; `bestPurchase` exposes the simulator's recommendation (the simulator now uses it; its golden report is unchanged).
- `zarvan idle validate <game.json>`: validates an idle definition and lists every problem with its path (exit 1), for agents and CI.
- Docs: real screenshots of the studio and the idle game, generated by tests (`UPDATE_SCREENSHOTS=1`), used in the user guide and idle guide/tutorial.
- `idle_game` template: Progress (prestige + achievements) and Settings (number format + save code) tabs, and `BrowserSaveStore` so web builds keep their save.
- Studio: git status marks in the project file tree (M/A/D/R/?/! beside files, a dot on folders that contain changes; works for a project inside a larger repository; no git or no repository just shows nothing).
- Studio: a "Get packages" button runs `flutter pub get` in the project and shows its output (failures, timeouts and a missing SDK are results, not crashes).
- Studio: strings with values (counts, paths, errors) are translatable too (`{placeholder}` syntax); the Persian catalog covers them, and a test checks translations keep their placeholders.
- Networking: `LobbyServer`, a room list over any `NetEndpoint`: hosts `create`/`update`/`close` rooms, players `list` open ones and connect to the room's `url`. Rooms die with their host's connection, only owners change them, sizes and counts are capped. No NAT traversal.
- Networking: a UDP transport in `zarvan_core_io.dart` (`UdpListener.bind`, `connectUdp`): per-peer endpoints from the first datagram, goodbye on close, keep-alives and an idle timeout, malformed/oversized messages counted instead of thrown. Guide section on when to use it.
- Networking authentication: `HostSession(authenticate: (token, name) => ...)` (sync or async) holds new connections until a `hello` with a valid token arrives; refusals get `denied` and are closed, silent connections time out (`authTimeoutTicks`). `ClientSession(token:, name:)` and `denied`.
- Studio: the level editor notices when the level file is saved by someone else. Clean editors reload (with a note); editors with unsaved edits ask (Reload / Keep my edits). Own saves and half-written files are ignored.
- Studio code editor: real code folding. The gutter chevron collapses a block to its first line (the text is unchanged and unsaved edits are never lost); an edit or a caret entering hidden code expands everything; fold regions refresh after typing. Replaces the old select-and-reveal.
- Real-time strategy: big units (`GridFootprint`) now get their own flow fields (`GridNavigator.forFootprint`, `FlowFieldCache.fieldFor(footprint:)`), so a 2x2 unit is routed around gaps it cannot fit and fails a move that only a 1x1 unit can make; real-time attack reach is measured edge to edge.
- Studio: "Show unsaved changes" in the level editor opens a readable diff (`LevelDiffView`: entities added/removed, per-field old → new) of the open level against the saved file.
- Studio plugin API: `StudioPlugin` + `StudioPlugins.register` add graph node kinds (shown in the add-node menu, validated, with inspector params) and replace the inspector control for any `component.field`, with edits still going through the undoable, schema-checked path.
- Studio profiler: shows the preview's own paint time (smoothed) next to the simulation cost.
- Studio "Run game": pick the device from `flutter devices`, a stop button while it runs, a relaunch stops the previous game, and closing the level editor stops it (it used to leave games running).
- `OnlineStrategyView` (`zarvan_gameplay`): a multiplayer client screen. Give it an open `NetEndpoint`; it mirrors the host into a local world, draws it with `EngineView`, selects your units on tap and sends move/attack orders (refusals reach `onRejected`; connecting/disconnected states are builders).
- Networking: a browser transport, `connectBrowserWebSocket` in `package:zarvan_core/zarvan_core_web.dart` (a `NetEndpoint` over the page's `WebSocket`, no new dependency), plus `decodeNetFrame`/`encodeNetFrame` shared with the `dart:io` transport. Guide section on browser clients and `wss://`.
- Docs: Cinematics and transitions guide (the engine already had `CinematicSystem`, scene transitions and `VideoPlayer`; none was documented); samples run by tests. Running them showed `addStep` only extends a cinematic that is still playing, which the guide now says.
- Strategy: `GridFootprint(size)` gives a unit an NxN body. It blocks (and is blocked by) every cell it covers, turn-based routing keeps a big unit out of gaps it cannot fit, and attack range is measured edge to edge (`footprintDistance`). `occupiedBy` gained `footprints:`/`navigator:`.
- Idle: `SaveCodePanel` (show/copy a save code, paste to load, plain-language errors), a v1 save fixture test, a determinism guard test and `benchmark/idle_bench.dart`.
- `BrowserSaveStore`: an idle `SaveStore` over the browser's `localStorage` (in-memory off the web), tolerant of quota errors and unreadable values.
- Idle cloud saves: `CloudSaveStore` interface + `IdleSession.syncCloud` (later save wins, optional resolver, empty side filled from the other; pulling pays no offline time). `IdleController.format` now memoises results.
- Idle: generator rows show progress to the next milestone (`Generator.nextMilestone`).
- Idle: `PrestigeRule.keepGenerators` (generators whose count survives prestige) and game-event achievements: `recordIdleEvent` + the `event:<name>` stat, saved in `IdleStats.eventCounts`.
- Docs: "Build your first level" studio walkthrough (studio and command-line, the CLI steps tested).
- Studio: a first non-English catalog, Persian (`packages/zarvan_studio/locales/fa.json`), with a test that it only uses real keys and covers >85% of the studio's text.
- Studio: the level screen, entity palette and inspector panel now take their text from `StudioStrings` (translatable); a test guards that every looked-up key exists in the English catalog.
- `EngineView(colorblindMode:)`: protanopia, deuteranopia and tritanopia simulation over the whole view (the old `_drawColorblind` placeholder drew nothing). `colorblindMatrix` / `colorblindFiltered` are exported and tested.
- `zarvan idle simulate <game.json> [--days N] [--prestige-at X]`. To make it possible the Flutter-free idle rules (components, economy, progression, golden events, definition loader, simulator) moved from `zarvan_gameplay` into `zarvan_core`, behind a separate `package:zarvan_core/zarvan_core_idle.dart` entry point; `zarvan_gameplay` re-exports it, so existing imports keep working.
- `NumberStyle.grouped` and `groupSeparator`: exact digits with thousands separators (`1,234,567`, `1.234.567` in comma locales), scientific past 1e15; offered in `IdleSettingsPanel`.
- `IdleController.decimalSeparator`: every idle widget writes numbers with the locale's decimal mark (`1,23M`).
- `zarvan_gameplay` golden events ("golden cookie"): `GoldenEvents` component, `GoldenEventSystem(DeterministicRandom)` and `claimGolden`: timed random offers whose reward is a boost or an instant payout; reproducible from the seed, saved mid-wait, announced by `GoldenOfferedEvent`.
- Event-aware offline catch-up for changing rates (auto-buyers): `OfflineProgress.applyInSlices` and `IdleSession(whileAway:, awaySlices:)` pay the absence in slices and let game code buy/recompute between them.
- `zarvan_gameplay` `IdleSettingsPanel` and `IdleController.setStyle`: switch the number format everywhere at once and state the offline cap/efficiency to the player.
- `zarvan_gameplay` `IdleAnalytics`: `idle_purchase`, `idle_prestige` and `idle_offline_return` events, sent through `AnalyticsManager` (consent respected) by `IdleController(analytics:)` and `IdleSession`.
- `zarvan_gameplay` `PrestigePanel` (gain preview, held bonus, confirm-before-reset) and `AchievementList` (progress bars, done state).
- `OfflineSummaryDialog(onDouble:)` and `IdleSession.doubleOffline`: an optional "Double it" button for a rewarded-ad flow (the game supplies the ad; the dialog pops `true` when earned). The dialog now pops `false` on Collect.
- `zarvan_gameplay` `ReturnNotifier` interface (+ `RecordingNotifier` for tests): `IdleSession` schedules a "generators are full" reminder at the offline cap when the app pauses and cancels it on resume.
- `TableCost` cost curve (`{"type": "table", "prices": [...], "tailGrowth": 1.5}`): exact hand-authored prices with a growth rule past the table, closed-form `totalCost` and bisecting `maxAffordable`; accepted by idle definitions and validated with paths.
- `zarvan_gameplay` generator milestones: `milestones: [{"owned": 25, "multiplier": "2"}]` multiplies a generator's output once enough copies are owned; reached milestones stack, and the definition validator reports bad ones with their path.
- `zarvan create --template idle_game`: a playable idle game driven by `assets/idle_game.json` (tap, generators, upgrades, save, offline catch-up) with a widget test. `zarvan upgrade` now repins `zarvan_gameplay` too; the CLI CI template matrix builds it.

### Fixed
- `InvestigateBehavior.timeout` was accepted but ignored. `HearingSystem` now keeps an `age` (seconds) on `memory['lastHeardSound']`, and the behaviour forgets a sound older than the timeout.
- `OfflineProgress.applyToTreasury` reported an empty summary when the wallet dwarfed the earnings (e.g. 1e300 coins): it diffed wallet balances, which lose the payout below the number's precision. The summary now comes from rate × time, so the dialog and the stats still count the payout. Found by the new idle performance-budget test.
- `BigNumber` quantises its mantissa to 14 decimals after every operation. Binary noise used to accumulate (`1000 - 10 - 10 ...` drifted to `989.9999999999999`, and a wallet drained by purchases ended a hair off zero, refusing an exactly affordable price).
- Viewport / aspect-ratio handling (`ViewportConfig`) did not work and was not even exported: its scale was `1/ratio` for every screen (so a matching screen was shrunk and letterboxed), `cover` equalled `contain`, and the camera re-applied the layout offset the widget had already applied. Rewritten as a pure rectangle layout (`contain`/`cover`/`width`/`height`, safe area), exported, with taps and camera-follow using the drawn area. **Breaking, but the feature never worked:** `minScale`/`maxScale`, `ViewportLayout.scale`/`worldToScreen`/`screenToWorld` and `Camera.viewportManager` are removed. Tested in `viewport_test.dart`.
- The real-time strategy builder component is `BuildWorker`, not `Builder` (which clashed with Flutter's `Builder` widget for anyone importing both).
- `build-release` produced commands Flutter rejects (`flutter build appbundle --keystore ...`, `flutter build ipa --team-id ...` do not exist), so signed builds could never work. Android signing now goes through a temporary `android/key.properties` and refuses to build if Gradle does not read it (otherwise Flutter signs with the debug key); iOS uses an `ExportOptions.plist` (generated for `--team-id`, or yours). Now tested (`release_plan_test.dart`) and documented in the new Releasing guide.
- `JobSystem`: every `dispatch` hung forever (the reply was type-matched as `JobResult<Output>` but arrives as `JobResult<dynamic>`), `dispatchBatch` before the workers were up indexed an empty worker list, a `shutdown` during start leaked workers, and jobs in flight at shutdown never completed. Now tested (`job_system_test.dart`) and documented.
- Error reporting no longer uses `dart:io` `Platform` (it throws on the web): `CapturedError.platform` and the Sentry device context use `currentPlatformName()`.

### Added
- `zarvan_gameplay` balance simulator: `simulateIdle` (deterministic greedy play, milestones, stall reasons) and `dart run tool/simulate.dart <game.json>`; sample game `example/cookie_clicker.json`; the idle guide now covers definitions, saving, screens and tuning.
- `zarvan_gameplay` data-driven games: `validateIdleDefinition` / `loadIdleDefinition` build a whole idle game (resources, generators, upgrades, achievements, prestige, offline rules) from one JSON file and report every problem with its path; `package:zarvan_gameplay/idle_logic.dart` is the Flutter-free entry point for tools.
- `zarvan_gameplay` persistence: `IdleSession` (save/load of the whole world with migration and offline catch-up, autosave, pause/resume, export/import codes), `SaveStore` (`MemorySaveStore`, `FileSaveStore`), `IdleLifecycleHost` widget. `IdleController.wallet` is now looked up from the world, so restoring a save never leaves it stale.
- `zarvan_gameplay` UI: `IdleController` (real-time stepping at 10 Hz, number-style switch, buy/tap/prestige entry points), `ResourceHeader`, `GeneratorList` / `GeneratorRow` (×1/×10/×100/Max), `UpgradeList`, `OfflineSummaryDialog`.
- `zarvan_gameplay` active play: `tapEarn` and timed `Boost` / `activateBoost` / `BoostSystem`.
- `zarvan_gameplay` progression: `IdleStats` (run/lifetime earnings, taps, play time), `PrestigeRule` + `performPrestige` (square-root-style gain, permanent currency as a multiplier, reset scope), `Achievement` + `checkAchievements` (stat goals with multiplier rewards). `IdleSystem` records earnings.
- Saving for long-lived games: `SaveMigrator` (versioned migration, refuses newer saves), `SaveCodec` (copyable `GSAVE1.<payload>.<checksum>` export/import with clear errors) in `zarvan_core`, and `AtomicSave` (crash-safe write with backup fallback) in `zarvan_core_io`.
- `zarvan_gameplay` (scaffold + first features): `Generator`, `Upgrade`, `IdleModifiers` components with schemas, `computeIncome` / `recomputeIncome`, `buyGenerator` (×1/×N/max, ownership cap, tech locks), `buyUpgrade`, `IdleSystem`.
- `CostCurve` (`GeometricCost`, `LinearCost`) with closed-form bulk `totalCost` and loop-free `maxAffordable`, and `ModifierStack` (named additive/multiplicative bonuses with a breakdown) in `zarvan_core`, for idle-game pacing.
- `OfflineProgress` / `OfflineConfig` (`zarvan_core`): cap, efficiency and minimum-away rules, clock-went-backwards safety, `catchUp` onto a `BigTreasury` with a gains summary, `untilCap` for reminders. Guide: `docs/concepts/idle-games.md`.
- `BigTreasury` (`zarvan_core`): named resources and per-second income as `BigNumber`s, all-or-nothing `spend`, `accrue` correct for any step size; registered as the `bigTreasury` component. The int `Treasury` is unchanged.
- `BigNumber` (mantissa/exponent, ~15 digits, range ~1e±9e15, immutable, JSON as `1.5e300`) and `formatBigNumber` (`1.23K` / `1.23e45` / engineering styles with rounding carry) for idle-game scale numbers. New package scaffold `zarvan_gameplay`.
- `Camera.shakeIntensity`: multiplies every camera shake (accessibility; bind it to `PlayerOptions.screenShakeIntensity`).
- Real-time strategy builder units: `BuildWorker`, `assignBuild`, `BuildSystem`, `placeBuilding(needsBuilder: true)`; construction only progresses while assigned team builders stand next to the site (more builders, faster). `installRealtimeStrategySystems(building: true)`. Shared `queueMoveNextTo` helper.
- Real-time strategy tech trees: `Producer.requires`, `Provides` (finished buildings unlock tech) and `TechState` / `grantTech` (unlock by name); `availableTech`, `missingTech`; `ProductionLockedEvent`.
- `PathfindingJob` (a `JobSystem` job) now does four-way A* over a tile grid instead of returning an empty path.
- Real Wave Function Collapse: `WFCRules` (learned with `WFCRules.fromSample` or stated by hand) and a propagating, restarting `WFCGenerator`; unsatisfiable rules throw instead of returning a broken level. (`WFCConfig.allowBacktracking`, which did nothing, is removed.)
- `AnalyticsManager.setConsent` / `hasConsent`: while off nothing is queued or sent, and turning it off discards what was queued.
- Studio updates window: signed release manifest check, per-item Accept / Later / Skip, checksum-verified atomic installs with retry, offline mode that keeps cached packs usable; `ReleaseManifestVerifier.fromPublicKeyBytes`. Configured via `updates` in `studio_prefs.json`; off by default. `zarvan_studio/tool/package_macos.sh` builds a `.dmg`.
- Shared-folder editing: `FileLock` (`zarvan_core_io`) advisory `<file>.lock`; the studio locks a level while open (banner, no saving, Take over when held by someone else); `studio lock` / `unlock`.
- Level diff and merge: `diffLevels`, `mergeLevels` (`zarvan_core`) and `zarvan studio diff` / `studio merge`, usable as a git merge driver. Entities match by name; conflicts keep ours and exit 1.
- Studio: a **Run game** button starts the project's own game as a separate process on the level being edited (unsaved edits included); failures are shown, not thrown.
- Studio: a Profiler switch in the preview shows live `WorldProfiler` data - step time, entity count, a step-time sparkline and the slowest systems.
- Networking: interest management. `StateSyncServer.addClient(interest: ...)` sends a client only the entities a rule admits (`nearbyInterest` for radius-based views); deltas are taken against what that client was sent, so departures are removed cleanly.
- Real-time strategy: gathering and building. `ResourceNode`, `Depot`, `Gatherer` with `assignGather` and `GatherSystem` (walk, harvest, haul to the nearest depot, deliver to the team `Treasury`); `placeBuilding` with `BuildFailure` reasons and `Construction` / `ConstructionSystem`; `installRealtimeStrategySystems(gathering: true)`. Producers and depots under construction are inert.
- Studio localization mechanism: `StudioStrings.t(key)` over the engine's `LocalizationManager`; translations are `~/.zarvan/locales/<code>.json`, the language is `locale` in `studio_prefs.json`. The project window is migrated; other screens follow.
- Studio: keyboard shortcuts are configurable. `~/.zarvan/studio_prefs.json` (`{"shortcuts": {"save": "mod+k"}}`) overrides the defaults for save, find, replace and project search; `mod` is Command on macOS and Control elsewhere. A bad binding disables that shortcut instead of breaking startup.
- Play-test hot reload: the studio passes `ASSET_DIR` to the game; the generated game reads levels from disk and restarts its scene when the level file is saved. `CallbackAssetHandler` (`zarvan_flutter`).
- Studio assets: an asset browser (sprite sheets with their sprites, other files by
  kind), a sprite picker behind the inspector's `sprite` field, level problems for
  sprites/atlases that do not exist, tile and prefab brushes with a stamp tool
  (one undo step per stamp), and "Save as prefab" from the selection.
- Studio: graphs are typed. Behavior trees and state machines are edited on the same
  pan/zoom canvas as dialogue graphs, validated for their own rules, exported to
  engine JSON in `assets/ai/` and (trees) imported from existing JSON. The project
  window lists graphs, creates new ones from a menu, and shows level and graph
  problems together. The standalone `bt_editor_web` package was removed.
- `behaviorTreeNodeKinds`, `stateMachineNodeKinds`, `GraphType`, `compileBehaviorTree`,
  `graphFromBehaviorTree`, `compileStateMachine`, `validateBehaviorTree`,
  `validateStateMachine` (`zarvan_core`).
- Real-time strategy, next layer: formations (`formationCells`, `commandSelected(formation:)`,
  `GridTapController(formation:)`), `SmoothGridToWorldSystem`, `RealtimeAISystem`
  (the turn-based AIs now drive real-time units too), and an economy: `Treasury`
  (fractional income, serialized carry), `Producer` / `ProductionSystem` / `queueProduction`,
  `UnitProducedEvent`, `ProductionStalledEvent`.
- Multiplayer sessions: `NetEndpoint`, `HostSession` / `ClientSession` (team
  assignment, server-side order validation, ping/pong clock sync) and, in
  `package:zarvan_core/zarvan_core_io.dart`, a real `WebSocketEndpoint` /
  `WebSocketListener` / `connectWebSocket`. Docs: networking guide and tutorial 4.
- `ObjectiveAI` plays the carry rules: carriers deliver, the nearest unit fetches loose
  flags, guards chase an enemy carrier, a `Vip` keeps out of reach.
- Escort and capture-the-flag rules: `Vip` (its death loses the game), `Flag`
  (picked up by enemies, carried, dropped on carrier death), `DeliveryZone`,
  `FlagRules`, and the pickup/drop/capture events; works turn-based and real-time.
- Real-time strategy: `RealtimeOrderSystem` (continuous movement and cooldown
  combat, auto-engage), `RealtimeStats`, `LastTeamStandingSystem`, `FlowField` /
  `FlowFieldCache` (one search shared by a group), `installRealtimeStrategySystems`,
  `GameConfig.fixedTimestepSeconds`, and `localTeam` for taps/selection. A world
  with no turn clock is real-time.
- Determinism fix: `OrderSystem`, `RealtimeOrderSystem` and the AIs now process
  units in entity-id order. Store order depends on history, so a world restored
  from a snapshot used to resolve contested cells differently from the original.
- Objectives: `Objective` capture points (taken by standing on one as your turn
  begins), optional `ObjectiveRules` hold-to-win, `ObjectiveCapturedEvent`, and
  `ObjectiveAI` (garrison, engage, march, spread).
- `FogShadeSystem` (`installStrategySystems(fogShade:)`): draws fog of war for
  the local team and hides enemy sprites in unseen cells (`FogHidden`). The
  `strategy_game` starter now has fog, a `TacticalAI` opponent that explores,
  terrain and a move-range highlight.
- `OverwatchOrder` / `OverwatchTriggeredEvent`: a unit holds its points and
  shoots the first enemy to move into its range, stopping that enemy mid-path.
  `resolveAttack` applies a hit immediately (what `installCombat` uses per event).
- `MoveRangeHighlightSystem` (`installStrategySystems(moveHighlight:)`), and a
  `strategy_game` starter with a real terrain `TileMap` (forest costs 3,
  mountains block) read by `GridNavigator.fromTileMap`.
- Turn-based: per-unit `AttackProfile` (ranged attacks, per-unit cost),
  `StatusEffects` (+ `applyStatus`, `StatusAppliedEvent`/`StatusExpiredEvent`,
  ticked at the owner's turn start), `DefendOrder`, `TacticalAI` (focus fire,
  retreat, exploration, hold), and `spawnStrategyUnit(attackRange:, attackCost:)`.
- Local split-screen: `SplitScreenView` draws one shared `World` through up to
  four cameras (`SplitScreenLayout.rects`), stepping it exactly once
  (`EngineView.stepsWorld`); `installPlatformerSystems(additionalPlayers:)`
  gives each extra player their own input, ladder and ledge-grab systems.
- Networking foundation in `zarvan_core` (`lib/src/net/`): `WorldSnapshot` /
  `WorldDelta` (capture, restore with original entity ids, entity-level diffs),
  `StateSyncServer`/`StateSyncClient` (deltas against the client's last
  *acknowledged* tick, so loss never breaks them), `RollbackSession`
  (prediction, rollback and replay, authoritative correction),
  `PositionHistory` (lag compensation), and a seeded `LoopbackLink` with
  latency/jitter/loss for deterministic tests. `EntityManager.ensureAlive` and
  `World.setTick` support restoring state.
- Scene transitions `slideLeft/Right/Up/Down`, `crossfade` and `pixelDissolve`.
  They draw a snapshot of the outgoing scene over the incoming one
  (`SnapshotTransition`), so they need no second `World`.
- Asset hot-reload: `AssetHotReloader` polls an `AssetSource` (a directory via
  `directoryAssetSource`) and reloads changed levels (`LevelAssetHandler`, via
  `LevelHandle`, so a broken edit leaves the running level untouched) and
  sprite atlases (`AtlasAssetHandler`). `AtlasRegistry.tryResolve`; the
  normal-mapping texture cache no longer goes stale when an atlas is replaced.
- Profiling and debug tools: `WorldProfiler` (`world.profiler = WorldProfiler()`)
  times every system and the event flush; `World.componentCounts()`;
  `FrameTimingMonitor` (Flutter build/raster/GPU times, jank counting);
  `FrameStats` history; and a `DebugOverlay` with frame/step/raster/memory
  graphs, a profiler table, a component census, aliased input display and an
  entity inspector.
- `ActionAliases` (`zarvan_core`) and `InputController.aliases`: friendly names for
  input actions, shown by the keyboard and gamepad remap menus.
- Turn-based strategy support (see the [turn-based guide](docs/concepts/turn-based-strategy.md)): turn clock, JSON orders,
  weighted 8-way grid navigation, combat and victory, per-team fog of war,
  selection and tap input, an AI turn driver, the `zarvan_gameplay` package and
  `zarvan create --template strategy_game`.
- Documentation site (MkDocs Material) published to GitHub Pages: new
  architecture and turn-based concept guides, tutorials 2 and 3, tested recipes,
  and generated component/events/CLI reference pages.
- `zarvan studio validate [project]`: checks every level under
  `assets/levels` against the engine's component schemas and exits non-zero on
  errors (`--strict` also fails on warnings, such as an exit the player cannot
  reach).
- `Core schema library`: a pure-Dart package holding every component's schema, so the
  CLI and the studio validate levels without importing Flutter.
- `zarvan studio export-levels`: re-writes levels in one canonical format,
  validating each first (invalid levels are left unchanged).
- `zarvan studio project-manifest`: writes `project.json` (name, engine ref,
  levels), keeping keys it does not own.
- `zarvan studio import-tmx`: converts a Tiled map into a validated level.
- Studio data model (in `zarvan_core`): `LevelDocument`, undoable edit commands
  with `CommandHistory`, and `LevelValidator`.


### New engine features (round 6)

- Scene transition effects: fade and iris transitions between scenes,
  configurable duration/easing. `SceneTransitionType`/
  `SceneTransitionConfig`/`SceneTransition`/`SceneTransitionSystem`
  (`logic/scene_transition.dart`) plus
  `SceneController.loadSceneWithTransition`/
  `GameRunner._loadSceneWithTransition`, which play the same config
  twice — once covering the outgoing scene, once revealing the
  incoming one — around the existing `World`-per-scene swap, reusing
  `ScreenTint` (fade) and `ClipShape` (iris) rather than needing true
  multi-scene rendering.
- Save slot thumbnails: `SceneController.captureScreenshot`
  (`logic/game.dart`/`logic/scene.dart`) wraps the base scene's
  `EngineView` in a `RepaintBoundary` and snapshots it as PNG bytes —
  meant to feed `SaveGame.save`'s existing `thumbnail` parameter right
  before saving. `SaveSlotMenuScene` (`ui/save_slot_menu_scene.dart`)
  now decodes each slot's saved thumbnail (if any) during `populate`
  and shows it beside that slot's button, via a new
  `ButtonMenuScene.onButtonSpawned`/`trackExtraEntity` extension point
  (`ui/button_menu_scene.dart`) rather than branching on scene type
  inside `_spawnButtons` itself.

### Hardening pass (round 4)

- **`ButtonMenuScene`/`DialogueBoxScene` never re-spawned choice
  buttons when the current dialogue node changed**: `populate` only
  ever spawned buttons once, so a tap that correctly advanced the
  `DialogueRunner` to a new node left the previous node's now-stale
  buttons on screen with no way to act on the real ones underneath.
  Added `ButtonMenuScene.refreshButtons` (destroy-then-respawn, via a
  new `spawnMenuButton` return type tracking both entities a button
  spawn creates) and called it from `DialogueBoxScene.update` whenever
  `runner.currentNode.id` changes (`ui/button_menu_scene.dart`,
  `ui/dialogue_box_scene.dart`, `ui/menu_button_atlas.dart`).
- **`DialogueBoxScene.loadAssets` overriding without calling
  `super.loadAssets()`** left every choice button's `Sprite` pointing
  at the unregistered `kMenuButtonAtlasId` — `AtlasRegistry.resolve`
  throws uncaught mid-paint, silently killing the dialogue text and
  every choice button drawn after it in the same frame. Fixed by
  starting from `super.loadAssets()` (`ui/dialogue_box_scene.dart`).
- **Flutter Web's CanvasKit renderer had no default typeface for
  `Text`** until a custom font is bundled or its own default-font
  fetch succeeds — `Text` laid out with correct size/position but
  painted zero visible glyphs on web whenever that race was lost.
  Bundled Roboto Regular as `EngineDefault`
  (`assets/fonts/EngineDefault-Regular.ttf`, declared in
  `pubspec.yaml`), pinned every `Text`'s `fontFamily` to it
  (`rendering/engine_view.dart`), and awaited loading it once via
  `FontLoader` before a scene's first frame (`logic/game.dart`).
  Caching that load in a `static` field meant one transient asset-load
  failure (or a slow/never-replying mock asset channel under
  `testWidgets`) permanently broke every later scene load for the rest
  of the process — bounded the wait with a timeout and only cache a
  *successful* load, retrying from scratch otherwise
  (`logic/game.dart`).

### Hardening pass (round 3)

- **`HearingSystem` could silently stop working for a new `World`**:
  its "subscribed already" flag lived in a global
  `Map<int, bool>` keyed by `identityHashCode(world)`, which is only
  unique while the original `World` is reachable — once an earlier one
  was garbage-collected, a later `World` could reuse its hash and
  inherit a stale "already subscribed" entry, so it never actually
  subscribed and never heard any `SoundEvent`. Switched to an
  `Expando<bool>`, which ties the flag's lifetime to the `World`
  instance itself (`ai/hearing.dart`).
- **`PatrolBehavior` clobbered vertical velocity every tick**:
  `_PatrolStepAction.apply` hardcoded `Velocity(vx, 0)` instead of
  preserving `vy`. Since `AISystem` runs after `GravitySystem`/
  `MovementSystem`, this silently discarded whatever vertical speed
  gravity had accumulated that tick — a gravity-affected patroller
  never actually fell (`ai/patrol_behavior.dart`).
- **`PatrolBehavior.avoidLedges` flipped direction every tick while
  airborne**: its ground-ahead probe only checks a short strip directly
  below the entity's *current* y, so while still falling from well
  above the floor it read as "no ground ahead" on every tick regardless
  of real level geometry, oscillating direction with near-zero net
  movement well before reaching an actual ledge. Gated the probe on
  `PlatformerController.grounded` when a controller is present
  (`ai/patrol_behavior.dart`).
- **`DialogueBoxScene` positioned its background/text against
  `World.width`/`height`** instead of the viewport — on a level with
  large world bounds (e.g. `test_game`'s 4000x1440 prison level) this
  sent the dialogue background and text thousands of pixels
  off-screen, leaving only the portrait (positioned with its own
  literal constant) visible. Replaced with a fixed 800x600 screen-space
  reference matching the portrait's own constants
  (`ui/dialogue_box_scene.dart`).
- **The `colorblind.frag` shader failed to compile under Impeller**:
  `uniform int uColorblindType` hit "Non-floating-type struct member
  ... is not supported," breaking `flutter test`'s asset bundling for
  every `zarvan_flutter`-dependent package. Changed the uniform to
  `float`, rounded on read (`shaders/colorblind.frag`).
- Extracted `setVelocityX` (`ai/velocity_helpers.dart`): the "set `vx`,
  preserve `vy`" pattern was independently duplicated across every AI
  `Action` in `zarvan_gameplay` (`FollowBehavior`, `PatrolBehavior`,
  `PathFollowBehavior`, `InvestigateBehavior` — 8 call sites, 5 files),
  which is exactly how the `PatrolBehavior` vy-clobbering bug above got
  introduced in the first place.
- Fixed several stale/broken test fixtures surfaced while getting
  `zarvan_gameplay`'s suite green: `behaviors_test.dart` and
  `platformer_edge_cases_test.dart` still constructed the removed core
  `PathPoint` instead of `PlatformerPathPoint`;
  `investigate_behavior_test.dart`'s `HearingSystem`-integration tests
  under-simulated landing time and placed sounds exactly on tile
  boundaries (occluded by `raycastTileMap`'s line-of-sight check);
  `patrol_behavior_test.dart` never actually registered an `AISystem`,
  so every assertion was incidentally checking an inert entity rather
  than `PatrolBehavior` itself.

### New engine features (round 5)

- Dialogue / branching-conversation system: `DialogueGraph`/
  `DialogueNode`/`DialogueChoice` (`content/dialogue.dart`, plain-JSON
  round-trip like `Level`/`Cinematic`) plus a `DialogueRunner` driven
  on demand (not a `System`) that resolves choices through
  `StringTable` and emits each choice's event onto `EventBus`.
  `DialogueBoxScene` (`ui/dialogue_box_scene.dart`) renders it.
- AI steering primitives: `seek`/`arrive`/`wander`
  (`ai/steering.dart`) — plain functions, not `Behavior`s, meant as
  shared math for `FollowBehavior`/`AvoidanceBehavior` to call into,
  the same relationship `collision_math.dart` has to
  `PlatformerSystem`/`TileCollisionSystem`. `arrive` in particular
  gives a decelerating approach instead of `FollowBehavior`'s existing
  hard stop/start at `stopDistance`.
- `FollowBehavior.jumpAcrossGaps`: an NPC blocked by a gap it's
  physically capable of clearing now requests a real jump (via
  `PlatformerController.jumpRequested`, the same field player input
  sets) computed from the same arc math `JumpSystem` uses, instead of
  just walking up to the edge and stopping.
- `AttackSystem.requireLineOfSight`: gates melee/ranged attacks on
  `WorldView.hasLineOfSight`, the same convention
  `FollowBehavior`/`FleeBehavior` already use — an attacker behind a
  wall from its target no longer fires through it. Cooldown still
  ticks down while blocked.
- Hearing / sound propagation: `SoundEvent` (`ai/hearing.dart`) is an
  `EventBus` event any system can emit; `HearingSystem` matches it
  against every `HearingComponent`-bearing entity's range and tile
  occlusion (reusing `raycastTileMap`'s traversal) and writes a heard
  position into that entity's `AIState.memory` blackboard.
  `InvestigateBehavior` (`zarvan_gameplay`) consumes it to walk the
  NPC toward the last-heard sound.
- TileMap collision layers/groups: `Collider.collisionGroup`/
  `collisionMask` and a matching per-tile-id `TileMap.collisionGroups`
  bitmask, checked by both `CollisionSystem` and
  `TileCollisionSystem` — lets a level or spawn helper put player,
  enemies, and projectiles in different collision groups (e.g. so
  enemies stop colliding with each other) without affecting who still
  collides with solid tiles.
- Camera shake enhancements: `Camera.shake` grew named params
  (`frequency`, `decay`, `impulse` for a sharp one-time hit vs.
  sustained, `axis` for per-axis shake, `stack` for additive multiple
  shakes) on top of the original `shake(magnitude, duration)`.
- TileMap auto-tile bitmask debug overlay:
  `EngineView.showAutoTileBitmask` draws each auto-tiled cell's
  computed neighbor bitmask with a hover tooltip, now also wired
  through `GameConfig.showAutoTileBitmask`/`Scene.showAutoTileBitmask`
  so a game can actually turn it on (previously implemented only in
  `EngineView` itself, unreachable from any real app).

### Performance (round 5)

- Single-pass ambient-lighting shader (`ambient_lighting.frag`):
  computes the combined darkness mask for every light in one fragment
  shader invocation instead of the legacy `saveLayer` + per-light draw
  path (1 draw instead of 1+N). Opt-in via
  `EngineView.singlePassLighting`/`GameConfig.singlePassLighting`
  (default `false`); falls back to the legacy path for any light using
  `castsShadows`, `coneAngle`, or `useGpuShadows`.

### Documentation

- Added a top-level `docs/` tutorial/concept layer (`docs/README.md`,
  `docs/getting-started.md`, `docs/concepts/{ecs,content-as-data,
  agent-api,rendering,platformer}.md`, `docs/tutorials/01-hello-world.md`,
  `docs/examples/{README,spawn-enemy-with-patrol-ai,health-bar,
  save-load,custom-behavior}.md`), written for both human developers and
  AI coding agents, with every code sample checked against current
  signatures under `packages/*/lib/src/` rather than reconstructed from
  memory of similar engines.
- Root `README.md`: added badges (placeholder pending a pub.dev
  publish), a "Why not Flame/Unity/Godot" section, a License section,
  and links into the new `docs/` tree.
- Fixed stale `Game.populateWorld`/single-scene quickstart examples in
  `packages/zarvan_flutter/README.md` and
  `packages/zarvan_gameplay/README.md` — that API was replaced by
  `Game.createInitialScene()` + `Scene.populate(world, scenes, state)`
  a while ago (see `Scene`'s doc comment, which already referenced the
  old name only to explain the rename), but both READMEs' quick-start
  code samples hadn't been updated to match and would not have
  compiled against current source.
- Documented `zarvan pack-assets` in `packages/zarvan_cli/README.md`
  (previously undocumented there despite being referenced from the
  root README and used by real projects).

### Performance (round 4)

- Particle rendering: plain (spriteless) particles now batch through
  one `Canvas.drawAtlas` call per `zIndex` via a new tiny cached
  `ParticleDotTexture`, instead of one `drawCircle`/`Paint` pair per
  particle — the same win `_collectSpriteItems`'s existing sprite
  batching already gets, now applied to the same shape of problem for
  particles (a single torch alone can have 30-50 active at once).
  Falls back per-particle to the original `drawCircle` path for any
  frame before the texture's one-time async generation resolves
  (typically within the first frame or two) or for a particle that
  carries its own registered `Sprite`. A real pixel-sampling test
  proves multiple batched particles still render at their own distinct
  position/color, not just "doesn't crash."
- `_collectParticleItems` no longer does a `Sprite` component-store
  lookup per particle when nothing in the world has a `Sprite`
  attached to a particle entity at all (the common case, since
  `ParticleSystem` itself never attaches one) — checked once per frame
  instead of once per particle.
- `AnimationClip.sequence` is now memoized by its full argument set —
  a call site that rebuilds the same sequence repeatedly (e.g. from
  `Scene.populate`, which reruns on every scene reload/room
  transition) gets the same cached instance back instead of
  re-running `List.generate`/reallocating a fresh clip every time.

### Performance (round 3, unverified — see TODO.md)

- `Light2D.useGpuShadows`'s GPU shadow pass now composites with
  `BlendMode.screen` instead of `BlendMode.plus` — a candidate fix for
  the known multi-light oversaturation bug (a mechanistically-explained
  hypothesis: the shader's `falloff()` plateau draws a fully opaque
  disc over 60% of a light's radius, and unbounded `plus` let two such
  discs overlapping saturate to solid white). `screen` is bounded and
  mathematically can't do that. Zero live risk — `useGpuShadows`
  still defaults `false`, `test_game` still doesn't enable it — but
  **not yet confirmed fixed on a real device**; see TODO.md before
  relying on this.

### New engine features (round 4)

- `Gravity.fallMultiplier`: an extra gravity multiplier `GravitySystem`
  applies only while an entity is already falling (`Velocity.y > 0`),
  independent of `Gravity.scale` (which speeds up rise and fall
  equally, changing jump height/reach too). The standard "floaty rise,
  snappy fall" platformer feel — `1` (default) is no asymmetry,
  identical to every jump before this field existed.
- `ParallaxLayer.fitHeight`: stretches a background region to exactly
  the viewport's height instead of native size (optionally tiled).
  Existing tiling (`tileY`) only looks right for art authored as a
  seamless repeatable strip — repeating a one-off painted vista (its
  own full sky-to-ground composition) stacks visibly duplicate copies
  of the whole scene. `fitHeight` guarantees full coverage for that
  kind of art regardless of viewport size, at the cost of a non-uniform
  stretch. Found via a real content bug: a level's background mural,
  native-sized and centered, only covered part of the viewport,
  leaving a gap; naively enabling `tileY` "fixed" the gap but
  duplicated the whole scene instead.
- Melee (sword) and ranged (gun) combat: a new `Weapon` component
  (`WeaponKind.melee`/`ranged`, damage, cooldown, range/speed) plus
  `AttackSystem`, which fires on an `"attack"` input action or a
  directly-set `attackRequested` (for AI/touch-button use). Both kinds
  reuse the already-shipped `spawnProjectile`/`installProjectileDamage`
  — a melee swing is a zero-velocity, short-lived projectile positioned
  ahead of the attacker, so no new hitbox/collision machinery was
  needed.
- Positional/spatial audio: `AudioManager.playPositionalSound` pans and
  attenuates a one-shot SFX by distance from a listener position (the
  camera, typically), via a new pure `positionalAudioParams` helper —
  computed once at trigger time, not tracked live per frame.
- Tilemap auto-tiling: `TileMap.withAutotile` resolves a designer's
  single placed "wall" tile id into the correct edge/corner sprite
  variant per cell, via the standard 4-bit neighbor bitmask
  (`autotileBitmask`) — a load-time transform, so `EngineView`'s
  per-frame tile rendering needed zero changes.
- `SaveGame.listSlots()` enumerates every slot with a save currently
  stored, for a slot-picker UI that doesn't want to hardcode slot names
  up front.
- Gamepad support: `GamepadController` maps generic button/axis ids
  (matching the W3C standard gamepad button order) to the same logical
  actions keyboard and touch already write into `InputState` — the
  transport-agnostic binding layer any gamepad plugin's raw callbacks
  can wire into. `GamepadBindingsStorage` persists button bindings the
  same way `InputBindingsStorage` does for the keyboard.
- `zarvan lint --playable`: flood-fills a level's non-solid tiles
  from its spawn entity and reports any other entity not reachable —
  catches an item/exit sealed off behind solid tiles that plain
  schema validation can't see.

### Bug fixes (round 2)

- **A dusk/night `DayNightCycle` scene rendered brighter than its
  configured `ambientBrightness`**: `ambientColorArgb` held hand-
  darkened hues on a schedule independent of `timeOfDayBrightness`,
  so a still-bright color composited at a brightness-driven alpha —
  visually confirmed as a dark dome that failed to actually darken the
  revealed area around the player's own light. Fixed with two scaling
  passes: `DayNightCycle.ambientColorArgb` now scales its hue toward
  black by `timeOfDayBrightness` before weather blending, and
  `EngineView._effectiveAmbientColorArgb` does a second pass toward
  black by the scene's own `ambientBrightness` (a multiplier
  `DayNightCycle` has no way to know about on its own). Verified via a
  real pixel-sampling regression test mirroring dusk +
  `ambientBrightness: 0.25`.

### Performance (round 2)

- `Light2D.shadowEdgeSoftness` defaults to `8`, not `0` — a torch with
  no explicit value in its level JSON was still paying for a real
  `MaskFilter.blur` on its shadow-casting reveal paint. Proven via a
  controlled, screenshot-only on-device A/B (identical input recipe
  both times) to be the dominant raster-thread cost for a scene with
  several shadow-casting lights on screen at once: **raster avg
  3.0ms→1.7ms, max 5.7ms→2.6ms** with it set to `0` — a ~45-55%
  reduction. No engine code change; a level-authoring fix.
- New diagnostics for finding costs like the one above without a full
  DevTools session: `FrameStats.onSpike`/`spikeThresholdMs` (fires the
  instant a frame exceeds a threshold) and
  `EngineView.showPerformanceOverlay`/`GameConfig.showPerformanceOverlay`
  (Flutter's own raster/UI-thread bar-graph widget, wired end to end
  through `GameRunner`).
- `EngineView`'s whole ambient-lighting pass is now skipped when the
  resulting darkness would round away to fully transparent anyway
  (`ambientBrightness` above a `1 - 0.5/255` threshold, the exact
  8-bit alpha-rounding boundary) — zero visual risk, since the skipped
  work would have been invisible regardless.
- A concrete, mechanistically-explained (not yet device-confirmed)
  hypothesis for the `Light2D.useGpuShadows` oversaturation bug is now
  recorded on its own doc comment and in `TODO.md`: `light_shadow.frag`'s
  `falloff()` is flat at full strength out to 60% of a light's radius,
  drawing a fully opaque white disc there for an untinted light,
  composited with unbounded `BlendMode.plus` — two such plateaus
  overlapping (ordinary torch spacing) saturates the overlap to solid
  white well before any third light contributes.

### Performance

- `pack-assets` now bin-packs with a real MaxRects (Best Short-Side-Fit)
  algorithm instead of a row/shelf packer — noticeably denser output for
  a mixed-aspect-ratio sprite set, since a shelf packer wastes space
  sizing every row by its tallest item.
- `EngineView`'s debug overlays (`showColliderDebug`) now batch every
  collider circle into one `Path`/`drawPath` call and every tile border
  into one `Path` per collision kind (solid/one-way/slope), instead of
  one `drawCircle`/`drawRect` per collider/tile.
- New `AtlasRegistry.unregister(id)` actually disposes an atlas's
  decoded `ui.Image`, releasing its GPU texture — the registry
  previously had no way to release memory for an atlas a game is done
  with (e.g. after leaving a room for good).
- `CollisionSystem` now reuses one `SpatialHash` instance across ticks
  (rebuilt only when cell size or world width changes) instead of
  constructing and discarding a fresh one every `update()`.
  `SpatialHash` itself was rewritten with an active-key list + a
  recycled-bucket pool so `clear()` no longer needs to drop and
  reallocate its cell map every tick, while still bounding it to only
  cells touched in the current cycle (an earlier "empty buckets in
  place" attempt at this same fix regressed n=100 collision-tick cost
  3-4x, caught by `collision_system_benchmark.dart`, because it let
  every cell an entity had *ever* visited stay resident forever).
- `pack-assets` gained a `--scales` flag: pack the same source images
  at multiple resolution tiers (e.g. `--scales 0.5,1.0,2.0`), writing
  each tier with Flutter's own `@<scale>x` asset-variant suffix
  (`atlas@0.5x.png`) so a game can ship low/high-DPI variants without
  a second packing pass.
- `AudioManager.playSound` now pulls from a small pool of reused
  `AudioPlayer`s instead of constructing a new one per call.
- New opt-in `Light2D.cacheShadowGeometry`: when a shadow-casting
  light's position/radius/cone/ray-count/etc. are all bit-identical to
  the previous frame, `EngineView` reuses last frame's raycast-sweep
  distances instead of re-running it — a cache hit is pixel-identical
  to the uncached path, a miss invalidates completely and immediately
  (no interpolated lag, unlike the reverted `shadowSmoothingSeconds`
  approach). Off by default; doesn't detect `TileMap` content changes,
  so a game enabling it near destructible geometry must force
  invalidation itself.

### Asset packing

- New `zarvan pack-assets` command (`zarvan_cli`): recursively
  scans a directory of level image assets and packs them into one
  sprite sheet PNG + a region manifest, written in the exact
  `{"regions": {"name": {"x","y","w","h"}}}` shape
  `SpriteAtlas.fromManifest` (`zarvan_flutter`) already reads — no new
  loading code needed on the consuming side. Run it as a pre-build step
  ahead of `flutter run`/`flutter build` instead of loading one
  `SpriteAtlas` per source sprite at runtime.
- New `GameConfig.packedAtlasId`/`packedAtlasImage`/`packedAtlasManifest`
  (all `null` by default — no behavior change for an existing game):
  `GameRunner` auto-registers the packed atlas into every loaded
  `Scene`, decoding it once and reusing that same `SpriteAtlas` across
  scene switches rather than re-decoding per load; a scene that already
  registers something under the same id wins over the auto-
  registration, not clobbered by it. Gated by a new compile-time
  `usePackedAtlas` flag (`--dart-define=USE_PACKED_ATLAS=false` to fall
  back to per-scene loading while iterating on art) — the literal
  "build flag" mechanism requested.

### Bug fixes

- **`grounded` flickered false every other tick while resting on solid
  ground**: `resolveSolidCircleAabb`'s overlap test used `distSq >=
  radius * radius` to mean "no overlap," but an entity resolved to
  rest exactly on a surface (`pos.y = top - radius`, set by the very
  same function) sits precisely on that boundary — `>=` treated
  "touching" as "not touching," so `grounded` (reset every tick by
  `PlatformerSystem`, only re-set additively by a fresh detection)
  read false every other tick once settled: `GravitySystem` saw the
  false tick and nudged `vel.y` up, `MovementSystem` moved the entity
  a fraction of a pixel into the surface, and the next tick's
  detection caught it and snapped back — invisible in position, but
  very visible in `grounded` itself. With `JumpSystem`'s default
  `coyoteTimeSeconds: 0`, a jump only fires on an exact grounded tick,
  so roughly half of all jump presses while standing still were
  silently dropped; anything driving a falling/idle animation off
  `!grounded` flickered every other frame. Fixed by making the check
  strictly `>` — found live via a temporary debug readout in
  `test_game` showing `grounded: false` with `vy: 0.0` and an
  unchanging `y`, i.e. genuinely at rest, not actually falling.
- **A non-solid `TileMap` tile (e.g. `ladderTileIds`) rendered
  identically to a solid one**: `_collectTileMapItems`'s color lookup
  only special-cased `oneWayTileIds`/slope ids, so anything else —
  including a ladder, which the physics correctly treats as fully
  walk-through — fell through to the same opaque solid-tile gray as an
  actual wall. Visually indistinguishable from a real wall standing
  right next to the player. Ladder tiles now get their own translucent
  tan, matching the "translucent = passable" convention `oneWayTileIds`
  already established.
- **`LadderSystem` zeroed a jump's `Velocity.y` just from touching a
  ladder tile, even without pressing up/down**: it engaged climb
  override — `vel.y = 0` (or a climb speed) and `grounded = false` —
  on any `onLadder` overlap, regardless of input. A jump arc that
  merely passed through or near a ladder tile (or, as in `test_game`,
  a coin placed inside the ladder's own tile column, so jumping toward
  the coin necessarily crosses it) had its vertical velocity silently
  killed the instant the collider touched the tile, well before the
  player ever meant to grab the ladder — read live as "jump/falling is
  broken near the first coin." Now only engages while up or down is
  actually held that tick; a jump through/near a ladder is completely
  unaffected, and letting go of up/down mid-climb now stops overriding
  `vel.y` (lets gravity/whatever else apply) instead of freezing in
  place.
- **Shadow-casting lights flickered while moving**: `raycastTileMap`'s
  grid DDA traversal picked which axis to step with a strict `<`
  comparison between `tMaxX`/`tMaxY` — for a ray passing near a
  tile-grid corner (always true for *some* ray, since shadow-casting
  samples all the way around a light) those two values nearly tie, and
  which one a continuously moving light's position made momentarily
  smaller could flip from one frame to the next, changing whether a
  corner-adjacent solid tile blocked the ray. Now steps both axes
  together whenever they're within a small epsilon, treating the ray
  as passing exactly through the shared corner — deterministic
  regardless of a sub-pixel origin move.
- **Tilemap tiles rendered as flat placeholder colors, with no way to
  show real textures**: new `TileMap.atlasId`/`regionByTileId` let
  `EngineView` draw a tile id's actual atlas region instead of its
  debug color — `test_game`'s level now shows real dirt texture on its
  ground/platforms instead of flat gray blocks.

### Lighting quality

- **One-way platforms never blocked light/shadows**: new opt-in
  `Light2D.blockOneWayPlatforms` (`false` default) threaded into the
  shadow-casting raycast — a one-way platform renders as an opaque-
  looking surface but let light shine straight through by default;
  set it per light that's actually near one.
- **Flat/artificial, then "cartoony," then still-too-hazy light
  falloff + hard, faceted shadow edges**: three iterations landed on a
  *plateau* shape — full strength held flat out to 60% of the radius
  (the light's body reads as a real, solidly-lit area) then falling
  off only over the remaining 40% — instead of a curve that dims from
  the very center, however smooth. Softness now lives only at the
  edge, not smeared across the whole light. A shadow-casting/cone
  light's visibility-polygon edges get a blur (once per light per
  frame, not per sampled ray, so it costs nothing extra as
  `shadowRayCount` scales) instead of a hard cutoff, driven by a new
  configurable `Light2D.shadowEdgeSoftness` (default bumped from an
  initial `3` to `8` — reported live as too subtle to read as soft at
  all against a typical light radius).
- **A light attached to a moving entity didn't follow fixed-timestep
  interpolation**: `_drawLighting` now runs each light's position
  through the same `_interpolated` blend `Sprite`/`Particle` rendering
  already uses whenever `EngineView.fixedTimestepSeconds` is set — a
  light used to visibly lag/step relative to its own entity's smoothly-
  interpolated sprite; a no-op when fixed-timestep isn't in use.
- **Only `TileMap` geometry cast shadows**: new opt-in
  `Collider.blocksLight` (`false` default) — a shadow-casting light's
  per-ray raycast now also checks every light-blocking `Collider`
  (crates, pillars, closed doors — any solid prop not baked into the
  tile grid), taking whichever hit (tile or collider) is nearer, the
  same way multiple `TileMap`s already merge.
- **Overlapping lights didn't add brightness**: new opt-in
  `Light2D.overbrightIntensity` (`0` default) — a separate, plain-white
  additive (`BlendMode.plus`) glow pass against the real scene colors,
  independent of the brightness-reveal pass (which alone can only ever
  erase darkness back to "fully revealed," never past it). Two
  overlapping lights with this set now genuinely stack brighter.
- **A light revealed open air, not just surfaces**: new
  `Light2D.openAirFalloffScale` (`1.0` default) — for a shadow-casting
  light, any ray that travels its *entire* radius unobstructed
  (genuinely open air, e.g. sky above an outdoor level) is pulled in to
  `radius * openAirFalloffScale`; a ray that hits a real surface short
  of the radius is left untouched either way, so a light still fully
  illuminates whatever it's actually next to.
- **Shadow flicker while the light source moves**: root cause was the
  grid-raycast tie-break jitter (see above), already fixed there. A
  same-round attempt at an additional smoothing layer
  (`Light2D.shadowSmoothingSeconds`, exponentially blending each ray's
  distance toward its raw value over time) turned out to read as the
  shadow visibly *lagging*/animating into place instead of tracking
  the light exactly — reported live as "animating instead of casting
  real." Real light has zero transition delay, so `test_game`'s player
  light no longer sets it; the field stays available (`0` default,
  opt-in) for a game that deliberately wants that softened look, but
  the tie-break fix is the actual correct fix for the flicker.
- **Frame-rate cap**: new `EngineView.maxFps`/`GameConfig.maxFps`
  (`null` default, uncapped) skips a ticker callback outright when it
  arrives sooner than `1 / maxFps` since the last processed one — a
  stable, platform-independent simulation/render rate instead of
  however fast a given display happens to run.
- **`maxFps` cap read as uneven/"not solid" rather than a clean rate**:
  the throttle compared each raw callback's timestamp against the
  *last processed* callback's own (jittery) timestamp — on a display
  whose refresh interval isn't an exact multiple of `1 / maxFps` (a
  90Hz or 120Hz phone capped to 60fps, reported live: "why cant be
  solid 60"), that produces alternating real frame gaps (e.g. ~11ms
  then ~22ms on 90Hz→60fps) even though the long-run average genuinely
  hits the target rate — visible as uneven pacing, not a real dropped
  frame. Fixed by scheduling against a virtual clock (`_nextTickDue`)
  that advances by exactly `1 / maxFps` every processed frame instead
  of re-anchoring to wherever the last raw callback happened to land;
  a stall (app backgrounded) resyncs the virtual clock to now rather
  than bursting through a backlog. New regression test in
  `fixed_timestep_test.dart` asserts every processed `dt` stays within
  6ms of the 60fps target under simulated 90Hz raw callbacks — a
  skip-based scheme fails this by alternating ~11ms/~22ms gaps.
- **A light always affected the whole screen regardless of any
  entity's `zIndex`** (reported live: "if light emitted from character
  z-index and not in z-index of that object why it should affect it"):
  the ambient-darkness pass was one full-screen darken-then-reveal
  layer drawn after every sprite, with no concept of z at all. New
  opt-in `Light2D.minZIndex`/`maxZIndex` (both `null` by default — no
  restriction, identical to the original behavior at no extra cost)
  scope a light to a z-band; `EngineView` implements this by splitting
  the z-sorted draw list into bands at every light's z boundary and
  compositing each band's own darkness/reveal pass in isolation before
  the next band draws on top, so a torch scoped to the ground layer
  can no longer bleed light onto a foreground overlay or background
  parallax layer sitting at a different `zIndex`. Real bug caught only
  by a genuine pixel-sampling test (not the usual "renders without
  crashing" pattern): each band's darkness rect was unconditionally
  full-screen, so a *later*, unlit band's rect painted solid black
  over the *entire* accumulated canvas, silently erasing every earlier
  band's already-revealed content. Fixed by compositing a banded
  darkness pass with `BlendMode.srcATop` instead of the default
  `srcOver`, so it only darkens pixels that band already drew into,
  leaving the rest of its layer transparent (a no-op against whatever
  other bands composited before or after it).

### Masking & clipping

- New `ClipShape` component (`zarvan_flutter`): a circle or rect,
  `reveal` mode (only show the scene through the shape — a spotlight/
  peephole/wipe transition) or `cutout` mode (punch a hole through the
  already-drawn scene — a vignette). `reveal` clips forward via
  `Canvas.clipPath` around the whole draw body; `cutout` erases
  backward via a `saveLayer` + `BlendMode.dstOut` pass, since a
  `Canvas` is immediate-mode and can't retroactively mask pixels
  outside a layer it still owns.

### Cinematic camera & screen effects

- `CameraPanStep`/`CameraZoomStep`/`CameraShakeStep`/
  `CameraFollowStep` (`zarvan_flutter`): `CinematicStep` implementations
  driving a `Camera` directly — pan/zoom capture their *from* value at
  `start()` so steps chain without hand-tracking the previous step's
  endpoint; `CameraShakeStep` just fires `Camera.shake()` once and
  holds the sequence for its duration (`Camera.update` already runs
  every frame regardless); `CameraFollowStep` continuously re-centers
  on a moving target for one cinematic beat (a fleeing enemy), distinct
  from `Scene.cameraFollowEntity`'s whole-scene, hard-snap-every-tick
  following. Live purely in `zarvan_flutter`, not alongside
  `CinematicStep` in `zarvan_core` — `Camera` is a rendering-only
  concept with no ECS/`World` presence, and a step needs a direct
  reference to the actual `Camera` instance `EngineView` renders with.
- New `ScreenTint` component + `ScreenTintStep`: a full-screen color
  overlay (alpha channel is strength, same convention as
  `Light2D.colorArgb`) for fades and impact flashes. Real bug caught
  by live testing, not unit tests: two independent `ScreenTintStep`s
  chained as a flash (up then down) each spawned their *own*
  `ScreenTint` entity by default, so the "up" step's entity was left
  stuck at its peak alpha forever once its own step completed — a
  persistent, wrong-looking tint for the rest of the cutscene, since
  nothing ever animated *that* entity back down. Fixed with a mutable,
  shareable `entity` constructor parameter so two steps can be pointed
  at one entity spawned up front; regression tests cover both the bug
  (unshared — stuck alpha) and the fix (shared — resets correctly).
- A `Scene` using any of these must leave `cameraFollowEntity` at its
  default `null` — `EngineView` hard-snaps the camera to a followed
  entity's `Position` *every* tick when set, which would immediately
  undo whatever a cinematic step just did that same tick.
- Second real bug caught only by live testing: a `Scene` referencing
  its own `Camera` field inside `populate()` (to build cinematic
  steps referencing it) threw `LateError: Field has not been
  initialized` — `Scene`'s documented lifecycle runs `populate()`
  *before* `createCamera()`, so a `late Camera` field assigned inside
  `createCamera()` doesn't exist yet when `populate()` needs it.
  Surfaced only as an uncaught console promise rejection and an
  infinite loading spinner, no visible error overlay. The general
  fix for any `Scene` in this position: initialize the field at
  declaration instead of inside `createCamera()`, which just returns it.
- `test_game`'s new `CinematicDemoScene` (gitignored, not part of this
  package) exercises the whole set: fade in, pan across a set, punch
  in with a shake + red flash, pull back out, follow a fleeing enemy,
  fade to black — reachable from the main menu's new "CINEMATIC DEMO"
  button.

### v1.0 release readiness

- **`LICENSE`**: MIT, at the repo root and in each of the four
  packages; `homepage`/`repository` added to every `pubspec.yaml`.
- **Malformed-input robustness**: `ComponentRegistry.applyToEntity`/
  `World.applyPatch` (the entity-patch-JSON entry points behind
  `Level.loadInto`, `SaveGame.load`, and direct `applyPatch` calls) now
  throw clear, catchable `ComponentApplyException`/`WorldPatchException`
  on malformed input instead of a bare `TypeError`. `SaveGame.load`
  also guards a corrupted (non-object) save the same way.
- **API stability commitment**: root `README.md` now documents the
  semver contract each package makes starting at `1.0.0` (its
  top-level export surface only, `src/` internals stay free to move),
  and explicitly keeps the `Text`/`Velocity`/`Action` Flutter-name-
  collision `hide` workaround as a permanent, deliberate decision.

### New engine features (round 2)

Working through TODO.md's "New engine features (round 2)" section, one
item at a time.

- **Multi-component query helper**: `WorldView.entitiesWithAll<A, B>()`
  — every entity carrying both component types, in no particular
  order, without hand-nesting a loop plus null-checks at the call site.
- **Variable jump height (jump-cut)**: `PlatformerController.jumpCutMultiplier`
  (opt-in, off by default) + `JumpSystem` — a one-shot `Velocity.y`
  clamp the tick the jump button is released while still ascending, for
  a short hop vs. a full jump from one input.
- **Spatial range queries**: `WorldView.entitiesWithinRadius(x, y,
  radius, {exclude})` — every entity with a `Position` within range,
  for AI perception / area-of-effect queries.
- **Deterministic RNG + replay/record**: `DeterministicRandom` (a
  seeded, resettable RNG wrapper) plus `ReplayRecorder`/`ReplayPlayer`
  for capturing and replaying a timestamped sequence of arbitrary JSON
  snapshots (input, agent actions, etc.) — both needed for
  reproducible testing/debugging of an agent-driven or physics-heavy
  game.
- **Content hot-reload**: `LevelHandle` re-loads a level JSON file into
  a running `World` — tracks every entity a level spawned and tears
  down exactly those before applying an edited version, validating the
  new JSON first so a malformed edit leaves the previous, working level
  untouched instead of tearing it down for a load that fails.
- **Multi-layer / animated tiles**: `TileMap.backgroundTiles`/
  `foregroundTiles` (purely visual layers drawn under/over the main
  collision layer) and `TileMap.tileAnimations`/`tileAnimationFps` +
  new `TileAnimationSystem` (base tile id cycles through a set of
  frames over time, resolved via `TileMap.currentTileId`) — collision
  always keys off the base id regardless of which frame is showing.
- **Swimming / water physics**: new `WaterZone` component +
  `WaterPhysicsSystem` (`zarvan_gameplay`) — a `PlatformerController`
  entity overlapping a water zone gets `controller.inWater = true`,
  buoyancy-capped `Velocity.y`, and a repeatable upward "stroke" on
  `jumpRequested` instead of a single jump arc.
- **Boss/enemy phase framework**: new `BossPhase`/`BossPhaseSystem`
  (`zarvan_gameplay`) ties `CinematicSystem` and `Health` together —
  watches an entity's health fraction and, the tick it crosses a
  configured threshold, emits `BossPhaseChangedEvent` (a game's cue to
  switch attack pattern) and optionally plays a one-shot cinematic beat.
- **Save-schema versioning**: `SaveGame.save`/`load` take a `version`
  and wrap the saved snapshot in a `{schemaVersion, world}` envelope;
  `load` takes an optional `migrate` callback and throws a new
  `SaveVersionException` on an unhandled version mismatch instead of
  silently loading wrong-shaped data. Pre-existing (unversioned) saves
  still load, read as version `1`.
- **Hitstun/knockback**: `damageEntity`/`dealDamageOnTouch` gained
  opt-in `knockbackSpeed` (pushes the damaged entity away from a
  `source`) and `hitstunSeconds` (freezes `PlatformerInputSystem`'s
  input handling for that entity via a new
  `PlatformerController.hitstunSeconds` + `HitstunSystem`).
- **Multi-line / wrapped `Text`**: new `maxWidth` field (`null` default
  — unbounded, single-line, unchanged from before) — `EngineView`
  passes it through to `TextPainter`'s own line-breaking, scaled by
  `Camera.zoom` in world space the same way `fontSize` already is.
- **Tile culling**: `_collectTileMapItems` now only walks tiles inside
  the current viewport (converted to tile-grid indices via
  `Camera.screenToWorld`), instead of every tile in the map every
  frame — render cost now scales with visible tiles, not total map
  size.
- **9-slice sprites**: new `NineSliceSprite` component — a resizable
  UI panel/dialog-box background from one atlas region, corners at
  native size, edges/center stretched to fill.
- **Priority-queue pathfinding**: `findPath`'s open set is now a binary
  min-heap instead of a sort-then-take-first list — O(log n) insert/
  extract-min instead of O(n log n) every iteration. Behavior-preserving.
- **Animation clip transitions**: `AnimationState.crossfadeSeconds`
  (opt-in, off by default) + new `AnimationTransition` component/
  `AnimationTransitionSystem` — a frozen-frame crossfade fades the
  outgoing clip's last frame out instead of popping instantly to the
  new clip.
- **Fixed-timestep + render interpolation**: new
  `EngineView.fixedTimestepSeconds` (opt-in, `null`/off by default) —
  decouples simulation from display refresh rate (a fixed-size
  `world.step` regardless of frame rate, capped backlog on a slow
  frame) and interpolates `Sprite`/`Particle` positions between
  simulated states for smooth motion at any display rate.
- **Localization / i18n**: new `StringTable` (`zarvan_core`) —
  JSON-authorable strings keyed by id then locale, with `{param}`
  substitution and a locale → default-locale → raw-key fallback chain.
- **Basic 2D lighting**: new `Light2D` component + `EngineView.ambientBrightness`
  (opt-in, `1.0`/off by default), also plumbed through
  `GameConfig.ambientBrightness` — darkens the scene and reveals it
  again through each light's soft radial falloff.
- **Lighting follow-ups** (all five, one pass): `Scene.ambientBrightness`
  per-scene override (`ButtonMenuScene` opts every menu out of
  darkening automatically); `Light2D.colorArgb` additive tint (alpha
  channel is tint strength, `0` = no tint pass at all); `Light2D.castsShadows`
  — real occlusion by `TileMap` walls via a `raycastTileMap`-sampled
  visibility polygon; `Light2D.flickerSpeed`/`flickerAmount` + new
  `LightFlickerSystem` for guttering/pulsing lights; `Light2D.coneAngle`/
  `coneDirection` for flashlight-style directional lights (composes
  with shadow casting for free — both use the same clip-path code).

This closes out the "Rendering (`zarvan_flutter`)" group of "New engine
features (round 2)" — see TODO.md for the remaining Core/Platformer
items in that section.

- **Lighting: viewport culling + configurable shadow ray count**:
  `EngineView` now skips a `Light2D` entirely (including its
  shadow-casting raycasts) once its screen-space circle no longer
  reaches the visible viewport, and the shadow-casting visibility
  polygon's ray count is now `Light2D.shadowRayCount` (`48` default,
  unchanged) instead of a hardcoded constant — both found from actually
  running several shadow-casting lights together in `test_game`.
- **Ladders, conveyors, per-tile friction**: `TileMap` gained
  `ladderTileIds`, `conveyorSpeedByTileId`, and `frictionByTileId`
  (all opt-in, empty by default, unchanged behavior for untagged
  tiles); new `zarvan_gameplay` `LadderSystem` (opt-in via
  `PlatformerController.climbSpeed`) turns up/down input into vertical
  climb movement while overlapping a ladder tile;
  `PlatformerInputSystem` slides instead of snapping grounded velocity
  when standing on a low-friction (icy) tile; `TileCollisionSystem`
  nudges `Position.x` for an entity grounded on a conveyor tile. First
  item of the "Platformer (`zarvan_gameplay`)" group of "New engine
  features (round 2)" — see TODO.md for the rest.
- **AI steering/avoidance**: new `AvoidanceBehavior`, a decorator
  around any `Behavior` (`AvoidanceBehavior(PatrolBehavior(...))`) that
  blends a horizontal separation push away from nearby `AIState`-
  carrying entities on top of the wrapped behavior's own decision,
  instead of overriding it — packs of `PatrolBehavior`/`FollowBehavior`/
  `PathFollowBehavior` entities no longer overlap/stack when their
  paths cross.
- **Ledge grab / mantle**: new `PlatformerController.ledgeGrabEnabled`
  (opt-in) + new `LedgeGrabSystem` — an airborne entity touching a
  wall right at its top edge grabs on instead of sliding/falling past
  it, freezing in place until the player mantles up (hold up/jump) or
  drops (hold down). `zarvan_gameplay`'s `README.md` also brought up
  to date in the same pass: a new "Movement feel" section documents
  every `PlatformerController` field (several previously undocumented
  entirely), a new "Tile-based terrain features" section covers
  ladders/conveyors/friction, and the system-order/Behaviors/Damage
  sections were corrected to match the current code.

### Fully-fledged platformer engine

Working through the gap list in TODO.md's "Fully-fledged platformer
engine" section, one item at a time.

- **Moving/kinematic platforms**: `PlatformerSystem` now carries a
  resting rider along a `PlatformBody` entity's horizontal `Velocity`
  — give any platform a `Velocity` (move it with `MovementSystem`, a
  `Tween`, or your own system) and a rider standing on it moves with
  it. Vertical motion already carried a rider "for free" since the
  collision AABB is recomputed from the platform's current position
  every tick; only horizontal needed the fix.
- **Modern jump-feel primitives**: coyote time, jump buffering, double
  jump, wall jump, wall slide, and dash — all opt-in per
  `PlatformerController` field (every default keeps the original
  strict grounded-jump behavior). New `DashSystem`. `collision_math.dart`'s
  `resolveSolidCircleAabb` now returns a `CollisionSide` enum instead
  of a bool, so wall contact can be derived from the same collision
  call that already resolved "grounded."
- **Sloped tile collision**: `TileMap.slopeUpRightTileIds`/
  `slopeUpLeftTileIds` + `TileCollisionSystem` — a walkable ramp
  surface (floor height linearly interpolated across the tile), not
  full polygon physics.
- **Tiled `.tmx` import**: `tileMapFromTmx` parses a self-contained
  (embedded tileset, CSV layer data) `.tmx` into a `TileMap`, with
  per-tile bool properties (`solid`/`oneWay`/`slopeUpRight`/
  `slopeUpLeft`) mapping onto the matching collision set.
- **`zarvan lint --render`**: rasterizes a level's `TileMap` (color-
  coded by collision kind) plus a labeled marker per named entity to a
  PNG, so a level's shape is visible without running the game.
- **`TriggerZone`** + `installTriggerZones`: a general "fires
  `TriggerEvent` on touch, never blocks movement" primitive — the
  generic counterpart to `RoomExit`. Along the way, fixed
  `EventBus.flush()` to deliver events emitted by another event's
  handler within the same flush, instead of a tick later.
- **`Pushable`** + `PushableSystem`: genre-general entity-pushes-entity
  resolution (a crate, a boulder) — pairs with `PlatformerController`
  for wall-blocking rather than duplicating tile/platform collision.
- **Ranged/projectile combat**: `Projectile` + `spawnProjectile` +
  `ProjectileSystem` (lifetime expiry) + `installProjectileDamage`
  (on-hit damage via one shared subscription, not one per projectile).
- **Remappable controls**: `InputController.captureNextKeyDown` (raw
  next-key capture) + `InputBindingsStorage` (save/load bindings) +
  `RemapMenuScene` (a ready-made "press a key to rebind" menu).
- **Screen shake**: `Camera.shake`/`Camera.update`, a decaying random
  jitter offset baked into `worldToScreen`/`screenToWorld` — `EngineView`
  now calls `camera.update(dt)` every frame unconditionally (`Camera`
  previously had no per-tick lifecycle hook at all).

This closes out every item added under "Fully-fledged platformer
engine" above.

### New engine features

Working through TODO.md's "New engine features" section, one item at
a time.

- **Text rendering**: `Text` component (`zarvan_flutter`) — drawn
  fresh every frame via `TextPainter`, `screenSpace` chooses
  world-space (scrolls/zooms with the camera) vs. screen-space (fixed
  viewport pixels, for a HUD).
- **Debug visualization**: `EngineView.showColliderDebug`/
  `GameConfig.showColliderDebug` — a stroked outline per `Collider` and
  per solid/one-way/slope `TileMap` tile. Also fixed slope tiles
  rendering visually identical to solid tiles in the normal renderer.
- **Raycasting**: `raycastTileMap` (grid-DDA, no tunneling through thin
  walls) + `raycastEntities` (nearest ray-vs-circle hit).
- **AI depth**: `findPath` (`zarvan_core`) — 4-directional A* pathfind
  over a `TileMap`. `WorldView.hasLineOfSight`, built on
  `raycastTileMap`. `FollowBehavior.requireLineOfSight` (opt-in, off by
  default) stops a chase blocked by a wall instead of following through
  it. New `PathFollowBehavior` (`zarvan_gameplay`) walks a `findPath`
  route one waypoint at a time.
- **HUD/UI framework**: `HudBar` component (`zarvan_flutter`) — a
  screen-space filled-rect bar (health/stamina/boss meters). New
  `HealthHudLink`/`HealthHudSystem`/`spawnHealthHudBar`
  (`zarvan_gameplay`) wire a `HudBar` to an entity's `Health`,
  kept in sync every tick.
- **`lib/src/` restructured by concern** in all three packages
  (`ecs`/`physics`/`ai`/`rendering`/`ui`/`content` in `zarvan_core`;
  `rendering`/`audio`/`input`/`logic`/`ui` in `zarvan_flutter`;
  `physics`/`ai`/`logic`/`rendering`/`ui` in `zarvan_gameplay`)
  instead of the flat `components/`/`systems/` split. Pure file moves
  plus import-path fixups, zero behavior change — every public export
  path is unchanged, only its internal `src/...` target moved.

This closes out every item added under "New engine features" above.

## [0.1.0]

### Scenes, menus & rooms

- **Room/door transitions**: `RoomExit` component (`zarvan_core`) +
  `installRoomExitTrigger` (`zarvan_flutter`) — touch a door, load the
  target `Scene`, appear at the matching spawn marker. The target scene
  is referenced by id (resolved against a game-registered factory map),
  the same "data references registered code" pattern as
  `AIState.behaviorId`.
- **`GameState`**: a JSON-serializable data bag that survives a
  `SceneController.loadScene` switch, unlike `World` (which is rebuilt
  from scratch per scene on purpose). A game reads/writes it across
  rooms/menus for things like a running score or unlocked content.
- **`Scene` / `SceneController`**: `zarvan_flutter`'s scene-management
  layer — `loadScene` (tear down and load a new room),
  `pushOverlay`/`popOverlay` (freeze the current scene under a menu
  without losing its state, e.g. a pause menu), and
  `Scene.showOnScreenControls` so a tap-driven menu doesn't show a
  joystick/action buttons meant for gameplay.
- **`ButtonMenuScene`** + `MenuButtonSpec`: a ready-made ECS menu —
  give it a button list and an action handler, it spawns the button
  entities and hit-tests taps against them. Built on a new generic
  `Button` component + `hitTestButton` in `zarvan_core`.
- **Human-authorable levels**: `TileMap.fromJson` accepts a
  `legend` + ASCII `rows` shape (characters instead of a flat id
  array) alongside the original flat-array form; `Level.loadInto` can
  name entities (`"name"` key) and returns a name → `EntityId` map, so
  a scene can look up "the player"/"a door" after a data-driven level
  load.
- **`SaveSlotMenuScene`** + `SaveSlotSpec`: a ready-made save/load
  slot-picker menu on top of `SaveGame` — checks `hasSave` per slot on
  every `populate` and reflects that in each button's label.
- **Cinematic support**: `CinematicSystem` + `CinematicStep`
  (`WaitStep`/`CallbackStep`/`TweenStep`) in `zarvan_core` — plays a
  scripted, non-interactive sequence (a cutscene, a boss intro) as a
  normal `System`, built on `Tween`'s own easing math. `skip()` jumps
  straight to `CinematicCompleteEvent`.

### Platformer & gameplay helpers (`zarvan_gameplay`)

- Damage/health/combat and checkpoint/respawn helpers
  (`damageEntity`/`healEntity`, `Checkpoint`/`LastCheckpoint`,
  `respawnPlayer`).
- Collectible/inventory helpers (`Inventory`, `collectItem`,
  `dealPickupOnTouch`).
- Patrol/follow AI behaviors, facing + movement-driven animation,
  `installPlatformerSystems` (registers every platformer system in the
  one order that's actually correct).
- Shared `spawnPlayer`/`spawnEnemy` spawn logic; shared
  `collision_math.dart` between `PlatformerSystem` and
  `TileCollisionSystem`.

### Rendering & assets (`zarvan_flutter`)

- z-index draw ordering for `Sprite`/`ParallaxLayer`/`TileMap`/
  `Particle`, with `Canvas.drawAtlas` batching per shared atlas/z-slot
  for sprite-heavy scenes.
- Particle effects (data + system in `zarvan_core`, rendering in
  `zarvan_flutter`) and parallax scrolling backgrounds.
- Tweening/easing helpers (`Tween`/`EasingType`/`TweenSystem`).
- Real sprite asset loading (`SpriteAtlas.loadFromAssets`) and audio
  playback (`AudioManager`, via `audioplayers`).
- `SaveGame`: cross-platform `World` snapshot save/load.
- A fuller `EngineView` debug overlay (fps, tick, entity/sprite/
  particle counts, resident memory where available).

### Input

- Mobile input: on-screen virtual joystick + buttons
  (`OnScreenControls`, `GameConfig.onScreenControls`), with haptics,
  press-scale animation, analog joystick output, sprite-customizable
  buttons, and a floating (not fixed-position) joystick to avoid
  overlapping gameplay content or the camera.

### Engine core & performance

- Spatial-hash collision (`CollisionSystem`) with an auto-sized cell
  size, and typed direct dispatch in `EventBus` (replacing
  `Function.apply`).
- `ComponentStore`'s sparse side switched from `Map<int,int>` to a
  `List<int>`. Along the way, fixed a real bug found by the benchmark
  suite: `remove` left a dangling sparse-index entry when removing the
  last entity in a store, which could silently corrupt component data
  or crash once a recycled entity id collided with it under sustained
  spawn/destroy churn.
- A performance benchmark suite (`benchmark/` in `zarvan_core`/
  `zarvan_gameplay`) and a full pass to 100% test coverage across
  `zarvan_core`/`zarvan_flutter`/`zarvan_gameplay`.

### Tooling

- `zarvan_cli`'s `zarvan` CLI: `create` (scaffold a new game),
  `upgrade` (repin an existing game's engine version), `lint` (validate
  a level/content file without running the game).
- `create`'s generated starter project rewritten to a real
  `zarvan_gameplay` starting point (a small data-driven tile level +
  player, `installPlatformerSystems`) instead of the original
  bouncing-circle stress-test demo. `upgrade` now rewrites every
  self-referencing engine package's git ref in a project's
  pubspec.yaml, not just `zarvan_core`'s.

### Foundation

- Initial ECS scaffold (`zarvan_core`): `World`, `ComponentStore`,
  systems, spatial hash.
- `zarvan_flutter`: the Flutter shell — sprites, animation, camera,
  input, `EngineView`.
- `zarvan_gameplay` split out from `zarvan_core` so a non-platformer
  2D game isn't forced to depend on gravity/jump concepts.
- The content DSL (`Level`) and the agent-facing runtime API
  (`WorldView`/`Behavior`/`AISystem`) — world state as data an agent
  can read/patch, and a sandboxed way for an agent to drive an entity
  without a path to corrupting simulation state.
- Tile-based platformer physics: gravity, ground detection, jump,
  one-way platforms; `TileMap` + `TileCollisionSystem`.
- `GameConfig` + the `Game`/`runGame` app framework.
