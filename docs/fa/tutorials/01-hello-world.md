---
title: "آموزش ۱: یک پلتفرمر کوچک"
description: "ساخت یک بازی پلتفرمر واقعی و حداقلی با بازیکن، زمین صلب، دشمن گشت‌زن، سکه و نوار سلامتی تنها با استفاده از API عمومی زروان (ZARVAN)."
---

# آموزش: یک پلتفرمر کوچک

یک بازی حداقلی اما واقعی را گام‌به‌گام می‌سازد — یک بازیکن، زمین صلب، یک دشمن
گشت‌زن، یک آیتم جمع‌آوری‌شدنی و یک نوار سلامتی — تنها با استفاده از API عمومی. ابتدا
[getting-started.md](../getting-started.md) را دنبال کنید تا `my_game` را ایجاد و اجرا
کنید؛ این آموزش فایل `lib/main.dart` را ویرایش می‌کند.

تمامی قطعات کد زیر در برابر امضاهای فعلی در
`packages/zarvan_core/lib/src/` و `packages/zarvan_platformer/lib/src/` بررسی شده‌اند.

## گام ۱ — یک `Game` و یک `Scene`

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_platformer/zarvan_platformer.dart';

class MyGame extends Game {
  final input = InputController();
  // InputController() بدون آرگومان از InputController.defaultBindings() استفاده می‌کند:
  // کلیدهای جهت‌نما -> چپ/راست/بالا/پایین، فاصله -> پرش. برای کلیدهای دیگر
  // یک Map<LogicalKeyboardKey, String> دلخواه به `bindings:` بدهید.

  @override
  GameConfig get config => const GameConfig(worldWidth: 800, worldHeight: 480);

  @override
  InputController? createInputController() => input;

  @override
  Scene createInitialScene() => MainScene(input);
}

void main() => runGame(MyGame());
```

`InputController` یک بار توسط `Game` ساخته می‌شود و به‌صورت صریح به
`Scene` تحویل داده می‌شود — `Scene.populate` آن را به‌طور ضمنی دریافت نمی‌کند،
بنابراین `input.state` (از نوع `InputState`) را به سازندهٔ `Scene` خودتان بدهید؛
همان الگویی که `spawnPlayer` انتظار دارد (`input:` یک
`InputState` می‌گیرد، نه خود `InputController`).

## گام ۲ — ثبت مؤلفه‌های پلتفرمر و ایجاد بازیکن

```dart
class MainScene extends Scene {
  MainScene(this.input);
  final InputController input;
  late final EntityId player;
  final behaviors = BehaviorRegistry();

  @override
  Future<void> populate(
    World world, SceneController scenes, GameState state,
  ) async {
    registerPlatformerComponents(world);

    player = spawnPlayer(
      world,
      x: 100, y: 100,
      input: input.state,
      jumpSpeed: 480,
      maxHealth: 100,
    );

    installPlatformerSystems(world, player: player, behaviors: behaviors);
  }
}
```

`spawnPlayer` مؤلفه‌های `Position`/`Velocity`/`Collider`/`Gravity`/
`PlatformerController` را متصل می‌کند و از آنجا که `maxHealth: 100` ارسال شده،
`Health` و یک `LastCheckpoint` را نیز در نقطهٔ شروع اضافه می‌کند. `installPlatformerSystems`
سیستم‌های گرانش، پرش، برخورد، ورودی، انیمیشن، تیک سلامتی و
حمله را دقیقاً به همان ترتیبی که درست کار می‌کند سیم‌کشی می‌کند — برای دانستن چرایی اهمیت این موضوع،
[concepts/platformer.md](../concepts/platformer.md) را ببینید.

## گام ۳ — زمین صلب: یک `TileMap`

```dart
final tileMap = TileMap(
  tileWidth: 32, tileHeight: 32,
  cols: 25, rows: 15,
  tiles: List.generate(25 * 15, (i) => i >= 25 * 13 ? 1 : 0), // شناسه کاشی 1 دو ردیف پایین را پر می‌کند
  solidTileIds: {1}, // شناسه کاشی 1 صلب است؛ 0 خالی/قابل عبور است
);
final groundEntity = world.spawn();
world.setComponent(groundEntity, tileMap);
```

`TileMap` همچنین از `oneWayTileIds` (سکوهایی که می‌توانید از پایین به بالا از آن‌ها بپرید)،
`slopeUpLeftTileIds`/`slopeUpRightTileIds` (شیب‌ها) و
مجموعه کاشی‌های نردبان/نوار نقاله/اصطکاک پشتیبانی می‌کند — پیش از طراحی یک
مرحلهٔ واقعی، بخش `TileMap` در `packages/zarvan_core/README.md` را ببینید؛
طرح بالا فقط حداقلِ لازم برای یک کف صلب را استفاده کرده است.

## گام ۴ — یک دشمن گشت‌زن

```dart
behaviors.register('patrol', PatrolBehavior(minX: 300, maxX: 500, speed: 60));

final enemy = spawnEnemy(
  world,
  x: 400, y: 400,
  behaviorId: 'patrol',
  affectedByGravity: true,
  maxHealth: 20,
);
```

`spawnEnemy` مؤلفهٔ `AIState('patrol')` را متصل می‌کند، بنابراین `AISystem` (که از قبل
با دادن `behaviors` توسط `installPlatformerSystems` نصب شده است)
در هر گام شبیه‌سازی (تیک) آن را از طریق `PatrolBehavior` ثبت‌شده هدایت می‌کند — برای دیدن نحوهٔ کارکرد این حلقهٔ تصمیم‌گیری
[concepts/agent-api.md](../concepts/agent-api.md) را ببینید.

## گام ۵ — یک نوار سلامتی

```dart
spawnHealthHudBar(world, source: player, x: 20, y: 20, width: 200, height: 20);
```

`HealthHudSystem` (که از قبل در `installPlatformerSystems` گنجانده شده است)
مقادیر `HudBar.value`/`maxValue` این نوار را در هر تیک با `Health` بازیکن همگام نگه می‌دارد — چیز دیگری برای متصل کردن وجود ندارد.

## گام ۶ — یک آیتم جمع‌آوری‌شدنی

```dart
final coinId = world.spawn();
world.setComponent(coinId, Position(450, 380));
world.setComponent(coinId, Collider(8));
world.setComponent(coinId, Sprite('items', 'coin')); // اگر اطلس بارگذاری‌شده دارید

world.setComponent(player, Inventory({'coin': 0}));
dealPickupOnTouch(world, {coinId}, 'coin');
```

`dealPickupOnTouch` یک شنوندهٔ برخورد ثبت می‌کند که
`collectItem` را صدا می‌زند (به `Inventory` بازیکن اضافه می‌کند و
`ItemCollectedEvent` را منتشر می‌کند) و به‌طور پیش‌فرض موجودیت سکه را از بین می‌برد.

## گام ۷ — مبارزه (اختیاری)

به دشمن یک `Weapon` بدهید یا اجازه دهید بازیکن به آن حمله کند — بخش
Combat در [concepts/platformer.md](../concepts/platformer.md)
و فایل `packages/zarvan_platformer/README.md` را برای راه‌اندازی `Weapon`/`AttackSystem`
ببینید؛ این بخش عمداً از این آموزش پایه حذف شده تا تمرکز آن حفظ شود،
اما هر ابزار کمکی که نیاز دارد (`damageEntity`،
`installProjectileDamage`) در آنجا پوشش داده شده است.

## اجرای بازی

```bash
flutter run
```

باید بازیکنی را ببینید که روی زمین صلب فرود می‌آید، می‌تواند با کلیدهای متصل حرکت/پرش کند،
دشمنی که بین `x=300` و `x=500` رفت‌وآمد می‌کند، یک نوار سلامتی در گوشهٔ بالا-چپ،
و سکه‌ای که هنگام تماس ناپدید می‌شود (و `Inventory` را افزایش می‌دهد).

## گام بعدی

- [examples/](../examples/README.md) — دستورالعمل‌های کوچک‌تر و متمرکز (ذخیره/بارگذاری، `Behavior` سفارشی و بیشتر).
- [concepts/](../concepts/architecture.md) — مدل زیربنایی برای تمام چیزهایی که در بالا استفاده شد.
