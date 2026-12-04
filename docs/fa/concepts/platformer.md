---
title: گیم‌پلی پلتفرمر (zarvan_platformer)
description: منطق گیم‌پلی سبک پلتفرمر روی zarvan_core و zarvan_flutter شامل گرانش، پرش، برخورد کاشی و سکو، هوش مصنوعی، مبارزه، نقاط چک‌پوینت و HUD.
---

# گیم‌پلی پلتفرمر (`zarvan_platformer`)

منطق گیم‌پلی مختص این سبک که بر پایهٔ `zarvan_core` و `zarvan_flutter` ساخته شده است:
گرانش، پرش، برخورد با کاشی/سکو، هوش مصنوعی گشت‌زنی و تعقیب، مبارزه،
سلامت/بازآفرینی (respawn)، موجودی (inventory)، اتصال HUD و انیمیشن مبتنی بر حرکت. این بخش به‌عمد بیرون از `zarvan_core` نگه داشته شده است — یک بازی دوبعدی غیرپلتفرمر (نمای بالا به پایین یا پازل) نباید مجبور باشد به مفاهیم گرانش و پرش وابسته شود. برای دو نقطهٔ ورود زیر، فایل‌های `packages/zarvan_platformer/lib/src/system_pack.dart` و `spawn_helpers.dart` را ببینید.

## ثبت مؤلفه‌ها

```dart
registerCoreComponents(world);
registerFlutterComponents(world);
registerPlatformerComponents(world); // Gravity, PlatformBody, PlatformerController,
                                      // Health, Inventory, Weapon, Projectile و غیره.
```

`Scene` و `GameRunner` دو مورد اول را از قبل برای شما انجام می‌دهند؛ اگر از `zarvan_platformer` استفاده می‌کنید، مورد سوم را خودتان اضافه می‌کنید.

## تولید موجودیت: `spawnPlayer` / توابع کمکی spawn

فایل `spawn_helpers.dart` کدهای تکراریِ ساخت دستی موجودیت و مؤلفه‌ها را که هر پلتفرمری نیاز دارد حذف می‌کند، بدون اینکه ماهیت واقعی مؤلفه‌ها را پنهان کند:

```dart
final player = spawnPlayer(
  world,
  x: 100, y: 100,
  input: inputState,               // InputState مربوط به InputController — PlatformerInputSystem این را می‌خواند
  jumpSpeed: 500,
  atlasId: 'characters', spriteRegion: 'player_idle',
  animations: MovementAnimationSet.fromSequences(idle: ..., walk: ..., jump: ...),
  maxHealth: 100,                  // همچنین Health و یک LastCheckpoint در نقطهٔ spawn متصل می‌کند
  startingInventory: {'coin': 0},  // همچنین Inventory را متصل می‌کند
);
```

این تابع مؤلفه‌های `Position`/`Velocity`/`Collider`/`Gravity`/
`PlatformerController` را به‌طور قطعی متصل می‌کند و `Sprite`/انیمیشن/
`Health`/`Inventory` را تنها زمانی اضافه می‌کند که آرگومان‌های متناظرشان را ارسال کنید — هرکدام به‌صورت مستقل اختیاری است.

## اتصال سیستم‌ها: `installPlatformerSystems`

```dart
installPlatformerSystems(
  world,
  player: player,       // PlatformerInputSystem را برای این موجودیت متصل می‌کند
  behaviors: behaviors, // BehaviorRegistry — AISystem را برای موجودیت‌های تحت کنترل هوش مصنوعی متصل می‌کند
);
```

این یک فراخوانی، ترتیب ثبت حدود ۱۰ سیستم را درست تنظیم می‌کند — گرانش، پرش، برخورد با کاشی/سکو، گرفتن لبه (ledge grab)، آب، نردبان، دش (dash)، ضربه‌خوردگی (hitstun)، جهت‌گیری، انیمیشن حرکت/پرش، تیک سلامت، عمر پرتابه و حمله — جایی که اشتباه چیدن ترتیب به‌صورت دستی یک دسته باگ واقعی و مستند ایجاد می‌کند (توضیح مستند روی `JumpSystem` را برای رگرسیون مشخصی که زمانی رخ داد ببینید: مصرف پرش پیش از حل‌وفصل شدن تماس با زمین بر پایهٔ کاشی اجرا می‌شد). برای یک جهان headless که اصلاً هیچ `Sprite` ندارد، `includeAnimation: false` را تنظیم کنید.

آسیب/مرگ/بازآفرینی و آسیب پرتابه به هدف **بخشی از این بسته نیستند** — آن‌ها را صراحتاً صدا بزنید تا *چه زمانی* و *چه چیزی* آسیب می‌بیند در کد بازی خودتان آشکار بماند:

```dart
installProjectileDamage(world); // هم برای Weapon نزدیک‌زن و هم دورزن لازم است، چون AttackSystem در پس‌زمینه یک Projectile تولید می‌کند
```

## مبارزه

مؤلفهٔ `Weapon` به همراه `AttackSystem` با کنش `"attack"` یک موجودیت یا مقداردهی مستقیم `Weapon.attackRequested` شلیک می‌کنند؛ هر دو سلاح نزدیک‌زن و دورزن در پس‌زمینه یک `Projectile` تولید می‌کنند که `ProjectileSystem` عمر/انقضای آن را پیش می‌برد و `installProjectileDamage` در لحظهٔ برخورد با `Health` آن را اعمال می‌کند. توابع کمکی در `combat_helpers.dart`:

```dart
damageEntity(world, target, amount);        // آسیب Health + بازهٔ شکست‌ناپذیری را اعمال می‌کند و برمی‌گرداند آیا باعث مرگ شد یا نه
healEntity(world, target, amount);
dealDamageOnTouch(world, source, targetTag, amount); // یک trigger/collision را برای فراخوانی damageEntity متصل می‌کند
```

`Health` به شکل `{current, max, invincibleSeconds}` با گترهای `isDead`/
`isInvincible` است — دادهٔ خالص؛ `HealthSystem` فقط `invincibleSeconds` را کم می‌کند و `HitstunSystem` فقط `PlatformerController.hitstunSeconds` را کم می‌کند. هیچ‌کدام به‌تنهایی آسیب اعمال نمی‌کنند.

## چک‌پوینت‌ها و بازآفرینی

```dart
trackCheckpoints(world, player);           // با لمس موجودیت‌های Checkpoint توسط بازیکن، LastCheckpoint را به‌روزرسانی می‌کند
respawnOnDeath(world, player, fallbackX: 100, fallbackY: 100); // هنگام DeathEvent -> respawnPlayer در LastCheckpoint (و در نبود آن، مختصات جایگزین)
```

برای مجموعهٔ کامل، از جمله `respawnPlayer` دستی، فایل `checkpoint_helpers.dart` را ببینید.

## هوش مصنوعی: گشت‌زنی / تعقیب / اجتناب

پیاده‌سازی‌های آمادهٔ `Behavior` در `ai/`:
`PatrolBehavior` (حلقهٔ نقاط مسیر)، `FollowBehavior` (تعقیب یک موجودیت هدف در محدوده)، `AvoidanceBehavior` (هدایت به اطراف موانع)، `PathFollowBehavior` (دنبال کردن یک مسیر A* از `zarvan_core`). مانند هر `Behavior` دیگری ثبت و متصل کنید — ببینید: [agent-api.md](agent-api.md).

## انیمیشن

`MovementAnimationSet` (کلیپ‌های idle/walk/jump که توسط `MovementAnimationSystem` بر اساس `Velocity` و وضعیت زمین جابه‌جا می‌شوند) و `JumpAnimationSet` (کلیپ‌های دقیق‌تر مراحل پرش — اوج‌گیری/قله/سقوط — از طریق `JumpAnimationSystem` که اگر موجودیتی `JumpAnimationSet` نداشته باشد هیچ کاری نمی‌کند، بنابراین برای بازی‌ای که فقط از کلیپ سادهٔ تکیِ پرش در `MovementAnimationSet` استفاده می‌کند هزینه‌ای ندارد). هر دو، لایهٔ تصمیم‌گیری `zarvan_platformer` روی `AnimationSystem` عمومی در `zarvan_flutter` هستند — ببینید: [rendering.md](rendering.md).

## HUD

```dart
final bar = spawnHealthHudBar(world, source: player, x: 20, y: 20, width: 200, height: 20);
// HealthHudSystem (که از قبل در installPlatformerSystems هست) مقدارهای
// HudBar.value و maxValue را در هر تیک از طریق HealthHudLink با Health بازیکن همگام نگه می‌دارد.
```

## همچنین ببینید

- [rendering.md](rendering.md) — اجزای پایهٔ `zarvan_flutter` که این بسته بر روی آن‌ها ساخته شده است.
- [agent-api.md](agent-api.md) — نوشتن یک `Behavior` سفارشی برای نوع جدیدی از دشمن.
- [`packages/zarvan_platformer/README.md`](../../../packages/zarvan_platformer/README.md) — مرجع کامل API (فازهای باس، نردبان‌ها، فیزیک آب، دش، پرش از دیوار، کاشی‌های یک‌طرفه و شیب‌دار).
