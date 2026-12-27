---
title: "نمایشگاه کامل قابلیت‌ها"
description: "نمایشگاه تعاملی ۲۶ صحنه برای همهٔ قابلیت‌های موتور ZARVAN همراه با جست‌وجو، فیلتر دسته، چیدمان واکنش‌گرا و دیباگر زندهٔ ۶ تبی و پروفایلر."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">همهٔ زیرسیستم‌های موتور · تعاملی</p>

# نمایشگاه کامل قابلیت‌ها

تمام زیرسیستم‌های ZARVAN را به‌صورت زنده در یک زمان اجرای واکنش‌گرا بررسی کنید — **۲۶ صحنهٔ تعاملی** در ۹ دسته، با **جست‌وجو**، **فیلتر بر اساس دسته**، چیدمان خودکار **دسکتاپ / تبلت / موبایل** و یک **دیباگر زندهٔ ۵ تبی** در هر صحنه.
</div>

## اجرای نمایشگاه

<div class="zv-live-demo" data-app="../../showcase/app/">
<div class="zv-live-bar">
<button class="is-active" data-demo="features" data-hint="۲۶ صحنهٔ تعاملی · جست‌وجو، فیلتر و دیباگر زندهٔ ۵ تبی">همهٔ ۲۶ قابلیت</button>
<a data-open href="../../showcase/app/?demo=features">باز کردن تمام‌صفحه ↗</a>
</div>
<div class="zv-live-stage"><div class="zv-live-box"><div class="zv-spin"><i></i>در حال بارگذاری نمایشگاه کامل قابلیت‌های ZARVAN…</div><iframe src="../../showcase/app/?demo=features" title="نمایشگاه کامل قابلیت‌های ZARVAN" loading="lazy" allow="autoplay"></iframe></div></div>
<div class="zv-live-hint">۲۶ صحنهٔ تعاملی · جست‌وجو، فیلتر و دیباگر زندهٔ ۵ تبی</div>
</div>

## چیدمان‌های واکنش‌گرا

| حالت | عرض صفحه | چیدمان |
|---|---|---|
| **دسکتاپ** | `>= 960px` | سایدبار جست‌وجوپذیر + بوم زندهٔ `EngineView` + دیباگر ثابت ۵ تبی |
| **تبلت** | `600–959px` | نوار جست‌وجو/فیلتر/تب‌های بالا + بوم زنده + دیباگر قابل باز/بسته شدن |
| **موبایل** | `< 600px` | نوار جست‌وجو/فیلتر فشرده + بوم در بالا + دیباگر ۵ تبی در پایین |

## دیباگر زنده، کنسول رویدادها و پروفایلر همیشه قابل‌مشاهده

در هر صحنه چیدمان به این صورت است:

- **پیش‌نمایش میانی + پنل پایین `Events & Log`** — بوم زندهٔ `EngineView` دقیقاً بالای کنسول رویدادها قرار دارد و امکان **جست‌وجو/فیلتر**، ارسال رویداد آزمایشی (**Ping**)، **توقف/ادامه** ثبت لاگ، **کپی همه** و **پاک‌سازی** را می‌دهد.
- **ستون راست · تب‌های بالا (`Controls`, `Entities`, `JSON`)** — کنترل‌های سفارشی‌سازی زنده برای **همهٔ ۲۶ صحنه**، فهرست قابل جست‌وجوی entityها با شناسه/نام/مختصات/مؤلفه‌ها، و پیش‌نمایش `world.toJson()` با دکمهٔ کپی.
- **ستون راست · همیشه قابل‌مشاهده `Perf`** — نمودار زندهٔ sparkline برای `paintMs` با مقادیر `cur`، `avg`، `p95`، `max` و دکمهٔ پاک‌سازی.
- **ستون راست · همیشه قابل‌مشاهده `Stats` (زیر `Perf`)** — نام صحنه/دسته/بسته، تعداد entity و tick، وضعیت دوربین، نمودار تفکیک مؤلفه‌ها (`Pos`, `Shape`, `Col`, `Light`, `Part`, `FX`) و دکمه‌های **Pause / Resume / Reset**.

## فهرست کامل ۲۶ صحنه

| # | صحنه | دسته | بسته | نکات کلیدی |
|---:|---|---|---|---|
| 1 | ECS & World Step | Core & ECS | `zarvan_core` | Entityها، `Position`، `Velocity`، `FixedStepper`، spawn زنده |
| 2 | Variables & Rules | Core & ECS | `zarvan_core` | `VariableStore` (دامنه‌های `game`/`scene`/`entity`) |
| 3 | Hierarchy, Tags & Events | Core & ECS | `zarvan_core` | `Parent`، `Name`، `Tags`، `EventBus` |
| 4 | Deterministic Replay | Core & ECS | `zarvan_core` | خروجی با seed قطعی `DeterministicRandom` |
| 5 | Collision & Spatial Hash | Physics | `zarvan_physics` | برخورد کشسان `CollisionSystem` و `SpatialHash` |
| 6 | Raycast & Hit Normals | Physics | `zarvan_physics` | `raycastTileMap`، `raycastEntitiesAll` و نرمال برخورد |
| 7 | RigidBodyWorld2D & Forces | Physics | `zarvan_physics` | اجسام دایره‌ای، `GravityForce`، `VortexForce` و انفجار |
| 8 | VerletRope & Joints | Physics | `zarvan_physics` | طناب `VerletRope` (SoA) با گرانش و باد |
| 9 | Procedural Generation | Physics | `zarvan_physics` | `MazeGenerator`، `ValueNoise2D.fbm`، `BSPGenerator`، `CellularAutomata` |
| 10 | Sprites, Shapes & Y-Sort | Rendering | `zarvan_rendering` | `EngineView.ySort`، `zIndex` و پریمیتیوهای `ShapeKind` |
| 11 | Camera, Rig & Rotation | Rendering | `zarvan_rendering` | `Camera.rotation`، `zoom`، `shake()` |
| 12 | Parallax & Viewport | Rendering | `zarvan_rendering` | لایه‌های چندعمقی و `ViewportConfig.fittingWorld` |
| 13 | TileMap & Autotile | Rendering | `zarvan_rendering` | پیش‌نمایش bitmask چهاربیتی autotile |
| 14 | Lighting & Day/Night | FX & Shaders | `zarvan_rendering` | `Light2D` نقطه‌ای/مخروطی/flicker و `DayNightCycle` |
| 15 | Particles & Presets | FX & Shaders | `zarvan_rendering` | `smoke`، `explosion`، `sparks`، `dust` |
| 16 | Post-FX & Colorblind | FX & Shaders | `zarvan_rendering` | `PostProcessed`، `ShaderPostFx`، `colorblindFiltered` |
| 17 | Procedural ShaderEffects | FX & Shaders | `zarvan_rendering` | هر ۲۰ افکت `.frag` داخلی `ShaderEffect` |
| 18 | Input & InputBuffer | Audio & Input | `zarvan_flutter` | تایمر `InputBuffer`، کانتکست‌ها و نگاشت گیم‌پد |
| 19 | Audio & Reverb Zones | Audio & Input | `zarvan_flutter` | `AudioBus`، `calculateSpatialAudioParams` و Doppler |
| 20 | Behavior Trees & FSM | AI & Strategy | `zarvan_core` | `BTRandomSelector` دترمینیستیک، `StateMachine` و steering |
| 21 | Pathfinding & Flow Fields | AI & Strategy | `zarvan_core` | مسیر A* با `GridNavigator` و تغییر زندهٔ دیوارها |
| 22 | Dialogue, I18n & RTL | Data & Net | `zarvan_core` | گراف دیالوگ و پیش‌نمایش RTL فارسی/انگلیسی |
| 23 | Persistence, DB & Ops | Data & Net | `zarvan_core` | پایگاه‌دادهٔ JSON، کدک ذخیره و ۲۳ گروه عملیات |
| 24 | Networking & Rollback | Data & Net | `zarvan_core` | شبیه‌ساز تأخیر `LoopbackLink` و `RollbackSession` |
| 25 | Gameplay Genres | Gameplay | `zarvan_gameplay` | پلتفرمر، استراتژی، Idle، آزمون، مچ‌۳، کارخانه، دستاوردها |
| 26 | Studio, CLI, Ads & Analytics | Studio & Tools | `zarvan_studio` | LSP/DAP، ادیتورها، MCP/CLI/build، تبلیغات و آنالیتیکس |

## گام‌های بعدی

- [نمایشگاه زنده](showcase.md) — بازی‌های قابل اجرا (`Pong`, `Snake`, `Breakout`, `Transitions`)
- [نمای کلی بسته‌ها](packages.md) — معماری و مرز وابستگی در همهٔ ۹ بسته
- [بنچمارک‌ها](benchmarks.md) — داده‌های واقعی کارایی و زمان فریم
