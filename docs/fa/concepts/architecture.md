---
title: معماری
description: بسته‌های زروان (ZARVAN) چگونه کنار هم قرار می‌گیرند و در هر فریم شبیه‌سازی و رندر چه اتفاقی می‌افتد.
---

# معماری

بسته‌ها چگونه کنار هم قرار می‌گیرند و در هر فریم چه می‌گذرد.

## گراف وابستگی بسته‌ها

وابستگی‌ها یک‌طرفه هستند. یک بسته می‌تواند از هر چیزی در سمت چپ خود استفاده کند، هرگز از چیزی در سمت راست خود.

```mermaid
flowchart LR
    core[zarvan_core] --> physics[zarvan_physics]
    core --> rendering[zarvan_rendering]
    physics --> rendering
    core --> flutter[zarvan_flutter]
    physics --> flutter
    rendering --> flutter
    core --> gameplay[zarvan_gameplay]
    physics --> gameplay
    rendering --> gameplay
    flutter --> gameplay
    core --> tools[zarvan_tools]
    physics --> tools
    core --> studio[zarvan_studio]
    flutter --> studio
    gameplay --> studio
    ads[zarvan_ads]
    analytics[zarvan_analytics]
```

این نمودار ۱۵ یال مستقیم مانیفست را نشان می‌دهد. Ads و Analytics برگ‌های اختیاری و مستقل هستند. مسئولیت بسته‌ها را در [نقشهٔ بسته‌ها](../packages.md) ببینید.

قاعده‌ای که این ساختار را سالم نگه می‌دارد: **داده‌های عمومی جهان به `zarvan_core` تعلق دارند، حتی اگر امروز فقط یک ژانر از آن‌ها استفاده کند؛ منطق عمومی حرکت و برخورد در `zarvan_physics` است و قوانین ویژهٔ ژانر در `zarvan_gameplay` می‌ماند.** `TileMap` نمونهٔ مهمی است: دادهٔ آن در Core قرار دارد تا هم سیستم فیزیک و هم `zarvan_rendering` بتوانند از آن استفاده کنند. رندرینگ از چرخهٔ عمر برنامه و صحنه در `zarvan_flutter` جداست. همین تفکیک اجازه می‌دهد Flutter shell و بازی‌ها به لایه‌های پایین‌تر وابسته باشند، بدون آنکه Core یا Physics به Flutter وابسته شوند.

## یک فریم

```mermaid
sequenceDiagram
    participant V as EngineView (تیکر Flutter)
    participant W as World
    participant S as Systems (به ترتیب)
    participant E as EventBus
    participant R as Renderer
    V->>W: step(dt) × N  (N = 1، یا چند بار با گام زمانی ثابت)
    loop هر سیستم، به ترتیب ثبت
        W->>S: update(world, dt)
        S-->>E: emit(event)
    end
    W->>E: flush()  (پردازشگرها می‌توانند تا ۲۰ دور رخداد جدید بفرستند)
    V->>R: draw(world, interpolation)
```

- به‌طور پیش‌فرض، نما در هر فریم رندرشده یک بار `world.step(dt)` را با `dt` همان فریم فراخوانی می‌کند. مقدار `EngineView.fixedTimestepSeconds` (معمولاً `1 / 60`) را تنظیم کنید تا شبیه‌سازی از نرخ نمایش جدا شود: زمان انباشته می‌شود، گام‌های ثابت کامل اجرا می‌شوند (حداکثر ۵ گام در هر فریم) و رندرینگ `Position` را بین دو وضعیت آخر درون‌یابی می‌کند — پس فیزیک روی یک گوشی ۶۰ هرتزی و یک نمایشگر ۱۴۴ هرتزی یکسان است. بازی‌های پلتفرمر باید آن را روشن کنند؛ بازی‌های نوبتی اصلاً به `dt` وابسته نیستند.
- **رخدادها در صف قرار می‌گیرند و پس از اجرای همهٔ سیستم‌ها، یک بار در هر گام تخلیه (flush) می‌شوند.** پردازشگرها می‌توانند رخدادهای جدیدی بفرستند؛ آن‌ها در همان تخلیه تحویل داده می‌شوند.
- سیستم‌ها هرگز یکدیگر را مستقیماً صدا نمی‌زنند. آن‌ها از طریق مؤلفه‌ها (Component) و رخدادها ارتباط برقرار می‌کنند و همین موضوع افزودن، حذف یا جایگزینی هر یک را ایمن می‌سازد.

## صحنه‌ها و وضعیت

```mermaid
flowchart TD
    Game --> |createInitialScene| Scene
    Scene --> |populate| World
    Scene --> |loadAssets| Atlases
    World --> |"موجودیت‌ها + مؤلفه‌ها"| Systems
    Game --> GameState
    GameState -. "در تغییر صحنه‌ها باقی می‌ماند" .-> Scene
```

یک `Scene` مالک یک `World` کاملاً جدید است. تغییر صحنه جهان قبلی را دور می‌ریزد؛ هر چیزی که باید باقی بماند (امتیاز، اتاق‌های بازشده، یک نقطهٔ ذخیره) در `GameState` زندگی می‌کند.

## چیزها کجا قرار می‌گیرند

| نیاز دارید به… | در اینجا قرار دهید |
|---|---|
| نوع جدیدی از داده روی موجودیت‌ها | یک کلاس مؤلفه (Component) + ثبت در `register…Components` بستهٔ مالک |
| قانونی که در هر گام شبیه‌سازی اجرا شود | یک `System`، اضافه‌شده در جای مناسب در ترتیب اجرا |
| واکنش به چیزی که رخ داده است | یک پردازشگر `EventBus` (`world.events.on<T>`) |
| تصمیمی که هوش مصنوعی یا یک LLM می‌گیرد | یک `Behavior` (بی‌درنگ) / `TurnAI` (نوبتی) |
| محتوایی که یک طراح یا عامل می‌سازد | فایل JSON بارگذاری‌شده توسط `Level.loadInto` |

## چرا لایهٔ نوبتی در هسته قرار دارد

```mermaid
flowchart TB
    subgraph core_turn["zarvan_core / turn"]
      T[TurnState · Team · ActionPoints]
      O[Order · OrderQueue · OrderSystem]
      N[GridNavigator]
      C[UnitStats · installCombat · WinConditionSystem]
      F[Vision · FogOfWar · VisionSystem]
      SEL[Selected · selectAtCell · commandSelected]
      AI[TurnAI · AggressiveAI · AITurnSystem]
    end
    subgraph flutter_ui["zarvan_flutter"]
      TAP[GridTapController]
      MARK[SelectionMarkerSystem]
    end
    subgraph strategy["zarvan_gameplay"]
      INST[installStrategySystems]
      SPAWN[spawnStrategyUnit]
    end
    core_turn --> strategy
    flutter_ui --> strategy
```

قوانین خالص در هسته به این معناست که آزمون‌ها، بازپخش‌ها و عامل‌های هوش مصنوعی می‌توانند یک بازی کامل را **بدون رابط گرافیکی (headless)** اجرا کنند — بدون Flutter و بدون صفحه‌نمایش. لایهٔ Flutter فقط پیکسل‌ها را به سلول‌ها نگاشت می‌کند و یک نشانگر رسم می‌نماید.

## مطالعهٔ بیشتر

- [تصمیم‌های معماری (ADRs)](https://github.com/arashrasoulzadeh/zarvan/tree/main/docs/adr) — چرا شماها (schema) به‌صورت دستی نوشته می‌شوند، چرا دستورها در هسته زندگی می‌کنند و چرا پیش‌نمایش توکار جایگزین اجرای آزمایشی در فرایند جداگانه شد.
- [فایل ریشهٔ ARCHITECTURE.md](https://github.com/arashrasoulzadeh/zarvan/blob/main/ARCHITECTURE.md) — نسخهٔ کوتاه‌تر.
