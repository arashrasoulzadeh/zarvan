---
title: "هوش مصنوعی: درخت‌های رفتار و ماشین‌های حالت"
description: درخت‌های رفتار (BehaviorTreeSystem)، ماشین‌های حالت (StateMachineSystem)، هدایت حرکتی (steering)، شنوایی، گریز و مسیریابی در زروان.
---

# هوش مصنوعی: درخت‌های رفتار و ماشین‌های حالت

هر دو **داده** هستند: JSONهایی که مؤلفهٔ `AIState` حمل می‌کند و در هر گام شبیه‌سازی توسط یک سیستم اجرا می‌شوند. [استودیو](../studio/user-guide.md#graphs) نیز همان JSON را ویرایش و صادر می‌کند. نمونه‌های زیر توسط `packages/zarvan_core/test/doc_examples_ai_test.dart` اجرا می‌شوند.

## رفتارها (Behaviors) برگ‌های درخت هستند

یک `Behavior` به جهان نگاه می‌کند و یک `Action` برمی‌گرداند؛ درخت‌ها و ماشین‌ها فقط تصمیم می‌گیرند *کدام* رفتار اجرا شود. رفتارها را با شناسه ثبت کنید:

```dart
final behaviors = BehaviorRegistry()
  ..register('see_player', SeePlayer())   // وقتی نمی‌بیند FailureAction برمی‌گرداند
  ..register('chase', Chase())
  ..register('patrol', Patrol());
```

یک گرهٔ برگ موفق می‌شود مگر آنکه رفتارش `FailureAction` برگرداند که باعث شکست آن می‌شود — بررسی‌هایی مانند «آیا بازیکن را می‌بینم؟» به همین شکل نوشته می‌شوند.

## درخت‌های رفتار

```dart
final tree = {
  'type': 'selector', 'id': 'root',            // فرزندان را امتحان کن تا یکی موفق شود
  'children': [
    {
      'type': 'sequence', 'id': 'attack',      // فرزندان را اجرا کن تا یکی شکست بخورد
      'children': [
        {'type': 'leaf', 'id': 'look', 'behaviorId': 'see_player'},
        {'type': 'leaf', 'id': 'go', 'behaviorId': 'chase'},
      ],
    },
    {'type': 'leaf', 'id': 'walk', 'behaviorId': 'patrol'},
  ],
};

world.componentsOf<AIState>().set(guard, AIState('tree', memory: {'_bt_root': tree}));
world.addSystem(BehaviorTreeSystem(behaviors));
```

در هر گام، سیستم به درخت تیک می‌زند: `look` شکست می‌خورد، بنابراین sequence پیش از `chase` متوقف می‌شود و selector به `patrol` می‌رسد.

انواع گره‌ها (`type` در JSON): `sequence`، `selector`، `parallel`، `randomSelector`، `randomSequence`؛ دکوراتورهای `inverter`، `succeeder`، `failer`، `repeater`، `untilSuccess`، `untilFailure`، `timeout`، `throttle`، `cooldown`؛ برگ‌های `leaf`، `wait`، `timer`. هر گره به یک `id` یکتا نیاز دارد: گره‌ای که در حال اجراست، پیشرفت خود را در **تخته‌سیاه (blackboard)** موجودیت (`AIState.memory['_bt_blackboard']`) زیر همان شناسه ذخیره می‌کند. همین درخت را می‌توان در Dart نیز ساخت (`BTSequence(children: [...])`) و با `toJson()` تبدیل کرد؛ این دو شکل کاملاً قابل تعویض با یکدیگرند.

!!! warning "به هر گره یک id بدهید"
    یک گرهٔ ترکیبی (composite) اینکه کدام فرزند را در حال اجرا بوده با کلید `<id>_runningIndex` ذخیره می‌کند. دو گرهٔ ترکیبی بدون شناسه (یا با شناسهٔ یکسان) در یک خانهٔ حافظه مشترک می‌نویسند و یکدیگر را دچار اختلال می‌کنند.

## ماشین‌های حالت

یک ماشین حالت‌های نام‌گذاری‌شده دارد؛ هر حالت یک درخت رفتار (یا یک رفتار تکی) را اجرا می‌کند و گذارهایی (transitions) به حالت‌های دیگر دارد:

```json
{
  "id": "guard",
  "currentState": "patrol",
  "states": {
    "patrol": {
      "name": "patrol",
      "behaviorTree": { "type": "leaf", "id": "p", "behaviorId": "patrol" },
      "transitions": { "chase": { "toState": "chase", "condition": "player_visible" } }
    },
    "chase": {
      "name": "chase",
      "behaviorTree": { "type": "leaf", "id": "c", "behaviorId": "chase" },
      "transitions": { "patrol": { "toState": "patrol", "condition": "player_lost" } }
    }
  }
}
```

شرط‌ها کد هستند، بنابراین JSON فقط **نام‌های** آن‌ها را نگه می‌دارد؛ بازی هنگام نصب سیستم، هر نام را به یک تابع متصل می‌کند:

```dart
world.addSystem(StateMachineSystem(behaviors, conditions: {
  'player_visible': (ctx) => canSee(ctx.view, ctx.entity),
  'player_lost': (ctx) => !canSee(ctx.view, ctx.entity),
}));
world.componentsOf<AIState>().set(guard, AIState('fsm', memory: {'_fsm_root': json}));
```

در هر گام، سیستم گذارهای حالت فعلی را به ترتیب امتحان می‌کند (اولین موردی که شرطش برقرار باشد برنده می‌شود) و سپس به حالت (جدید) تیک می‌زند. حالت فعلی دوباره در `currentState` در JSON نوشته می‌شود، بنابراین گذار ماندگار است — و همراه موجودیت ذخیره و بارگذاری می‌شود.

- نام شرطی که هیچ تابعی به آن متصل نباشد هرگز فعال نمی‌شود؛ بنابراین یک غلط املایی به‌جای کرش کردن، ماشین را بی‌کار نگه می‌دارد.
- یک حالت می‌تواند به‌جای درخت، یک `behaviorId` تکی داشته باشد؛ در این صورت آن رفتار در هر گام اجرا می‌شود.

## هدایت حرکتی (Steering)

توابع خالص از موقعیت‌ها به یک `Velocity`، برای استفاده درون رفتارهای خودتان:

```dart
seek(from, to, 100);              // مستقیم به سمت هدف با سرعت 100 واحد بر ثانیه
arrive(from, to, 100, 50);        // همانند قبل، اما با کاهش سرعت خطی درون شعاع 50 واحدی
wander(velocity, 0.5, 40, rng);   // چرخش تا +-0.5 رادیان از جهت فعلی، با سرعت 40
```

تابع `wander` به یک `DeterministicRandom` (بذرگذاری‌شده) نیاز دارد تا یک NPC سرگردان به‌صورت کاملاً یکسان بازپخش شود. هر سه تابع یا سرعت صفر برمی‌گردانند یا سرعت را دقیق نگه می‌دارند؛ هیچ‌کدام چیزی را جابه‌جا نمی‌کنند — اعمال نتیجه بر عهدهٔ شماست.

## شنوایی (Hearing)

مؤلفهٔ `HearingComponent(range)` روی موجودیتی با `Position` و `AIState`، به همراه `HearingSystem`:

```dart
world.addSystem(HearingSystem());
world.componentsOf<HearingComponent>().set(guard, HearingComponent(range: 200));

world.events.emit(const SoundEvent(x: 150, y: 100, loudness: 120, tag: 'footstep'));
// گام بعدی: AIState.memory['lastHeardSound'] برای guard == {x: 150, y: 100, loudness: 120, tag: 'footstep'}
```

- یک صدا زمانی شنیده می‌شود که شنونده در فاصلهٔ `min(range, loudness)` از آن باشد **و** هیچ کاشی جامد `TileMap` خط بین آن‌ها را مسدود نکند. موجودیت‌ها مانع عبور صدا نمی‌شوند.
- فقط *آخرین* صدای شنیده‌شده ثبت می‌شود و صدای قبلی را بازنویسی می‌کند. پس از رسیدگی به آن، پاکش کنید.
- رویداد `SoundEvent` را از کد گیم‌پلی خود منتشر کنید (صدای شلیک، پرتاب سنگ، سیستم صدای قدم‌ها).

رفتار `InvestigateBehavior` (در `zarvan_platformer`) در راستای محور x به سمت `lastHeardSound` حرکت می‌کند، از لبه‌ها دوری می‌کند و هنگام رسیدن، حافظه را پاک می‌کند. برای تعیین حداکثر عمر صدا بر حسب ثانیه، `timeout` را تنظیم کنید؛ به محض رسیدن `age` آن به این حد، رفتار حافظه را پاک کرده و متوقف می‌شود. `HearingSystem` در هر به‌روزرسانی عمر صداهای به‌خاطرسپرده‌شده را افزایش می‌دهد. اگر `timeout` برابر `null` (مقدار پیش‌فرض) باشد، رفتار تا زمان رسیدن یا پاک شدن حافظه توسط منطق دیگر بازی به بررسی ادامه می‌دهد. از آن به‌عنوان برگ در یک درخت یا حالت در یک ماشین استفاده کنید.

## گریز (Fleeing)

`FleeBehavior(target: playerId, speed: 80, minDistance: 200)` فقط در راستای **محور x** فرار می‌کند (یک رفتار سکوبازی است؛ سرعت افقی را تنظیم کرده و به سرعت عمودی دست نمی‌زند)، با رسیدن به `minDistance` متوقف می‌شود و با `requireLineOfSight: true` فقط از چیزی فرار می‌کند که بتواند ببیند.

## مسیریابی (Pathfinding)

- **شبکه‌ها (Grids)** (استراتژی، نمای از بالا): `GridNavigator.findPath` و میدان‌های جریان (flow fields) — راهنماهای [استراتژی نوبتی](turn-based-strategy.md) و [استراتژی هم‌زمان](realtime-strategy.md) را ببینید.
- **خارج از ایزولیت اصلی:** `PathfindingJob` الگوریتم A* چهارجهته را روی یک شبکهٔ کاشی در یک کارگر (worker) اجرا می‌کند؛ [کارایی](performance.md#background-work-jobsystem) را ببینید.
- مسیرهای آگاه از سکوبازی (که پرش‌ها و نردبان‌ها را می‌شناسند) در بخش مسیریابی `zarvan_platformer` قرار دارند.
