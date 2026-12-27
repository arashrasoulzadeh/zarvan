---
title: "Feature showcase"
description: "Interactive 26-scene ZARVAN runtime showcase with search, category filters, responsive Desktop/Tablet/Mobile layouts, and a 6-tab live debugger & profiler."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ALL ENGINE SUBSYSTEMS · INTERACTIVE</p>

# Feature Showcase

Explore every ZARVAN subsystem live in one responsive runtime — **26 interactive scenes** organized across 9 categories, with live **search**, **category filter chips**, automatic **Desktop / Tablet / Mobile** layouts, and a **5-tab Live Debugger** in every scene.
</div>

## Launch the showcase

<div class="zv-live-demo">
<div class="zv-live-bar">
<button class="is-active" data-demo="features" data-hint="26 interactive scenes · search, filter & 5-tab live debugger">All 26 Features</button>
<a data-open href="../showcase/app/?demo=features">Open full screen ↗</a>
</div>
<div class="zv-live-stage"><div class="zv-live-box"><div class="zv-spin"><i></i>Loading ZARVAN Feature Showcase…</div><iframe src="../showcase/app/?demo=features" title="ZARVAN Feature Showcase" loading="lazy" allow="autoplay"></iframe></div></div>
<div class="zv-live-hint">26 interactive scenes · search, filter &amp; 5-tab live debugger</div>
</div>

## Responsive layouts

| Tier | Breakpoint | Layout |
|---|---|---|
| **Desktop** | `>= 960px` | Left searchable sidebar + center live `EngineView` stage + right docked 5-tab Debugger |
| **Tablet** | `600–959px` | Top search/filter/scene chips + center live stage + collapsible Debugger panel |
| **Mobile** | `< 600px` | Compact top search/filter/scene chips + top live stage + bottom 5-tab Debugger |

## 6-tab live debugger & profiler

Every scene includes the same live inspector:

- **Stats** — active layout tier & viewport size, scene/category/package, entity count, component breakdown bars (`Position`, `Shape`, `Collider`, `Light2D`, `Particle`, `ShaderEffect`), tick count, `paintMs`, camera state, and **Pause / Resume / Reset** buttons.
- **Perf** — live `paintMs` sparkline graph with Average, p95, Peak, and sample buffer controls.
- **Controls** — rich scene-specific customization controls (sliders, toggles, presets, spawn/explosion/reseed/roll triggers).
- **Entities** — searchable live entity list showing entity IDs, names, positions, and attached components.
- **JSON** — live formatted `world.toJson()` snapshot preview with one-click copy.
- **Log** — tick-stamped event and debugger action ring buffer with clear control.

## All 26 scenes

| # | Scene | Category | Package | Highlights |
|---:|---|---|---|---|
| 1 | ECS & World Step | Core & ECS | `zarvan_core` | Entities, `Position`, `Velocity`, `FixedStepper`, live spawn |
| 2 | Variables & Rules | Core & ECS | `zarvan_core` | `VariableStore` (`game`/`scene`/`entity` scopes) |
| 3 | Hierarchy, Tags & Events | Core & ECS | `zarvan_core` | `Parent`, `Name`, `Tags`, `EventBus` |
| 4 | Deterministic Replay | Core & ECS | `zarvan_core` | `DeterministicRandom` seeded output |
| 5 | Collision & Spatial Hash | Physics | `zarvan_physics` | `CollisionSystem` elastic bounce + `SpatialHash` |
| 6 | Raycast & Hit Normals | Physics | `zarvan_physics` | `raycastTileMap`, `raycastEntitiesAll`, hit normals |
| 7 | RigidBodyWorld2D & Forces | Physics | `zarvan_physics` | Disc bodies, `GravityForce`, `VortexForce`, explosions |
| 8 | VerletRope & Joints | Physics | `zarvan_physics` | SoA `VerletRope` with `GravityForce` & `WindForce` |
| 9 | Procedural Generation | Physics | `zarvan_physics` | `MazeGenerator`, `ValueNoise2D.fbm`, `BSPGenerator`, `CellularAutomata` |
| 10 | Sprites, Shapes & Y-Sort | Rendering | `zarvan_rendering` | `EngineView.ySort`, `zIndex`, `ShapeKind` primitives |
| 11 | Camera, Rig & Rotation | Rendering | `zarvan_rendering` | `Camera.rotation`, `zoom`, `shake()` |
| 12 | Parallax & Viewport | Rendering | `zarvan_rendering` | Multi-depth bands & `ViewportConfig.fittingWorld` |
| 13 | TileMap & Autotile | Rendering | `zarvan_rendering` | 4-bit orthogonal autotile bitmask preview |
| 14 | Lighting & Day/Night | FX & Shaders | `zarvan_rendering` | `Light2D` point/cone/flicker + `DayNightCycle` |
| 15 | Particles & Presets | FX & Shaders | `zarvan_rendering` | `smoke`, `explosion`, `sparks`, `dust` |
| 16 | Post-FX & Colorblind | FX & Shaders | `zarvan_rendering` | `PostProcessed`, `ShaderPostFx`, `colorblindFiltered` |
| 17 | Procedural ShaderEffects | FX & Shaders | `zarvan_rendering` | All 20 built-in `.frag` `ShaderEffect` kinds |
| 18 | Input & InputBuffer | Audio & Input | `zarvan_flutter` | `InputBuffer` timers, contexts & gamepad mapping |
| 19 | Audio & Reverb Zones | Audio & Input | `zarvan_flutter` | `AudioBus`, `calculateSpatialAudioParams`, Doppler pitch |
| 20 | Behavior Trees & FSM | AI & Strategy | `zarvan_core` | Deterministic `BTRandomSelector`, `StateMachine`, steering |
| 21 | Pathfinding & Flow Fields | AI & Strategy | `zarvan_core` | `GridNavigator` A* with live wall toggling |
| 22 | Dialogue, I18n & RTL | Data & Net | `zarvan_core` | Branching dialogue & EN/FA RTL preview |
| 23 | Persistence, DB & Ops | Data & Net | `zarvan_core` | JSON `Database`, `SaveGame` codec, 23 ops groups |
| 24 | Networking & Rollback | Data & Net | `zarvan_core` | `LoopbackLink` RTT sim, `RollbackSession` |
| 25 | Gameplay Genres | Gameplay | `zarvan_gameplay` | Platformer, Strategy, Idle, Quiz, Match-3, Factory, Achievements |
| 26 | Studio, CLI, Ads & Analytics | Studio & Tools | `zarvan_studio` | LSP/DAP, editors, MCP/CLI/build, ads & analytics |

## Next steps

- [Live showcase](showcase.md) — playable games (`Pong`, `Snake`, `Breakout`, `Transitions`)
- [Packages overview](packages.md) — architecture and dependency boundaries across all 9 packages
- [Benchmarks](benchmarks.md) — measured frame-time and simulation baselines
