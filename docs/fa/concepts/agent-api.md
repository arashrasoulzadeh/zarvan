---
title: "رابط برنامه‌نویسی عاملمحور: Behavior + WorldView + AISystem"
description: رابط همکارانهٔ جداسازی مشاهده از کنش برای هدایت موجودیت‌ها توسط عامل‌های زمان اجرا (ماشین‌های وضعیت، قوانین گشت‌زنی یا LLMها) در حین شبیه‌سازی.
---

# رابط برنامه‌نویسی عاملمحور: `Behavior` + `WorldView` + `AISystem`

این بخش، دومین ستون دوستدار عامل هوش مصنوعی در موتور (در کنار [content-as-data.md](content-as-data.md)) است: رابطی برای آنکه یک عامل/NPC زمان اجرا بتواند *در طول شبیه‌سازی یک موجودیت را هدایت کند* — چه آن عامل یک ماشین وضعیت دست‌نویس باشد، چه یک هوش مصنوعی گشت‌زنی مبتنی بر قاعده، و چه یک تصمیم‌گیرندهٔ متکی به LLM — با استفاده از جداسازی همکارانه میان مشاهده و کنش. این رابط یک مرز امنیتی برای کد Dart غیرقابل‌اعتماد نیست.

## چرا مشاهده را از کنش جدا می‌کنیم

یک رفتار (Behavior) که بتواند آزادانه `World` را تغییر دهد، ممکن است بر اثر یک باگ یا فراخوانی نادرست ابزار LLM، ناوردهایی (invariants) را که سیستم دیگری به آن‌ها وابسته است بشکند (مثلاً موجودیتی را به بیرون از نقشه ببرد، مؤلفه‌ای را که سیستم دیگری بدون شرط می‌خواند حذف کند و مواردی از این دست). الگوی مورد نظر این است که یک `WorldView` بررسی شود و سپس یک `Action` برگردانده شود تا `AISystem` آن را اعمال کند. یک رفتار سفارشی Dart به‌عنوان کد مورد اعتماد در نظر گرفته می‌شود: `WorldView.world` خود `World` زیرین را در دسترس می‌گذارد و کوئری‌های مؤلفه می‌توانند اشیاء تغییرپذیر (mutable) برگردانند. با این رابط به‌عنوان ایزوله‌سازی فرآیند برخورد نکنید و کد دلخواه غیرقابل‌اعتماد را در آن اجرا نکنید.

```
Behavior.decide(WorldView, EntityId self) -> Action
                                                 |
                                                 v
                                    AISystem: action.apply(world)
```

## `WorldView`: کوئری‌های مشاهده

در مسیر `packages/zarvan_core/lib/src/ecs/world_view.dart` قرار دارد. یک `World` را در بر می‌گیرد و توابع کمکی کوئری را ارائه می‌دهد. مؤلفه‌های بازگشتی لزوماً تغییرناپذیر (immutable) نیستند:

```dart
class MyBehavior implements Behavior {
  @override
  Action decide(WorldView view, EntityId self) {
    final myPos = view.component<Position>(self);
    if (myPos == null) return const NoOpAction();

    for (final other in view.entitiesWith<Position>()) {
      if (other == self) continue;
      // بررسی سایر موجودیت‌ها؛ مؤلفه‌های آن‌ها را اینجا تغییر ندهید.
    }

    return const NoOpAction();
  }
}
```

کوئری‌های پرکاربرد: `component<T>(id)`، `hasComponent<T>(id)`، `entitiesWith<T>()`، `entitiesWithAll<A, B>()` و یک تابع کمکی برای نزدیک‌ترین موجودیت — فهرست کامل را در `world_view.dart` یا بخش agent-API در `packages/zarvan_core/README.md` ببینید.

## `Action`: مسیر درست برای ایجاد تغییر

```dart
abstract class Action {
  void apply(World world);
}
```

موتور کنش‌های عمومی آماده (مانند `NoOpAction` و `SetVelocityAction` در `packages/zarvan_core/lib/src/ai/set_velocity_action.dart`) را در کنار هر کنشی که بازی شما تعریف می‌کند ارائه می‌دهد — ساخت یک زیرکلاس `Action` مخصوص بازی، روش گسترش این سازوکار بدون نیاز به آگاهی موتور از منطق دامنهٔ شماست:

```dart
class StopAction implements Action {
  StopAction(this.target);
  final EntityId target;

  @override
  void apply(World world) {
    final velocity = world.getComponent<Velocity>(target);
    if (velocity == null) return;
    velocity.x = 0;
    velocity.y = 0;
  }
}
```

## `Behavior` + `BehaviorRegistry`

```dart
abstract class Behavior {
  Action decide(WorldView view, EntityId self);
}
```

رفتارها منطق دارند (closureها، ماشین‌های وضعیت) و بنابراین — برخلاف مؤلفه‌های صرفاً داده‌ای — به‌جای جاسازی در JSON، با یک شناسهٔ رشته‌ای ثبت می‌شوند و `AIState.behaviorId` به آن شناسه ارجاع می‌دهد:

```dart
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  final world = World(width: 320, height: 240);
  registerCoreComponents(world);

  final behaviors = BehaviorRegistry();
  behaviors.registerFn('idle', (view, self) => const NoOpAction());
  world.addSystem(AISystem(behaviors));

  final entity = world.spawn();
  world.setComponent(entity, AIState('idle'));
  world.step(1 / 60);
}
```

`AIState.memory` یک تختهٔ اشتراک‌گذاری (blackboard) آزاد و قابل سریال‌سازی به JSON است (مثلاً برای اندیس نقطهٔ مسیر یا تایمر زمان انتظار) که یک رفتار می‌تواند وضعیت را بین گام‌های شبیه‌سازی (تیک‌ها) بدون نیاز به نوع مؤلفهٔ اختصاصی در آن نگه دارد — به‌عنوان یک قرارداد مستند برای رفتارهای مورد اعتماد، آن را مستقیماً روی `AIState` ای که از طریق `view.component<AIState>(self)` در `decide` می‌خوانید تغییر دهید. سایر تغییرات مؤلفه‌ها باید از طریق کنش‌ها بیان شوند.

## `AISystem`

در هر تیک یک بار برای هر موجودیت دارای برچسب `AIState` اجرا می‌شود: `behaviorId` آن را از طریق رجیستری پیدا می‌کند، `decide` را صدا می‌زند و `Action` بازگشتی را اعمال می‌کند. در هر تیک یک `WorldView` می‌سازد و سپس هر رفتار را به‌ترتیب فراخوانی و اعمال می‌کند. این یک نمای زنده است، نه یک اسنپ‌شات تغییرناپذیر: کنش‌های قبلی می‌توانند بر مشاهدات بعدی اثر بگذارند. `AISystem` به‌صورت مستقل پیاده‌سازی‌های دلخواه و سفارشی `Action.apply` را اعتبارسنجی نمی‌کند.

## رفتارهای آماده در `zarvan_gameplay`

`PatrolBehavior`، `FollowBehavior`، `AvoidanceBehavior` و `PathFollowBehavior` (`packages/zarvan_gameplay/lib/src/ai/`) پیاده‌سازی‌های واقعی `Behavior` برای هوش مصنوعی رایج دشمنان هستند — یکی از آن‌ها را به‌عنوان نمونهٔ عملی برای نوشتن رفتار خودتان بخوانید.

## همچنین ببینید

- [ecs.md](ecs.md) — سازوکار `World`/`ComponentStore`/`System` در زیرساخت همهٔ این‌ها.
- [content-as-data.md](content-as-data.md) — مسیر خواندن/نوشتن دیگر (پچ کردن از بیرون شبیه‌سازی، در برابر تصمیم‌گیری در حین آن).
- [examples/custom-behavior.md](../examples/custom-behavior.md) — یک نمونهٔ عملی متمرکز و حداقلی.
- بخش «The agent-facing API» در [`packages/zarvan_core/README.md`](../../../packages/zarvan_core/README.md).

## دو درگاه، یک ایده: بی‌درنگ و نوبتی

اصل همکارانه — *عامل پیشنهاد می‌دهد، موتور اعمال می‌کند* — دو شکل در این موتور دارد:

| | بی‌درنگ (پلتفرمر) | نوبتی (استراتژی) |
|---|---|---|
| نوع عامل | `Behavior` | `TurnAI` (یا هر برنامهٔ بیرونی) |
| می‌خواند | `WorldView` (مشاهدهٔ زنده) | اسنپ‌شات `World.toJson()`، یا مخازن نوع‌دار |
| پیشنهاد می‌دهد | یک `Action` بازگشتی از `decide` | فرمان‌های `Order` ارسال‌شده به `submitOrder` |
| اعمال می‌شود توسط | `AISystem` | `OrderSystem` |
| رد می‌شود وقتی | پیاده‌سازی کنش آن را رد کند | نوبت آن تیم نباشد، بازی تمام شده باشد، یا فرمان غیرمجاز باشد |
| آهنگ اجرا | در هر تیک | یک بار در هر نوبت تیم |

برای عامل‌های بیرونی غیرقابل‌اعتماد، یک پروتکل اعتبارسنجی‌شده با مشاهدات فیلترشده ارائه دهید، نه جهان Dart تغییرپذیر را. `TurnAI.playTurn` شیء `World` را دریافت می‌کند و آن هم کد مورد اعتماد است؛ استراتژی‌های داخلی به‌طور قراردادی از قوانین فرمان و مه جنگ (fog) پیروی می‌کنند.

برای یک عامل نوبتی کامل که فقط JSON را می‌بیند، [آموزش ۳](../tutorials/03-agent-driven-game.md) را ببینید؛ و برای یک حریف دست‌نویس، [دستورالعمل TurnAI سفارشی](../examples/custom-turn-ai.md) را مطالعه کنید.

## مشاهدهٔ فیلترشده

عملیات `world.snapshot` انتخابگرهای اختیاری `components` و `region` را
می‌پذیرد. نمونهٔ درخواست در یک نشست سرور پایدار

```json
{"worldId":"WORLD_ID","components":["position"],"region":{"x":0,"y":0,"width":400,"height":300}}
```

پاسخ با `partial` مشخص است و فقط دادهٔ موجودیت‌ها را دارد. محدوده شامل
مرزهاست و از مختصات جهان استفاده می‌کند. کنترل دسترسی و دید عامل‌های
غیرقابل‌اعتماد بر عهدهٔ بازی است. معادل Dart آن `WorldObservation.snapshot`
است. برای همگام‌سازی موجودیت‌ها، گیرنده باید هنگام `full: true` خط پایه
را جایگزین کند. [راهنمای ECS](ecs.md) را ببینید.
