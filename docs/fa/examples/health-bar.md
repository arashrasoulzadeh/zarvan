---
title: "دستورالعمل: افزودن نوار جان"
description: "نحوهٔ افزودن نوار جان ثابت روی صفحه (HUD) یا شناور بالای سر دشمن در فضای جهان با spawnHealthHudBar، HealthHudSystem و HudBar در زروان (ZARVAN)."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">پلتفرمر و HUD · دستورالعمل تأییدشده با کد منبع</p>

# دستورالعمل: افزودن نوار جان

یک `HudBar` را به هر موجودیتی که مؤلفهٔ `Health` دارد متصل کنید و بگذارید `HealthHudSystem` در هر تیک مقادیر `Health.current` و `Health.max` را بازتاب دهد — چه به‌صورت چسبیده به نمای صفحه (HUD) و چه به‌صورت شناور بالای سر دشمن در فضای جهان.
</div>

## هدف و پیش‌نیازها

| مورد | جزئیات |
|---|---|
| **هدف** | نمایش نوار جان زنده برای بازیکن (HUD فضای صفحه) یا دشمن (فضای جهان) با همگام‌سازی خودکار مقدار |
| **بسته‌ها** | `zarvan_core`، `zarvan_flutter`، `zarvan_platformer` |
| **Importها** | `package:zarvan_core/zarvan_core.dart`، `package:zarvan_flutter/zarvan_flutter.dart`، `package:zarvan_platformer/zarvan_platformer.dart` |
| **ثبت مؤلفه‌ها** | `registerCoreComponents(world)`، `registerFlutterComponents(world)`، `registerPlatformerComponents(world)` |

!!! note
    `GameRunner` به‌صورت خودکار `registerCoreComponents` و `registerFlutterComponents` را صدا می‌زند؛ بنابراین درون `Scene.populate` فقط کافی است `registerPlatformerComponents(world)` را فراخوانی کنید. در تست‌های بدون رابط گرافیکی (`flutter test`) که از `GameRunner` استفاده نمی‌کنند، پیش از ساخت موجودیت‌ها هر سه تابع ثبت را صدا بزنید.

## نوار جان در فضای صفحه (HUD)

تابع `spawnHealthHudBar` را با پارامتر `source` متصل به موجودیتی که مؤلفهٔ `Health` دارد فراخوانی کنید:

```dart
final player = spawnPlayer(world, x: 0, y: 0, input: input, maxHealth: 100);

spawnHealthHudBar(
  world,
  source: player,
  x: 20, y: 20,          // پیکسل در فضای صفحه (screenSpace به‌صورت پیش‌فرض true است)
  width: 200, height: 20,
  fillColorArgb: 0xFFE0304C,
  backgroundColorArgb: 0x80000000,
);
```

همگام‌سازی `value` و `maxValue` از مؤلفهٔ `Health` بازیکن در هر تیک توسط `HealthHudSystem` انجام می‌شود — اگر `installPlatformerSystems(world, ...)` را صدا زده باشید، این سیستم از قبل اضافه شده است.
اگر از آن تابع کمکی استفاده نمی‌کنید، خودتان اضافه‌اش کنید: `world.addSystem(HealthHudSystem())`.

### پارامترهای `spawnHealthHudBar`

| پارامتر | نوع | پیش‌فرض | کاربرد |
|---|---|---|---|
| `source` | `EntityId` | *(اجباری)* | موجودیتی که `Health` آن از طریق `HealthHudLink` دنبال می‌شود |
| `x`، `y` | `double` | *(اجباری)* | فاصلهٔ پیکسلی از گوشهٔ بالا-چپ وقتی `screenSpace: true` است، یا واحد جهان وقتی `false` است |
| `width`، `height` | `double` | `100`، `12` | ابعاد نوار رسم‌شده |
| `fillColorArgb` | `int` | `0xFFE0304C` | رنگ بخش پرشدهٔ نوار (ARGB) |
| `backgroundColorArgb` | `int` | `0x80000000` | رنگ پس‌زمینهٔ بخش خالی نوار (ARGB) |
| `screenSpace` | `bool` | `true` | `true` نوار را به صفحه می‌چسباند؛ `false` همراه با `Camera` جابه‌جا می‌شود |
| `zIndex` | `int` | `0` | ترتیب رسم نسبت به سایر اشیای قابل رندر (`Sprite.zIndex`) |

## سیم‌کشی کامل در صحنه

در یک صحنهٔ بازی، توابع `registerPlatformerComponents`، `spawnPlayer`، `installPlatformerSystems` و `spawnHealthHudBar` را درون `Scene.populate` به هم متصل کنید:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_platformer/zarvan_platformer.dart';

class LevelScene extends Scene {
  LevelScene(this.input);
  final InputState input;

  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {
    registerPlatformerComponents(world);

    final player = spawnPlayer(
      world,
      x: 100,
      y: 100,
      input: input,
      maxHealth: 100,
    );

    installPlatformerSystems(world, player: player);

    spawnHealthHudBar(
      world,
      source: player,
      x: 20,
      y: 20,
      width: 200,
      height: 20,
      fillColorArgb: 0xFFE0304C,
      backgroundColorArgb: 0x80000000,
    );
  }
}
```

هر زمان کد بازی `damageEntity(world, player, 30)` یا `healEntity(world, player, 10)` را صدا بزند، `HealthHudSystem` در گام بعدی `world.step(dt)` مقادیر جدید `Health.current` و `Health.max` را روی `HudBar` کپی می‌کند.

## نوار جان شناور بالای سر دشمن به‌جای چسبیدن به صفحه

مقدار `screenSpace: false` را ارسال کنید تا نوار در مختصات جهان رسم شود و با `Camera` اسکرول و بزرگ‌نمایی شود:

```dart
final enemyBar = spawnHealthHudBar(
  world,
  source: enemy,
  x: enemy_x, y: enemy_y - 20, // اکنون بر حسب واحدهای فضای جهان است
  width: 40, height: 6,
  screenSpace: false,
);

// مقدار screenSpace: false یعنی Position به‌طور خودکار دنبال نمی‌شود —
// خودتان در هر تیک (مثلاً در یک System کوچک سفارشی) آن را به‌روزرسانی کنید تا دشمن را دنبال کند:
world.componentsOf<Position>().set(
  enemyBar,
  Position(world.componentsOf<Position>().get(enemy)!.x, world.componentsOf<Position>().get(enemy)!.y - 20),
);
```

برای خودکارسازی دنبال‌کردن همهٔ نوارهای فضای جهان و پاک‌کردن نوار هنگام مرگ دشمن، یک سیستم تابعی کوچک و یک شنوندهٔ `DeathEvent` اضافه کنید:

```dart
world.addSystemFn('follow-world-health-bars', (world, dt) {
  final links = world.componentsOf<HealthHudLink>();
  final positions = world.componentsOf<Position>();
  final bars = world.componentsOf<HudBar>();

  for (var i = 0; i < links.length; i++) {
    final barId = links.entityAt(i);
    final bar = bars.get(barId);
    if (bar == null || bar.screenSpace) continue;

    final sourcePos = positions.get(links.denseAt(i).source);
    if (sourcePos == null) continue;

    positions.set(barId, Position(sourcePos.x, sourcePos.y - 20));
  }
});

world.events.on<DeathEvent>((e) {
  final links = world.componentsOf<HealthHudLink>();
  for (var i = 0; i < links.length; i++) {
    if (links.denseAt(i).source == e.entity) {
      world.commands.destroy(links.entityAt(i));
    }
  }
});
```

برای توضیح کامل اینکه چرا نوارهای فضای جهان به‌طور خودکار دنبال نمی‌شوند، توضیح مستندات `HudBar.screenSpace`
([hud_bar.dart](../../../packages/zarvan_flutter/lib/src/rendering/hud_bar.dart)) را ببینید.

## نتیجهٔ مورد انتظار و تست بدون رابط گرافیکی

می‌توانید `spawnHealthHudBar`، `HealthHudSystem` و جابه‌جایی دستی نوارهای فضای جهان را بدون باز کردن پنجرهٔ Flutter آزمایش کنید:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_platformer/zarvan_platformer.dart';

void main() {
  test('HealthHudSystem keeps the bar synced with Health', () {
    final world = World(width: 800, height: 600);
    registerCoreComponents(world);
    registerFlutterComponents(world);
    registerPlatformerComponents(world);

    final player = spawnPlayer(
      world,
      x: 0,
      y: 0,
      input: InputController().state,
      maxHealth: 100,
    );
    installPlatformerSystems(world, player: player, includeAnimation: false);

    final bar = spawnHealthHudBar(
      world,
      source: player,
      x: 20,
      y: 20,
      width: 200,
      height: 20,
    );

    damageEntity(world, player, 30);
    world.step(1 / 60);

    final hudBar = world.componentsOf<HudBar>().get(bar)!;
    expect(hudBar.value, 70);
    expect(hudBar.maxValue, 100);
    expect(hudBar.fraction, closeTo(0.7, 1e-9));
  });
}
```

اجرای مجموعه تست دستورالعمل‌های پلتفرمر از پوشهٔ `packages/zarvan_platformer`:

```bash
cd packages/zarvan_platformer
flutter test test/doc_examples_recipes_test.dart
```

## خطاهای رایج و تنوع‌ها

!!! note "نوارهای فضای جهان و طول عمر در `HealthHudSystem`"
    - تنظیم `screenSpace: false` فقط به رندرکننده می‌گوید از `Camera.worldToScreen` استفاده کند؛ `HealthHudSystem` عمداً هیچ‌گاه `Position` را تغییر نمی‌دهد.
    - هنگامی که موجودیت `source` نابود می‌شود یا `Health` ندارد، `HealthHudSystem` بدون خطا از آن نوار رد می‌شود تا اگر نوار یک یا دو فریم بیشتر از دشمن زنده ماند مشکلی پیش نیاید. برای حذف نوار، در شنوندهٔ `DeathEvent` از `world.commands.destroy` استفاده کنید.

!!! tip "تنوع‌ها: HUD بدون لرزش و نوارهای غیر از جان"
    - اگر می‌خواهید عناصر رابط کاربریِ فضای جهان هنگام لرزش دوربین تکان نخورند، `zIndex` را بزرگ‌تر یا مساوی `camera.shakeFreeFromZ` قرار دهید؛ نوارهای `screenSpace: true` از اساس تحت تأثیر تبدیل‌های `Camera` نیستند.
    - `HudBar` یک نوار پرشوندهٔ عمومی است (`value`، `maxValue`، `fraction`) — می‌توانید آن را بدون `HealthHudLink` مستقیماً برای استقامت، مانا یا نوار تعادل (`Health.stability` / `Health.effectiveMaxStability`) بسازید.

## دستورالعمل‌ها و آموزش‌های مرتبط

- [آموزش ۱ · اولین پلتفرمر کوچک](../tutorials/01-hello-world.md)
- [مفاهیم گیم‌پلی پلتفرمر](../concepts/platformer.md)
- [ایجاد دشمن با هوش مصنوعی گشت‌زنی](spawn-enemy-with-patrol-ai.md)
- [مفاهیم رندرینگ](../concepts/rendering.md)
