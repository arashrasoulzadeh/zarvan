---
title: برگه تقلب
description: پرکاربردترین فراخوانی‌ها و الگوهای موتور زروان (ZARVAN) در یک صفحه.
---

# برگه تقلب

یک صفحه از فراخوانی‌هایی که بیش از همه از آن‌ها استفاده خواهید کرد. هر بخش به توضیح کامل خود پیوند دارد.

## جهان‌ها، موجودیت‌ها، مؤلفه‌ها

```dart
final world = World(width: 800, height: 600, seed: 1);
registerCoreComponents(world);                 // + registerFlutterComponents / registerPlatformerComponents
final e = world.spawnWith([Position(10, 20)]); // یا world.spawn() / world.spawnAt(x, y)
world.setComponent(e, Velocity(5, 0));
world.getComponent<Position>(e);               // Position? (در صورت نبودن null)
world.hasComponent<Position>(e);
world.removeComponent<Velocity>(e);
world.destroy(e);
world.addSystem(MySystem());                   // ترتیب = فاز، سپس ترتیب ثبت
world.step(1 / 60);                            // اجرای همه سیستم‌ها و تخلیه رویدادها
world.systemOrder;                             // ['orders', 'turn', …]
world.toJson();                                // بررسی وضعیت سریال‌سازی‌شده
world.checkPatch(json);                        // اعتبارسنجی بدون اعمال
world.applyPatch(json, strict: true);           // به‌روزرسانی موجودیت‌های موجود
world.save();    world.load(data);             // کل جهان شامل جریان اعداد تصادفی
```

کوتاه‌ترین نقطهٔ شروع: `GameBuilder.create(width: 320, height: 240, fixedStep: 1 / 60)`.

← [نوشتن بازی با کد کمتر](../concepts/authoring.md) · [ECS](../concepts/ecs.md) · [محتوا به‌عنوان داده](../concepts/content-as-data.md)

## پیمایش یک مخزن مؤلفه

```dart
final store = world.componentsOf<Position>();
for (var i = 0; i < store.length; i++) {
  final entity = store.entityAt(i);
  final pos = store.denseAt(i);
}
```

## رویدادها

```dart
world.events.on<UnitDamagedEvent>((e) => …);
world.events.emit(MyEvent());
```

← [مرجع رویدادها](events.md)

## پلتفرمر در پنج خط

```dart
registerPlatformerComponents(world);
final player = spawnPlayer(world, x: 100, y: 100, input: input, maxHealth: 100);
spawnEnemy(world, x: 400, y: 400, behaviorId: 'patrol', maxHealth: 20);
installPlatformerSystems(world, player: player, behaviors: behaviors);
spawnHealthHudBar(world, source: player, x: 20, y: 20, width: 200, height: 20);
```

← [آموزش ۱](../tutorials/01-hello-world.md) · [مفاهیم پلتفرمر](../concepts/platformer.md)

## استراتژی نوبتی در هشت خط

```dart
final nav = GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1);
installStrategySystems(world, navigator: nav, cellSize: 48,
    aiTeams: {'blue': AggressiveAI()}, fog: false);
final u = spawnStrategyUnit(world, team: 'red', col: 1, row: 6, cellSize: 48);
startTurnBasedGame(world, ['red', 'blue']);       // پس از ایجاد موجودیت‌ها
GridTapController(48).handleTap(world, worldPosition);   // در Scene.handleTap
submitOrder(world, u, MoveOrder(3, 4));           // یا AttackOrder(enemyId)
endTurn(world);
```

← [آموزش ۲](../tutorials/02-turn-based-strategy.md) · [مفاهیم](../concepts/turn-based-strategy.md)

## مرجع سریع بازی نوبتی

| می‌خواهم بدانم… | فراخوانی |
|---|---|
| نوبت چه کسی است؟ | `turnStateOf(world)!.activeTeam` |
| شمارهٔ دور (Round) | `turnStateOf(world)!.round` |
| چه کسی برنده شده است؟ | `turnStateOf(world)!.winner` (در حین بازی `null`) |
| خرج کردن امتیاز کنش | `trySpendActionPoints(world, unit, cost)` |
| دستور دادن به یک واحد | `submitOrder(world, unit, MoveOrder(c, r))` |
| ارزان‌ترین مسیر | `nav.findPath(from, to, blocked: …)` |
| خانه‌های در دسترس حرکت | `nav.reachable(from, budget, blocked: …)` |
| انتخاب / انتخاب کادری | `selectAtCell` · `selectInBox` |
| فرمان دادن به واحدهای انتخاب‌شده | `commandSelected(world, col, row)` |
| آیا تیم می‌تواند واحد را ببیند؟ | `canSee(world, team, entity)` |
| فاصلهٔ چبیشف | `GridPosition.chebyshev(other)` |
| اجرای نوبت هوش مصنوعی | ارسال `aiTeams: {'blue': MyAI()}` |

## مقادیر پیش‌فرض

| مورد | پیش‌فرض |
|---|---|
| سلامت / حمله / دفاع / امتیاز کنش در `spawnStrategyUnit` | 10 / 3 / 0 / 3 |
| هزینهٔ حرکت / هزینهٔ حمله / برد حمله در `OrderSystem` | 1 / 1 / 1 |
| آسیب در `installCombat` | `max(1, attack − defense)` |
| حد زنجیرهٔ رویداد در هر تخلیه (flush) | ۲۰ دور |
| `EngineView.fixedTimestepSeconds` | `null` (`dt` متغیر)؛ مقدار اختیاری متداول `1 / 60` |

## ابزار خط فرمان (CLI)

```bash
zarvan create my_game --template strategy_game
zarvan upgrade --ref main
zarvan lint assets/levels/main.level.json --playable
```

← [مرجع CLI](cli.md)
