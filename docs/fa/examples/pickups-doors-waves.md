---
title: "دستورالعمل: جمع‌آوری آیتم‌ها، درها، گشت‌زنی‌ها و موج‌های دشمن"
description: "چهار دستورالعمل کوتاه فقط با APIهای هستهٔ زروان (ZARVAN) برای جمع‌آوری سکه، در و کلید، گشت‌زنی و موج دشمنان."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">هستهٔ ECS · Dart خالص · تأییدشده با تست</p>

# جمع‌آوری آیتم‌ها، درها، گشت‌زنی‌ها و موج‌های دشمن

چهار الگوی کوچک گیم‌پلی که تنها با ابزارهای بنیادی `zarvan_core` ساخته شده‌اند — بدون هیچ وابستگی به Flutter یا بسته‌های اختصاصی سبک بازی. هر چهار دستورالعمل به‌صورت بدون رابط گرافیکی توسط [doc_examples_pickups_test.dart](../../../packages/zarvan_core/test/doc_examples_pickups_test.dart) آزمایش می‌شوند.
</div>

## هدف و پیش‌نیازها

| مورد | جزئیات |
|---|---|
| **هدف** | پیاده‌سازی جمع‌آوری بر اساس مجاورت، درهای رویدادمحور، گشت‌زنی محدود و موج‌های زمان‌بندی‌شدهٔ ایجاد دشمن با APIهای هسته |
| **بسته** | `zarvan_core` (Dart خالص، قابل اجرا با `dart test`) |
| **Import** | `import 'package:zarvan_core/zarvan_core.dart';` |
| **ثبت مؤلفه‌ها** | `registerCoreComponents(world)` |

## ۱. جمع‌آوری سکه

روی سکه‌ها برچسب `EntityTags` بگذارید، با `world.findNear` بپرسید چه چیزهایی نزدیک بازیکن است، و نابودسازی را از طریق `world.commands` انجام دهید تا در میانهٔ حلقه چیزی حذف نشود:

```dart
final player = world.spawnAt(0, 0);
world.spawnWith([Position(3, 0), EntityTags(['coin'])]);
var coins = 0;
world.addSystemFn('pickup', (world, dt) {
  final p = world.getComponent<Position>(player)!;
  for (final id in world.findNear(p.x, p.y, 8, exclude: player)) {
    if (world.hasTag(id, 'coin')) {
      world.commands.destroy(id);
      coins++;
    }
  }
});
```

**چرا `world.commands.destroy` مهم است:** زروان مؤلفه‌ها را در آرایه‌های متراکم و فشرده نگه می‌دارد که هنگام حذف، عملیات swap-remove انجام می‌دهند. صف‌بندی نابودسازی در `world.commands` حذف را تا بلافاصله پس از پایان سیستم به تعویق می‌اندازد تا `World.step` بدون جاانداختن موجودیت‌ها یا خراب‌شدن حلقه تغییرات را اعمال کند.

## ۲. در و کلید

آیتم‌های برداشته‌شده خودشان را با یک رویداد اعلام می‌کنند؛ در به آن گوش می‌دهد و همهٔ موجودیت‌های دارای برچسب `'door'` را نابود می‌کند:

```dart
world.on<KeyPicked>((_) {
  for (final id in world.withTag('door').toList()) {
    world.commands.destroy(id);
  }
});
world.events.emit(KeyPicked());
```

**نحوهٔ اجرا:** متد `world.events.emit(...)` رویداد را تا پایان تیک و اجرای `events.flush()` در `World.step(dt)` در صف نگه می‌دارد (و پس از آن دوباره `commands.apply()` اجرا می‌شود). فراخوانی `.toList()` پیش از صف‌بندی حذف، یک کپی از `withTag('door')` می‌گیرد تا حتی با چند درِ هم‌برچسب هم حلقه ایمن بماند.

## ۳. گشت‌زنی

یک سیستم تابعی که سرعت را در مرزها برعکس می‌کند. `query2` دو مؤلفه را به هم پیوند می‌دهد؛ `SystemPresets.core` منطق حرکت را فراهم می‌کند:

```dart
world.addSystemFn('patrol', (world, dt) {
  for (final (_, pos, vel) in world.query2<Position, Velocity>()) {
    if (pos.x > 20 && vel.x > 0 || pos.x < 0 && vel.x < 0) vel.x = -vel.x;
  }
}, phase: SystemPhase.prePhysics);
SystemPresets.core(world);
```

**چرا `SystemPhase.prePhysics`:** متد `SystemPresets.core(world)` سیستم `MovementSystem` را در فاز `SystemPhase.physics` ثبت می‌کند. قراردادن `'patrol'` در فاز `SystemPhase.prePhysics` تضمین می‌کند `vel.x` *پیش از* آنکه `MovementSystem` در همان تیک `pos.x += vel.x * dt` را اعمال کند، برعکس شود.

## ۴. موج دشمنان

متد `world.sequence` کنش‌ها را اجرا می‌کند و بر اساس زمان شبیه‌سازی‌شده منتظر می‌ماند:

```dart
world.sequence([
  SeqStep.run(() => world.spawnAt(0, 0)),
  const SeqStep.wait(2),
  SeqStep.run(() => world.spawnAt(10, 0)),
]);
```

**نحوهٔ پیشروی زمان شبیه‌سازی‌شده:** `world.sequence` با مقدار `dt` ورودی به `world.step(dt)` جلو می‌رود (ضرب‌شده در `world.timeScale` و متوقف‌شونده هنگام `world.hitStop`). هرگز ساعت واقعی سیستم را نمی‌خواند؛ بنابراین موج‌ها در تست‌های بدون رابط گرافیکی و بازپخش‌ها کاملاً قطعی (deterministic) باقی می‌مانند.

## اجزا چگونه کنار هم کار می‌کنند

| الگو | ابزار بنیادی در هسته | زمان اجرا در `world.step(dt)` |
|---|---|---|
| بررسی مجاورت | `world.findNear(x, y, radius, exclude: ...)` | درون متد `update` سیستم شما |
| گروه‌بندی با برچسب | `EntityTags(['coin'])`، `world.hasTag`، `world.withTag` | در هر زمان قابل پرس‌وجو؛ به‌صورت خودکار سریال‌سازی می‌شود |
| حذف ایمن | `world.commands.destroy(id)` | پس از هر سیستم و پس از `events.flush()` اعمال می‌شود |
| جداسازی با رویداد | `world.events.emit(...)` + `world.on<T>(...)` | در پایان `World.step(dt)` تخلیه می‌شود |
| اعمال حرکت | `SystemPresets.core(world)` (`MovementSystem`) | در فاز `SystemPhase.physics` |
| زمان‌بندی اسکریپتی | `world.sequence([...])` با `SeqStep.run` / `SeqStep.wait` | در ابتدای `World.step` توسط `WorldTimers` جلو می‌رود |

### مثال کامل سیم‌کشی در Dart خالص

ترکیب هر چهار الگو در یک جهانِ Dart خالص:

```dart
import 'package:zarvan_core/zarvan_core.dart';

class KeyPicked {}

World buildCoreWorld() {
  final world = World(width: 200, height: 100);
  registerCoreComponents(world);

  final player = world.spawnWith([Position(0, 0), Velocity(0, 0)]);
  world.spawnWith([Position(50, 0), EntityTags(['door'])]);
  world.spawnWith([Position(0, 0), Velocity(60, 0)]);

  var coins = 0;
  world.addSystemFn('pickup', (world, dt) {
    final p = world.getComponent<Position>(player)!;
    for (final id in world.findNear(p.x, p.y, 8, exclude: player)) {
      if (world.hasTag(id, 'coin')) {
        world.commands.destroy(id);
        coins++;
      }
    }
  });

  world.addSystemFn('patrol', (world, dt) {
    for (final (_, pos, vel) in world.query2<Position, Velocity>()) {
      if (pos.x > 20 && vel.x > 0 || pos.x < 0 && vel.x < 0) vel.x = -vel.x;
    }
  }, phase: SystemPhase.prePhysics);

  SystemPresets.core(world);

  world.on<KeyPicked>((_) {
    for (final id in world.withTag('door').toList()) {
      world.commands.destroy(id);
    }
  });

  world.sequence([
    SeqStep.run(() => world.spawnWith([Position(3, 0), EntityTags(['coin'])])),
    const SeqStep.wait(2),
    SeqStep.run(() => world.spawnWith([Position(10, 0), EntityTags(['coin'])])),
  ]);

  return world;
}
```

## نتیجهٔ مورد انتظار و تست بدون رابط گرافیکی

هر قطعه‌کد این صفحه مستقیماً در `packages/zarvan_core/test/doc_examples_pickups_test.dart` بررسی می‌شود:

```dart
import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  test('wave: a sequence spawns enemies on a schedule', () {
    final world = World(width: 200, height: 100);
    registerCoreComponents(world);

    world.sequence([
      SeqStep.run(() => world.spawnAt(0, 0)),
      const SeqStep.wait(2),
      SeqStep.run(() => world.spawnAt(10, 0)),
    ]);

    world.step(0.5);
    expect(world.componentsOf<Position>().length, 1);

    world.step(1.5);
    expect(world.componentsOf<Position>().length, 2);
  });
}
```

اجرای مجموعه تست:

```bash
cd packages/zarvan_core
dart test test/doc_examples_pickups_test.dart
```

## خطاهای رایج و تنوع‌ها

!!! warning "هرگز از `const` برای `Position`، `Velocity` یا `Collider` استفاده نکنید"
    مؤلفه‌های `Position`، `Velocity` و `Collider` تغییرپذیر (mutable) هستند و سازندهٔ `const` ندارند. تنها `SeqStep.wait(...)` (مانند `const SeqStep.wait(2)`) می‌تواند `const` باشد.

!!! tip "وقتی به ذخیره/بارگذاری، Prefab یا انبار پلتفرمر نیاز دارید"
    - **موج‌هایی که در ذخیره و بارگذاری حفظ شوند:** متد `world.sequence` شامل closureهای Dart است و در زمان اجرا می‌ماند، بنابراین درون `world.toJson()` ذخیره نمی‌شود. برای موج‌های داده‌محور که در میانهٔ زمان‌بندی ذخیره و بازیابی شوند، از مؤلفهٔ `Spawner` (`SpawnWave`) همراه با `SpawnerSystem` استفاده کنید.
    - **جمع‌آوری آیتم‌ها در پلتفرمر:** اگر از `zarvan_platformer` استفاده می‌کنید، توابع `dealPickupOnTouch(world, {coinId}, 'coin')` و `collectItem(world, player, 'coin')` مستقیماً با `Inventory` و `ItemCollectedEvent` یکپارچه هستند.
    - **تعداد زیاد موجودیت‌ها:** `world.findNear` روی مؤلفه‌های `Position` یک پیمایش خطی انجام می‌دهد؛ برای صدها موجودیت برخوردکننده در هر فریم، اجازه دهید `CollisionSystem` (با `SpatialHash`) رویداد `CollisionEvent` تولید کند و با `world.onCollisionWithAny` به آن مشترک شوید.

## دستورالعمل‌ها و آموزش‌های مرتبط

- [آموزش ۷ · بازی نمای بالا](../tutorials/07-top-down-game.md)
- [معماری ECS](../concepts/ecs.md)
- [ایجاد دشمن با هوش مصنوعی گشت‌زنی](spawn-enemy-with-patrol-ai.md)
- [مؤلفه و سیستم سفارشی](custom-component-system.md)
