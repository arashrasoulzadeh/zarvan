---
title: "zarvan_gameplay"
description: "اسمبلی استراتژی نوبتی و هم‌زمان در زروان (ZARVAN) روی قوانین ساعت نوبت، فرمان‌ها، میدان‌های جریان و مه‌جنگ هسته."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · بستهٔ ژانر · وابسته به zarvan_core، zarvan_flutter و `zarvan_core/schemas.dart`</p>

# Gameplay · Strategy

**محیط اجرا:** Flutter · **مخاطب:** توسعه‌دهندگان · **وابسته به:** `zarvan_core`، `zarvan_physics`، `zarvan_rendering`، `zarvan_flutter`

اسمبلی استراتژی نوبتی و هم‌زمان (real-time) روی شبکه. داده‌ها و قوانین عمومی ژانر (ساعت نوبت، فرمان‌ها، مسیریابی شبکه‌ای، میدان‌های جریان، مبارزه، مه‌جنگ و انتخاب) در `zarvan_core` زیر مسیر `lib/src/turn/` قرار دارند تا تست‌های بی‌سر و عامل‌های بیرونی بدون Flutter اجرا شوند. این بسته سیستم‌ها را به ترتیب صحیح متصل می‌کند و ابزارهای رندر و ورودی را می‌افزاید.

</div>

## محتویات بسته

| خروجی | نوع | کاری که انجام می‌دهد |
|---|---|---|
| `installStrategySystems` | تابع راه‌اندازی | سیستم‌های `VisionSystem` (با `fog: true`)، `OrderSystem.withNavigator`، `AITurnSystem`، `TurnSystem`، `WinConditionSystem`، `GridToWorldSystem`، `SelectionMarkerSystem`، در صورت نیاز `FogShadeSystem` و `MoveRangeHighlightSystem` و `installCombat` را به ترتیب دقیق ثبت می‌کند. |
| `installRealtimeStrategySystems` | تابع راه‌اندازی | همتای هم‌زمان که `RealtimeInstall` (`FlowFieldCache`، `LastTeamStandingSystem` و موجودیت اختیاری مه) را همراه با سیستم‌های اختیاری ساخت‌وساز، تولید، جمع‌آوری منابع، `RealtimeAISystem`، `RealtimeOrderSystem` و `SmoothGridToWorldSystem` نصب می‌کند. |
| `TurnGame` | کلاس نما (Facade) | رابط سطح بالا برای بازی‌های نوبتی (`TurnGame.setup`، `spawnUnit`، `start`، `moveTo`، `endTurn`، `activeTeam`، `round` و `winner`). |
| `spawnStrategyUnit` | تابع ایجاد واحد | یک واحد را با `Team`، `GridPosition`، `Position`، `UnitStats` و به‌صورت اختیاری `ActionPoints` یا `RealtimeStats`، `AttackProfile`، `Vision` و `Sprite` می‌سازد. |
| `SmoothGridToWorldSystem` | سیستم | موقعیت بصری `Position` را به‌نرمی به سمت مرکز خانه می‌لغزاند (و فراتر از `snapDistanceCells` پرش می‌کند)، در حالی که `GridPosition` مرجع اصلی شبیه‌سازی باقی می‌ماند. |
| `MoveRangeHighlightSystem`، `MoveRangeMarker` | سیستم و مؤلفه | خانه‌های قابل دسترس برای واحد انتخاب‌شده را بر اساس `ActionPoints` و `GridNavigator` هایلایت می‌کند. |
| `FogShadeSystem`، `FogShadeCell`، `FogHidden` | سیستم و مؤلفه‌ها | کاشی‌های مه دیده‌نشده/کشف‌شده/روشن را برای یک تیم رسم و دشمنان خارج از دید را پنهان می‌کند. |
| `OnlineStrategyView` | ویجت Flutter | صفحهٔ کلاینت چندنفره مبتنی بر `ClientSession` و `NetEndpoint` که جهان میزبان را آینه می‌کند و ضربه‌های `tapCell` را به فرمان‌های تاییدشده در سرور تبدیل می‌نماید. |

## مثال سریع

```dart
import 'package:flutter/rendering.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_gameplay/strategy.dart';

void setupTurnMatch() {
  final world = World(width: 384, height: 384);
  registerCoreComponents(world);
  registerFlutterComponents(world);

  const cellSize = 48.0;
  final navigator = GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1);

  installStrategySystems(
    world,
    navigator: navigator,
    cellSize: cellSize,
    fog: true,
    aiTeams: {'blue': AggressiveAI()},
  );

  // واحدها را پیش از شروع ساعت نوبت ایجاد کنید
  spawnStrategyUnit(world, team: 'red', col: 1, row: 6, cellSize: cellSize, visionRange: 3);
  spawnStrategyUnit(world, team: 'blue', col: 5, row: 1, cellSize: cellSize, visionRange: 3);
  startTurnBasedGame(world, ['red', 'blue']);

  // درون Scene.handleTap:
  final taps = GridTapController(cellSize);
  taps.handleTap(world, const Offset(1.5 * cellSize, 6.5 * cellSize)); // انتخاب
  taps.handleTap(world, const Offset(1.5 * cellSize, 4.5 * cellSize)); // فرمان حرکت
  world.step(1 / 60);
}
```

## نکات مهم و بهترین روش‌ها

!!! warning "واحدها را پیش از فراخوانی `startTurnBasedGame` بسازید"
    تابع `spawnStrategyUnit` مقدار اولیهٔ `ActionPoints` را `current: 0` می‌گذارد تا واحدهایی که در میانهٔ بازی ساخته می‌شوند در همان نوبت نتوانند عمل کنند. `startTurnBasedGame(world, teams)` امتیازهای کنش تیم اول را پر می‌کند؛ بنابراین اگر پیش از ساختن واحدها فراخوانی شود، ارتش آغازین در نوبت اول امتیاز کنش صفر خواهد داشت.

!!! note "تفکیک هسته از Flutter و ترتیب سیستم‌ها"
    تمام داده‌های شبیه‌سازی (`TurnState`، `ActionPoints`، `OrderQueue`، `Selected` و `FogOfWar`) و قوانین (`submitOrder`، `endTurn`، `canSee` و `GridNavigator`) در `zarvan_core` هستند و با `World.toJson()` سریال‌سازی می‌شوند. در `installStrategySystems`، سیستم `VisionSystem` پیش از `OrderSystem` اجرا می‌شود تا بررسی دید حمله به‌روز باشد و `GridToWorldSystem` پس از `OrderSystem` قرار می‌گیرد تا رندر یک تیک عقب نماند.

!!! tip "استراتژی هم‌زمان به گام زمانی ثابت (fixed timestep) نیاز دارد"
    هنگام استفاده از `installRealtimeStrategySystems`، مقدار `GameConfig.fixedTimestepSeconds` (مثلاً `1 / 20`) را تنظیم کنید. سیستم‌های هم‌زمان فقط برای گام‌های `dt` یکسان قطعی هستند و تغییر دلتای فریم، بازپخش (replay)، عقب‌گرد (rollback) و شبکهٔ قفل‌گام را خراب می‌کند. هر زمان زمین بازی در زمان اجرا تغییر کرد، `install.fields.invalidate()` را فراخوانی کنید.

## عامل‌ها

تمام وضعیت نوبت بخشی از وضعیت جهان است و با `World.toJson()` سریال‌سازی می‌شود. یک عامل بیرونی یا هوش مصنوعی از طریق `submitOrder(world, unit, MoveOrder(c, r) | AttackOrder(id))` کنش انجام می‌دهد که دقیقاً همان مسیر ضربهٔ کاربر است، و برای رعایت دید تیم خودش از `canSee` و `FogOfWar` استفاده می‌کند. پروژهٔ آغازین را با دستور زیر بسازید:

```bash
zarvan create my_game --template strategy_game
```

## نصب

هنوز روی pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابسته شوید، همان‌طور که `zarvan create` پروژه‌های ساخته‌شده را متصل می‌کند:

```yaml
dependencies:
  zarvan_gameplay:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_gameplay
      ref: main
```

## گام‌های بعدی

- مدل داده و قوانین را در [استراتژی نوبتی](../concepts/turn-based-strategy.md) و [استراتژی هم‌زمان](../concepts/realtime-strategy.md) بخوانید.
- [آموزش ۲: استراتژی نوبتی](../tutorials/02-turn-based-strategy.md) و [آموزش ۴: چندنفره](../tutorials/04-multiplayer.md) را دنبال کنید.
- ببینید: [کد منبع و README](../../../packages/zarvan_gameplay/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_gameplay))، [تغییرات نسخه (Changelog)](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_gameplay/CHANGELOG.md) و [مرجع API تولیدشده](https://meetarash.ir/zarvan/api/zarvan_gameplay/).
- مشاهدهٔ [همهٔ بسته‌ها](../packages.md).
