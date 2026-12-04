---
title: نوشتن بازی با کد کمتر
description: کوتاه‌ترین مسیر از صفر تا یک شبیه‌سازی در حال اجرا در زروان (ZARVAN) و مجموعهٔ کوچکی از فراخوانی‌های روزمرهٔ World API.
---

# نوشتن بازی با کد کمتر

کوتاه‌ترین مسیر از هیچ تا یک شبیه‌سازی در حال اجرا، و مجموعهٔ کوچکی از فراخوانی‌هایی که هر روز از آن‌ها استفاده خواهید کرد. همه‌چیز در اینجا در لایهٔ زیرین همان API سادهٔ `World` است، بنابراین هر زمان که نیاز داشتید می‌توانید مستقیماً به سراغ [ECS](ecs.md) بروید. کدهای این صفحه توسط `packages/zarvan_core/test/doc_examples_authoring_test.dart` اجرا و بررسی می‌شوند.

## یک فراخوانی برای شروع

```dart
final game = GameBuilder.create(width: 320, height: 240, fixedStep: 1 / 60);
final ball = game.spawn([Position(10, 10), Velocity(60, 0)]);

game.update(1 / 60);          // یک بار در هر فریم صدا بزنید؛ تعداد گام‌های اجراشده را برمی‌گرداند
```

متد `GameBuilder.create` مؤلفه‌های هسته را ثبت می‌کند، `SystemPresets.core` را (شامل زمان‌سنج‌ها، هوش مصنوعی اختیاری، حرکت، برخورد، هل دادن، انیمیشن کاشی، میان‌یابی (tween) و ذرات با ترتیبی تاییدشده) اضافه می‌کند، `world.random` را مقداردهی اولیه (seed) می‌کند و با `fixedStep`، فارغ از نرخ فریم، شبیه‌سازی را در گام‌های کامل پیش می‌برد. متدهای `game.pause()`، `resume()` و `stop()` دقیقاً همان کاری را می‌کنند که از نامشان پیداست؛ و `game.world` همان جهان (World) بازی است.

## مؤلفه‌ها (Components)

```dart
final id = world.spawn();
world.setComponent(id, Position(1, 2));    // اگر موجودیت از بین رفته باشد خطا (throw) می‌دهد
world.getComponent<Position>(id);          // Position? (در صورت نبودن null)
world.hasComponent<Position>(id);
world.removeComponent<Position>(id);
world.componentsOf<Position>();            // کل مجموعه، مناسب برای حلقه‌ها
```

متد `storeOf` حذف شده است؛ به‌جای آن از `componentsOf` استفاده کنید (ببینید: [راهنمای مهاجرت](../migrating-from-storeof.md)).

## ساخت موجودیت‌ها

```dart
final a = world.spawnWith([Position(10, 20), Velocity(5, 0)]);
final b = world.spawnAt(3, 4);
final c = world.entity().at(10, 20).add(Collider(8)).build();   // یک EntityRef

world.addTag(a, 'enemy');
world.withTag('enemy');                    // همهٔ موجودیت‌های دارای برچسب "enemy"
```

متد `spawnWith` به‌صورت همه‌یاهیچ (all-or-nothing) عمل می‌کند: یک مؤلفهٔ ثبت‌نشده پیش از ایجاد هر موجودیتی خطا پرتاب می‌کند. متد `build()` یک `EntityRef` برمی‌گرداند که یک دستهٔ (handle) متصل به جهان است و عملیات آن بررسی می‌کنند که موجودیت همچنان همان موجودیت قبلی باشد (زیرا شناسه‌ها بازیافت می‌شوند).

## یافتن موجودیت‌ها

```dart
for (final (id, pos) in world.query<Position>()) { /* ... */ }
for (final (id, pos, vel) in world.query2<Position, Velocity>()) {
  pos.x += vel.x * dt;
}
```

پرس‌وجوها (Queryها) تنبل (lazy) هستند و مستقیماً از مجموعه‌های مؤلفه می‌خوانند. درون حلقه موجودیت‌ها را نابود نکنید و مؤلفه‌ای که رویش حلقه می‌زنید را اضافه یا حذف نکنید: ترتیب مجموعه به هم می‌ریزد. در ساخت‌های debug یک `assert` به شما هشدار می‌دهد؛ راه‌حل در بخش بعدی آمده است.

## اعمال تغییرات هنگام پیمایش حلقه

```dart
for (final (id, health) in world.query<Health>()) {
  if (health.current <= 0) world.commands.destroy(id);
}
// پس از پایان سیستم (و بین سیستم‌ها) اعمال می‌شود
```

شیء `world.commands` عملیات `set`، `remove` و `destroy` (و یک `spawn` فوری) را در صف می‌گذارد. تغییری که برای موجودیتی صف‌بندی شده اما تا زمان اجرا از بین رفته باشد نادیده گرفته می‌شود، حتی اگر شناسهٔ آن دوباره استفاده شده باشد.

## تعریف سیستم‌ها در یک خط

```dart
world.addSystemFn('spin', (world, dt) {
  for (final (_, r) in world.query<Rotation>()) {
    r.angle += dt;
  }
});

world.addSystem(SystemGroup('combat', [DamageSystem(), DeathSystem()]));
world.addSystemFn('hud', updateHud, phase: SystemPhase.late);
world.setSystemEnabled('combat', false);   // نادیده گرفته می‌شود، ولی جایگاهش را حفظ می‌کند
world.validateSystemOrder();               // وقتی همهٔ شرط‌های after برقرار باشند [] برمی‌گرداند
```

فازها به ترتیب `prePhysics`، `physics` (پیش‌فرض)، `postPhysics` و `late` اجرا می‌شوند؛ درون هر فاز، ترتیب اجرا همان ترتیب ثبت است. فراخوانی `addSystem(system, after: ['movement'])` یک وابستگی ثبت می‌کند که `validateSystemOrder` آن را بررسی می‌کند. هیچ‌چیز پشت سر شما به‌طور خودکار جابه‌جا نمی‌شود.

## زمان و تصادفی‌سازی

```dart
world.after(2.0, () => spawnBoss());       // ثانیه‌های شبیه‌سازی‌شده، نه ساعت دیواری
final tick = world.every(0.5, spawnCoin);
tick.cancel();

world.random.nextInt(6);                   // دانه‌دار (seeded)، تکرارپذیر، قابل اسنپ‌شات
final w = World(width: 800, height: 600, seed: 42);
```

متدهای `after` و `every` از closureها استفاده می‌کنند، بنابراین ذخیره نمی‌شوند. برای زمان‌سنجی که باید از ذخیره/بارگذاری (save/load) جان سالم به در ببرد، یک مؤلفهٔ `CountdownTimer` روی موجودیت قرار دهید، `CountdownTimerSystem` را اضافه کنید و به رویداد `CountdownTimerFired` گوش دهید.

## ذخیره، بررسی و بازرسی

```dart
final data = world.save();                 // JSON ساده، شامل جریان تصادفی
world.load(data);                          // شناسه‌ها، مؤلفه‌ها و تیک را بازیابی می‌کند

world.checkPatch(patch);                   // خطاها را با مسیرشان برمی‌گرداند، چیزی اعمال نمی‌کند
world.applyPatch(patch, strict: true);     // همه‌یاهیچ
print(world.debug());                      // خلاصهٔ یک‌صفحه‌ای
```

## آزمایش بازی

```dart
final t = GameTester(width: 100, height: 100, seed: 1);
final ball = t.world.spawnWith([Position(0, 0), Velocity(60, 0)]);
t.advance(1);                                  // یک ثانیهٔ شبیه‌سازی‌شده
expect(t.component<Position>(ball).x, closeTo(60, 1));
expectGolden('test/golden/ball.json', t.snapshotText());
```

از `import 'package:zarvan_core/zarvan_core_testing.dart'` استفاده کنید. متد `tickUntil` منتظر برقراری یک شرط می‌ماند و به‌جای قفل شدن با `world.debug()` شکست می‌خورد؛ `expectGolden` فایل golden ناموجود را می‌سازد و با `UPDATE_GOLDENS=1` آن را تازه‌سازی می‌کند.

## آنچه عامل‌ها می‌توانند صدا بزنند و آنچه در کد می‌ماند

API عامل مجموعه‌ای از عملیات‌هاست (ببینید: [مرجع عملیات](../reference/operations.md)). امکانات راحتیِ این صفحه بیشتر پوشش‌های (sugar) درون‌فرایند روی همان مؤلفه‌های ثبت‌شده هستند، بنابراین عمداً به‌صورت عملیات ارائه نشده‌اند:

| API در کد | مسیر عامل |
|---|---|
| `spawnWith`، `entity()`، `spawnAt`، `EntityRef` | `level.add_entity` (فایل‌ها) یا `world.build` (یک جهان sandbox)؛ همان JSON مؤلفه‌ها |
| `query`، `query2`، `query3` | `world.query` (بر اساس نام مؤلفه و مقادیر فیلدها) |
| برچسب‌ها (tags)، `CountdownTimer` | مؤلفه‌های معمولی: `level.set_field`، `world.patch` |
| `save` / `load` | `world.snapshot` یک جهان sandbox را می‌خواند؛ جهان‌های sandbox یک‌بارمصرف هستند |
| `checkPatch`، `applyPatch` سخت‌گیرانه | `world.patch` همراه با `dryRun` / `strict` |
| `commands`، رویدادها، سیستم‌ها، فازها، `after`/`every`، `GameBuilder` | کدی که بازی را اجرا می‌کند، نه داده‌ای که عامل ویرایش کند |
| `world.describe()` | عملیات `world.describe` (همان داده) |
| `world.find`، `Name`، `PrefabRef`، `Level.loadInto(prefabs:, defaults:)` | مؤلفه‌های معمولی و گزینه‌های مرحله: `name` در JSON مرحله، `prefabRef` از طریق `level.set_field` / `world.patch` |
| `setBehavior`، `runTree`، `Steer`، `StateMachineBuilder`، `registerCondition` | کدی که رفتار را تعریف می‌کند؛ داده‌ای که به آن اشاره می‌کنند (`aiState`، درخت‌ها به‌صورت JSON) قابل ویرایش است |
| `SessionRecorder` / `SessionReplayer`، `InputDriver`، `LevelScene` | کدی که بازی را اجرا یا تست می‌کند |
| `validateSystemOrder`، `debug()` | به کد بازی شما نیاز دارد، پس در تست با `GameTester` (`zarvan_core_testing`) بررسی‌اش کنید؛ `zarvan project doctor` محتوا و اتصال وابستگی‌ها را بررسی می‌کند |

## ایمپورت‌های کوچک‌تر

بستهٔ `package:zarvan_core/zarvan_core_essentials.dart` فقط مجموعهٔ پرکاربرد روزانه (جهان، مؤلفه‌ها، مراحل، prefabها، رویدادها، پرس‌وجوها، `GameBuilder`) را اکسپورت می‌کند تا تکمیل خودکار (autocomplete) خوانا بماند. این‌ها دقیقاً همان نوع‌های barrel اصلی هستند، پس آزادانه می‌توانید ترکیبشان کنید.
