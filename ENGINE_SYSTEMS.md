# ZARVAN engine systems and mechanics — agent navigation

**Repository coding agents:** read [AGENTS.md](AGENTS.md) first. Use this
capability map to find ownership and related contracts, and the
[complete generated inventory](agent-index/README.md) to find **every**
tracked implementation, test, public library, shader, document and asset.
The public API is defined by the current exports and signatures, not by
these summaries. A row is a navigation aid, not a promise that every
possible gameplay feature is implemented or covered by a passing test.

## How to use this map

1. Locate a capability below. All short source and test paths in a package
   section are relative to that package's root.
2. Open that package's inventory for the exact path of every file, including
   nested implementation, fixtures, benchmarks, platform code and integration
   tests. Read its README, manifest and actual public barrel.
3. Inspect the nearest tests and downstream consumers. Some tests exercise
   another package's logic (notably rendering tests in `zarvan_flutter` and
   shared physics contracts in `zarvan_core`); search all affected inventories.
4. Verify behavior using source and tests; for external operations discover
   the live registry (`engine.capabilities`, `engine.operations`,
   `engine.operation`, `engine.docs`). Do not guess schemas or signatures.

The dependency DAG, simulation/runtime lifecycle and SDK requirements are
described in [ARCHITECTURE.md](ARCHITECTURE.md),
[CONTRIBUTING.md](CONTRIBUTING.md), and the actual package manifests. Start
[here](FOR_AGENTS.MD) for documentation, tooling and repository workflows.

## 1. zarvan_core — deterministic world and data contracts

[All files and tests](agent-index/zarvan_core.md) · [README](packages/zarvan_core/README.md) ·
[Package guide](docs/packages/zarvan_core.md)

| Capability | Source area / entry | Start with docs and tests |
|---|---|---|
| Scoped variables, authored rules, hooks, listeners, signals, batches and snapshots | `lib/src/variables/`, `lib/src/ecs/world.dart`, `lib/src/content/level.dart` | [Core guide](packages/zarvan_core/README.md#scoped-variable-store), [Variable guide](docs/concepts/variables.md); `test/variable_store_test.dart`, `test/ops/world_ops_test.dart`, `benchmark/variable_store_benchmark.dart` |
| ECS entities, generation, membership revision, pools, archetypes, component stores/registry and JSON | `lib/src/ecs/` (`entity*`, `archetype.dart`, `component_*`, `register_core_components.dart`) | [ECS](docs/concepts/ecs.md), [components](docs/reference/components.md); `test/entity_*_test.dart`, `component_*_test.dart` |
| Read-only component, ID and region projections, adaptive entity synchronization | `lib/src/ecs/world_observation.dart`, `lib/src/ecs/entity.dart`, `lib/src/ops/groups/world_ops.dart` | [ECS](docs/concepts/ecs.md), [operations](docs/reference/operations.md); `test/world_observation_test.dart`, `test/ops/world_ops_test.dart`, `benchmark/filtered_snapshot_benchmark.dart`, `benchmark/agent_export_benchmark.dart` |
| Incremental world observation and export | `lib/src/ecs/world_delta_exporter.dart` | [ECS](docs/concepts/ecs.md), [benchmarks](docs/benchmarks.md); `test/world_delta_exporter_test.dart`, `benchmark/agent_export_benchmark.dart` |
| World lifecycle, hierarchy, names/tags, queries, builders, spawners, command buffering, snapshots/deltas/patches, serialization and save/restore | `ecs/world*.dart`, `hierarchy.dart`, `name.dart`, `tags.dart`, `game_builder.dart`, `spawner.dart`, `net/world_snapshot.dart` (all under `lib/src/`) | [ECS](docs/concepts/ecs.md), [content as data](docs/concepts/content-as-data.md); `test/world*_test.dart`, `hierarchy_test.dart`, `spawner_test.dart` |
| Fixed stepping, system phases/order/groups/enabling, job execution, time scale, timers, event subscriptions, error diagnostics, profiling, deterministic RNG and replay | `lib/src/ecs/` (`fixed_stepper.dart`, `system*.dart`, `function_system.dart`, `job_system.dart`, `event_bus.dart`, `countdown_timer.dart`, `deterministic_random.dart`, `replay_recorder.dart`, `session_replay.dart`, `world_profiler.dart`, `dev_warnings.dart`, `engine_error.dart`, `ring_buffer.dart`, `world_timers.dart`) | [events](docs/reference/events.md), [replay diagnosis](docs/examples/debug-deterministic-replay.md), [performance](docs/concepts/performance.md); `test/system*_test.dart`, `fixed_stepper_test.dart`, `determinism_regression_test.dart`, `restore_determinism_test.dart`, `replay_recorder_test.dart`, `session_replay_test.dart` |
| Runtime agent observation/actions, AI state/system, behavior trees, steering, hearing, flee and state machines | `lib/src/ecs/{action,behavior,world_view}.dart`, `lib/src/ai/`, `lib/src/graph/behavior_tree_graph.dart` | [AI](docs/concepts/ai.md), [runtime agent API](docs/concepts/agent-api.md), [custom behavior](docs/examples/custom-behavior.md); `test/ai*_test.dart`, `behavior_tree*_test.dart`, `state_machine_builder_test.dart`, `flee_behavior_test.dart`, `steering_test.dart` |
| Shared world data, positions/velocities, colliders/pushables, tiles/autotiling | `lib/src/world/` | [platformer](docs/concepts/platformer.md), [physics package](docs/packages/zarvan_physics.md); `test/autotile_test.dart`, `collider_test.dart`, physics and gameplay tests |
| Turn-based and real-time strategy: orders, turns, movement, footprints/occupancy, flow fields/grid navigation, formation, selection, fog, combat/overwatch/status, construction, carrying/VIP, gathering/economy, tech, objectives and tactical AI | `lib/src/turn/` | [turn-based](docs/concepts/turn-based-strategy.md), [real-time](docs/concepts/realtime-strategy.md), [strategy](docs/gameplay/strategy.md); `test/turn_system_test.dart`, `order_system_test.dart`, `combat_test.dart`, `overwatch_test.dart`, `grid_navigation_test.dart`, `flow_field_test.dart`, `fog_of_war_test.dart`, `gathering_test.dart`, `realtime*_test.dart`, `tactical_ai_test.dart` |
| Level/prefab/content JSON, level document and diff, brush, TMX import/export, validators/reachability, component and field schemas | `lib/src/content/{level*,prefab*,brush,tmx_*}.dart`, `lib/src/validation/`, `lib/src/schemas/`, `lib/schemas.dart` | [authoring](docs/concepts/authoring.md), [content as data](docs/concepts/content-as-data.md), [schemas](docs/core/schemas.md); `test/level*_test.dart`, `tmx_import_test.dart`, `prefab_registry_test.dart`, `reachability_test.dart`, `test/schemas/` |
| Dialogue, cinematics, animation clip data, graph model/compiler and validation | `lib/src/content/{dialogue,cinematic,animation_clip_json}.dart`, `lib/src/graph/` | [dialogue](docs/concepts/dialogue.md), [cinematics](docs/concepts/cinematics.md), [animation events](docs/examples/animation-events.md); `test/dialogue*_test.dart`, `cinematic_test.dart`, `animation_clip_json_test.dart`, `graph*_test.dart` |
| Localization, string tables, calendar dates, text and number formatting, action aliases, beat/bar music clock (`BeatClock`), options, game state, inventory, offline progress, modifiers, big numbers/treasury and cost curves | `lib/src/content/` | [localization](docs/concepts/localization.md), [settings](docs/concepts/settings.md), [idle](docs/concepts/idle-games.md); `test/localization_test.dart`, `string_table_test.dart`, `content/utilities_and_diagnostics_test.dart`, `beat_clock_test.dart`, `number_format_test.dart`, `big_number_test.dart`, `modifier_stack_test.dart`, `cost_curve_test.dart` |
| Persistence, atomic writes/locks, key-value state, codec/migrations, database/encryption/storage | `lib/src/content/{game_state,key_value_store,save_codec,save_migrations}.dart`, `lib/src/io/`, `lib/src/database/`, `lib/database.dart` | [save/load recipe](docs/examples/save-load.md), [database](docs/core/database.md); `test/game_state_test.dart`, `key_value_store_test.dart`, `file_lock_test.dart`, `save_*_test.dart`, `test/database/` |
| Idle simulation: active play, advisor/analytics, auto-buying, challenges, daily rewards, economy, progression, golden events, research/talent tree, season pass, time warp and definition/schema | `lib/src/idle/`, `lib/zarvan_core_idle.dart` | [idle concepts](docs/concepts/idle-games.md), [idle gameplay](docs/gameplay/idle.md); `test/idle/`, `idle_determinism_test.dart`, `idle_daily_test.dart` |
| Quiz bank/questions/items, text/blank/distractor generation, word index, modes, rounds/runs, scoring, rules, progress, simulation, validation and seeded random | `lib/src/quiz/`, `lib/zarvan_core_quiz.dart` | [quiz concepts](docs/concepts/quiz-games.md), [quiz gameplay](docs/gameplay/quiz.md); `test/quiz/`, `quiz_generator_test.dart`, `quiz_progress_test.dart`, `quiz_scoring_test.dart` |
| Networking: frames, sessions, endpoint/loopback/UDP transport, lobbies, state sync, rollback, snapshots, lag compensation | `lib/src/net/` | [networking](docs/concepts/networking.md), [multiplayer tutorial](docs/tutorials/04-multiplayer.md); `test/net_frame_test.dart`, `lobby_test.dart`, `session*_test.dart`, `udp_transport_test.dart`, `websocket_transport_test.dart`, `interest_management_test.dart` |
| Tween/easing, adaptive offscreen shader resolution scaler (`AdaptiveResolutionScaler`), UI data and hit testing, toolkit, console, room exits/triggers, sound events and analytics/diagnostics contracts | `lib/src/rendering/`, `lib/src/ui/`, `lib/src/content/{play_sound_event,analytics}.dart`, `lib/src/diagnostics/` | [effects](docs/concepts/effects.md), [audio](docs/concepts/audio.md), [analytics/errors](docs/concepts/analytics-and-errors.md); `test/tween_test.dart`, `adaptive_resolution_scaler_test.dart`, `button_hit_test_test.dart`, `room_exit_test.dart`, `ui_toolkit_test.dart`, `analytics_test.dart` |
| Asset archives/builders/manifests, pack caching, worker/remote clients, release distribution | `lib/src/assets/`, `lib/src/distribution/`, `lib/assets*.dart` | [assets](docs/core/assets.md), [Zarvan assets](docs/concepts/zarvan-assets.md), [build-time assets](docs/concepts/build-time-assets.md); `test/assets/`, `assets_phase_test.dart`, `release_manifest_test.dart` |
| Edit command model, history, composite/entity/prefab/tile changes | `lib/src/command/` | [command ADR](docs/adr/0002-command-model-in-engine-core.md); `test/edit_command_test.dart`, `tile_commands_test.dart` |
| Operation definitions, registry, typed params/results, schema, cancellation, permissions, paths, undo journal, sandbox world, project manifest/tree/assets/search/symbols/git, atlas packing/rendering and release plans | `lib/src/ops/`, `lib/zarvan_core_ops.dart` | [operations](docs/reference/operations.md), [agent hub](docs/agents.md), [extension guide](docs/guides/extending-operations.md); `test/ops/` (including `moved/`) |
| Every operation group: animation, asset, database, engine, graph, i18n, idle, level/lint/write, prefab, problems, project, quiz, release, save, schema, strategy, TMX, undo and world | `lib/src/ops/groups/`, `all_operations.dart` under `ops/` | [operations](docs/reference/operations.md), [transports](docs/reference/transports.md); `test/ops/*_ops_test.dart`, registry, safety, and docs tests. Live group list is authoritative. |
| Headless game tester, deterministic golden helper, benchmarks | `lib/src/testing/`, `lib/zarvan_core_testing.dart`, `lib/benchmark.dart`, `benchmark/` | [core testing](packages/zarvan_core/README.md#testing), [benchmarks](docs/benchmarks.md); `test/game_tester_helpers_test.dart`, `golden_behavior_test.dart`, `benchmark_harness_test.dart` |

## 2. zarvan_physics — reusable 2D mechanics

[All files and tests](agent-index/zarvan_physics.md) · [README](packages/zarvan_physics/README.md) ·
[Physics guide](docs/packages/zarvan_physics.md)

| Capability | Source | Test starting points |
|---|---|---|
| Component/system registration, world integration, movement, bounds, multi-shape collisions (`ColliderShape` + `testColliderPair`: circle/AABB/OBB/capsule/polygon/segment/compound) and groups, collision jobs, spatial hash | `lib/src/{install_physics_systems,register_physics_components}.dart`, `lib/src/physics/{movement_system,collision_shapes_2d,collision_system,collision_job,spatial_hash,world_movement,world_spatial}.dart` | `test/collision_*_test.dart`, `spatial_hash_test.dart`, `world_movement_test.dart`, `world_spatial_test.dart`, `physics_determinism_regression_test.dart` |
| Raycast (tilemap/entities/multi-hit/AABB/normals/`circleCast`/`boxCast`/`capsuleCast`/`raycastRigidBodies`), overlap queries (`queryCircle`/`queryAabb`/`queryPolygon`), line of sight & `VisionCone`, pathfinding, pushables, tile animation, level mechanics (teleporters, conveyors) and procedural generation (BSP, CA, WFC, `ValueNoise2D`, `PerlinNoise2D`, `PoissonDiscSampler`, `MazeGenerator`, `DrunkardWalkGenerator`, `VoronoiCells2D`) | `lib/src/physics/{raycast,line_of_sight,pathfinding,pushable_system,tile_animation_system,level_mechanics,procedural_generation}.dart` | `test/raycast_test.dart`, `pathfinding_test.dart`, `pushable_system_test.dart`, `tile_animation_system_test.dart`, `level_mechanics_test.dart`, `level_zone_spatial_test.dart`, `benchmark/level_zones_benchmark.dart`, `benchmark/zone_allocation_profile.dart`, `procedural_generation_test.dart`; [procedural generation](docs/concepts/procedural-generation.md) |
| Joints (`spring`/`rope`/`rod`/`hinge`/`prismatic`/`weld`/`wheel`/`gear`/`pulley`), SoA Verlet ropes (`resolveFloor`, `resolveCircleObstacle`, `splitAt`, `VerletRopeSystem`), force fields (`ForceFieldComponent`/`ForceFieldSystem`), 2D rigid bodies (`isKinematic`, layer masks, top/bottom bounds, per-body friction, non-circle `shape`, sleeping, `ContactManifold2D` warm-starting, `TileMap` collision, CCD, JSON snapshots + `RigidBodyWorldSnapshotExtension`), `NavMesh2D` + `computeRvoVelocity` | `lib/src/physics/{joint,verlet_rope,physics_ecs_wrappers,rigid_body_2d,nav_mesh_2d}.dart` | `test/joint_test.dart`, `verlet_rope_test.dart`, `rigid_body_2d_test.dart`, `rigid_body_rollback_test.dart`, `p2_physics_ai_test.dart` |
| 2D loop/trail geometry: strict segment intersections (`SegmentHit2D`, `segmentIntersection2D`) and closed-trail point containment (`pointInClosedTrail2D`) for lasso, tether and selection mechanics | `lib/src/physics/geometry_2d.dart` | `test/geometry_2d_test.dart`; [physics guide](docs/packages/zarvan_physics.md) |
| Event/trigger helpers and shared integration contracts | `lib/src/ecs/event_helpers.dart`, `lib/src/ui/trigger_helpers.dart` | `test/event_helpers*_test.dart`, `trigger_zone_test.dart`, `coverage_contracts_test.dart`, `benchmark/physics_suite_benchmark.dart` |

Genre-specific gravity, tile/platform collision and movement controller rules
belong to Gameplay, not generic Physics. Shared component data stays in Core.

## 3. zarvan_rendering — visual systems

[All files and tests](agent-index/zarvan_rendering.md) · [README](packages/zarvan_rendering/README.md) ·
[Rendering](docs/concepts/rendering.md) · [Effects](docs/concepts/effects.md)

All rendering implementation below is in `lib/src/rendering/`; the public
barrel is `lib/zarvan_rendering.dart`. Check the package registration and
installation files under `lib/src/`, shaders under `shaders/` and both
Rendering and Flutter test inventories.

| Capability | Source names | Related docs / tests |
|---|---|---|
| Engine view/warmup (`ySort` opt-in sorting), viewport, `SubViewport` / `CanvasGroup`, camera/rig (`Camera.rotation`, `visibleWorldBounds`, rotated clamping), split screen, parallax, static tile map cache | `engine_view`, `engine_warmup`, `viewport`, `sub_viewport`, `camera*`, `split_screen`, `parallax*`, `static_tile_map_cache` | [rendering](docs/concepts/rendering.md), [performance](docs/concepts/performance.md); Rendering `sub_viewport_test.dart`; Flutter `camera*_test.dart`, `viewport*_test.dart`, `tile_rendering_test.dart` |
| Sprite rendering, atlas/sheet loading, pivots, sprite states, culling, mirrored buffer pooling, nine-slice, shape/clip (including `ShapeKind.ribbon`, `ShapeKind.polygon`, `ClipShape` polygon/entity/texture metadata), text measurement/cache, HUD bars and image cards | `sprite*`, `nine_slice_sprite`, `shape*`, `clip_shape`, `text*`, `hud_bar`, `image_card_artwork` | [rendering](docs/concepts/rendering.md), [Zarvan assets](docs/concepts/zarvan-assets.md); Flutter `sprite*_test.dart`, `engine_view_test.dart`, `shape_test.dart`, `text*_test.dart`, `rendering_edge_cases_test.dart`, `benchmark/rendering_stress_benchmark_test.dart`; Rendering `text_painter_cache_test.dart`, `shape_ribbon_test.dart` |
| Animation, transitions, particle and shake cues, emitter/forces/presets, one-shot effects, hit flash, disintegration, screen tint | `animation*`, `particle*`, `one_shot_fx`, `hit_flash`, `disintegration`, `screen_tint` | [effects](docs/concepts/effects.md), [animation events](docs/examples/animation-events.md); Rendering `particle*_test.dart`, Flutter `animation*_test.dart`, `one_shot_fx_test.dart` |
| 2D lights (`LightKind.directional`, specular/penumbra metadata, `LightOccluder2D`), flicker, day/night, ambient/GPU lighting, normal mapping, `SpriteMaterial`, post-processing, shader effects, backdrop blur and colorblind filters | `light2d`, `light_flicker_system`, `day_night_cycle`, `*lighting_shader`, `gpu_light_shader`, `normal_mapping*`, `sprite_material`, `post_process`, `shader*`, `backdrop_blur`, `colorblind_filter` | [lighting](docs/concepts/lighting.md), [post-processing](docs/concepts/post-processing.md); Rendering `day_night_cycle_test.dart`, `p2_batch_c_test.dart`, Flutter light/shader/post-process tests |
| Diagnostics, debug overlays/memory, frame stats/timing | `debug*`, `frame*` | [performance](docs/concepts/performance.md), [benchmarks](docs/benchmarks.md); `test/frame_observability_test.dart`, `benchmark/particle_system_benchmark.dart`, `integration_test/ecs_integration_test.dart` |

## 4. zarvan_flutter — game shell and platform integration

[All files and tests](agent-index/zarvan_flutter.md) · [README](packages/zarvan_flutter/README.md) ·
[Package guide](docs/packages/zarvan_flutter.md)

| Capability | Source area | Docs / representative tests |
|---|---|---|
| Game configuration, runner, scenes/stacks, level scenes, fixed step integration, game flow, transitions/snapshots, cinematic steps, video, loading and startup timeline | `lib/src/logic/` (`game*`, `scene*`, `level_scene.dart`, `cinematic_camera_steps.dart`, `loading*`, `snapshot_transition.dart`, `startup_timeline.dart`, `video_scene.dart`) | [transitions](docs/concepts/transitions.md), [splash](docs/concepts/splash-screen.md), [cinematics](docs/concepts/cinematics.md); `test/game*_test.dart`, `scene*_test.dart`, `fixed_timestep_test.dart`, `loading*_test.dart` |
| Keyboard/mouse/wheel/gamepad/controller/mapping, context and action facade, `InputBuffer`, touch/on-screen controls, joystick, `GamepadBindingsStorage` (incl. `axisDeadzones`), pluggable `GamepadVibrationBackend` haptics, input test driver | `lib/src/input/`, `lib/src/testing/input_driver.dart` | [Flutter README](packages/zarvan_flutter/README.md#input), [settings](docs/concepts/settings.md); `test/input*_test.dart`, `mouse_input_test.dart`, `gamepad*_test.dart`, `on_screen_controls_test.dart`, `analog_joystick_test.dart`, `phone_haptics_test.dart` |
| Audio manager/game audio, nested `AudioBusGraph` & 7 DSP effects (`LowPassFilterEffect`, `EqEffect`, `CompressorEffect`, `LimiterEffect`, `DelayEffect`, `PitchShiftEffect`, `ReverbEffect`), `AudioDspBackend`, custom attenuation callback, animation/dialogue audio cues, reverb | `lib/src/audio/` | [audio](docs/concepts/audio.md), [animation events](docs/examples/animation-events.md); `test/audio*_test.dart`, `game_audio_test.dart`, `animation_sfx_system_test.dart` |
| Local/remote assets, JSON and level assets, directory sources/cache, background workers, hot reload | `lib/src/logic/{asset*,directory_asset_source*,json_asset,level_asset,shared_preferences_asset_cache,zarvan_*asset_bundle}.dart` | [Zarvan assets](docs/concepts/zarvan-assets.md); `test/asset*_test.dart`, `remote_asset_lifecycle_test.dart`, `zarvan_asset_bundle_test.dart` |
| Persistence/game saves, preferences/options, localization, network wiring, share/URL/platform, analytics/error reporting and backends | `lib/src/logic/` | [settings](docs/concepts/settings.md), [localization](docs/concepts/localization.md), [networking](docs/concepts/networking.md), [analytics/errors](docs/concepts/analytics-and-errors.md); `test/save_game_test.dart`, `preferences_key_value_store_test.dart`, `game_network_test.dart`, `localization_rtl_test.dart`, `error_reporting_backends_test.dart` |
| Reusable menus, credits, dialogue, settings/remap/save slots, loading/splash, modal/panels, grid/list/tab/scroll, UI builder/toolkit, independent carousel, world text/fit/semantics, responsive layout and dev console | `lib/src/ui/` | [settings](docs/concepts/settings.md), [dialogue](docs/concepts/dialogue.md); `test/button_menu_scene_test.dart`, `dialogue_box_scene_test.dart`, `settings_menu_test.dart`, `save_slot_menu_scene_test.dart`, `ui_builder_test.dart`, `world_semantics_test.dart`, `word_swarm_test.dart` |

The Flutter package also contains cross-package renderer regression tests,
widget setup, device integration tests and rendering/BunnyMark benchmarks.
Use its inventory even when changing `zarvan_rendering`.

## 5. zarvan_gameplay — genre-specific features and mechanics

[All files and tests](agent-index/zarvan_gameplay.md) · [README](packages/zarvan_gameplay/README.md) ·
[Package guide](docs/packages/zarvan_gameplay.md)

| Feature / mechanics | Source and public entrypoint | Docs / test suite |
|---|---|---|
| Platformer: movement controller/input, gravity, grounding and tile collisions (slopes, one-way and moving platforms), jumping, dash, attack, hitstun, ladders, ledge grabbing, water zones, pathfinding (incl. `movingPlatforms` corridor transit), collision math and system order | `lib/platformer.dart`, `lib/src/platformer/physics/`, `system_pack.dart` | [platformer](docs/gameplay/platformer.md), [concept](docs/concepts/platformer.md); `test/platformer/`, `integration_test/platformer/`, `benchmark/platformer/` |
| Platformer combat, health, weapons/projectiles, pickups, checkpoints, boss phases, parry, enemy follow/patrol/avoidance/investigation/combat/path-follow, facing/movement/jump animation, health HUD and spawners | `lib/src/platformer/{logic,ai,rendering,ui}/`, `spawn_helpers.dart` | [pickups/doors/waves](docs/examples/pickups-doors-waves.md), [patrol AI](docs/examples/spawn-enemy-with-patrol-ai.md), [health bar](docs/examples/health-bar.md); `test/platformer/` |
| Strategy: turn game/online views, fog shades, movement range highlights, smooth motion, spawn/system adapters atop Core's turn mechanics | `lib/strategy.dart`, `lib/src/strategy/` | [strategy](docs/gameplay/strategy.md), [fog](docs/examples/fog-of-war.md), [move range](docs/examples/move-range-overlay.md), [save/restore](docs/examples/save-restore-turn-game.md); `test/strategy/` |
| Idle: session, browser/local/cloud/HTTP save adapters, return notification, menus, stats/prestige/research/challenge/season pass/golden/time warp/settings/save code UI and idle sound | `lib/idle.dart`, `lib/idle_logic.dart`, `lib/src/idle/`, `menu/`, `ui/` | [idle](docs/gameplay/idle.md), [idle tutorial](docs/tutorials/05-idle-game.md); `test/idle/`, `benchmark/idle/` |
| Idle wave-combat platformer: automatic combat, combos, conditions/powers/skills, lunge/death, fighters, hitstop/damage feedback, wave data/random waves/progress/automation, gear/loot/loadouts/skills/offline rules, walk-phase/wave scene/game lighting and HUD | `lib/src/idle/platformer/{combat,fighters,fx,hud,level,progress,scene}/`, registration and barrel | [idle gameplay](docs/gameplay/idle.md), [idle concept](docs/concepts/idle-games.md); `test/idle/platformer/` |
| Quiz: sessions, content repository/database, analytics observer, theme/strings, medals/ornaments, home/stages/game/result/settings/tutorial/about screens | `lib/quiz.dart`, `lib/src/quiz/` | [quiz](docs/gameplay/quiz.md), [Flutter quiz app](docs/tutorials/09-flutter-quiz-app.md); `test/quiz/` |
| Match-3: horizontal/vertical runs and merging intersections (game owns swap/refill/score/animation) | `lib/match3.dart` | [match-3](docs/gameplay/match-3.md); `test/match3_test.dart` |
| Factory puzzle: directed conveyor nodes, route switches, part spawning/routing/rejection, timed assembly/recipes, glitch repair/jam/overheat, surge bonuses, wave quota/efficiency/combo/scrap, between-wave upgrades | `lib/factory_puzzle.dart`, `lib/src/factory_puzzle/factory_puzzle.dart` | [factory puzzle](docs/gameplay/factory-puzzle.md); `test/factory_puzzle_test.dart` |
| Achievements: definitions/catalog, sorting, tracker, progression and saved state integration | `lib/achievements.dart`, `lib/src/achievements/` | [achievements](docs/gameplay/achievements.md); `test/achievements/` |

## 6. zarvan_tools — CLI, agent transports and build

[All files and tests](agent-index/zarvan_tools.md) · [README](packages/zarvan_tools/README.md) ·
[CLI reference](docs/reference/cli.md) · [tools docs](docs/tools/cli.md)

| Capability | Source area | Docs / tests |
|---|---|---|
| CLI entrypoints, project scaffolding/templates, upgrading, Git ref pinning, lint, asset packs, DB, idle commands, common registry operations and Studio commands | `bin/`, `templates/`, `lib/cli.dart`, `lib/src/cli/` | [CLI](docs/reference/cli.md), [tools CLI](docs/tools/cli.md); `test/cli/`, `integration_test/cli/` |
| MCP stdio/SSE/session/RPC/tools/prompts, HTTP and JSON-RPC server, OpenAPI, bearer token, requests/config/version, docs and Flutter-specific operations | `lib/api.dart`, `lib/src/api/`, `http/`, `mcp/` | [agent hub](docs/agents.md), [transports](docs/reference/transports.md), [tools API](docs/tools/api.md); `test/api/` |
| Trusted build service and Studio build panel | `zarvan_tools/lib/src/cli/build_server.dart`, `zarvan_tools/lib/src/build/process_tree.dart`, `zarvan_studio/lib/src/project/build_panel.dart` | [Build service](docs/tools/build.md#trusted-build-service), [Studio guide](docs/studio/user-guide.md#build-service); `build_server_test.dart`, `process_tree_test.dart`, `build_panel_test.dart` |
| Platform game builds via `zarvan build <platform>`, optional default target, agent plans/preflight/diagnostics/resume/comparison, resource limits and toolchain-aware caching, configurable build pipelines: step scheduling, cache/artifact store, events, history, cancellation/retry/timeouts, asset conversion/WebP, build-pack, Flutter build/install and release planning, unified Flutter step logging, terminal and line-oriented console output, profiles, hooks, conditions, matrices, plugin aliases, quality and delivery modules, toolchain locks, profiling, provenance, SBOM, reproducibility, watch, trusted plugins, remote cache and workers, signing, device tests and release promotion, and agent game.build delegation | `lib/build.dart`, `lib/src/build/`, `lib/src/cli/{asset_pipeline_steps,build*,flutter_build_command,release*,webp_transform}.dart` | [build](docs/tools/build.md), [release](docs/releasing.md), [assets](docs/concepts/build-time-assets.md); `test/build*_test.dart`, `test/build/`, `test/cli/build*_test.dart`, `webp_transform_test.dart` |

## 7. zarvan_studio — authoring and desktop integrations

[All files and tests](agent-index/zarvan_studio.md) · [README](packages/zarvan_studio/README.md) ·
[Studio guide](docs/packages/zarvan_studio.md) · [User guide](docs/studio/user-guide.md)

| Capability | Source area (under `lib/src/`) | Representative tests / docs |
|---|---|---|
| Studio app, graphite desktop theme and typography, UI component scopes, preferences/shortcuts/strings, plugins and ads integration | `studio_app.dart`, `studio_component_scope.dart`, `ui/`, `prefs/`, `plugins/` | `test/accessibility_test.dart`, `studio_plugins_test.dart`, `ads_studio_registration_test.dart`, `strings*_test.dart`; [design](docs/studio/design.md) |
| Bootstrap/update feed; desktop build, distribution, platform runners and locale assets | `bootstrap/`, package `linux/`, `macos/`, `windows/`, `tool/`, `locales/`, `assets/` | `test/bootstrap*_test.dart`, `http_update_feed_test.dart`, `locales_test.dart`; [desktop apps](docs/desktop-apps.md) |
| Projects/open/create, recent cover cards, workspace headers, explorer/tree/filter, git/status, search, problems/diagnostics, terminal with bounded Unicode output and process-tree cancellation, SDK/pub get, file polling, atomic save, recovery | `project/`, `lsp/sdk_locator.dart` | `test/create_project_test.dart`, `git*_test.dart`, `project*_test.dart`, `studio_terminal_test.dart`, `process_tree_test.dart`, `unsaved_work_safety_test.dart`; [Studio](docs/studio/studio.md) |
| IDE editor, Dart syntax/completion/analysis, auto-close/indent, folding/bracket/marks, search/replace, flow, symbol outline, script dependency links, JSON formatting/highlighting and property outlines, LSP sessions/edits/client and Dart DAP debugger with scoped process lifecycle | `code/`, `lsp/`, `debug/` | `test/dart_adapter_test.dart`, `breakpoints_test.dart`, `test/code*_test.dart`, `completion_test.dart`, `lsp_client_test.dart`, `dart_session_test.dart`, `analysis_test.dart`, `rename_test.dart`, `quick_fixes_test.dart` |
| Level/scene editing, canvas/geometry/shortcuts/saver, entity palette/inspector, level diff, validation | `level/`, `palette/`, `inspector/`, `diff/`, `validation/` | `test/level*_test.dart`, `entity*_test.dart`, `inspector*_test.dart`, `validation_panel_test.dart`; [first level](docs/studio/first-level.md) |
| Asset browser/index/references, atlas textures, brushes/tile patterns/stores/scans | `assets/`, `textures/` | `test/assets*_test.dart`, `atlas_catalog_test.dart`, `textures_test.dart`, `project_asset_scans_test.dart`; [asset viewer](docs/packages/zarvan_asset_viewer.md) |
| Graphs and animation editor/clip timeline/preview/playtest, embedded world preview, profiler, separate playtest | `graph/`, `animation/`, `preview/`, `playtest/` | `test/graph*_test.dart`, `clip*_test.dart`, `preview*_test.dart`, `play_test_test.dart`, `profiler_panel_test.dart`; [preview ADR](docs/adr/0005-embedded-preview.md), [playtest ADR](docs/adr/0003-play-test-as-separate-process.md) |
| Built-in asset viewer, database editor, documentation view, engine workspace, home/settings | `tools/`, bundled docs under `assets/studio_docs/` | [database editor](docs/studio/database-editor.md), [desktop apps](docs/desktop-apps.md); `test/widget_test.dart` and relevant tool/asset tests |

## 8. zarvan_ads and 9. zarvan_analytics

| Package | Capabilities / source | Docs and every test |
|---|---|---|
| `zarvan_ads` | `lib/zarvan_ads.dart`, `lib/src/`: ad service, AdMob/Tapsell clients/IDs, fallback/fake/no-ads, consent/UMP and interstitial pacing | [README](packages/zarvan_ads/README.md), [ads concept](docs/concepts/ads.md), [all files and tests](agent-index/zarvan_ads.md); Studio `ads_studio_registration_test.dart` |
| `zarvan_analytics` | `lib/zarvan_analytics.dart`, `lib/src/{eye_client,game_activity}.dart`: analytics client and activity helpers | [README](packages/zarvan_analytics/README.md), [analytics/errors](docs/concepts/analytics-and-errors.md), [all files and tests](agent-index/zarvan_analytics.md) |

## 10. Repository-wide docs, integrations and validation

- [Gameplay variables](docs/concepts/variables.md) covers scopes, runtime
  rules and persistence. The [Studio guide](docs/studio/user-guide.md) covers
  authoring and playtest. Product requirements are kept in [prd/](prd/variable-store-prd.md).

- [English documentation](agent-index/docs-en.md) and
  [Persian documentation](agent-index/docs-fa.md): every tracked concept,
  gameplay guide, API/CLI/component/event/operation/transport reference,
  tutorial, recipe, ADR, Studio document, proposal, data file and image.
  [Site navigation](tool/site_nav.yaml) defines published EN/FA routes.
- [Other tracked files](agent-index/repository.md): all root guidance, tools,
  Git hooks, CI workflows, blog, landing page, Showcase app and supporting
  resources. Studio bundled docs are indexed in its package shard.
- Use [CONTRIBUTING.md](CONTRIBUTING.md) and
  [full validation workflow](.github/workflows/full_validation.yml) for
  package/SDK lanes, coverage, integration suites, external Git template
  validation and native reports. Historical coverage artifacts are not
  independently verified results for the current revision.
- Read [documentation contribution rules](docs/contributing-docs.md) for
  generated reference and offline-bundle updates, bilingual parity, site
  checks and release docs. [API reference](docs/api-reference.md) points to
  public libraries; [Agent hub](docs/agents.md) is for operator/runtime agents.
- `tool/audit_inventory.py`, `tool/audit_tests.py`, `tool/check_coverage.py`,
  `tool/coverage.sh`, `tool/run_benchmarks.py` and their tests provide
  validation evidence. The agent index is a separate navigation/path gate;
  do not infer passing tests or runtime coverage from it.

## Maintenance rule

This map owns semantic navigation. When a capability, mechanic, system,
public API, operation/schema, module, test suite, documentation area or
ownership boundary is added, removed, renamed or changes behavior, review
and update the affected row(s), owning package documentation, tests and
generated references **in the same change**. If an existing row is still
accurate, verify it explicitly; never leave a new capability discoverable
only by chance. Regenerate the exact-file catalog after all staged path
changes and pass `python3 tool/update_agent_index.py --check`. The catalog
must maintain 100% tracked-path coverage; behavioral and executable-line
coverage have separate validation rules.

### Renderer draw ordering

`engine_view.dart` checks the collected draw order before sorting and reuses
sprite source radii for consecutive regions. See [performance](docs/concepts/performance.md#draw-order-and-culling),
[benchmarks](docs/benchmarks.md#render-order-and-sprite-culling), and the Flutter
`shape_test.dart`, `sprite_rendering_test.dart` and
`benchmark/rendering_stress_benchmark_test.dart` cases.
