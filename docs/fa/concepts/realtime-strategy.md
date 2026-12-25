---
title: استراتژی هم‌زمان (RTS)
description: اجرای دستورها، انتخاب، مسیریابی با میدان جریان، مه‌جنگ، هم‌زمانی قطعی، اقتصاد، جمع‌آوری منابع، ساخت‌وساز و درخت فناوری در استراتژی هم‌زمان زروان.
---

# استراتژی هم‌زمان

همان دستورها، انتخاب، مسیریابی و مه‌جنگِ موجود در [استراتژی نوبتی](turn-based-strategy.md)،
که این بار به جای نوبت‌ها با **زمان** هدایت می‌شوند. جهانی که هیچ `TurnState` نداشته باشد، هم‌زمان (real-time) است.

```mermaid
flowchart LR
    Tap["انتخاب کشیدنی + لمس"] -->|submitOrder| Q[OrderQueue]
    Q --> RT[RealtimeOrderSystem]
    FF["FlowFieldCache<br/>یک میدان به‌ازای هر مقصد"] --> RT
    RT -->|"speed × dt"| GP[GridPosition]
    RT -->|cooldown| HIT[resolveAttack]
    HIT --> LT[LastTeamStandingSystem]
```

## شروع سریع

```dart
final install = installRealtimeStrategySystems(
  world,
  navigator: GridNavigator(cols: 40, rows: 40, terrainCost: (c, r) => 1),
  cellSize: 32,
);

spawnStrategyUnit(world, team: 'red', col: 2, row: 5, cellSize: 32,
    attack: 4, realtime: RealtimeStats(speed: 4, attackInterval: 0.8));

final taps = GridTapController(32, localTeam: 'red');   // در Scene.handleTap
taps.handleTap(world, worldPosition);
taps.handleDrag(world, dragStart, dragEnd);             // انتخاب کادری

// بعدتر: install.matchRule.winner  ← 'red' | null
```

!!! warning "از گام زمانی ثابت استفاده کنید"
    مقدار `GameConfig.fixedTimestepSeconds` را تنظیم کنید (برای نمونه `1 / 20` در
    `game_config.json`). سیستم‌ها **برای `dt` یکسان** قطعی هستند؛ چیزی که
    بازپخش، rollback و چندنفرهٔ lockstep به آن نیاز دارند، در حالی که زمان‌های خام
    فریم این خاصیت را می‌شکنند. بازی‌های نوبتی به این موضوع اهمیتی نمی‌دهند.

## چه چیزهایی با حالت نوبتی فرق دارد

| | نوبتی | هم‌زمان |
|---|---|---|
| بودجه | `ActionPoints` در هر نوبت | `RealtimeStats.speed` (خانه/ثانیه)، `attackInterval` (ثانیه) |
| ساعت | `TurnState`، `endTurn` | ندارد — `world.step(fixedDt)` |
| چه کسی می‌تواند دستور بگیرد | تیم فعال | هر واحدی با `Team`؛ *فراخوانی‌کننده* تصمیم می‌گیرد کدام‌یک (`localTeam` را پاس دهید) |
| حرکت | `OrderSystem`، یک `findPath` در هر گام | `RealtimeOrderSystem`، [میدان‌های جریان](#flow-fields) اشتراکی |
| نبرد | روی یک `AttackResolvedEvent` | اعمال مستقیم، بر اساس زمان انتظار (cooldown) هر واحد |
| برنده | `WinConditionSystem` + `TurnState.winner` | `LastTeamStandingSystem.winner` |
| دستورها | حرکت، حمله، دفاع، کمین | حرکت، حمله |

## میدان‌های جریان {#flow-fields}

`GridNavigator.findPath` به‌ازای هر واحد یک جست‌وجو اجرا می‌کند. صد واحد را به یک
نقطه بفرستید و صد جست‌وجو خواهید داشت. یک **میدان جریان (flow field)** یک پیمایش
روی شبکه است که هزینهٔ هر خانه تا هدف را ثبت می‌کند؛ سپس هر واحد فقط یک گام رو به
پایین برمی‌دارد.

```dart
final field = FlowField.build(navigator, goalCol, goalRow);
field.costAt(col, row);                       // هزینه تا هدف، یا FlowField.unreachable
field.nextStep(position, blocked: isOccupied); // بهترین همسایهٔ آزاد اکیداً نزدیک‌تر، یا null
```

`FlowFieldCache` میدان‌ها را به‌ازای هر مقصد به اشتراک می‌گذارد (LRU، پیش‌فرض ۳۲).
هنگام تغییر عوارض زمین، `fields.invalidate()` را صدا بزنید. میدان‌ها از قوانین خود
مسیریاب (هزینهٔ عوارض زمین، حرکت مورب، عدم برش گوشه) استفاده می‌کنند، بنابراین
واحدها همان مسیرهایی را طی می‌کنند که `findPath` انتخاب می‌کرد.

## رفتار نبرد

- یک `AttackOrder` باعث می‌شود واحد هدفش را تعقیب کند (با خواندن دوبارهٔ خانهٔ هدف
  در حین حرکتش) و هر `attackInterval` یک بار به آن ضربه بزند تا بمیرد.
- با فعال بودن `autoEngage` (به‌طور پیش‌فرض روشن)، واحدی که **بیکار یا محاصره شده**
  است به‌طور خودکار به نزدیک‌ترین دشمنِ دیده‌شده در برد خود ضربه می‌زند. بدون این
  قابلیت، ستونی از واحدهای گیرکرده پشت هم — که هرکدام دستور حمله به هدفی دور دارند
  — فقط آنجا می‌ایستند و تیر می‌خورند.
- واحدهای دوربرد از `AttackProfile.range` استفاده می‌کنند؛ مه‌جنگ (`canSee`) دقیقاً
  مانند بازی نوبتی اعمال می‌شود.

## قطعیت: دامِ ترتیب پیمایش { #determinism-the-iteration-order-trap }

Rollback و بازپخش، یک جهان را از روی یک تصویر لحظه‌ای (snapshot) بازسازی می‌کنند —
داده‌ها یکسان‌اند، اما *ترتیب درونی* هر `ComponentStore` به تاریخچهٔ افزودن/حذفش
بستگی دارد و بنابراین متفاوت است. پس هر سیستمی که یک تساوی یا یک خانهٔ مورد نزاع را
با «هر کس که store اول فهرستش کند» حل کند، متفاوت اجرا می‌شود و دو شبیه‌سازی
بی‌سروصدا از هم واگرا می‌شوند.

!!! tip "قانون"
    در یک سیستم قطعی، **به ترتیب شناسهٔ موجودیت (entity-id)** پیمایش کنید و
    تساوی‌ها را با شناسه بشکنید، نه با ترتیب store. `RealtimeOrderSystem`،
    `OrderSystem` و هوش‌های مصنوعی این کار را می‌کنند؛ اگر از این کار دست بکشند،
    `restore_determinism_test.dart` شکست می‌خورد.

این موضوع توسط آزمونی کشف شد که یک نبرد را در نیمه‌راه ذخیره (snapshot) می‌کرد،
در یک جهان تازه بازیابی می‌کرد و بازپخش می‌نمود — بازپخش تا زمانی که سیستم‌ها بر
اساس شناسه مرتب‌سازی نکردند، نتیجهٔ متفاوتی می‌داد.

## چندنفرهٔ Lockstep

قطعه‌ها به خوبی در کنار زیرساخت شبکه‌سازی در `zarvan_core/lib/src/net/`
(`WorldSnapshot`، `RollbackSession`، `StateSyncServer`) قرار می‌گیرند: فقط
*دستورها* (JSON بسیار کوچک) را همراه با تیکی که روی آن اعمال می‌شوند بفرستید، همهٔ
کلاینت‌ها را با همان `dt` ثابت اجرا کنید، و برای بازیکنان تازه‌وارد و بازیابی از
ناهماهنگی (desync) از `WorldSnapshot` استفاده کنید. انتقال واقعی با WebSocket
(از جمله کلاینت مرورگر) و UDP در دسترس است؛ جزئیات را در [شبکه](networking.md) ببینید.

## آرایش‌های حرکتی (Formations)

ده واحد که به یک خانه فرستاده شوند همگی به سمت آن مسیریابی می‌کنند و راه بند
می‌آورند. یک navigator به کنترلر لمس بدهید تا یک دستور گروهی واحدها را روی خانه‌های
مجزا در اطراف هدف پخش کند، از نزدیک‌ترین به دورترین:

```dart
GridTapController(32, localTeam: 'red', formation: navigator);
// یا به‌صورت مستقیم:
commandSelected(world, col, row, team: 'red', formation: navigator);
final cells = formationCells(navigator, GridPosition(10, 10), 7);   // ۷ خانهٔ آزاد مجزا
```

خانه‌هایی که دیوار هستند، خارج از نقشه‌اند، توسط واحدهای بیکار اشغال شده‌اند، یا
دسترسی به آن‌ها از هدف قطع شده است نادیده گرفته می‌شوند؛ هر خانه به نزدیک‌ترین
واحدِ بدون تخصیص می‌رسد تا مسیرها با هم تلاقی نکنند.

## حرکت نرم

واحدها در هر گام یک *خانه* پیش می‌روند که شبیه پریدن به نظر می‌رسد.
`SmoothGridToWorldSystem` (به‌طور پیش‌فرض در `installRealtimeStrategySystems` روشن
است؛ برای حالت جهشی `smoothMotion: false` را بدهید) هر `Position` را به‌نرمی به
سمت مرکز خانه‌اش سر می‌دهد. این کار صرفاً بصری است: `GridPosition` همچنان مرجع
حقیقت برای قوانین، مه‌جنگ و شبکه‌سازی می‌ماند، و واحدی که پرش بلندی انجام دهد
(باززایی یا بازیابی از snapshot) به جای سر خوردن روی نقشه، فوراً در مقصد ظاهر
می‌شود.

## حریفان هوش مصنوعی

همان کلاس‌های `TurnAI` که بازی‌های نوبتی را بازی می‌کنند، بازی‌های هم‌زمان را نیز
هدایت می‌کنند — واحدهای بدون `ActionPoints` به‌سادگی همیشه آمادهٔ کنش در نظر گرفته
می‌شوند:

```dart
installRealtimeStrategySystems(world, navigator: nav, cellSize: 32,
    aiTeams: {'blue': TacticalAI(navigator: nav)}, aiInterval: 1.0);
```

`RealtimeAISystem` متد `playTurn` هر تیم را هر `aiInterval` ثانیه فراخوانی می‌کند
(۰٫۵ تا ۲ ثانیه حس انسانی دارد؛ عدد کمتر یعنی دشواری بیشتر). این سیستم `dt` را
می‌شمارد و تیم‌ها را به ترتیب نام سر می‌زند، بنابراین تصمیم‌های هوش مصنوعی در همهٔ
دستگاه‌ها در یک بازی lockstep یکسان است.

## اقتصاد و تولید

```dart
installRealtimeStrategySystems(world, navigator: nav, cellSize: 32, production: true);

world.componentsOf<Treasury>().set(world.spawn(),
    Treasury('red', amounts: {'gold': 100}, incomePerSecond: {'gold': 1.5}));

world.componentsOf<Producer>().set(barracks, Producer(
  cost: {'gold': 30},
  seconds: 8,
  template: {                                   // چیزی که می‌سازد: JSON سادهٔ مؤلفه‌ها
    'unitStats': {'maxHp': 12, 'hp': 12, 'attack': 4, 'defense': 1},
    'realtimeStats': {'speed': 3.0, 'attackInterval': 1.0},
  },
));
queueProduction(world, barracks, 3);
```

- هزینه هنگام **آغاز** تولید یک واحد پرداخت می‌شود؛ اگر تیم توان پرداخت آن را
  نداشته باشد، تولیدکننده منتظر می‌ماند و یک `ProductionStalledEvent` (با ذکر آنچه
  کم است) صادر می‌کند.
- واحد تکمیل‌شده با تیمِ تولیدکننده در نزدیک‌ترین خانهٔ آزاد ظاهر می‌شود
  (`UnitProducedEvent`). اگر همهٔ خانه‌های نزدیک پر باشند، به جای هم‌پوشانی منتظر
  می‌ماند.
- درآمد کسری میان تیک‌ها منتقل می‌شود (۰٫۵ در ثانیه واقعاً هر دو ثانیه یک واحد
  می‌دهد) و بخشی از وضعیت ذخیره‌شده است، بنابراین یک جهانِ بازیابی‌شده دقیقاً در
  همان تیک پرداخت می‌کند.
- تولیدکنندگان به ترتیب شناسهٔ موجودیت اجرا می‌شوند، بنابراین دو سربازخانه که برای
  ۳۰ سکهٔ طلای آخر رقابت می‌کنند در همه‌جا یکسان نتیجه می‌دهند.

## جمع‌آوری منابع و ساخت‌وساز

برای افزودن حلقهٔ برداشت و ساخت‌وساز، `gathering: true` را به
`installRealtimeStrategySystems` پاس دهید. (`production: true` نیز
`ConstructionSystem` را اضافه می‌کند.)

```dart
final mine = world.spawn();
world.components.applyToEntity(mine, {
  'resourceNode': {'resource': 'gold', 'amount': 200},
  'gridPosition': {'col': 12, 'row': 4},
});

// تالار شهر: هر ساختمان تیم دارای `depot` محموله‌ها را به Treasury تیم خود تحویل می‌گیرد.
world.components.applyToEntity(world.spawn(), {
  'depot': {},                       // یا {'accepts': ['gold']}
  'team': {'id': 'red'},
  'gridPosition': {'col': 3, 'row': 4},
});

// کارگر یک واحد (با realtimeStats و orderQueue) است که `gatherer` نیز دارد.
world.components.applyToEntity(worker, {'gatherer': {'capacity': 10, 'secondsPerUnit': 1}});
assignGather(world, worker, mine);   // اگر جمع‌آورنده نباشد یا منبع خالی باشد false برمی‌گرداند
```

کارگر کنار منبع می‌رود، هر `secondsPerUnit` یک واحد برداشت می‌کند تا به اندازهٔ
`capacity` حمل کند (یا منبع خشک شود)، به **نزدیک‌ترین انبارِ تکمیل‌شدهٔ تیم خودش**
می‌رود، تحویل می‌دهد (یک `ResourceDeliveredEvent`)، و برمی‌گردد تا زمانی که منبع
تمام شود. منبع خالی حذف می‌شود (`ResourceDepletedEvent`). اگر انباری نباشد، با بار
خود منتظر می‌ماند. تمام وضعیت آن، از جمله پیشرفتِ میانِ کار، در مؤلفه قرار دارد،
بنابراین یک بازی ذخیره‌شده یا rollback دقیقاً از همان نقطه ادامه می‌یابد.

قرار دادن یک ساختمان:

```dart
final result = placeBuilding(world, navigator,
    team: 'red', template: barracksTemplate, col: 8, row: 8,
    cost: {'gold': 150}, buildSeconds: 20);

if (result.failure case final why?) {
  // outOfBounds | blocked (عوارض زمین) | occupied (موجودیت دیگری آنجاست) | noTreasury | cantAfford
}
```

این عملیات همه‌یاهیچ است: در صورت رد شدن نه چیزی خرج می‌شود و نه چیزی ساخته
می‌شود. با `buildSeconds > 0` ساختمان یک مؤلفهٔ `Construction` حمل می‌کند؛ در
`ConstructionSystem` شمارش معکوس می‌شود، یک تولیدکننده یا انبار روی آن تا پیش از
اتمام کاری نمی‌کند، و `BuildingCompletedEvent` یک بار منتشر می‌شود.

### سازندگان

به‌طور پیش‌فرض یک ساختمان خودش را می‌سازد. اگر `needsBuilder: true` را به
`placeBuilding` (و `building: true` را به `installRealtimeStrategySystems`) بدهید،
ساعت آن فقط زمانی پیش می‌رود که **سازندگانِ تخصیص‌یافتهٔ تیمش کنار آن ایستاده
باشند**:

```dart
final site = placeBuilding(world, navigator, team: 'red', template: tower, col: 8, row: 3,
    cost: {'gold': 80}, buildSeconds: 20, needsBuilder: true).id!;

world.components.applyToEntity(worker, {'builder': {}});     // یک واحد با realtimeStats + orderQueue
assignBuild(world, worker, site);                             // false: سازنده نیست / کارگاه نیست / تیم دیگر
```

سازنده به سمت کارگاه می‌رود، کار می‌کند، و با تکمیل ساختمان آزاد می‌شود. هر سازندهٔ
تخصیص‌یافتهٔ مجاور یک ثانیه کار در هر ثانیه اضافه می‌کند، بنابراین دو سازنده در نصف
زمان کار را تمام می‌کنند.

## درخت‌های فناوری

یک تولیدکننده می‌تواند پیش از ساخت هر چیزی به فناوری‌هایی نیاز داشته باشد:

```dart
Producer(cost: {'gold': 30}, seconds: 4, template: knight, requires: ['barracks']);
```

یک تیم زمانی یک فناوری را **دارد** که یا

- یک ساختمان **تکمیل‌شده** از تیمش دارای `Provides({'barracks'})` باشد (پس پیش‌نیاز
  *خودِ* یک ساختمان است، و از دست دادنش دوباره فناوری را قفل می‌کند)؛ یا
- کد بازی آن را با نام باز کرده باشد: `grantTech(world, 'red', 'feudalism')`
  (پژوهشی که به پایان رسیده، یا پاداش یک کمپین). این مورد در یک `TechState`
  به‌ازای هر تیم ذخیره می‌شود.

تا زمانی که هر موردی از `requires` کم باشد، تولیدکننده واحد را شروع نمی‌کند،
هزینه‌ای کسر نمی‌کند، و یک `ProductionLockedEvent(producer, missing)` منتشر می‌کند
تا رابط کاربری بتواند بگوید ابتدا چه چیزی باید ساخته شود. ساختمانی که هنوز در حال
ساخت است به حساب نمی‌آید. `availableTech(world, team)` و
`missingTech(world, team, requires)` به همین پرسش برای رابط کاربری خودتان پاسخ
می‌دهند.

سازوکار *پژوهش* توکار (خرج کردن منابع در طول زمان برای گرفتن یک فناوری) وجود ندارد؛
آن را با یک ساختمان شبیه `Producer` از آن خودتان مدل‌سازی کنید که پس از تکمیل،
`grantTech` را صدا می‌زند. پیاده‌سازی پژوهش زمان‌دارِ توکار به‌عنوان پیشنهاد در
[TODO اصلی](https://github.com/arashrasoulzadeh/zarvan/blob/main/TODO.md#strategy-gameplay) ثبت شده است.

## واحدهای چندخانه‌ای

`GridFootprint(size)` محدودهٔ مربعی `size × size` را از `GridPosition` واحد
مشخص می‌کند؛ در نبود آن، واحد یک خانه را اشغال می‌کند. لایه‌های استراتژی هم‌زمان
و نوبتی از این محدوده برای اشغال خانه‌ها، مسیریابی و بررسی برد حمله استفاده
می‌کنند. این محدوده شبکه‌ای است، نه شعاع برخورد پیوستهٔ فیزیکی.
