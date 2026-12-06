---
title: zarvan_core
description: هستهٔ خالص Dart موتور بازی زروان (ZARVAN) شامل ECS، فیزیک، هوش مصنوعی، محتوا، قوانین ژانر و رجیستری عملیات.
---

# zarvan_core

عملیات تولید و ویرایش پروژه شامل ویرایش‌های ساختاریافتهٔ مرحله (Level)، گراف، انیمیشن، بومی‌سازی و سایر دامنه‌ها، به علاوهٔ عملیات عمومی فایل پروژه برای کد/پیکربندی سفارشی UTF-8 و دارایی‌های باینری base64 است. عملیات نوشتن و حذف عمومی پیش‌نمایش diff ارائه می‌دهند، نیازمند تأیید هستند و قابلیت بازگشت (undo) دارند. [مرکز عامل‌ها](../agents.md) و [مرجع عملیات](../reference/operations.md) را ببینید.

**زمان اجرا:** Dart خالص، بدون Flutter · **مخاطب:** توسعه‌دهندگان، عامل‌ها · **وابسته به:** ندارد (Dart خالص)

خود موتور اصلی. هر چیزی که رسم گرافیکی، ورودی یا صدا نباشد اینجا قرار دارد تا یک شبیه‌سازی بتواند به‌صورت بی‌صفحه (headless) در CI، در CLI یا تحت کنترل یک عامل اجرا شود.

## محتویات داخلی

| بخش (`lib/src/`) | آنچه در اختیارتان می‌گذارد |
|---|---|
| `ecs` | `World`، موجودیت‌ها، `ComponentStore`، سیستم‌ها، رجیستری مؤلفه‌ها، تصادفی قطعی (deterministic random)، ضبط بازپخش، `WorldView` و `Behavior`. |
| `world` | داده‌های مشترک `Position`، `Velocity`، `Collider`، `Pushable` و `TileMap`. رفتارهای فیزیک در بستهٔ [`zarvan_physics`](zarvan_physics.md) هستند. |
| `ai` | درخت‌های رفتار (behavior trees)، ماشین‌های حالت، هدایت (steering)، فرار، شنوایی، کمک‌کننده‌های مسیریابی. |
| `content` | زبان توصیف محتوا (`Level`)، دیالوگ، سینماتیک، موجودی (inventory)، کلیپ‌های انیمیشن، مخازن کلید-مقدار، جدول رشته‌های بومی‌سازی‌شده (`StringTable`). |
| `turn` | قوانین استراتژی نوبتی: ساعت نوبت، دستورها، ناوبری شبکه‌ای، مبارزه، مه‌جنگ (fog of war). |
| `idle` | قوانین idle/افزایشی: اقتصاد، پرستیژ، پیشرفت آفلاین، `BigNumber`، شبیه‌ساز تعادل. |
| `quiz` | قوانین آزمون: بانک سؤال، کارخانهٔ سؤال، حالت‌ها، امتیازدهی، پیشرفت، شبیه‌سازی. |
| `ui` | داده‌های دکمه و آزمون برخورد (hit-test) مستقل از رندرر. |
| `graph` | مدل گراف گره‌ها، اعتبارسنج، و کامپایلر به درخت‌های رفتار و دیالوگ. |
| `command` | مدل دستور ویرایش با قابلیت بازگشت که Studio و API به اشتراک می‌گذارند ([ADR 0002](../adr/0002-command-model-in-engine-core.md)). |
| `ops` | رجیستری عملیات: هر عملیات به‌عنوان دستور CLI، ابزار MCP، مسیر REST و متد JSON-RPC. |
| `net` | پایه‌های شبکه و lockstep. |
| `distribution` | مانیفست‌های انتشار. |
| `validation`، `testing`، `io` | اعتبارسنجی محتوا، کمک‌کننده‌های تست، ورودی/خروجی مبتنی بر فایل. |

## نقاط ورود (Entry points)

کدهای مربوط به ژانرها و پلتفرم‌ها در کتابخانه‌های جداگانه تفکیک شده‌اند تا یک بازی فقط آنچه را استفاده می‌کند import نماید:

| Import | آنچه در اختیارتان می‌گذارد |
|---|---|
| `package:zarvan_core/zarvan_core.dart` | موتور عمومی. |
| `zarvan_core_essentials.dart` | سطح API کوچک‌تر برای ابزارها. |
| `zarvan_core_idle.dart` | قوانین idle (همچنین توسط `zarvan_gameplay` بازصادرات می‌شود). |
| `zarvan_core_quiz.dart` | قوانین آزمون (همچنین توسط `zarvan_gameplay` بازصادرات می‌شود). |
| `zarvan_core_ops.dart` | رجیستری عملیات. |
| `zarvan_core_io.dart`، `zarvan_core_web.dart` | ورودی/خروجی مخصوص پلتفرم. |
| `zarvan_core_testing.dart` | کمک‌کننده‌های تست. |

## مثال سریع

```dart
final world = World(width: 800, height: 480);
registerCoreComponents(world); // Position, Velocity, Collider, AIState, TileMap
// Install MovementSystem from zarvan_physics when physics behavior is needed.
world.step(1 / 60);

final snapshot = world.toJson();   // full state as JSON
world.applyPatch(patch);           // an agent edits state through a patch
```

## رابط برنامه‌نویسی سمت عامل

سه بخش از یکپارچه‌سازی عامل پشتیبانی می‌کنند: محتوا به‌عنوان داده (`Level`)، وضعیت JSON (`World.toJson()` / `applyPatch()`)، و رابط مشارکتی `WorldView` + `Behavior`. رفتارهای (Behaviors) قابل‌اعتماد Dart از نظر امنیتی ایزوله نیستند. [API عامل](../concepts/agent-api.md) و [ECS](../concepts/ecs.md) را ببینید.

## نصب

هنوز در pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابسته شوید، همان‌طور که `zarvan create` پروژه‌های تولیدشده را متصل می‌کند:

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
```

## پیوندها

- [سورس و README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_core)
- [تاریخچهٔ تغییرات (Changelog)](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_core/CHANGELOG.md)
- [مرجع API تولیدشده](https://meetarash.ir/zarvan/api/zarvan_core/)
- [همهٔ بسته‌ها](../packages.md)
