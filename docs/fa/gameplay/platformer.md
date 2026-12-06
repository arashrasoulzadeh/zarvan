---
title: "zarvan_gameplay"
description: "گیم‌پلی ژانر پلتفرمر در زروان (ZARVAN) شامل فیزیک، کنترلر حرکت، مبارزه، هوش مصنوعی، مسیریابی و انیمیشن."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · بستهٔ ژانر · وابسته به zarvan_core، zarvan_flutter و `zarvan_core/schemas.dart`</p>

# Gameplay · Platformer

**محیط اجرا:** Flutter · **مخاطب:** توسعه‌دهندگان · **وابسته به:** `zarvan_core`، `zarvan_physics`، `zarvan_rendering`، `zarvan_flutter`

گیم‌پلی ژانر پلتفرمر ساخته‌شده بر پایهٔ هستهٔ ECS و پوستهٔ Flutter. داده‌های عمومی بین ژانرها (مانند `TileMap`) در `zarvan_core` باقی می‌مانند؛ این بسته **مؤلفه‌ها، سیستم‌ها، رفتارهای هوش مصنوعی، ابزارهای مبارزه و توابع ایجاد موجودیت** مخصوص پلتفرمر را فراهم می‌کند.

</div>

## محتویات بسته

| بخش | خروجی‌های کلیدی | آنچه در اختیارتان می‌گذارد |
|---|---|---|
| راه‌اندازی و اتصال | `registerPlatformerComponents`، `installPlatformerSystems` | ثبت هر ۱۶ مؤلفهٔ پلتفرمر و نصب سیستم‌های فیزیک، مبارزه، HUD و انیمیشن به ترتیب دقیق و صحیح. |
| حرکت و فیزیک | `PlatformerController`، `Gravity`، `PlatformBody`، `WaterZone`، `PlatformerSystem`، `TileCollisionSystem`، `JumpSystem`، `LadderSystem`، `LedgeGrabSystem`، `DashSystem`، `WaterPhysicsSystem` | زمان کایوتی (coyote time)، بافر پرش، پرش هوایی، سر خوردن و پرش از دیوار، برش پرش، گرانش نامتقارن سقوط، جهش سریع (dash)، نردبان، گرفتن لبه، شناوری در آب، نوار نقاله، شیب‌ها و اصطکاک هر کاشی. |
| ابزارهای ایجاد موجودیت | `spawnPlayer`، `spawnEnemy`، `spawnBody` | اتصال `Position`، `Velocity`، `Collider`، `Gravity`، `PlatformerController`، `InputState`، `Sprite`، `MovementAnimationSet`، `Health`، `LastCheckpoint` و `Inventory` بدون کدهای تکراری. |
| مبارزه و سلامت | `Health`، `Weapon`، `WeaponKind`، `Projectile`، `Parry`، `damageEntity`، `healEntity`، `dealDamageOnTouch`، `installProjectileDamage`، `spawnProjectile`، `BossPhase`، `BossPhaseSystem` | آسیب و بازیابی صریح، بازهٔ شکست‌ناپذیری، ضربهٔ عقب‌نشینی و توقف ورودی (hitstun)، دفاع و تعادل (poise)، دفع حمله (parry)، کمبوهای نزدیک، پرتابه‌های جاروب‌شونده و فازهای باس. |
| چک‌پوینت و اقلام | `Checkpoint`، `LastCheckpoint`، `trackCheckpoints`، `respawnOnDeath`، `respawnPlayer`، `collectItem`، `dealPickupOnTouch` | ردیابی خودکار چک‌پوینت، بازگشت پس از مرگ و جمع‌آوری آیتم‌ها با انتشار رویداد `ItemCollectedEvent`. |
| هوش مصنوعی و مسیریابی | `PatrolBehavior`، `FollowBehavior`، `InvestigateBehavior`، `PathFollowBehavior`، `AvoidanceBehavior`، `EnemyCombat`، `findPlatformerPath`، `PlatformerPathfinderConfig` | گشت‌زنی افقی، تعقیب با خط دید، بررسی صدا، دوری از ازدحام، ماشین وضعیت مبارزهٔ دشمن با نشانه‌گذاری پیشاپیش و مسیریابی A* آگاه از پرش و نردبان. |
| انیمیشن و HUD | `MovementAnimationSet`، `JumpAnimationSet`، `FacingSystem`، `MovementAnimationSystem`، `JumpAnimationSystem`، `spawnHealthHudBar`، `HealthHudLink`، `HealthHudSystem` | تعویض خودکار انیمیشن بر اساس سرعت و فاز پرش، چرخش جهت اسپرایت و همگام‌سازی نوار سلامت `HudBar`. |

## مثال سریع

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_gameplay/platformer.dart';

class PlatformerScene extends Scene {
  PlatformerScene(this.input);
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
      x: 40,
      y: 40,
      input: input,
      jumpSpeed: 500,
      maxHealth: 100,
      startingInventory: {'coin': 0},
      atlasId: 'atlas',
      spriteRegion: 'idle',
      animations: MovementAnimationSet.fromSequences(
        idleRegion: 'idle',
        walkPrefix: 'walk',
        walkFrameCount: 8,
        jumpPrefix: 'jump',
        jumpFrameCount: 4,
      ),
    );

    // تنظیم ویژگی‌های اختیاری حس حرکت روی PlatformerController
    final controller = world.componentsOf<PlatformerController>().get(player)!;
    controller.coyoteTimeSeconds = 0.1;
    controller.jumpBufferSeconds = 0.15;
    controller.maxAirJumps = 1;
    controller.jumpCutMultiplier = 0.5;

    final behaviors = BehaviorRegistry()
      ..register(
        'patrol',
        AvoidanceBehavior(PatrolBehavior(minX: 100, maxX: 300, speed: 60)),
      )
      ..register(
        'chase',
        FollowBehavior(target: player, speed: 90, maxDistance: 200),
      );

    installPlatformerSystems(world, player: player, behaviors: behaviors);
    installProjectileDamage(world);
    trackCheckpoints(world, player);
    respawnOnDeath(world, player, fallbackX: 40, fallbackY: 40);

    final enemy = spawnEnemy(
      world,
      x: 180,
      y: 40,
      behaviorId: 'patrol',
      maxHealth: 30,
      atlasId: 'atlas',
      spriteRegion: 'enemy_idle',
    );
    dealDamageOnTouch(world, {enemy}, 10, knockbackSpeed: 180, hitstunSeconds: 0.25);
  }
}
```

## نکات مهم و بهترین روش‌ها

!!! warning "همیشه برای ترتیب سیستم‌ها از `installPlatformerSystems` استفاده کنید"
    سیستم `JumpSystem` **حتماً** باید پس از هر دو سیستم `PlatformerSystem` (موجودیت‌های `PlatformBody`) و `TileCollisionSystem` (کاشی‌های `TileMap`) اجرا شود، زیرا وضعیت روی‌زمین‌بودن می‌تواند از هر یک از این دو منبع بیاید. افزودن دستی سیستم‌ها به ترتیب نادرست باعث می‌شود پرش از روی زمینِ کاشی‌بندی‌شده بی‌صدا عمل نکند (باگی که در تست رگرسیون این بسته کشف شد). برای چندنفرهٔ محلی با `SplitScreenView` از پارامتر `additionalPlayers` استفاده کنید.

!!! note "آسیب و پرتابه‌ها نیازمند فراخوانی صریح هستند"
    `installPlatformerSystems` سیستم‌های `HealthSystem`، `HitstunSystem`، `ProjectileSystem` و `AttackSystem` را ثبت می‌کند، اما هنگام برخورد به‌صورت خودکار آسیبی وارد نمی‌کند. در صورت استفاده از `Weapon` یا `spawnProjectile` حتماً `installProjectileDamage(world)` را صدا بزنید و برای آسیب تماسی از `dealDamageOnTouch` یا `damageEntity` استفاده کنید.

!!! tip "حس حرکت و ویژگی‌های زمین `TileMap` به‌صورت اختیاری (opt-in)"
    یک نمونهٔ پیش‌فرض `PlatformerController()` پرش سخت‌گیرانهٔ فقط-روی-زمین بدون هیچ پنجرهٔ ارفاقی را حفظ می‌کند. ویژگی‌هایی مانند `coyoteTimeSeconds`، `jumpBufferSeconds`، `maxAirJumps`، `wallJumpPushSpeed`، `dashSpeed`، `climbSpeed` یا `ledgeGrabEnabled` را پس از `spawnPlayer` روی مؤلفه تنظیم کنید. برای سطوح لغزنده یا نوار نقاله از `TileMap.frictionByTileId`، `TileMap.conveyorSpeedByTileId` و `TileMap.ladderTileIds` بهره ببرید.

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

- برای جزئیات فیزیک، مبارزه و مسیریابی، [گیم‌پلی پلتفرمر](../concepts/platformer.md) را بخوانید.
- برای ساخت نخستین صحنهٔ قابل بازی، [آموزش ۱: سلام دنیا](../tutorials/01-hello-world.md) را دنبال کنید.
- ببینید: [کد منبع و README](../../../packages/zarvan_gameplay/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_gameplay))، [تغییرات نسخه (Changelog)](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_gameplay/CHANGELOG.md) و [مرجع API تولیدشده](https://meetarash.ir/zarvan/api/zarvan_gameplay/).
- مشاهدهٔ [همهٔ بسته‌ها](../packages.md).
