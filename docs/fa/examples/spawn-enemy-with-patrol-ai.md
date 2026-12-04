---
title: "دستورالعمل: ایجاد دشمن با هوش مصنوعی گشت‌زنی"
description: "نحوهٔ ثبت PatrolBehavior، FollowBehavior و AvoidanceBehavior در BehaviorRegistry و ایجاد دشمن دارای هوش مصنوعی گشت‌زنی یا تعقیب با spawnEnemy و AISystem در زروان (ZARVAN)."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">هوش مصنوعی پلتفرمر · دستورالعمل تأییدشده با کد منبع</p>

# دستورالعمل: ایجاد دشمن با هوش مصنوعی گشت‌زنی

یک `PatrolBehavior` را در `BehaviorRegistry` ثبت کنید، آن را با `spawnEnemy` به دشمن متصل کنید و اجازه دهید `AISystem` در هر تیک سرعت افقی دشمن را با رعایت مرزهای تعریف‌شده و لبه‌های سکو هدایت کند.
</div>

## هدف و پیش‌نیازها

| مورد | جزئیات |
|---|---|
| **هدف** | ایجاد دشمن پلتفرمر که بین دو مرز گشت بزند، از سقوط در پرتگاه جلوگیری کند یا بازیکن را تعقیب نماید |
| **بسته‌ها** | `zarvan_core`، `zarvan_flutter`، `zarvan_platformer` |
| **Importها** | `package:zarvan_core/zarvan_core.dart`، `package:zarvan_flutter/zarvan_flutter.dart`، `package:zarvan_platformer/zarvan_platformer.dart` |
| **ثبت مؤلفه‌ها** | `registerCoreComponents(world)`، `registerFlutterComponents(world)`، `registerPlatformerComponents(world)` |

## گشت‌زنی بین دو مرز

```dart
final behaviors = BehaviorRegistry();
behaviors.register(
  'guard-patrol',
  PatrolBehavior(minX: 200, maxX: 400, speed: 50, avoidLedges: true),
);

final guard = spawnEnemy(
  world,
  x: 300, y: 300,
  behaviorId: 'guard-patrol',
  affectedByGravity: true, // مؤلفه‌های Gravity و PlatformerController را هم متصل می‌کند
  maxHealth: 30,
  atlasId: 'characters',
  spriteRegion: 'guard_idle',
);

// برای اینکه موجودیت‌های دارای AIState واقعاً حرکت کنند، AISystem باید در حال اجرا باشد —
// فراخوانی installPlatformerSystems(world, behaviors: behaviors) این اتصال را برایتان انجام می‌دهد،
// یا می‌توانید مستقیماً اضافه‌اش کنید: world.addSystem(AISystem(behaviors));
```

تابع `spawnEnemy` در پشت صحنه مؤلفهٔ `AIState('guard-patrol')` را متصل می‌کند که به `AISystem` می‌گوید کدام `Behavior` ثبت‌شده هدایت این موجودیت را بر عهده دارد — برای جزئیات بیشتر
[concepts/agent-api.md](../concepts/agent-api.md) را ببینید.

تنظیم `PatrolBehavior.avoidLedges: true` باعث می‌شود نگهبان در لبهٔ شکاف‌های زمین دور بزند، حتی اگر آن شکاف درون بازهٔ `[minX, maxX]` قرار داشته باشد؛ این قابلیت به‌جای دور زدن صرف در مرزهای تعریف‌شده، یک لایهٔ ایمنی روی بازه ایجاد می‌کند و جایگزین آن نیست.

## اجزا چگونه کنار هم کار می‌کنند

1. **`BehaviorRegistry` + `AISystem`:** سیستم `AISystem(behaviors)` جهان را در یک `WorldView` می‌پیچد، برای هر موجودیت دارای `AIState` متد `behavior.decide(view, id)` را صدا می‌زند و پس از جمع‌آوری تصمیم‌ها، `Action.apply(world)` را اجرا می‌کند.
2. **سرعت افقی سازگار با جاذبه:** `PatrolBehavior` فقط `Velocity.x` را (از طریق `setVelocityX`) تغییر می‌دهد و جهت کنونی را در `AIState.memory['dir']` (`1.0` یا `-1.0`) ذخیره می‌کند؛ `Velocity.y` دست‌نخورده می‌ماند تا `GravitySystem` و `TileCollisionSystem` دشمن را روی زمین فرود بیاورند.
3. **بررسی لبه فقط روی زمین:** وقتی `affectedByGravity: true` باشد، `spawnEnemy` یک `PlatformerController` هم اضافه می‌کند. `PatrolBehavior` پیش از بررسی وجود زمین در جلو (`ledgeCheckAheadDistance`) مقدار `controller.grounded` را چک می‌کند تا دشمن هنگام سقوط در هوا مدام جهت عوض نکند.
4. **بازنویسی اختصاصی برای هر دشمن با `AIState.memory`:** می‌توانید `'guard-patrol'` را یک‌بار ثبت کنید و برای هر دشمن از طریق `memory: {'minX': 120, 'maxX': 260, 'speed': 40}` در `spawnEnemy` (یا JSON مرحله) مقادیر اختصاصی بدهید.

### رفتارهای آمادهٔ پلتفرمر

| رفتار | پارامترهای کلیدی و پیش‌فرض‌ها | عملکرد |
|---|---|---|
| `PatrolBehavior` | `minX`، `maxX`، `speed = 60`، `avoidLedges = false`، `ledgeCheckAheadDistance = 24` | حرکت رفت‌وبرگشتی بین مرزها؛ در صورت فعال‌بودن `avoidLedges` پیش از شکاف کاشی‌ها برمی‌گردد |
| `FollowBehavior` | `target`، `speed = 80`، `maxDistance`، `stopDistance = 4`، `requireLineOfSight = false`، `jumpAcrossGaps = false`، `jumpCheckAheadDistance = 64` | تعقیب افقی `target`؛ در لبه‌ها متوقف می‌شود (یا با `jumpAcrossGaps: true` می‌پرد) |
| `AvoidanceBehavior` | `inner`، `avoidRadius = 40`، `avoidStrength = 80` | دکوراتوری که نیروی جداسازی افقی نسبت به سایر موجودیت‌های `AIState` اضافه می‌کند |

## سیم‌کشی کامل در صحنه

درون `Scene.populate` رجیستری `behaviors` را بسازید، `installPlatformerSystems` را صدا بزنید، یک `TileMap` جامد برای زمین قرار دهید و در صورت نیاز با `dealDamageOnTouch` برخورد با دشمن را آسیب‌زا کنید:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_platformer/zarvan_platformer.dart';

class PatrolScene extends Scene {
  PatrolScene(this.input);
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
      x: 80,
      y: 260,
      input: input,
      maxHealth: 100,
    );

    final behaviors = BehaviorRegistry()
      ..register(
        'guard-patrol',
        AvoidanceBehavior(
          PatrolBehavior(minX: 200, maxX: 400, speed: 50, avoidLedges: true),
        ),
      )
      ..register(
        'chase',
        FollowBehavior(
          target: player,
          speed: 80,
          maxDistance: 250,
          requireLineOfSight: true,
        ),
      );

    installPlatformerSystems(world, player: player, behaviors: behaviors);

    final guard = spawnEnemy(
      world,
      x: 300,
      y: 300,
      behaviorId: 'guard-patrol',
      affectedByGravity: true,
      maxHealth: 30,
      atlasId: 'characters',
      spriteRegion: 'guard_idle',
    );

    dealDamageOnTouch(world, {guard}, 15, knockbackSpeed: 180, hitstunSeconds: 0.25);
  }
}
```

## تعقیب به‌جای گشت‌زنی: `FollowBehavior`

```dart
behaviors.register('chase', FollowBehavior(target: player, speed: 80, maxDistance: 250));
```

پارامتر `maxDistance` (پیش‌فرض: نامحدود) حداکثر فاصله‌ای را که تعقیب‌کننده درگیر می‌شود محدود می‌کند؛
`stopDistance` (پیش‌فرض `4`) فاصله‌ای است که پس از رسیدن به آن از نزدیک‌تر شدن متوقف می‌شود؛
و `requireLineOfSight` (پیش‌فرض `false`) پیش از شروع تعقیب، وجود خط دید مستقیم (raycast بدون مانع) به هدف را نیز الزامی می‌کند —
برای جزئیات، [follow_behavior.dart](../../../packages/zarvan_platformer/lib/src/ai/follow_behavior.dart) را ببینید.

## نتیجهٔ مورد انتظار و تست بدون رابط گرافیکی

گشت‌زنی دشمن، اتصال مؤلفه‌ها و ثبت رفتارها را می‌توانید بدون پنجرهٔ گرافیکی آزمایش کنید:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_platformer/zarvan_platformer.dart';

void main() {
  test('patrolling guard moves within its range once AISystem runs', () {
    final world = World(width: 800, height: 600);
    registerCoreComponents(world);
    registerFlutterComponents(world);
    registerPlatformerComponents(world);

    final behaviors = BehaviorRegistry();
    behaviors.register(
      'guard-patrol',
      PatrolBehavior(minX: 200, maxX: 400, speed: 50, avoidLedges: true),
    );

    final guard = spawnEnemy(
      world,
      x: 300,
      y: 300,
      behaviorId: 'guard-patrol',
      affectedByGravity: true,
      maxHealth: 30,
      atlasId: 'characters',
      spriteRegion: 'guard_idle',
    );
    world.addSystem(AISystem(behaviors));

    expect(world.componentsOf<Gravity>().has(guard), isTrue);
    expect(world.componentsOf<PlatformerController>().has(guard), isTrue);
    expect(world.componentsOf<Health>().get(guard)!.max, 30);

    world.step(1 / 60);
    expect(world.componentsOf<Velocity>().get(guard)!.x.abs(), 50);
  });
}
```

اجرای مجموعه تست تأییدشده:

```bash
cd packages/zarvan_platformer
flutter test test/doc_examples_recipes_test.dart
```

## خطاهای رایج و تنوع‌ها

!!! warning "اشتباهات رایج در راه‌اندازی"
    - **دشمن بی‌حرکت می‌ماند:** `spawnEnemy` فقط `AIState(behaviorId)` را متصل می‌کند. حتماً `behaviors` را به `installPlatformerSystems(world, behaviors: behaviors)` بدهید یا `AISystem(behaviors)` را دستی اضافه کنید.
    - **فعال‌بودن `avoidLedges: true` بدون `TileMap`:** `PatrolBehavior` کاشی‌های جامد `TileMap` زیر پای دشمن را بررسی می‌کند. اگر هیچ `TileMap` در جهان وجود نداشته باشد (مثلاً زمین فقط از `PlatformBody` ساخته شده باشد)، دشمن روی زمین هم «نبود کاشی» را تشخیص می‌دهد و در هر تیک جهت را عوض می‌کند؛ در آن حالت `avoidLedges: false` بگذارید.

!!! tip "تنوع‌ها: پرش از روی گودال‌ها و جلوگیری از روی‌هم‌افتادن دشمنان"
    - برای دشمنان تعقیب‌کننده، `jumpAcrossGaps: true` را به `FollowBehavior` بدهید و روی `PlatformerController` مقدار `jumpSpeed` غیرصفر بگذارید تا از روی شکاف‌ها بپرند.
    - هر رفتاری را درون `AvoidanceBehavior(...)` بپیچید تا گروه‌های دشمن هنگام گشت یا تعقیب از هم فاصله بگیرند و روی یک نقطه انباشته نشوند.

## نوشتن رفتار اختصاصی خودتان

اگر هیچ‌کدام از رفتارهای آماده نیاز شما را برآورده نمی‌کند، مستقیماً `Behavior` را پیاده‌سازی کنید —
[custom-behavior.md](custom-behavior.md) را ببینید.

## دستورالعمل‌ها و آموزش‌های مرتبط

- [رفتار سفارشی](custom-behavior.md)
- [آموزش ۱ · اولین پلتفرمر کوچک](../tutorials/01-hello-world.md)
- [مفاهیم گیم‌پلی پلتفرمر](../concepts/platformer.md)
- [API عامل](../concepts/agent-api.md)
