---
title: "معماری ECS: World، Entity، Component، System"
description: "مدل شبیه‌سازی Entity-Component-System در zarvan_core شامل موجودیت‌ها، مؤلفه‌ها، سیستم‌ها، کوئری‌ها، رخدادها و مکانیک‌های آماده."
---

# معماری ECS: `World`، `Entity`، `Component`، `System`

مدل شبیه‌سازی `zarvan_core` در مسیر `packages/zarvan_core/lib/src/ecs/`.

## موجودیت (`Entity`)

یک `EntityId` صرفاً یک شناسه است (ببینید `packages/zarvan_core/lib/src/ecs/entity.dart`) — یک موجودیت به‌تنهایی هیچ داده یا رفتاری ندارد؛ تنها کلیدی است که مؤلفه‌ها (Component) زیر آن ذخیره می‌شوند.

```dart
final id = world.spawn(); // EntityId
```

## مؤلفه (`Component`)

یک مؤلفه داده‌ای ساده با `toJson`/`fromJson` است — مانند `Position`، `Velocity`، `Collider` (`packages/zarvan_core/lib/src/world/`). هر نوع مؤلفه در `ComponentStore<T>` مخصوص به خود زندگی می‌کند. برای کار با یک موجودیت از فراخوانی‌های تک‌موجودیتی و هنگام پیمایش روی همهٔ آن‌ها از `world.componentsOf<T>()` استفاده کنید:

```dart
world.setComponent(id, Position(100, 100));          // اگر موجودیت مرده باشد خطا پرتاب می‌کند
final pos = world.getComponent<Position>(id);        // Position?
final has = world.hasComponent<Position>(id);        // bool
final all = world.componentsOf<Position>();          // کل مجموعه
```

پیش از آنکه یک نوع مؤلفه بتواند در `World.toJson()`/`applyPatch()`/`Level.loadInto()` مشارکت کند، باید **ثبت (register)** شود — ببینید [content-as-data.md](content-as-data.md). مؤلفه‌های داخلی موتور توسط `registerCoreComponents`/`registerFlutterComponents`/`registerPlatformerComponents` ثبت می‌شوند؛ مؤلفه‌های مخصوص بازی خودتان نیز به همین روش از طریق `world.components.register<T>(id, toJson, fromJson)` ثبت می‌شوند. یک مؤلفهٔ ثبت‌نشده به‌صورت بی‌صدا امکان سریال‌سازی نخواهد داشت — این یک اشتباه رایج مستندشده است (بخش ECS در `CLAUDE.md` را ببینید).

## سیستم (`System`)

یک `System` یک واحد از منطق شبیه‌سازی است که در هر گام شبیه‌سازی (tick) روی هر موجودیتی که به آن مربوط است اجرا می‌شود (`packages/zarvan_core/lib/src/ecs/system.dart`):

```dart
abstract class System {
  void update(World world, double dt);
}
```

یک سیستم را با `world.addSystem(YourSystem())` اضافه کنید. **فاز سیستم و ترتیب ثبت اهمیت دارند** — سیستمی که وضعیتی را می‌خواند که سیستم دیگری در همین گام تولید می‌کند باید بعد از آن اجرا شود. `installPlatformerSystems` در `zarvan_gameplay` دقیقاً به این دلیل وجود دارد که درست درآوردن این ترتیب به‌صورت دستی یک مشکل واقعی و مستعد خطاست (توضیح مستند آن در `packages/zarvan_gameplay/lib/src/system_pack.dart` را برای باگ عینی‌ای که زمانی به همین خاطر رخ داد ببینید: مصرف پرش پیش از حل‌شدن وضعیت قرارگیری روی کاشی زمین اجرا می‌شد).

## جهان (`World`)

`World` مالک تمام `ComponentStore`ها، فهرست سیستم‌ها و شمارندهٔ گام زمانی ثابت است:

```dart
final world = World(width: 800, height: 600);
registerCoreComponents(world); // Position, Velocity, ... (یک بار برای هر جهان لازم است)
world.addSystem(MovementSystem());
final id = world.spawn();
world.componentsOf<Position>().set(id, Position(0, 0));
world.componentsOf<Velocity>().set(id, Velocity(50, 0));
```

`GameRunner` (در `zarvan_flutter`) برای هر `Scene` یک `World` می‌سازد و سیستم‌های آن را در هر فریم با گام زمانی ثابت هدایت می‌کند — در یک بازی عادی Flutter خودتان `update` را صدا نمی‌زنید؛ فقط سیستم‌ها را اضافه می‌کنید و موجودیت‌ها را در `Scene.populate` ایجاد (spawn) می‌کنید.

## کوئری‌ها (Queries)

برای پیمایش‌های موردی خارج از حلقهٔ دست‌نویس یک سیستم (معمولاً در یک `Behavior`، ببینید [agent-api.md](agent-api.md))، `WorldView` متدهای `entitiesWith<T>()` و `entitiesWithAll<A, B>()` را فراهم می‌کند — ببینید `packages/zarvan_core/lib/src/ecs/world_view.dart`.

## رخدادها (Events)

`EventBus` (`packages/zarvan_core/lib/src/ecs/event_bus.dart`) سازوکار جداسازی (decoupling) بین سیستم‌هایی است که نباید مستقیماً یکدیگر را صدا بزنند — برای مثال، یک سیستم برخورد یک رخداد «آسیب» (damage) منتشر می‌کند که سیستم نبرد در آن مشترک می‌شود، به‌جای آنکه سیستم برخورد منطق نبرد را وارد (import) و مستقیماً فراخوانی کند. برای API دقیق بخش «Events» در `packages/zarvan_core/README.md` و برای پوشش‌دهنده‌های کاربردی رایج `event_helpers.dart` را ببینید.

## همچنین ببینید

- [content-as-data.md](content-as-data.md) — سریال‌سازی و وصله‌زدن (patching) یک `World` به‌صورت JSON.
- [agent-api.md](agent-api.md) — رابط همکار `Behavior`/`WorldView` برای عامل‌های زمان اجرای مورد اعتماد.
- [`packages/zarvan_core/README.md`](../../../packages/zarvan_core/README.md) — مرجع کامل API.

## مقیاس زمان، توقف ضربه، استخر موجودیت و ایجادکننده‌ها { #time-scale-hit-stop-pooling-and-spawners }

**مقیاس زمان (Time scale).** `world.timeScale` (مقدار ۱ عادی، `0.25` حرکت آهسته، `0` توقف) در `dt` که هر سیستم و زمان‌سنج دریافت می‌کند ضرب می‌شود. سیستمی که باید زمان واقعی را حفظ کند (رابط کاربری، دوربین، ورودی) عبارت `implements RealTimeSystem` را اضافه می‌کند. رخدادها همچنان در هر گام تخلیه (flush) می‌شوند تا یک جهان متوقف‌شده بتواند به ورودی واکنش نشان دهد. `world.hitStop(0.07)` زمان شبیه‌سازی‌شده را برای همان تعداد ثانیهٔ *واقعی* منجمد می‌کند و سپس با مقیاس فعلی ادامه می‌دهد: یک فراخوانی برای ضربه‌ای سنگین. هیچ‌یک از این دو بخشی از فایل ذخیره نیستند.

**استخر موجودیت (Pooling).** `EntityPool(world)` اشیاء مؤلفه‌های موجودیت‌های کوتاه‌عمر (گلوله‌ها، جرقه‌ها) را بازیافت می‌کند: `pool.acquire()` یک `PooledEntity` برمی‌گرداند که پرچم `recycled` آن می‌گوید آیا مؤلفه‌های مانده از استفادهٔ قبلی را حمل می‌کند (هر فیلدی را که به آن تکیه دارید مقداردهی کنید) یا کاملاً جدید است (طبق معمول بسازیدش)؛ `pool.release(id)` موجودیت را تخلیه کرده و در مخزن می‌گذارد. شمارنده‌های `created` و `recycled` استخر نشان می‌دهند آیا به‌درستی کار می‌کند یا نه.

**ایجادکننده‌ها (Spawners).** یک مؤلفهٔ `Spawner` روی موجودیتی دارای `Position`، همراه با `SpawnerSystem(prefabRegistry)`، یک پیش‌ساخته (prefab) را طبق برنامه به‌صورت دادهٔ خالص ایجاد می‌کند: `{"prefab": "coin", "every": 2, "delay": 1, "maxAlive": 5, "total": 20, "radius": 30}`، یا موج‌های زمان‌بندی‌شده با `"waves": [{"at": 5, "count": 3}]`. اولین ایجاد دوره‌ای در زمان `delay` رخ می‌دهد؛ `maxAlive` موجودیت‌های زندهٔ ایجادشده توسط این ایجادکننده را می‌شمارد (هرکدام با `SpawnedBy` برچسب‌گذاری می‌شود) و یک ایجادکنندهٔ مسدودشده به‌جای انباشتن موج، صبر می‌کند؛ `total` آن را بازنشسته می‌کند؛ ایجادها برای seed جهان قطعی هستند. هر ایجاد یک رخداد `Spawned` منتشر می‌کند.

## مفصل‌ها (Joints)

یک مؤلفهٔ `Joint` موجودیت خود را بر اساس فاصله به موجودیت دیگر (`other`) یا به یک نقطهٔ ثابت جهان (`anchorX`، `anchorY`) متصل می‌کند و `JointSystem` آن را در هر گام حل می‌نماید: `{"kind": "spring", "other": 12, "length": 50, "stiffness": 40, "damping": 4}`. انواع آن: `spring` از هر دو سو به سمت `length` می‌کشد، `rope` فقط وقتی بیش از آن کشیده شود می‌کشد، و `rod` دقیقاً همان فاصله را نگه می‌دارد (یک آونگ، میله‌ای به یک نقطهٔ ثابت است). `breakDistance` مفصل را می‌شکند (آن را حذف کرده و `JointBroken` را منتشر می‌کند). فنرها و طناب‌ها `Velocity` دو سر را هل می‌دهند؛ میله مستقیماً `Position` را اصلاح کرده و سرعت در امتداد میله را حذف می‌کند. `JointSystem` را **پیش از** `MovementSystem` ثبت کنید تا تغییر در همان گام انتگرال‌گیری شود. نابودشدن سرِ دورتر، مفصل را غیرفعال رها می‌کند.

## کنسول توسعه‌دهنده (Developer console)

`DevConsole` یک کنسول فرمان بدون وابستگی به Flutter است: `run(line)` دستور را تجزیه (با پشتیبانی از گیومه)، اجرا و ثبت می‌کند؛ `previous()`/`next()` تاریخچه را پیمایش می‌کنند؛ `complete(typed)` نام دستورها، پیش‌ساخته‌ها و مؤلفه‌ها را پیشنهاد می‌دهد؛ دستورهای ناشناخته پیام «آیا منظورتان ... بود» دریافت می‌کنند. دستورهای داخلی: `help`، `timescale`، `pause`، `resume`، `step`، `hitstop`، `entities`، `inspect`، `systems`، `spawn`، `kill`، `teleport`، `set`. بازی‌ها با `addCommand(ConsoleCommand(...))` کدهای تقلب یا ابزارهای دلخواه اضافه می‌کنند. در Flutter، ویجت `DevConsoleOverlay(console: console)` را نمایش دهید (برای نمونه پشت یک کلید فقط-دیباگ).

## مشاهدهٔ افزایشی

`WorldDeltaExporter` با `dirtyEntities` معتبر و `compareValues: false`
فقط موجودیت‌های مشخص‌شده را صادر می‌کند. در صورت ثابت بودن عضویت، پیمایش
همهٔ موجودیت‌ها انجام نمی‌شود. مقدار `world.entities.revision` با ایجاد،
حذف و استفادهٔ مجدد از شناسه تغییر می‌کند و ذخیره نمی‌شود. پیش از آغاز
خط پایهٔ جدید `reset()` را فراخوانی کنید و همهٔ موجودیت‌های تغییریافته
را مشخص کنید. [بنچمارک](../benchmarks.md#performance-tuning) را ببینید.

اگر شناسه‌ای بین دو خروجی حذف و دوباره استفاده شود، در هر دو بخش
`removed` و `entities` می‌آید. ابتدا موجودیت قبلی را در گیرنده حذف کنید،
سپس آن را بسازید و مؤلفه‌های جدید را اعمال کنید. تغییر جهان خط پایهٔ کامل می‌فرستد.

## مشاهدهٔ تطبیقی و فیلترشده

`AdaptiveWorldExporter` با رسیدن سهم شناسه‌های تغییریافته به
`fullThreshold` یا پایان فاصلهٔ تعیین‌شده، خط پایهٔ کامل موجودیت‌ها را
می‌فرستد. پاسخ دارای `full: true` باید خط پایهٔ گیرنده را جایگزین کند.
همهٔ شناسه‌های تغییریافته را در `dirtyEntities` بدهید. تغییر جهان یا شیوهٔ
ردیابی، خط پایهٔ تازه‌ای می‌سازد.

```dart
final exporter = AdaptiveWorldExporter(fullThreshold: 0.75, fullInterval: 60);
final update = exporter.export(world, dirtyEntities: changedIds);
final view = WorldObservation.snapshot(world,
  components: {'position'}, region: ObservationRegion(0, 0, 400, 300));
```

خروجی `WorldObservation` مستقل و با `partial` مشخص است و برای همگام‌سازی
به کار نمی‌رود. عملیات `world.snapshot` نیز `components` و `region` را
می‌پذیرد. کنترل دسترسی و مه جنگ بر عهدهٔ برنامه است.
برای انتخاب تعداد کمی شناسه، فقط شناسه‌های زندهٔ درخواستی با حفظ ترتیب درج بررسی می‌شوند.

## مکانیک‌های مرحله { #level-mechanics }

`ConveyorZone` اجسام درون مستطیل خود را با یک سرعت مشخص می‌کشاند؛ `Teleporter` اجسام را با یک زمان انتظار (cooldown) برای هر جسم به یک نقطه یا موجودیت منتقل می‌کند و رخداد `Teleported` را منتشر می‌سازد. `ConveyorZoneSystem` را پیش از حرکت و `TeleporterSystem` را در هر جا ثبت کنید. `DestructibleTiles(map, {tileId: DestructibleTile(hits:, becomes:)})` کاشی‌ها را از طریق `hit(col,row)` یا `blast(x,y,radius)` می‌شکند. هر دو مؤلفه دارای شما (schema) هستند، بنابراین استودیو می‌تواند آن‌ها را قرار دهد.

در صحنه‌های بزرگ و پراکنده، سیستم‌های ناحیه از نمایه مکانی هر گام استفاده می‌کنند. ترتیب پردازش موجودیت‌ها حفظ می‌شود و موقعیت اجسام جابه‌جا شده برای ناحیه‌های بعدی به‌روز می‌شود. در حالت‌های کوچک یا متراکم، پیمایش معمول انجام می‌شود. [نتایج بنچمارک](../../performance-baseline.md#level-zones-spatial-filtering) را ببینید.

## مدل‌های جعبهٔ ابزار رابط کاربری

بلوک‌های سازندهٔ Dart خالص برای رابط کاربری درون بازی: `layoutStack(bounds, [40, null, null], gap:, padding:, vertical:)` فضا را بین فرزندان ثابت و انعطاف‌پذیر تقسیم می‌کند؛ `anchorRect(parent, UiAnchor.bottomRight, w, h, dx:, dy:)` یک جعبه را به گوشه، لبه یا مرکز سنجاق می‌کند؛ `ScrollListModel` پیمایش محدودشده، لختی پرتاب (fling inertia)، آزمایش برخورد (hit-testing) و انتخاب با صفحه‌کلید را مدیریت می‌کند؛ `TextInputModel` متن، مکان‌نما، محدودیت طول و فیلتر نویسه را نگه می‌دارد. `zarvan_flutter` آن‌ها را به‌صورت ویجت رندر می‌کند: `ModelScrollList` (کشیدن، پرتاب، چرخ ماوس، انتخاب با کلیدهای جهت، آزمایش برخورد لمس؛ فقط ردیف‌های قابل مشاهده را می‌سازد)، `ModelTextField`، `GameTabs`، `showGamePopup` (سنجاق‌شده با `anchorRect`) و `GameTooltip`.
