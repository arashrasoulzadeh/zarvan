---
title: "واژه‌نامه"
description: "واژه‌نامه مرجع اصطلاحات موتور زروان شامل ECS، شبیه‌سازی، استراتژی نوبتی، رجیستری عملیات، MCP، پایگاه‌داده، بسته‌های دارایی، خط ساخت و ZARVAN Studio همراه با نگاشت دقیق نوع‌های Dart."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">مرجع · هسته · API · دارایی‌ها · بیلد · استودیو</p>

# واژه‌نامه

اصطلاحات فنی به‌کاررفته در شبیه‌سازی Dart خالص زروان، زمان اجرای Flutter،
لایهٔ عملیات عامل‌ها، ابزارهای دارایی و بیلد، و محیط دسکتاپ ZARVAN Studio همراه با
نوع‌ها و بسته‌های دقیق Dart.
</div>

## معماری ECS و شبیه‌سازی هسته

| اصطلاح | معنا | نوع / بستهٔ Dart | مطالعهٔ بیشتر |
|---|---|---|---|
| **ECS (موجودیت-مؤلفه-سیستم)** | معماری شبیه‌سازی زروان که شناسه‌های موجودیت، مؤلفه‌های داده‌محور و سیستم‌های مرتب‌شده را بدون وابستگی به Flutter از هم جدا می‌کند. | `World`، `EntityId`، `ComponentStore`، `System` (`zarvan_core`) | [معماری ECS](../concepts/ecs.md) |
| **World (جهان)** | ریشهٔ شبیه‌سازی که مالک همهٔ `ComponentStore`ها، `ComponentRegistry`، `EventBus`، `WorldRandom`، فهرست `System`ها و شمارندهٔ گام ثابت `tick` است. | `World` (`zarvan_core`) | [معماری ECS](../concepts/ecs.md) |
| **Entity (موجودیت)** | یک شناسهٔ عدد صحیح ساده (`typedef EntityId = int`). به‌تنهایی داده یا متدی ندارد؛ مؤلفه‌ها زیر آن ذخیره می‌شوند. | `EntityId`، `EntityManager` (`zarvan_core`) | [معماری ECS](../concepts/ecs.md) |
| **Component (مؤلفه)** | دادهٔ ساده و قابل سریال‌سازی به JSON متصل به یک موجودیت که برای `Level.loadInto`، `World.toJson` و وصله‌ها (patches) با نام ثبت می‌شود. | `ComponentRegistry` (`zarvan_core`) | [مؤلفه‌ها](components.md) |
| **System (سیستم)** | یک واحد از منطق شبیه‌سازی که در هر `World.step(dt)` به ترتیب فاز و ثبت اجرا می‌شود. | `System`، `SystemPhase`، `SystemGroup` (`zarvan_core`) | [معماری ECS](../concepts/ecs.md) |
| **Tick (تیک / گام شبیه‌سازی)** | یک گام گسستهٔ شبیه‌سازی (`World.step(dt)`). شمارندهٔ `world.tick` را یک واحد جلو می‌برد و `world.deltaTime` را ثبت می‌کند. | `World.tick`، `World.step` (`zarvan_core`) | [معماری ECS](../concepts/ecs.md) |
| **Fixed timestep (گام زمانی ثابت)** | پیشبرد شبیه‌سازی در بازه‌های برابر `dt` مستقل از نرخ تازه‌سازی نمایشگر، برای حفظ قطعیت و بازپخش یکسان. | `FixedStepper`، `EngineView(fixedTimestepSeconds: ...)` | [کارایی](../concepts/performance.md) |
| **FixedStepper** | انباشتگر زمانی که زمان‌های متغیر فریم را به تعداد صحیحی از گام‌های ثابت شبیه‌سازی تبدیل می‌کند (با سقف `maxStepsPerFrame` برای جلوگیری از مارپیچ کندی) و کسر `alpha` را برای درون‌یابی رندر در اختیار می‌گذارد. | `FixedStepper` (`zarvan_core`) | [`zarvan_core`](../packages/zarvan_core.md) |
| **Store (مخزن)** | ذخیره‌سازی sparse-set برای یک نوع مؤلفه با دسترسی $O(1)$ و آرایه‌های متراکم سازگار با کش. | `ComponentStore<T>` (`zarvan_core`) | [معماری ECS](../concepts/ecs.md) |
| **Dense iteration (پیمایش فشرده)** | پیمایش یک `ComponentStore<T>` با اندیس فشرده (`length`، `entityAt(i)`، `denseAt(i)`) بدون هیچ خانهٔ خالی. | `ComponentStore<T>` (`zarvan_core`) | [کارایی](../concepts/performance.md) |
| **Archetype (آرک‌تایپ)** | گروه‌بندی درونی موجودیت‌هایی با مجموعه نوع مؤلفهٔ یکسان برای بهینه‌سازی کوئری‌ها (بهینه‌سازی داخلی است، نه API عمومی). | `ArchetypeManager` (`zarvan_core`) | [`zarvan_core`](../packages/zarvan_core.md) |
| **Event / EventBus (رویداد / گذرگاه رویداد)** | کانال پیام نوع‌دار pub/sub روی `world.events` برای جداسازی سیستم‌ها از یکدیگر. | `EventBus` (`zarvan_core`) | [رویدادها](events.md) |
| **Flush (تخلیه)** | تحویل دادن همهٔ رویدادهای در صف روی `world.events`؛ به‌طور خودکار در پایان هر `World.step` اجرا می‌شود. | `EventBus.flush()` (`zarvan_core`) | [رویدادها](events.md) |
| **Registry (رجیستری)** | نگاشت نام مؤلفه ↔ کدک JSON (`world.components`) مورد استفاده در `Level.loadInto`، `World.toJson()` و `World.applyPatch()`. | `ComponentRegistry` (`zarvan_core`) | [محتوا به‌عنوان داده](../concepts/content-as-data.md) |
| **Schema (طرح‌واره)** | توصیف دست‌نویس فیلدها (`FieldSchema`، `FieldType`، `ComponentSchema`) برای اعتبارسنجی، بازرس استودیو و مستندات تولیدشده. | `ComponentSchema` (`zarvan_core/schemas.dart`) | [`zarvan_core/schemas.dart`](../core/schemas.md) |
| **Chronicle (تاریخچه)** | تاریخچهٔ ضبط‌شدهٔ شبیه‌سازی: فریم‌های زمان‌دار ورودی/کنش همراه با اسنپ‌شات‌های متعارف `World` برای بازپخش قطعی و آزمون‌های طلایی. | `ReplayRecorder`، `ReplayPlayer`، `ReplayFrame` (`zarvan_core`) | [دیباگ بازپخش قطعی](../examples/debug-deterministic-replay.md) |
| **TileMap (نقشهٔ کاشی)** | مؤلفهٔ شبکه با فیلدهای `cols`، `rows`، `tileWidth`، `tileHeight`، آرایهٔ `tiles` (یا `legend` متنی)، مجموعه‌های برخورد (`solidTileIds`، `oneWayTileIds`، شیب‌ها، نردبان‌ها)، لایه‌های اختیاری `backgroundTiles`/`foregroundTiles` و انیمیشن کاشی. | `TileMap`، `TileAnimationSystem` (`zarvan_core`) | [پلتفرمر](../concepts/platformer.md) |
| **Scene (صحنه)** | یک صفحه یا مرحله در بازی Flutter؛ مالک یک `World` تازه، دارایی‌ها و دوربین است، در حالی که `GameState` میان گذارها حفظ می‌شود. | `Scene`، `SceneController`، `GameRunner` (`zarvan_flutter`) | [`zarvan_flutter`](../packages/zarvan_flutter.md) |
| **Content as data (محتوا به‌عنوان داده)** | تألیف مراحل، موجودیت‌ها، گراف‌های دیالوگ و تنظیمات در JSON معتبر به‌جای کدنویسی مستقیم در Dart. | `Level`، `LevelDocument`، `LevelValidator` (`zarvan_core`) | [محتوا به‌عنوان داده](../concepts/content-as-data.md) |

## هوش مصنوعی، عامل‌ها و استراتژی نوبتی

| اصطلاح | معنا | نوع / بستهٔ Dart | مطالعهٔ بیشتر |
|---|---|---|---|
| **Agent (عامل)** | هر تصمیم‌گیرنده — اسکریپت، درخت رفتار، حریف هوش مصنوعی، LLM یا سیاست یادگرفته‌شده — که `WorldView` یا اسنپ‌شات JSON را می‌بیند و از طریق `Action`، `Order` یا رجیستری عملیات عمل می‌کند. | `Behavior`، `TurnAI`، `OperationRegistry` | [مرکز عامل‌ها](../agents.md) |
| **WorldView** | واسط مشاهدهٔ همکار که به `Behavior.decide` داده می‌شود و کوئری‌های نوع‌دار (`component<T>`، `entitiesWith<T>`، `entitiesWithAll<A, B>`، `nearestWithPosition`، `hasLineOfSight`) را فراهم می‌کند. | `WorldView` (`zarvan_core`) | [API عامل](../concepts/agent-api.md) |
| **Behavior (رفتار)** | منطق تصمیم‌گیری زمان اجرا برای یک موجودیت: `WorldView` را می‌خواند و یک `Action` پیشنهادی برمی‌گرداند تا `AISystem` آن را اعمال کند. | `Behavior`، `FunctionBehavior`، `BehaviorRegistry` (`zarvan_core`) | [API عامل](../concepts/agent-api.md) |
| **Action (کنش)** | تغییر وضعیت پیشنهادی که توسط `Behavior` برگردانده شده و توسط `AISystem` روی `World` اعمال می‌شود. | `Action`، `NoOpAction`، `SetVelocityAction`، `FailureAction` (`zarvan_core`) | [API عامل](../concepts/agent-api.md) |
| **Order (دستور)** | قصد قابل سریال‌سازی به JSON برای واحدهای نوبتی یا بی‌درنگ (`MoveOrder`، `AttackOrder`) که در `OrderQueue` صف و توسط `OrderSystem` اجرا می‌شود. | `Order`، `MoveOrder`، `AttackOrder`، `OrderQueue` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Action points (AP) (امتیاز کنش)** | بودجهٔ هر نوبت یک واحد که با حرکت و حمله مصرف و در شروع نوبت تیمش دوباره پر می‌شود. | `ActionPoints` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Cell (خانه)** | یک مربع از شبکهٔ استراتژی با مختصات `(col, row)`. | `GridPosition` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Chebyshev distance (فاصلهٔ چبیشف)** | فاصلهٔ شبکه‌ای که در آن گام‌های قطری هم `1` واحد حساب می‌شوند: `max(|dc|, |dr|)`. برای برد حمله استفاده می‌شود. | `GridNavigator` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Fog of war (مه‌جنگ)** | لایهٔ دید به تفکیک تیم که واحدهای دشمن را پنهان می‌کند و مانع حمله به اهداف دیده‌نشده می‌شود. | `FogOfWar`، `Vision`، `VisionSystem` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Explored (کاوش‌شده)** | خانه‌های مهی که یک تیم دست‌کم یک بار دیده است (زمین به‌خاطرسپرده‌شده). در برابر **Visible**. | `FogOfWar` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Visible (قابل مشاهده)** | خانه‌های مهی که هم‌اکنون در برد `Vision` دست‌کم یک واحد خودی قرار دارند (محاسبهٔ مجدد در هر تیک). | `FogOfWar`، `canSee` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Grid navigator (ناوبر شبکه)** | مسیریاب A* هشت‌جهتهٔ وزن‌دار و محاسبه‌گر دسترس‌پذیری با اعمال مرزها، هزینهٔ زمین و قوانین حرکت قطری. | `GridNavigator` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Round (دور)** | یک چرخهٔ کامل از نوبت همهٔ تیم‌های فعال. | `TurnState` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Team (تیم)** | شناسهٔ متنی که موجودیت‌ها را در یک جبهه یا جناح گروه‌بندی می‌کند. | `Team` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **Terrain cost (هزینهٔ زمین)** | امتیاز کنش لازم برای ورود به یک خانه؛ مقدار `null` یعنی خانه غیرقابل‌عبور است. | `GridNavigator` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |
| **TurnAI** | واسط کنترلر هوش مصنوعی که تمام نوبت یک تیم را با ارسال `Order`ها بازی می‌کند. | `TurnAI`، `AggressiveAI`، `AITurnSystem` (`zarvan_core`) | [استراتژی نوبتی](../concepts/turn-based-strategy.md) |

## ابزارها، API، ذخیره‌سازی، دارایی‌ها و استودیو

| اصطلاح | معنا | نوع / بستهٔ Dart | مطالعهٔ بیشتر |
|---|---|---|---|
| **Operation Registry (رجیستری عملیات)** | منبع واحد حقیقت در `zarvan_core_ops` که تمام عملیات نوع‌دار موتور، مرحله، گراف، پایگاه‌داده، پروژه و انتشار (`Operation`) را به‌طور یکسان در CLI، MCP، REST و JSON-RPC عرضه می‌کند. | `OperationRegistry`، `Operation`، `buildRegistry()` (`zarvan_core`) | [مرجع عملیات](operations.md) |
| **MCP (پروتکل زمینهٔ مدل)** | پروتکل ابزاری ارائه‌شده توسط `zarvan_tools` روی stdio (`dart run bin/zarvan_tools.dart`) یا HTTP (`POST /mcp`) که عملیات `OperationRegistry` را با اعتبارسنجی طرح‌واره، توکن تأیید و شناسهٔ بازگشت (undo) در دسترس می‌گذارد. | `zarvan_tools` (`McpSession`) | [راهنمای سریع انتقال‌ها](transports.md) · [`zarvan_tools`](../packages/zarvan_tools.md) |
| **`zarvan_core/database.dart`** | پایگاه‌دادهٔ سند JSON با Dart خالص با پشتیبانی از کالکشن‌های نام‌دار، شناسه‌های پایدار `_id`، ایندکس‌های برابری، تراکنش‌های ترتیبی، مهاجرت طرح‌واره و رمزنگاری اختیاری AES-256-GCM (`AesGcmDatabaseCipher`). | `Database`، `DatabaseCollection`، `DatabaseSchema`، `DatabaseStorage` (`zarvan_core/database.dart`) | [`zarvan_core/database.dart`](../core/database.md) · [ویرایشگر پایگاه‌داده](../studio/database-editor.md) |
| **`.zarvanasset`** | بستهٔ دارایی باینری نسخه‌دار و قطعی تولیدشده توسط `zarvan_core/assets.dart` با جدول فهرست JSON، هم‌ترازی ۱۶ بایتی، فشرده‌سازی zlib به تفکیک ورودی و هش یکپارچگی SHA-256؛ با پشتیبانی از بسته‌های `shared`، `scenes` و `groups` تنبل. | `zarvan_core/assets.dart` | [بسته‌های دارایی زروان](../concepts/zarvan-assets.md) · [`zarvan_core/assets.dart`](../core/assets.md) |
| **`zarvan_tools`** | اجراگر گراف خط لولهٔ ساخت (DAG) با Dart خالص که گام‌های `zarvan.build.yaml` را با هم‌زمانی محدود (`maxParallel`)، کش هش محتوا (`.zarvan/cache/build`) و رویدادهای ساختاری JSONL (`.zarvan/build/runs.jsonl`) اجرا می‌کند. | `PipelineConfig`، `PipelineRunner`، `FilePipelineCache` (`zarvan_tools`) | [`zarvan_tools`](../packages/zarvan_tools.md) · [CLI](cli.md) |
| **ZARVAN Studio (استودیوی زروان)** | میزکار دسکتاپ Flutter شامل ویرایشگر مرحله، پیش‌نمایش زندهٔ `PreviewWorld`، ویرایشگر گراف دیالوگ/BT/FSM، ویرایشگر کلیپ انیمیشن، ویرایشگر کد، ویرایشگر پایگاه‌داده و نمایشگر دارایی `.zarvanasset`، با API افزونه‌ها در همان بسته. | `ZarvanStudioApp`، `StudioPlugin`، `DatabaseEditorScreen`، `PreviewWorld` (`zarvan_studio`) | [برنامه‌های دسکتاپ](../desktop-apps.md) · [راهنمای کاربری استودیو](../studio/user-guide.md) |
