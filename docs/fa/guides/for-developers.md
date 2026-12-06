---
title: "برای توسعه‌دهندگان"
description: "مدل ذهنی، مرز یک‌سویهٔ بسته‌ها، نمونهٔ کامل شبیه‌سازی بی‌صفحه و آزمون با GameBuilder و دستورات اعتبارسنجی موتور با Dart."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">توسعه‌دهندگان DART · شبیه‌سازی DART خالص · گراف یک‌سویه</p>

# برای توسعه‌دهندگان

شما روی زروان (ZARVAN) کد گیم‌پلی Dart می‌نویسید یا مستقیماً روی بسته‌های موتور کار می‌کنید. این راهنما مدل ذهنی ECS، مرز بسته‌ها، یک مثال کامل شبیه‌سازی بی‌صفحه به همراه تست، و حلقهٔ اعتبارسنجی مونوریپو را پوشش می‌دهد.
</div>

## مدل ذهنی در یک دقیقه

- یک **`World`** نگه‌دارندهٔ **موجودیت‌ها** (شناسه‌های `EntityId` عددی صحیح)، **مؤلفه‌ها (Components)** (کلاس‌های دادهٔ ساده و تغییرپذیر در مخزن‌های sparse-set از نوع `ComponentStore<T>`) و **سیستم‌ها** (قوانین کوچکی که به ترتیب قطعیِ فاز و ثبت اجرا می‌شوند) است.
- سیستم‌ها از طریق مؤلفه‌ها و **`EventBus`** با هم ارتباط می‌گیرند و هرگز مستقیماً یکدیگر را صدا نمی‌زنند.
- شبیه‌سازی از ارائه جداست: `zarvan_core` و `zarvan_physics` Dart خالص هستند؛ `zarvan_rendering` جهان را رسم می‌کند و `zarvan_flutter` چرخهٔ بازی، ورودی، صدا و سرویس‌های پلتفرم را فراهم می‌کند.
- هر شبیه‌سازی با `dt` مشخص، `world.random` (`WorldRandom`) بذرگذاری‌شده و ترتیب صریح `world.systemOrder` اجرا می‌شود — هیچ خواندن ساعت واقعی (wall-clock) درون قوانین شبیه‌سازی مجاز نیست.

بخوانید: [مفهوم](../concepts/concept.md) ← [معماری](../concepts/architecture.md) ← [ECS](../concepts/ecs.md) ← [نوشتن بازی با کد کمتر](../concepts/authoring.md).

## راهنمای مرز بسته‌ها

وابستگی‌ها در یک **گراف جهت‌دار بی‌دور یک‌سویه (DAG)** جریان دارند — برای لبه‌های دقیق، [بسته‌ها](../packages.md) و `pubspec.yaml` هر بسته را ببینید:

```mermaid
flowchart LR
    core[zarvan_core<br/>ECS + data libraries] --> physics[zarvan_physics]
    core --> rendering[zarvan_rendering]
    physics --> rendering
    core --> flutter[zarvan_flutter]
    physics --> flutter
    rendering --> flutter
    core --> gameplay[zarvan_gameplay]
    physics --> gameplay
    rendering --> gameplay
    flutter --> gameplay
    core --> tools[zarvan_tools]
    physics --> tools
    flutter --> studio[zarvan_studio]
    gameplay --> studio
    ads[zarvan_ads]
    eye[zarvan_analytics]
```

| لایه | بسته‌ها | قانون مرزی |
|---|---|---|
| داده و فیزیک موتور | `zarvan_core`، `zarvan_physics` | شبیه‌سازی قطعی، دادهٔ جهان، برخورد و حرکت عمومی؛ بدون وابستگی Flutter. |
| رندرینگ و پوسته | `zarvan_rendering`، `zarvan_flutter` | رندر مشترک در Rendering؛ چرخهٔ بازی و صحنه، ورودی، صدا و سرویس‌های پلتفرم در پوسته. |
| ویژگی‌های بازی | `zarvan_gameplay` | کتابخانه‌های پلتفرمر، استراتژی، Idle، آزمون، معمای کارخانه و دستاورد، همراه سیستم‌ها و سازگارکننده‌های مختص هر ژانر. |
| ابزارها و Studio | `zarvan_tools`، `zarvan_studio` | CLI و ابزارهای عامل از عملیات مشترک استفاده می‌کنند؛ Studio لایه‌ها را برای تألیف پروژه ترکیب می‌کند. |
| سرویس‌های اختیاری | `zarvan_ads`، `zarvan_analytics` | یکپارچه‌سازی تبلیغ و تحلیل‌گر اختیاری است. |

!!! warning
    همیشه کتابخانه‌های عمومی بسته‌ها (`package:zarvan_core/zarvan_core.dart`، `package:zarvan_core/zarvan_core_testing.dart` و غیره) را ایمپورت کنید. هر چیزی زیر `lib/src/` جزئیات پیاده‌سازی داخلی برای مصرف‌کنندگان است.

## مثال کامل شبیه‌سازی بی‌صفحه و آزمون

مثال زیر از `GameBuilder.create` (`package:zarvan_core/zarvan_core.dart`) و `GameTester` (`package:zarvan_core/zarvan_core_testing.dart`) استفاده می‌کند تا یک مؤلفهٔ سفارشیِ قابل سریال‌سازی `Energy` تعریف کند، آن را در یک `System` قطعی به‌روزرسانی کند، با گام زمانی ثابت شبیه‌سازی را پیش ببرد، خروجی `World.toJson()` را بررسی کند و رفتار را بدون هیچ وابستگی به Flutter در `dart test` بیازماید:

```dart
import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/zarvan_core_testing.dart';

/// مؤلفهٔ سفارشی: دادهٔ ساده همراه با سریال‌سازی JSON برای ذخیره و patch.
class Energy {
  double amount;
  Energy(this.amount);

  Map<String, dynamic> toJson() => {'amount': amount};

  factory Energy.fromJson(Map<String, dynamic> json) {
    final amount = (json['amount'] as num).toDouble();
    if (!amount.isFinite || amount < 0) {
      throw FormatException('Energy must be finite and non-negative.');
    }
    return Energy(amount);
  }
}

/// طرح‌وارهٔ اختیاری تا Studio و `zarvan lint` بتوانند Energy را بررسی و اعتبارسنجی کنند.
const energySchema = ComponentSchema('energy', [
  FieldSchema('amount', FieldType.double, min: 0, required: true),
]);

void registerEnergy(World world) {
  world.components.register<Energy>(
    'energy',
    (energy) => energy.toJson(),
    Energy.fromJson,
    schema: energySchema,
  );
}

/// سیستم سفارشی: انرژی را در طول زمان شبیه‌سازی با `world.query2` مصرف می‌کند.
class EnergyDrainSystem implements System {
  @override
  String get name => 'energyDrain';

  @override
  void update(World world, double dt) {
    for (final (id, _, energy) in world.query2<Position, Energy>()) {
      final next = energy.amount - dt * 2.0;
      energy.amount = next < 0 ? 0 : next;
      if (energy.amount == 0) {
        // تغییرات ساختاری را به‌جای تغییر وسط حلقهٔ query، در world.commands صف کنید.
        world.commands.remove<Velocity>(id);
      }
    }
  }
}

void main() {
  test('GameBuilder steps custom system and serializes World.toJson()', () {
    // ۱. راه‌اندازی تک‌فراخوانی شبیه‌سازی بی‌صفحه با گام ثابت ۶۰ هرتز.
    final game = GameBuilder.create(
      width: 320,
      height: 240,
      seed: 42,
      fixedStep: 1 / 60,
      register: [registerEnergy],
    );
    game.world.addSystem(EnergyDrainSystem(), phase: SystemPhase.postPhysics);

    // ۲. ایجاد موجودیت (سازنده‌های Position و Velocity غیر-const هستند).
    final runner = game.spawn([
      Position(10, 20),
      Velocity(60, 0),
      Energy(1.0),
    ]);

    // ۳. پیشبرد ۰٫۵ ثانیه (۳۰ گام ثابت ۱/۶۰ ثانیه‌ای).
    final steps = game.update(0.5);
    expect(steps, 30);

    // موقعیت به اندازهٔ 60 * 0.5 = 30 واحد حرکت کرده؛ انرژی به ۰ رسیده و Velocity حذف شده است.
    expect(game.world.getComponent<Position>(runner)!.x, closeTo(40, 1e-6));
    expect(game.world.getComponent<Energy>(runner)!.amount, closeTo(0, 1e-6));
    expect(game.world.hasComponent<Velocity>(runner), isFalse);

    // ۴. اسنپ‌شات کامل جهان به صورت JSON ساده.
    final snapshot = game.world.toJson();
    expect(snapshot['tick'], 30);
    final entities = snapshot['entities'] as List;
    expect(entities.single['components']['energy'], {'amount': 0.0});

    game.stop();
  });

  test('GameTester drives the same world deterministically', () {
    final tester = GameTester(
      width: 320,
      height: 240,
      seed: 42,
      register: [registerEnergy],
    );
    tester.world.addSystem(EnergyDrainSystem(), phase: SystemPhase.postPhysics);

    final runner = tester.world.spawnWith([
      Position(10, 20),
      Velocity(60, 0),
      Energy(1.0),
    ]);

    tester.advance(0.25);
    expect(tester.component<Energy>(runner).amount, closeTo(0.5, 1e-6));
    tester.expectHas<Velocity>(runner);

    tester.tickUntil(() => tester.component<Energy>(runner).amount == 0);
    tester.expectMissing<Velocity>(runner);
  });
}
```

!!! tip
    اگر به‌جای `GameBuilder.create(...)` مستقیماً یک `World(...)` می‌سازید، پیش از ایجاد موجودیت‌ها با مؤلفه‌های پیش‌فرض یا بارگذاری مراحل، `registerCoreComponents(world)` را صدا بزنید.

## الگوهای روزمره

| می‌خواهم… | مطالعه کنید |
|---|---|
| نوع جدیدی از داده به موجودیت‌ها اضافه کنم | [مؤلفه و سیستم سفارشی](../examples/custom-component-system.md)، [ECS](../concepts/ecs.md) |
| قانونی اضافه کنم که در هر تیک اجرا شود | [ECS](../concepts/ecs.md) (ترتیب سیستم‌ها و `SystemPhase`) |
| به رخدادی که اتفاق افتاده واکنش نشان دهم | [رویدادها](../reference/events.md) |
| کاری کنم یک NPC تصمیم‌گیری کند | [درخت‌های هوش مصنوعی و ماشین‌های حالت](../concepts/ai.md)، [رفتار (Behavior) سفارشی](../examples/custom-behavior.md) |
| ذخیره و بارگذاری کنم | [ذخیره / بارگذاری](../examples/save-load.md) |
| بدون رابط گرافیکی (headless) آزمون بنویسم | `GameTester` در [نوشتن بازی با کد کمتر](../concepts/authoring.md) |
| بازی را شبکه‌ای کنم | [شبکه](../concepts/networking.md) |
| کارایی را بهینه کنم | [کارایی](../concepts/performance.md) |
| نبود قطعیت (nondeterminism) را عیب‌یابی کنم | [اشکال‌زدایی بازپخش قطعی](../examples/debug-deterministic-replay.md) |
| یک عملیات قابل دسترس برای عامل به موتور اضافه کنم | [گسترش رجیستری عملیات](extending-operations.md) |

## کار روی خود موتور

در ریشهٔ مخزن فایل `pubspec.yaml` وجود ندارد — ابزارهای Dart و Flutter را همیشه درون دایرکتوری هر بستهٔ درگیر و بسته‌های وابستهٔ پایینی آن اجرا کنید:

```bash
git clone https://github.com/arashrasoulzadeh/zarvan.git && cd zarvan

# بسته‌های Dart خالص (Dart ^3.9.0)
for pkg in zarvan_core zarvan_physics zarvan_tools zarvan_analytics; do
  (cd packages/$pkg && dart analyze --fatal-infos && dart test) || exit 1
done

# بسته‌های Flutter دارای دایرکتوری test/ (Dart ^3.9.0، و ^3.10.8 برای zarvan_studio)
for pkg in zarvan_rendering zarvan_flutter zarvan_gameplay zarvan_ads zarvan_studio; do
  (cd packages/$pkg && flutter analyze --fatal-infos && flutter test) || exit 1
done

# بسته‌های Flutter بدون دایرکتوری test/ (فقط analyze)
```

برای ماتریس کامل اعتبارسنجی، تنظیمات محلی `pubspec_overrides.yaml` و بنچمارک‌ها، [CONTRIBUTING](../../../CONTRIBUTING.md) را بخوانید. هنگام نوشتن بازی از خروجی‌های عمومی کتابخانه استفاده کنید، نه از ایمپورت‌های داخلی `lib/src/`.

قوانینی که حتماً باید رعایت شوند:

- یک مؤلفهٔ جدید باید با `world.components.register<T>(...)` ثبت شود (و در صورت نیاز `ComponentSchema` داشته باشد)، وگرنه در `World.toJson()` سریال‌سازی نخواهد شد و در `zarvan lint` / Studio اعتبارسنجی نمی‌شود.
- منطق مشترک در یک فایل مشترک قرار می‌گیرد (هرگز منطق فیزیک یا سریال‌سازی تکراری در چند بسته ننویسید).
- هر نماد عمومی باید نظر مستندسازی (doc comment) داشته باشد که *چرایی* را توضیح دهد و هر رفتار باید آزمون داشته باشد.
- قطعیت شبیه‌سازی را حفظ کنید: گام زمانی ثابت، `world.random` (هرگز `Random` بدون بذر از `dart:math` استفاده نکنید) و ترتیب صریح سیستم‌ها (`World.validateSystemOrder()`).

[CONTRIBUTING](https://github.com/arashrasoulzadeh/zarvan/blob/main/CONTRIBUTING.md) و [کار روی مستندات](../contributing-docs.md) را ببینید. تصمیم‌های طراحی در قالب [ADRها](../adr/0001-hand-written-component-schemas.md) ثبت شده‌اند.

## گام‌های بعدی

- تسلط خود بر ECS را با [ECS](../concepts/ecs.md) و [مؤلفه و سیستم سفارشی](../examples/custom-component-system.md) عمیق‌تر کنید.
- همهٔ ۹ بسته و URI ایمپورت عمومی آن‌ها را در [مرجع API](../api-reference.md) ببینید.
- در حال مهاجرت کد قدیمی هستید؟ [مهاجرت از `World.storeOf`](../migrating-from-storeof.md) را بخوانید.
