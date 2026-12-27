---
title: رندرینگ (zarvan_flutter)
description: خط لولهٔ رندرینگ از Game و Scene تا EngineView، اسپرایت‌ها و اطلس‌ها، دوربین، متن و رابط، نورپردازی، انیمیشن، نسبت تصویر و پس‌پردازش.
---

# رندرینگ (`zarvan_flutter`)

همهٔ بخش‌های زیر `packages/zarvan_rendering/lib/src/rendering/` و `logic/`. این بسته پوستهٔ Flutter پیرامون شبیه‌سازی `zarvan_core` است — آنچه را در `World` وجود دارد رسم می‌کند و هرگز خودِ منطق گیم‌پلی را در بر نمی‌گیرد.

## بخش مورد نیاز خود را پیدا کنید

| هدف | بخش |
|---|---|
| درک رندرینگ و راه‌اندازی صحنه | [خط لوله](#the-pipeline-game-scene-engineview) |
| رسم اشیاء بازی | [اسپرایت و اطلس](#sprite-data-only-resolved-against-an-atlasregistry)، [متن و HudBar](#text-and-hudbar) |
| پیکربندی کادربندی | [دوربین](#camera)، [نسبت تصویر و نواحی امن](#aspect-ratio-and-safe-areas) |
| افزودن حرکت و جلوه‌ها | [انیمیشن](#animation)، [نورپردازی](lighting.md)، [پس‌پردازش](post-processing.md) |
| عیب‌یابی مشکلات بصری | [پوشش‌های دیباگ](#debug-overlays)، [کارایی](performance.md) |

## خط لوله: `Game` ← `Scene` ← `EngineView` {#the-pipeline-game-scene-engineview}

- `Game` (`logic/game.dart`) — نقطهٔ ورود برنامهٔ شما. `config` و `createInitialScene()` را پیاده‌سازی کنید؛ و در صورت نیاز `createInputController()`، `cameraFollowEntity()` و موارد مشابه را بازنویسی (override) کنید. یک نمونه را به `runGame()` بدهید.
- `Scene` (`logic/scene.dart`) — یک مرحله یا اتاق. `GameRunner` برای هر صحنه یک `World` تازه می‌سازد، مؤلفه‌ها را ثبت می‌کند و سپس به‌ترتیب `populate(world, scenes, state)` ← `loadAssets()` ← `createCamera(world)` را صدا می‌زند.
- `EngineView` — حلقهٔ واقعی `CustomPaint` و رندر؛ در استفادهٔ عادی مستقیماً به آن دست نمی‌زنید، زیرا `GameRunner` مالک آن است.

## یک فریم، از ابتدا تا انتها

یک گام شبیه‌سازی (تیک) از بازی، از ورودی تا پیکسل‌ها. شبیه‌سازی به‌صورت Dart خالص در `zarvan_core` است و در حالت بی‌سر (headless: تست‌ها، CLI، عامل‌ها) دقیقاً یکسان اجرا می‌شود؛ مرحلهٔ رسم و پوسته در Flutter قرار دارند.

```mermaid
flowchart LR
    IN["ورودی<br/>بازیکنان · اسکریپت‌ها · عامل‌ها"] --> SIM["۱ · شبیه‌سازی<br/>zarvan_core · گام زمانی ثابت"]
    SIM -- "وضعیت جهان، فقط خواندنی" --> DRAW["۲ · رسم<br/>EngineView paint"]
    DRAW --> SHELL["۳ · پوسته<br/>پس‌پردازش · پوشش‌ها"]
    SHELL --> SCREEN(("صفحه نمایش"))
    AGENT["رابط عامل<br/>خواندن / پچ کردن جهان"] -. "عملیات امن" .-> SIM
```

### ۱ · شبیه‌سازی (گام زمانی ثابت)

```mermaid
flowchart TB
    A["ورودی و کنش‌های عامل<br/>Behaviors · AISystem"] --> B["SpawnerSystem<br/>EntityPool موجودیت‌ها را بازیافت می‌کند"]
    B --> C["JointSystem<br/>فنرها · طناب‌ها · میله‌ها"]
    C --> D["ConveyorZoneSystem · TeleporterSystem"]
    D --> E["MovementSystem · Collision · TileCollision<br/>DestructibleTiles"]
    E --> F["Animation · Tween · SpriteStates"]
    F --> G["تخلیه EventBus<br/>یک تحویل در هر گام"]
    T["World.timeScale · hitStop<br/>RealTimeSystem همچنان زمان واقعی می‌گیرد"] -.-> C
```

### ۲ · رسم (`EngineView paint`، فقط خواندنی)

```mermaid
flowchart TB
    A["Camera<br/>CameraRig: ناحیه مرده · پیش‌نگری · مرزها · لرزش"] --> B["لایه‌های پارالاکس"]
    B --> C["TileMap<br/>کاشی‌های متحرک"]
    C --> D["اسپرایت‌ها و nine-slice<br/>یک دسته drawRawAtlas برای هر اطلس"]
    D --> E["ذرات · Text · HudBar"]
    E --> F["نورپردازی<br/>شیدر محیطی · سایه‌های Light2D · نقشه‌های نرمال"]
    F --> G["ScreenTint و محوشدن‌ها"]
```

### ۳ · پوسته (ویجت‌های روی بوم)

```mermaid
flowchart TB
    A["فیلتر کوررنگی"] --> B["PostProcessed<br/>ColorGrade · Vignette · Scanlines"]
    B --> C["ShaderPostProcessed<br/>bloom · chromatic aberration · pixelate · CRT · grain"]
    C --> D["پوشش‌ها<br/>DevConsoleOverlay · آمار دیباگ"]
    D --> E["WorldSemantics<br/>گره‌های TalkBack و VoiceOver"]
```

| مرحله | چه چیزی اجرا می‌شود | کجا مستند شده است |
|---|---|---|
| شبیه‌سازی | سیستم‌ها به ترتیب ثبت، در هر نوبت یک گام ثابت؛ رخدادها یک بار در هر گام تحویل داده می‌شوند | [ECS](ecs.md)، [معماری](architecture.md) |
| کنترل زمان | `World.timeScale` (حرکت آهسته، توقف)، `hitStop`؛ یک `RealTimeSystem` همچنان زمان واقعی را می‌گیرد | [ECS](ecs.md#time-scale-hit-stop-pooling-and-spawners) |
| مکانیک‌های مرحله | `ConveyorZone`، `Teleporter`، `Joint`، `DestructibleTiles` | [ECS](ecs.md#level-mechanics) |
| دوربین | بزرگ‌نمایی، حرکت (pan) و لرزش `Camera`؛ ناحیهٔ مرده، پیش‌نگری و مرزهای مرحلهٔ `CameraRig` | [دنبال کردن هدف](#following-a-target-dead-zone-look-ahead-bounds) |
| لایه‌های جهان | پارالاکس، کاشی‌ها، اسپرایت‌ها، ذرات، متن، رسم‌شده بر اساس `zIndex`؛ اسپرایت‌ها در هر اطلس در یک `drawRawAtlas` دسته‌بندی می‌شوند | [اسپرایت](#sprite-data-only-resolved-against-an-atlasregistry) |
| نورپردازی | یک گذر شیدر محیطی، `Light2D` با سایه‌های اختیاری، اسپرایت‌های دارای نقشهٔ نرمال | [نورپردازی](#lighting-light2d) |
| پس‌پردازش | تصحیح رنگ، وینیت و خطوط اسکن ارزان، سپس یک شیدر فرگمنت برای درخشش (bloom)، ابیراهی رنگی، پیکسلی‌کردن، CRT و دانهٔ فیلم | [پس‌پردازش](#post-processing)، [پس‌پردازش شیدری](#shader-post-processing) |
| پوشش‌ها | کنسول توسعه‌دهنده، آمار دیباگ و زمان‌بندی فریم | [پوشش‌های دیباگ](#debug-overlays) |
| دسترس‌پذیری | گره‌های صفحه‌خوان بازسازی‌شده از موجودیت‌های `Button` و `Text`، فقط زمانی که ناوبری کمکی روشن است | [صفحه‌خوان‌ها](#screen-readers) |

خط لوله دو قانون را رعایت می‌کند: مرحلهٔ رسم فقط `World` را **می‌خواند** (هرگز وضعیت شبیه‌سازی را تغییر نمی‌دهد) و هر جلوه در سمت راست مرحلهٔ رسم اختیاری است و وقتی خاموش باشد هیچ هزینه‌ای ندارد.

## `Sprite`: صرفاً داده‌ای، حل‌شده در برابر `AtlasRegistry` {#sprite-data-only-resolved-against-an-atlasregistry}

یک مؤلفهٔ `Sprite` (`rendering/sprite.dart`) صرفاً `{atlasId, region, rotation, scaleX, scaleY, screenSpace}` است — یک JSON ساده که در زمان رندر در برابر یک `AtlasRegistry` بارگذاری‌شده حل می‌شود، نه یک ارجاع زنده به `Image`. همین ویژگی است که آن را مانند هر مؤلفهٔ دیگری به محتوای قابل تولید توسط عامل تبدیل می‌کند.

```dart
world.componentsOf<Sprite>().set(id, Sprite('characters', 'player_idle'));
```

فیلد `screenSpace` (به‌صورت پیش‌فرض `false`) یک اسپرایت را بین فضای جهان (همراه با `Camera` پیمایش و بزرگ‌نمایی می‌شود؛ حالت پیش‌فرض) و فضای صفحه (پیکسل‌های ثابت دریچهٔ دید، برای تزئینات رابط کاربری مانند قاب‌های منو یا آیکون‌ها) جابه‌جا می‌کند — `Text` و `HudBar` نیز همین پرچم را با مقدار پیش‌فرض *معکوس* دارند (`HudBar` به‌طور پیش‌فرض `true`/فضای صفحه است، چون نوار HUD سنجاق‌شده به دریچهٔ دید تنها موردی بود که وجود آن را توجیه می‌کرد).

اطلس‌ها را در `Scene.loadAssets()` بارگذاری کنید:

```dart
@override
Future<AtlasRegistry> loadAssets() async {
  final registry = AtlasRegistry();
  registry.register('characters', await SpriteAtlas.loadFromAssets(
    imageAssetPath: 'assets/characters.png',
    manifestAssetPath: 'assets/characters.json',
  ));
  return registry;
}
```

اسپرایت‌ها برای هر `zIndex` از طریق `Canvas.drawRawAtlas` دسته‌بندی (batch) می‌شوند و مستقیماً در بافرهای نوع‌دار نوشته می‌شوند (بدون ایجاد شیء به ازای هر اسپرایت). اسپرایت‌های رنگ‌آمیزی‌شده (فلش‌های ضربه) با رنگ مخصوص هر اسپرایت دسته‌بندی می‌شوند. اسپرایت‌های آینه‌ای (مقدار منفی `scaleX`، که روش چرخش به چپ در `FacingSystem` است) از طریق یک `drawVertices` برای هر تصویر با مختصات بافت وارونه‌شده دسته‌بندی می‌شوند؛ بنابراین هیچ کپی آینه‌ای از بافت در حافظه نگه داشته نمی‌شود. نمای بازی بافرهای اسپرایت آینه‌ای را میان فریم‌ها دوباره استفاده می‌کند. اسپرایت‌هایی که دایرهٔ محاطی آن‌ها کاملاً بیرون از صفحه است (فراتر از `EngineView.cullBufferPx`) پیش از دسته‌بندی نادیده گرفته می‌شوند، همان‌طور که شکل‌ها و نقاط ذرات خارج از صفحه نیز حذف می‌شوند. تنها اسپرایت‌هایی که مقیاس غیریکنواخت دارند به‌صورت جداگانه رسم می‌شوند — برای ابزار بسته‌بندی (`zarvan pack-assets`) که مانیفست را تولید می‌کند، `packages/zarvan_flutter/README.md` را ببینید.

## کش قطعه‌های نقشهٔ کاشی‌ای

برای نقشه‌های بزرگ و ثابت، `StaticTileMapCache` را روی همان موجودیتی قرار دهید که `TileMap` دارد تا تصویر قطعه‌های قابل‌مشاهدهٔ نقشه در حافظه نگه‌داری و در فریم‌های بعد دوباره رسم شود:

```dart
final cache = StaticTileMapCache(chunkSizeCells: 8);
world.componentsOf<TileMap>().set(mapEntity, map);
world.componentsOf<StaticTileMapCache>().set(mapEntity, cache);

// پس از تغییر درجا در کاشی‌ها یا لایهٔ نمایشی:
map.tiles[row * map.cols + col] = replacementTile;
cache.invalidate();
```

هر قطعه به‌طور پیش‌فرض ۸×۸ خانه است. کش هر نما حداکثر ۳۲ مگابایت تصویر نگه می‌دارد و قطعه‌های کمتر استفاده‌شده را برای آزادکردن حافظه حذف می‌کند. جایگزینی خود `TileMap`، افزایش نسخهٔ کش، تغییر بزرگ‌نمایی دوربین یا جایگزینی تصویر اطلس باعث بازسازی قطعه‌های لازم می‌شود. برای تغییرات درجا در شناسهٔ کاشی‌ها، رنگ‌های نوع برخورد یا نگاشت ناحیه‌های اطلس، `revision` را افزایش دهید یا `invalidate()` را فراخوانی کنید. نقشه‌های دارای انیمیشن کاشی و پوشش دیباگ بیت‌ماسک از مسیر عادی رسم استفاده می‌کنند؛ نقشه‌هایی که `StaticTileMapCache` ندارند نیز بدون تغییر رسم می‌شوند.

## دوربین {#camera}

`Camera` (`rendering/camera.dart`) شامل `{x, y, zoom}` به علاوهٔ وضعیت لرزش صفحه (`shake(magnitude, duration)`) است. `Scene.createCamera(world)` دوربین اولیه را برمی‌گرداند (پیش‌فرض: متمرکز روی جهان)؛ `Game.cameraFollowEntity(world)` یک `EntityId` برمی‌گرداند تا در هر فریم به‌جای یک نقطهٔ ثابت روی آن متمرکز شود.

## `Text` و `HudBar` {#text-and-hudbar}

`Text` (در فضای جهان یا صفحه، تک‌خطی یا چندخطی) و `HudBar` (یک نوار مستطیلی پرشونده — نوارهای سلامت/استقامت/رئیس) در هر فریم از روی داده‌های مؤلفهٔ خود به‌تازگی رسم می‌شوند — نخستین‌اصولِ «نحوهٔ کار را پنهان نمی‌کند»، با همان فلسفهٔ `Sprite`. هیچ‌کدام `value`/`text` خود را خودکار به‌روزرسانی نمی‌کنند — خودتان در هر گام آن‌ها را از جایی که عدد واقعی قرار دارد همگام‌سازی کنید (برای نمونه `Health` در `zarvan_gameplay` از طریق `HealthHudSystem`/`HealthHudLink`؛ ببینید: [platformer.md](platformer.md)).

متن راست‌به‌چپ (فارسی، عربی): `Text` از جهت زبان (locale) فعال پیروی می‌کند؛ برای اجبار جهت برای یک خط، `Text.rtl` (`true` / `false`، پیش‌فرض `null` = پیروی از locale) را تنظیم کنید — مثلاً برای یک سطر داستان فارسی درون یک رابط کاربری انگلیسی. سطرهای پیچیده‌شده (`maxWidth`) درون جعبهٔ خود از `align` مؤلفه پیروی می‌کنند.

## نورپردازی: `Light2D` {#lighting-light2d}

نورپردازی دوبعدی با افت تدریجی نرم، رنگ‌آمیزی، سایه‌اندازی واقعی (به‌طور پیش‌فرض raycast در CPU روی `TileMap`؛ و به‌صورت اختیاری سایه‌های شیدری GPU با `Light2D.useGpuShadows` که روی یک گوشی Android واقعی آزموده شده است)، حالت مخروطی/چراغ‌قوه، سوسوزدن و چرخهٔ نور محیطی شبانه‌روز (`DayNightCycle` در `zarvan_rendering`، چون دادهٔ خط زمانی عمومی برای همهٔ سبک‌هاست نه مختص رندرینگ). مقدار `GameConfig.ambientBrightness < 1.0` کل صحنه را تاریک می‌کند و از طریق هر موجودیت `Light2D` دوباره روشن می‌شود.

## دنبال کردن هدف: ناحیهٔ مرده، پیش‌نگری، مرزها {#following-a-target-dead-zone-look-ahead-bounds}

`Camera.follow` روی یک هدف متمرکز می‌شود؛ `followSmooth` حرکت را نرم می‌کند. برای حس پلتفرمر، یک `CameraRig` به `EngineView` بدهید:

```dart
EngineView(
  // ...
  cameraFollowEntity: player,
  cameraRig: CameraRig(
    deadZoneWidth: 60, deadZoneHeight: 30,   // هدف در این پنجره آزادانه حرکت می‌کند؛ دوربین ثابت می‌ماند
    lookAhead: 40, lookAheadSpeed: 120,      // تا ۴۰ واحد جلوتر در جهت حرکت را نشان می‌دهد
    lookAheadHalfLife: 0.25, halfLife: 0.1,  // هموارسازی تا دور زدن باعث پرش ناگهانی نما نشود
    bounds: Rect.fromLTWH(0, 0, 2000, 600),  // هرگز بیرون از مرحله را نشان نمی‌دهد (پیش‌فرض: مستطیل جهان)
  ),
)
```

سرعت از مؤلفهٔ `Velocity` هدف می‌آید. مرحله‌ای که از دریچهٔ دید کوچک‌تر باشد در مرکز قرار می‌گیرد. متد `rig.reset(camera, x, y)` برای تله‌پورت فوراً جای دوربین را قفل می‌کند؛ `Camera.clampTo(rect, viewport)` همان قاعدهٔ مرزها برای کدهای خودتان است.

## نسبت تصویر و نواحی امن {#aspect-ratio-and-safe-areas}

`EngineView(viewportConfig: ViewportConfig(...))` **مستطیلی** را تعیین می‌کند که بازی روی صفحه‌هایی با هر شکل در آن رسم می‌شود؛ به‌صورت پیش‌فرض جهان را مقیاس نمی‌کند (یک واحد جهان همچنان برابر با `Camera.zoom` پیکسل است).

```dart
EngineView(
  // ...
  viewportConfig: const ViewportConfig(
    targetAspectRatio: 16 / 9,
    fit: ViewportFit.contain,        // contain | cover | width | height
    letterboxColorArgb: 0xFF000000,  // رنگ نوارهای حاشیه
  ),
)
```

| `fit` | نتیجه |
|---|---|
| `contain` | بزرگ‌ترین ناحیهٔ ۱۶:۹ که جا بگیرد؛ بقیهٔ فضا با نوار پر می‌شود. هیچ‌چیز بریده نمی‌شود. |
| `cover` | کوچک‌ترین ناحیهٔ ۱۶:۹ که صفحه را بپوشاند. بدون نوار؛ بخش اضافی بریده می‌شود. |
| `width` / `height` | تمام عرض یا ارتفاع صفحه را می‌گیرد؛ در محور دیگر نوار یا برش رخ می‌دهد. |

`WaveCombatGame` همین انتخاب را به‌عنوان `viewportFit:` دریافت می‌کند (پیش‌فرض `contain`). گزینهٔ `ViewportFit.cover` یک گوشی کشیده را بدون نوار سیاه پر می‌کند و طرفین جهان را می‌برد (حدود ۹٪ از هر طرف در گوشی ۹:۱۹.۵ برای یک جهان ۹:۱۶)، بنابراین عناصر HUD را درون بخشی نگه دارید که همچنان قابل مشاهده است.

با `avoidSystemUi` (پیش‌فرض)، ناحیه درون ناحیهٔ امن سیستم (ناچ، نوار وضعیت و نوار ناوبری) باقی می‌ماند. صفحه‌ای که از پیش نسبت هدف را داشته باشد دقیقاً کل صفحه را بدون نوار می‌گیرد. ضربه‌ها (`onWorldTap`) و محدودسازی دنبال‌کردن دوربین از اندازه و مبدأ خودِ ناحیهٔ رسم‌شده استفاده می‌کنند، بنابراین ضربه روی نوار حاشیه به‌سادگی بیرون از بازی است. برای حفظ میدان دید ثابت در هر صفحه‌ای، خودتان `Camera.zoom` را بر اساس اندازهٔ صفحه انتخاب کنید یا `fitWorld: true` را تنظیم کنید تا موتور این کار را انجام دهد: در هر فریم `Camera.zoom` را طوری تنظیم می‌کند که کل عرض جهان ناحیهٔ رسم‌شده را پر کند. یک بازی عمودی ۱۸۰×۳۲۰ به‌صورت `ViewportConfig.fittingWorld(180, 320)` تعریف می‌شود (همان چیزی که `Game.viewportConfig` برمی‌گرداند: همان نسبت تصویر، با نوار حاشیه، مقیاس‌شده، با نادیده‌گرفتن حاشیه‌های سیستم) و نیازی به هیچ ریاضی بزرگ‌نمایی جداگانه‌ای ندارد. حالت تمام‌صفحه/فراگیر همان `GameConfig.fullscreen` (`"fullscreen": true` در `game_config.json`) است؛ کل `main` فقط `runGame(game)` خواهد بود. این رفتار در `packages/zarvan_flutter/test/viewport_test.dart` تست شده است.

## انیمیشن {#animation}

`AnimationClip`/`AnimationState` + `AnimationSystem` پخش فریم‌های اسپرایت را از روی داده‌های مؤلفه هدایت می‌کنند؛ `AnimationTransitionSystem` بین کلیپ‌ها محوگذر (crossfade) می‌سازد. `MovementAnimationSet` و `JumpAnimationSet` در `zarvan_gameplay` (ببینید: [platformer.md](platformer.md)) لایهٔ مخصوص سبک پلتفرمر هستند که بر اساس وضعیت حرکت تصمیم می‌گیرند *کدام* کلیپ پخش شود — این بسته فقط هر کلیپی را که به آن گفته شود پخش می‌کند.

### شیت‌ها با فایل جانبی (Sidecar)

`loadSpriteSheet('assets/hero/hero_idle')` فایل `hero_idle.png` را به‌صورت یک اطلس نواری که با فایل جانبی `hero_idle.json` چیدمان شده (`cell`، `gap`، `frames`؛ فریم `i` مربع به اندازهٔ `cell` در `x = gap + i * (cell + gap)`، نواحی `'0'..'frames-1'`) بارگذاری می‌کند و جای پای هر فریم را اندازه می‌گیرد (در ادامه ببینید). `loadFxClip` تعداد فریم‌های یک شیت جلوه (FX) را به همین روش می‌خواند. فایل گرافیکی به همراه یک JSON کوچک، بدون نیاز به نوشتن اندازهٔ سلول‌ها در کد.

### وضعیت‌های اسپرایت (`SpriteStates`)

شخصیت‌های نقاشی‌شده با دست معمولاً یک شیت برای هر وضعیت دارند. `SpriteStates` به ازای هر وضعیت (`idle`، `attack`، `death`، …) یک کلیپ نگه می‌دارد که هرکدام `atlasId`، تعداد فریم، سرعت و `frameEvents` اختیاری خود را دارد. با `playSpriteState(world, entity, 'attack')` یک وضعیت را درخواست کنید؛ `SpriteStateSystem` (آن را پیش از `AnimationSystem` ثبت کنید) اطلس و کلیپ اسپرایت را عوض می‌کند، یک وضعیت تک‌بارهٔ پایان‌یافته را به `restState` (`idle`) برمی‌گرداند و `holdStates` (به‌طور پیش‌فرض `death`) را روی آخرین فریمشان متوقف نگه می‌دارد. `spriteStateFinished(world, entity, 'death')` می‌گوید چه زمانی یک کلیپ تا انتها پخش شده است. `frameEvents` هر کلیپ همراه با `AnimationClip` در حال پخش حرکت می‌کند، بنابراین `installAnimationCueSystems` لرزش دوربین، انفجار ذرات و جلوهٔ صوتی را روی همان فریم فعال می‌کند.

### محورهای پا (Feet pivots)

شیت‌ها برای هر ژست بریده می‌شوند، پس رسم مرکزی هر فریم باعث سر خوردن و بالا و پایین پریدن شخصیت می‌شود. `sheetPivots` جای پای هر فریم را از روی پیکسل‌ها اندازه می‌گیرد (پایین‌ترین ردیف مات؛ محور X از پایین سیلوئت، نه از کادر محاطی‌ای که یک نیزه آن را کج کند)؛ `loadSpriteSheet` این کار را برای شما در یک `PivotTable` انجام می‌دهد. `SpritePivotSystem(table)` (آن را دقیقاً بعد از `AnimationSystem` ثبت کنید) هر اسپرایت `SpriteStates` را طوری جابه‌جا می‌کند که پاهایش در سراسر فریم‌ها و وضعیت‌ها دقیقاً جایی بایستد که فریم `0` وضعیت `idle` ایستاده است. این کار نیاز به نوشتن دستی `AnimationClip.frameOffsets` را برطرف می‌کند.

### جلوه‌های تک‌باره

`spawnFx(world, FxClip('fx_spark', 5), x: ..., y: ..., scale: ...)` یک شیت جلوه را یک بار و به‌صورت متمرکز در یک نقطه پخش می‌کند؛ `OneShotFxSystem` (پس از `AnimationSystem`) وقتی کلیپ تمام شد آن را حذف می‌کند.

### اسکرول پارالاکس

`ParallaxScroller.spawn(world, 'bg', [ParallaxSpec('far', 0.3), ParallaxSpec('ground', 1.0), ...])` لایه‌های کاشی‌شدهٔ `ParallaxLayer` می‌سازد (اطلس `bg_<name>`)؛ `scroller.scroll(world, distance)` هر لایه را به اندازهٔ `distance × speed` از طریق `Position` حرکت می‌دهد. برای قهرمانی که روی صفحه ثابت می‌ماند (بازی‌های Idle و پیاده‌روی خودکار) دوربین و HUD هرگز حرکت نمی‌کنند.

## پوشش‌های دیباگ {#debug-overlays}

`GameConfig.showColliderDebug`/`showPerformanceOverlay`/`showFpsOverlay` — همه در بیلدهای انتشار (release) بدون توجه به `game_config.json` همراه بازی، به‌اجبار خاموش می‌شوند (یک تور ایمنی عمدی، نه باگ — کامیت «Force debug overlays off in release builds» را ببینید). `FrameStats.onSpike` در لحظه‌ای که یک فریم از آستانه عبور کند فراخوانی می‌شود تا بتوانید یک گزارش افت سرعت مشخص را بدون یک نشست پروفایلر کامل دنبال کنید.

## همچنین ببینید

- [platformer.md](platformer.md) — لایهٔ مخصوص سبک پلتفرمر که روی این بسته ساخته شده است.
- [`packages/zarvan_flutter/README.md`](../../../packages/zarvan_flutter/README.md) — مرجع کامل API (ورودی، صدا، ذخیره/بارگذاری، کنترل‌های روی صفحه، منوها).

## پس‌پردازش {#post-processing}

`PostProcessed(effects: [...], child: ...)` ورودی‌های `ColorGrade` را در یک فیلتر رنگ ترکیب می‌کند و `Vignette` و `Scanlines` را به‌صورت پوشش رسم می‌کند. آن‌قدر کم‌هزینه است که روشن بماند. مرجع کامل، اندازه‌گیری‌ها و دستورالعمل‌ها: [پس‌پردازش و جلوه‌های صفحه](post-processing.md).

## صفحه‌خوان‌ها {#screen-readers}

بوم (canvas) برای TalkBack و VoiceOver نامرئی است، بنابراین نمای بازی را در `WorldSemantics(worldOf:, cameraOf:, onActivate:, child:)` بپیچید. این ویجت گره‌های برچسب‌دار را از موجودیت‌های `Button` + `ButtonHitBox` (با برچسب‌گذاری از روی `Text` درون آن‌ها) بازسازی می‌کند و باقی `Text`ها را به‌عنوان سطرهای فقط-خواندنی در دسترس می‌گذارد؛ دو بار ضربه زدن (double-tap) تابع `onActivate(actionId)` را صدا می‌زند. تا زمانی که ناوبری کمکی روشن نباشد هیچ کاری انجام نمی‌دهد.

## پس‌پردازش شیدری {#shader-post-processing}

`ShaderPostProcessed(fx: ShaderPostFx(...), child: ...)` بازی را از یک شیدر فرگمنت عبور می‌دهد: درخشش (bloom)، ابیراهی رنگی (chromatic aberration)، پیکسلی‌کردن، CRT و دانهٔ فیلم (grain). مقدار `game.postFx.value` آن را در زمان اجرا تغییر می‌دهد. این ویجت در هر فریم از فرزند خود تصویر می‌گیرد (snapshot)، بنابراین هزینه‌اش به تعداد پیکسل‌ها بستگی دارد نه به تعداد جلوه‌ها، و اسنپ‌شات به‌طور پیش‌فرض به ۱.۶ مگاپیکسل محدود شده است. همهٔ جزئیات همراه با بنچمارک‌ها و نمودارها در [پس‌پردازش و جلوه‌های صفحه](post-processing.md) آمده است.

## کاهش هزینهٔ raster کردن Spriteها

در صحنه‌هایی که GPU به‌خاطر Spriteهای بزرگ و پرتعداد محدود شده، `EngineView.spriteRenderScale` اندازهٔ رسم‌شدهٔ Spriteها را کم می‌کند، بی‌آنکه موقعیت‌های بازی، رفتار دوربین یا شبیه‌سازی تغییر کند. این گزینه روی Spriteهای معمولی، normal-map و فریم‌های crossfade انیمیشن اعمال می‌شود. مقدار پیش‌فرض `1.0` اندازهٔ طراحی‌شده را حفظ می‌کند؛ مقادیری مثل `0.75` یا `0.5` عرض و ارتفاع را به همان نسبت کاهش می‌دهند و بنابراین مساحت پیکسل رسم‌شده به‌صورت درجه‌دو کم می‌شود. مقدار مناسب را با بررسی کیفیت تصویر روی دستگاه‌های هدف انتخاب کنید.

```dart
EngineView(
  // ...
  spriteRenderScale: 0.75,
)
```

بازهٔ مجاز بزرگ‌تر از `0` تا `1` است. این گزینه موازنه‌ای بین کیفیت دیداری و کارایی است: وضوح texture، تعداد Spriteها یا هندسهٔ برخورد و hit-test را تغییر نمی‌دهد.

برای LOD خودکار بر اساس اندازه، `autoSpriteLod` را فعال کنید. Spriteهای world-space که بزرگ‌ترین ضلع تصویر چرخیده و فرافکنی‌شده‌شان از `spriteLodMaxDimensionPx` بیشتر باشد، تا همان سقف پیکسلی کوچک می‌شوند. Spriteهای screen-space در اندازهٔ اصلی می‌مانند. Spriteهای world-space که در هر دو بُعد دست‌کم ۸۰٪ نما را می‌پوشانند نیز در اندازهٔ اصلی حفظ می‌شوند؛ این کار از کوچک‌شدن پس‌زمینه‌هایی جلوگیری می‌کند که اندازه‌شان پس از تنظیم دوربین کمی از نما کوچک‌تر است. این گزینه پیش‌فرض خاموش است، چون ممکن است ظاهر هنری بخش‌های مهم بازی را تغییر دهد؛ قبل از انتشار، نتیجه را در بازی خود بررسی کنید.

```dart
EngineView(
  // ...
  autoSpriteLod: true,
  spriteLodMaxDimensionPx: 128, // پیش‌فرض؛ پیکسل منطقی
)
```
