---
title: "دستورالعمل: نوشتن هوش مصنوعی نوبتی اختصاصی"
description: "پیاده‌سازی TurnAI برای بازی‌های استراتژی نوبتی با هدف‌گیری آگاه از مه‌جنگ، ارسال فرمان‌ها با submitOrder و کنترل پایان نوبت توسط AITurnSystem در زروان (ZARVAN)."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">استراتژی نوبتی · هوش مصنوعی سفارشی · تأییدشده با تست</p>

# دستورالعمل: نوشتن هوش مصنوعی نوبتی اختصاصی

یک `TurnAI` کل نوبت یک تیم را با فراخوانی `submitOrder` بازی می‌کند — همان تابعی که یک لمس (tap) از آن استفاده می‌کند. این فرمان‌ها مشمول قوانین نوبت و گیم‌پلی هستند. یک `TurnAI` سفارشی یک `World` تغییرپذیر دریافت می‌کند و باید داوطلبانه از این قرارداد پیروی کند؛ این کدِ Dart مورد اعتماد است، نه یک مرز ایزوله‌سازی.
</div>

## هدف و پیش‌نیازها

| مورد | جزئیات |
|---|---|
| **هدف** | نوشتن یک سیاست `TurnAI` سفارشی (`FocusFireAI`)، اتصال آن در `installStrategySystems` و واگذاری اجرا و پایان نوبت به `AITurnSystem` |
| **بسته‌ها** | `zarvan_core`، `zarvan_flutter`، `zarvan_strategy` |
| **Importها** | `package:zarvan_core/zarvan_core.dart`، `package:zarvan_flutter/zarvan_flutter.dart`، `package:zarvan_strategy/zarvan_strategy.dart` |
| **ثبت مؤلفه‌ها** | `registerCoreComponents(world)`، `registerFlutterComponents(world)` |

## پیاده‌سازی `TurnAI`

```dart
/// دشمن قابل مشاهده‌ای را که کمترین امتیاز جان را دارد هدف می‌گیرد.
class FocusFireAI implements TurnAI {
  @override
  void playTurn(World world, String team) {
    final teams = world.componentsOf<Team>();
    final stats = world.componentsOf<UnitStats>();

    // ۱. انتخاب یک هدف از میان دشمنانی که این تیم واقعاً می‌تواند ببیند.
    EntityId? weakest;
    for (var i = 0; i < teams.length; i++) {
      final e = teams.entityAt(i);
      if (teams.denseAt(i).id == team || !canSee(world, team, e)) continue;
      final hp = stats.get(e)?.hp;
      if (hp == null) continue;
      if (weakest == null || hp < stats.get(weakest)!.hp) weakest = e;
    }
    if (weakest == null) return;            // چیزی در دید نیست: موقعیت را حفظ کن

    // ۲. همه به آن حمله می‌کنند. واحدها به‌طور خودکار به محدودهٔ تیررس می‌آیند.
    for (var i = 0; i < teams.length; i++) {
      if (teams.denseAt(i).id != team) continue;
      submitOrder(world, teams.entityAt(i), AttackOrder(weakest));
    }
  }
}
```

ثبت آن:

```dart
installStrategySystems(world, navigator: nav, cellSize: 48,
    aiTeams: {'blue': FocusFireAI()});
```

## اجزا چگونه کنار هم کار می‌کنند

`installStrategySystems` سیستم `OrderSystem.withNavigator` را *پیش از* `AITurnSystem(aiTeams)` ثبت می‌کند. به همین دلیل نوبت هوش مصنوعی طی تیک‌های متوالی به شکل زیر اجرا می‌شود:

1. **تیک برنامه‌ریزی:** وقتی `TurnState.activeTeam` در `aiTeams` وجود دارد، `AITurnSystem` کلید تازهٔ `'${state.round}:${state.activeTeam}'` را می‌بیند، `ai.playTurn(world, state.activeTeam)` را صدا می‌زند و بلافاصله برمی‌گردد تا فرمان‌های صف‌بندی‌شده در تیک بعدی اجرا شوند.
2. **تیک(های) اجرا:** `OrderSystem.withNavigator` هر `Order` را از صف جلو می‌برد (برای `AttackOrder` در صورت نیاز به‌طور خودکار به محدودهٔ `attackRange` نزدیک می‌شود و `ActionPoints` مصرف می‌کند).
3. **تحویل نوبت:** به‌محض اینکه `AITurnSystem` ببیند `_canStillAct == false` است (هیچ واحدی در آن تیم هم صفِ غیرخالی و هم `ActionPoints.current > 0` ندارد)، به‌طور خودکار `endTurn(world)` را صدا می‌زند.

### سیاست‌های آمادهٔ `TurnAI` در برابر کد سفارشی

| سیاست | بسته | خلاصهٔ رفتار |
|---|---|---|
| `AggressiveAI` | `zarvan_core` | هر واحد به نزدیک‌ترین دشمن قابل مشاهده (`canSee`) حمله می‌کند |
| `TacticalAI` | `zarvan_core` | تمرکز آتش، عقب‌نشینی در جان کم (`retreatBelow`)، کاوش مه‌جنگ (`explore`) و `DefendOrder` اختیاری هنگام بیکاری |
| `ObjectiveAI` | `zarvan_core` | تصرف و نگهداشتن `Objective`ها، اسکورت `Flag`ها و دور نگه‌داشتن `Vip` از خطر |
| `TurnAI` سفارشی شما | کد بازی | هر سیاست تیمی با `submitOrder`؛ در حالت بی‌درنگ هم از طریق `RealtimeAISystem` کار می‌کند |

## نوبت چگونه به پایان می‌رسد

شما `endTurn` را صدا نمی‌زنید. `AITurnSystem` به‌محض اینکه هیچ‌یک از فرمان‌های در صف تیم دیگر نتوانند پیشرفت کنند (منتظر امتیازهایی هستند که در نوبت بعدی می‌رسند)، نوبت را به پایان می‌رساند. واحدی که امتیازش تمام شده است و فرمانی دارد، به‌سادگی در دور بعدی کارش را از سر می‌گیرد.

## سیم‌کشی کامل در صحنه

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_strategy/zarvan_strategy.dart';

void setupSkirmish(World world) {
  registerCoreComponents(world);
  registerFlutterComponents(world);

  final nav = GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1);
  installStrategySystems(
    world,
    navigator: nav,
    cellSize: 48,
    fog: true,
    aiTeams: {'blue': FocusFireAI()},
  );

  spawnStrategyUnit(world, team: 'red', col: 1, row: 1, cellSize: 48, maxHp: 20, visionRange: 4);
  spawnStrategyUnit(world, team: 'red', col: 1, row: 2, cellSize: 48, maxHp: 5, visionRange: 4);
  spawnStrategyUnit(world, team: 'blue', col: 3, row: 2, cellSize: 48, attack: 4, visionRange: 5);

  startTurnBasedGame(world, ['red', 'blue']);
}
```

## ایده‌هایی برای توسعهٔ بیشتر

| رفتار | راهنمایی |
|---|---|
| عقب‌نشینی هنگام آسیب‌دیدگی | اگر `hp / maxHp < 0.3` بود، به‌جای حمله، `MoveOrder` به سمت نیمهٔ خودی نقشه بدهید. |
| نگه داشتن یک گلوگاه (choke point) | `MoveOrder` به خانه‌های ثابت؛ هرگز `AttackOrder` ندهید مگر اینکه دشمن مجاور باشد. |
| اکتشاف | وقتی چیزی در دید نیست، `MoveOrder` به نزدیک‌ترین خانه‌ای که در `fog.explored[team]` نیست بدهید. |
| شخصیت‌های متفاوت برای هر تیم | `aiTeams: {'blue': FocusFireAI(), 'green': AggressiveAI()}`. |

## نتیجهٔ مورد انتظار و تست بدون رابط گرافیکی

می‌توانید بررسی کنید که `FocusFireAI` به‌محض شروع نوبت خود، یک `AttackOrder` به سمت ضعیف‌ترین دشمن قابل مشاهده در صف قرار می‌دهد:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_strategy/zarvan_strategy.dart';

void main() {
  test('custom TurnAI: focus fire on the weakest visible enemy', () {
    final world = World(width: 384, height: 384);
    registerCoreComponents(world);
    registerFlutterComponents(world);
    installStrategySystems(
      world,
      navigator: GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1),
      cellSize: 48,
      aiTeams: {'blue': FocusFireAI()},
    );

    spawnStrategyUnit(world, team: 'red', col: 0, row: 0, cellSize: 48, maxHp: 20);
    final weak = spawnStrategyUnit(world, team: 'red', col: 0, row: 1, cellSize: 48, maxHp: 5);
    final bot = spawnStrategyUnit(world, team: 'blue', col: 1, row: 1, cellSize: 48, attack: 2);

    startTurnBasedGame(world, ['red', 'blue']);
    endTurn(world);
    world.step(1 / 60);

    final order = world.componentsOf<OrderQueue>().get(bot)!.orders.single;
    expect((order as AttackOrder).target, weak);
  });
}
```

اجرای مجموعه تست:

```bash
cd packages/zarvan_strategy
flutter test test/doc_examples_test.dart
```

## نکته‌ها و خطاهای رایج

- `playTurn` در هر دور، یک بار برای هر تیم اجرا می‌شود. می‌تواند چند فرمان را برای هر واحد در صف بگذارد؛ آن‌ها به ترتیب اجرا می‌شوند.
- اگر ممکن است واحدی هنوز فرمانی از نوبت قبل نگه داشته باشد، ابتدا فرمان‌های قدیمی آن را پاک کنید (`world.componentsOf<OrderQueue>().get(unit)?.orders.clear()`) — `AggressiveAI` این کار را انجام می‌دهد.
- برای استفاده از یک LLM، یک مشاهدهٔ فیلترشده بر اساس تیم از `world.toJson()` بسازید و پاسخ را با `Order.fromJson` تجزیه کنید — ببینید: [آموزش ۳](../tutorials/03-agent-driven-game.md).

!!! warning "قطعیت بازپخش (Determinism) و عدالت مه‌جنگ"
    - مخازن مؤلفه‌ها از آرایه‌های متراکم استفاده می‌کنند که هنگام حذف موجودیت‌ها ترتیبشان تغییر می‌کند. اگر هوش مصنوعی شما در شرایط مساوی هدف انتخاب می‌کند یا خانه‌ها را رزرو می‌کند، ابتدا شناسه‌های موجودیت را جمع‌آوری و مرتب (`.sort()`) کنید تا بازپخش‌ها قطعی بمانند.
    - پیش از هدف‌گیری هر دشمن، همیشه `canSee(world, team, enemy)` را بررسی کنید تا هوش مصنوعی دقیقاً مانند بازیکن انسانی تابع `FogOfWar` باشد.

## دستورالعمل‌ها و آموزش‌های مرتبط

- [آموزش ۲ · استراتژی نوبتی](../tutorials/02-turn-based-strategy.md)
- [آموزش ۳ · بازی عامل‌محور](../tutorials/03-agent-driven-game.md)
- [مه‌جنگ همراه با دیوار](fog-of-war.md)
- [نمایش شعاع حرکت](move-range-overlay.md)
- [رفتار سفارشی (بلادرنگ / پلتفرمر)](custom-behavior.md)

*تأییدشده توسط `doc_examples_test.dart` (`"custom TurnAI"`).*
