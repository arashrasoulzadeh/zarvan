---
title: "آموزش ۲: نبرد استراتژی نوبتی"
description: "ساخت یک میدان نبرد ۸×۸ نوبتی با دو ارتش، عوارض زمین، حرکت شبکه‌ای، هوش مصنوعی، مه‌جنگ و رویدادهای نبرد در زروان (ZARVAN)."
---

# آموزش ۲: یک نبرد استراتژی نوبتی

**آنچه خواهید ساخت:** یک میدان نبرد ۸×۸ که در آن دو واحد قرمز را در برابر یک
ارتش آبی تحت کنترل کامپیوتر فرماندهی می‌کنید، همراه با زمین‌هایی که حرکت را کند می‌کنند،
مه‌جنگ و پیام پیروزی.

![میدان نبرد: کاشی‌های چمن، جنگل و کوه، دو واحد قرمز در پایین-چپ و دو واحد آبی در بالا-راست](../../img/strategy-skirmish.png)

**زمان:** حدود ۳۰ دقیقه. **پیش‌نیاز:** [شروع سریع](../getting-started.md).
مطالعهٔ تکمیلی، در صورت تمایل:
[مفاهیم استراتژی نوبتی](../concepts/turn-based-strategy.md).

!!! tip "صرفه‌جویی در تایپ"
    دستور `zarvan create my_war --template strategy_game` این نبرد را به‌صورت
    ازپیش‌آماده تولید می‌کند: نقشه و واحدها در `assets/levels/skirmish.level.json`
    (قابل ویرایش با `level.*` یا `strategy.simulate_turns`)، سیستم‌ها و هوش مصنوعی در
    `lib/main.dart`. این آموزش همان اجزا را نشان می‌دهد تا بتوانید آن‌ها را تغییر دهید.

هر بلوک کد زیر توسط
`packages/zarvan_strategy/test/doc_examples_test.dart` اجرا می‌شود، بنابراین آنچه می‌خوانید
همان چیزی است که اجرا می‌شود.

## آنچه می‌سازید

```mermaid
flowchart LR
    You["شما ضربه می‌زنید"] -->|انتخاب + دستور| R["واحدهای قرمز"]
    R -->|حمله| B["واحدهای آبی"]
    AI["AggressiveAI"] -->|همان API submitOrder| B
    B -->|حمله| R
```

## گام ۱ — یک جهان و یک شبکه

*شبکه (grid)* یک `GridNavigator` است: اندازهٔ صفحه چقدر است و ورود به هر خانه چه
هزینه‌ای دارد. با هزینهٔ ۱ برای هر خانه شروع کنید.

```dart
final world = World(width: 384, height: 384);
registerCoreComponents(world);
registerFlutterComponents(world);   // GameRunner هر دو را برای شما درون Scene انجام می‌دهد

const cell = 48.0;                  // پیکسل به ازای هر خانه شبکه
final nav = GridNavigator(cols: 8, rows: 8, terrainCost: (col, row) => 1);
```

`terrainCost` تعداد امتیاز کنش لازم برای *ورود* به یک خانه را برمی‌گرداند، یا برای دیوار `null` می‌گرداند.

## گام ۲ — نصب سیستم‌ها

```dart
installStrategySystems(world, navigator: nav, cellSize: cell);
```

یک فراخوانی، سیستم‌های دستورها، مدیریت نوبت، تشخیص پیروزی، همگام‌سازی شبکه به پیکسل،
نشانگرهای انتخاب و مبارزه را **به ترتیبی که درست کار می‌کند** ثبت می‌کند. چاپ کردن
`world.systemOrder` نتیجهٔ زیر را نشان می‌دهد:
`[orders, turn, winCondition, gridToWorld, selectionMarkers]`.

## گام ۳ — ایجاد دو ارتش

```dart
final knight = spawnStrategyUnit(world,
    team: 'red', col: 1, row: 6, cellSize: cell,
    maxHp: 12, attack: 5, actionPoints: 4);
final archer = spawnStrategyUnit(world,
    team: 'red', col: 2, row: 6, cellSize: cell,
    attack: 3, actionPoints: 3);
final goblin = spawnStrategyUnit(world,
    team: 'blue', col: 5, row: 2, cellSize: cell,
    maxHp: 8, attack: 2);
```

`spawnStrategyUnit` مؤلفه‌های `Team`، `GridPosition`، `Position`،
`ActionPoints`، `UnitStats` (و در صورت دادن `visionRange` یا `atlasId` + `spriteRegion`،
مؤلفه‌های `Vision` / `Sprite`) را متصل می‌کند. مقادیر پیش‌فرض: ۱۰ جان، ۳ حمله،
۰ دفاع، ۳ امتیاز کنش.

| واحد | تیم | خانه | HP | حمله | امتیازها |
|---|---|---|---|---|---|
| knight | red | (1, 6) | 12 | 5 | 4 |
| archer | red | (2, 6) | 10 | 3 | 3 |
| goblin | blue | (5, 2) | 8 | 2 | 3 |

## گام ۴ — شروع ساعت بازی

```dart
startTurnBasedGame(world, ['red', 'blue']);
```

!!! warning "ابتدا ایجاد کنید، سپس شروع کنید"
    شروع کردن ساعت، امتیازهای کنش تیم اول را پر می‌کند. واحدی که
    پس از آن ایجاد شود با ۰ امتیاز شروع می‌کند و تا نوبت بعدی تیمش نمی‌تواند کاری انجام دهد.

قرمز ابتدا حرکت می‌کند. `turnStateOf(world)!.activeTeam` برابر با `'red'` است و شوالیه
۴ امتیاز دارد.

## گام ۵ — لمس‌ها به دستور تبدیل می‌شوند

`GridTapController` یک لمس در فضای جهان را به فراخوانی مناسب تبدیل می‌کند:

```dart
final taps = GridTapController(cell);

taps.handleTap(world, const Offset(1.5 * cell, 6.5 * cell)); // لمس شوالیه -> انتخاب شد
taps.handleTap(world, const Offset(1.5 * cell, 4.5 * cell)); // لمس خانه خالی -> دستور حرکت
world.step(1 / 60);                                          // دستور اجرا می‌شود
```

شوالیه دو خانه به سمت شمال حرکت می‌کند و به ازای هر خانه ۱ امتیاز می‌پردازد، بنابراین ۲ امتیاز برایش باقی می‌ماند.

لمس کردن یک **دشمن** دستور حمله صادر می‌کند. واحد ابتدا به داخل برد حرکت می‌کند:

```dart
taps.handleTap(world, const Offset(5.5 * cell, 2.5 * cell)); // لمس گابلین
```

در یک بازی واقعی، این را در صحنهٔ خود قرار دهید:

```dart
@override
void handleTap(World world, SceneController scenes, Offset worldPosition) {
  taps.handleTap(world, worldPosition);
}
```

و راهی به بازیکن بدهید تا نوبت را رد کند — قالب از یک نوار در زیر
شبکه استفاده می‌کند:

```dart
if (worldPosition.dy >= 8 * cell) endTurn(world);
```

## گام ۶ — عوارض زمین

با استفاده از یک `TileMap` برخی خانه‌ها را کند و برخی را غیرقابل عبور کنید:

```dart
const forest = 2, mountain = 3;
final map = TileMap(
  cols: 5, rows: 1, tileWidth: 48, tileHeight: 48,
  tiles: [0, forest, forest, mountain, 0],
  solidTileIds: {mountain},
);
final nav = GridNavigator.fromTileMap(map, terrainCosts: {forest: 3});
```

| کاشی | هزینه |
|---|---|
| `0` چمن | ۱ |
| `2` جنگل | ۳ |
| `3` کوه | غیرقابل عبور |

با `reachable` به بازیکن نشان دهید یک واحد تا کجا می‌تواند برود:

```dart
final reach = nav.reachable(GridPosition(0, 0), 4);   // Map<(col,row), cost>
reach[(1, 0)];                                        // 3 — یک خانه جنگل
reach.containsKey((2, 0));                            // false — 3 + 3 > 4
```

این خانه‌ها را به‌صورت مستطیل‌های نیمه‌شفاف رسم کنید:
[همپوشانی محدودهٔ حرکت](../examples/move-range-overlay.md) را ببینید.

## گام ۷ — یک حریف

برای هر تیم تحت کنترل کامپیوتر یک `TurnAI` ارسال کنید:

```dart
installStrategySystems(
  world,
  navigator: nav,
  cellSize: cell,
  aiTeams: {'blue': AggressiveAI()},
);
```

وقتی نوبت آبی شروع می‌شود، `AggressiveAI` به هر واحدی که امتیاز کنش دارد
دستور می‌دهد به نزدیک‌ترین دشمنی که آبی می‌بیند حمله کند. موتور دستورها را اجرا
می‌کند و به محض اینکه دیگر دستور قابل پرداختی در صف نماند، به‌طور خودکار نوبت را پایان می‌دهد.

## گام ۸ — واکنش به اتفاقات

رویدادها (Events) راهی هستند که رابط کاربری، صداها و امتیاز شما از رخدادها مطلع می‌شوند. یک بار مشترک شوید:

```dart
final log = <String>[];
world.events.on<UnitDamagedEvent>((e) => log.add('hit ${e.target} for ${e.amount}'));
world.events.on<VictoryEvent>((e) => log.add('${e.team} wins'));
```

| رویداد | کاربرد |
|---|---|
| `TurnStartedEvent` | بنر «نوبت شما»، پاک کردن انتخاب |
| `MovedEvent` | صدای قدم‌ها |
| `UnitDamagedEvent` | اعداد آسیب، چشمک‌زدن ضربه |
| `UnitDefeatedEvent` | انیمیشن مرگ |
| `VictoryEvent` | صفحهٔ پایان |

## گام ۹ — اجرای یک بازی کامل بدون رابط گرافیکی

از آنجا که قوانین به Flutter وابسته نیستند، می‌توانید کل بازی را در یک تست
یا اسکریپت اجرا کنید. در اینجا قهرمان قرمز هر دور حمله می‌کند و هوش مصنوعی آبی پاسخ می‌دهد:

```dart
for (var round = 0; round < 10 && turnStateOf(world)!.winner == null; round++) {
  submitOrder(world, hero, AttackOrder(orc));
  world.step(1 / 60);                       // دستورها اجرا می‌شوند
  endTurn(world);
  for (var i = 0; i < 4; i++) {
    world.step(1 / 60);                     // هوش مصنوعی برنامه‌ریزی و عمل می‌کند، نوبت را برمی‌گرداند
  }
}
// turnStateOf(world)!.winner == 'red'
```

## گام ۱۰ — مه‌جنگ (Fog of war)

```dart
final walls = {(4, 3)};
installStrategySystems(
  world,
  navigator: nav,
  cellSize: cell,
  fog: true,
  blocksSight: (col, row) => walls.contains((col, row)),
);
spawnStrategyUnit(world, team: 'red', col: 2, row: 3, cellSize: cell, visionRange: 4);
```

اکنون دشمنان پشت دیوار در `(4, 3)` برای قرمز نامرئی هستند و همچنین
حمله به آن‌ها نیز ممکن نیست. [دستورالعمل مه‌جنگ](../examples/fog-of-war.md) را ببینید.

## نقطهٔ بررسی: چه چیزی باید ببینید

- لمس یک واحد قرمز نوار فیروزه‌ای را زیر آن نمایش می‌دهد.
- لمس یک خانهٔ آزاد آن را حرکت می‌دهد و به ازای هر گام یک امتیاز مصرف می‌کند.
- لمس یک واحد آبی به سمت آن می‌رود و به اندازهٔ `attack − defense` ضربه می‌زند.
- رد کردن نوبت باعث می‌شود آبی به سمت شما حرکت کرده و حمله کند.
- از بین رفتن آخرین واحد یک تیم پیام پیروزی را نشان می‌دهد و ورودی را متوقف می‌کند.

## گام بعدی

- حریف خودتان را بنویسید: [TurnAI سفارشی](../examples/custom-turn-ai.md).
- بگذارید یک LLM یا اسکریپت بازی کند: [آموزش ۳](03-agent-driven-game.md).
- بازی را ماندگار کنید: [ذخیره و بازیابی](../examples/save-restore-turn-game.md).
- همه چیز در یک جا: [برگهٔ تقلب](../reference/cheatsheet.md).
