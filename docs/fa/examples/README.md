---
title: "مثال‌ها و دستورالعمل‌ها"
description: "دستورالعمل‌های کوتاه، متمرکز و قابل کپی در زروان (ZARVAN) در دسته‌های گیم‌پلی و اکشن، استراتژی و هوش مصنوعی، توسعهٔ ECS و ذخیره/بازپخش."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">دستورالعمل‌های قابل کپی · امضاهای تأییدشده</p>

# مثال‌ها

دستورالعمل‌های متمرکز و قابل کپی. هر کدام یک مسئلهٔ مشخص را حل می‌کند، هشدارهای کلیدی را یادآوری می‌نماید و مستقیماً از APIهای عمومی بسته‌های ZARVAN استفاده می‌کند.
</div>

**نحوهٔ راستی‌آزمایی این مثال‌ها:** دستورالعمل‌های *نوبتی* توسط `packages/zarvan_gameplay/test/doc_examples_test.dart` اجرا می‌شوند؛ دستورالعمل مؤلفهٔ سفارشی تست `packages/zarvan_core/test/custom_component_docs_test.dart` را دارد؛ دستورالعمل‌های آیتم‌ها/درها/موج‌ها و گفت‌وگو با NPC دارای `packages/zarvan_core/test/doc_examples_pickups_test.dart` و `packages/zarvan_core/test/doc_examples_talk_to_npc_test.dart` هستند؛ و آموزش اپلیکیشن آزمون تست `packages/zarvan_gameplay/test/tutorial_app_docs_test.dart` را دارد. سایر مثال‌ها به‌صورت دستی با امضای فعلی توابع بررسی شده‌اند. این مخزن عمداً هیچ اپلیکیشن نمونهٔ قابل اجرایی ارائه نمی‌کند (ببینید: [CLAUDE.md](https://github.com/arashrasoulzadeh/zarvan/blob/main/CLAUDE.md)) — قطعه‌کدها را در `Scene.populate` پروژه‌ای که با `zarvan create` ساخته شده است قرار دهید.

## گیم‌پلی و اکشن

| دستورالعمل | APIهای کلیدی | راستی‌آزمایی | چه می‌آموزید |
|---|---|---|---|
| [ایجاد دشمن با هوش مصنوعی گشت‌زنی](spawn-enemy-with-patrol-ai.md) | `spawnEnemy`، `PatrolBehavior`، `BehaviorRegistry` | بررسی‌شده با امضا | اتصال یک دشمن گشت‌زن به صحنهٔ پلتفرمر |
| [افزودن نوار جان](health-bar.md) | `spawnHealthHudBar`، `Health` | بررسی‌شده با امضا | نوارهای جان در فضای جهان در برابر فضای صفحه |
| [جمع‌آوری آیتم‌ها، درها، گشت‌زنی‌ها و موج‌های دشمن](pickups-doors-waves.md) | `world.findNear`، `EntityTags`، `world.commands`، `EventBus` | `doc_examples_pickups_test.dart` | جمع‌آوری سکه با برچسب، رویداد در/کلید، گشت‌زنی و موج دشمنان |
| [رویدادهای فریم انیمیشن](animation-events.md) | `AnimationClip`، `AnimationSystem`، `AnimationFrameEvent` | بررسی‌شده با امضا | فعال‌سازی افکت صوتی، هیت‌باکس، لرزش صفحه و ذرات روی فریم‌های مشخص |
| [گفت‌وگو با یک NPC](talk-to-npc.md) | `DialogueRunner`، `world.find`، مجاورت، رویدادهای انتخاب | `doc_examples_talk_to_npc_test.dart` | اتصال گراف‌های دیالوگ داده‌محور به تریگرهای گیم‌پلی |

## استراتژی و هوش مصنوعی

| دستورالعمل | APIهای کلیدی | راستی‌آزمایی | چه می‌آموزید |
|---|---|---|---|
| [هوش مصنوعی نوبتی خود را بنویسید](custom-turn-ai.md) | `TurnAI`، `submitOrder`، `canSee` | `doc_examples_test.dart` | هدف‌گیری آگاه از مه‌جنگ، محدودیت امتیاز کنش و نحوهٔ پایان نوبت‌ها |
| [مه‌جنگ همراه با دیوار](fog-of-war.md) | `FogOfWar`، `blocksSight`، `canSee`، `VisionSystem` | `doc_examples_test.dart` | مسدودکننده‌های خط دید و فیلترکردن دید برای هر تیم |
| [نمایش محدودهٔ حرکت یک واحد](move-range-overlay.md) | `GridNavigator.reachable`، `GridPosition` | `doc_examples_test.dart` | محاسبهٔ بودجهٔ حرکت پیرامون موانع و رسم لایهٔ هم‌پوشان |
| [رفتار (Behavior) سفارشی](custom-behavior.md) | `Behavior`، `WorldView`، `Action` | بررسی‌شده با امضا | قرارداد `WorldView` ← `Action` برای باس‌ها، ربات‌ها و بازیگران اسکریپت‌شده |

## توسعهٔ ECS

| دستورالعمل | APIهای کلیدی | راستی‌آزمایی | چه می‌آموزید |
|---|---|---|---|
| [مؤلفه و سیستم سفارشی](custom-component-system.md) | `ComponentSchema`، `world.components.register`، `world.checkPatch` | `custom_component_docs_test.dart` | ثبت JSON، اعتبارسنجی اسکیما، اعمال پچ سخت‌گیرانه و تست Dart بدون رابط گرافیکی |

## ذخیره / بازپخش

| دستورالعمل | APIهای کلیدی | راستی‌آزمایی | چه می‌آموزید |
|---|---|---|---|
| [ذخیره / بارگذاری](save-load.md) | `SaveGame.save`، `SaveGame.load`، `SaveGame.restoreStep` | بررسی‌شده با امضا | اسلات‌های ذخیرهٔ نام‌گذاری‌شده، پوشش `GameState`، نسخه‌بندی و مهاجرت داده |
| [ذخیره و بازیابی یک بازی نوبتی](save-restore-turn-game.md) | `World.toJson`، `World.applyPatch` | `doc_examples_test.dart` | اسنپ‌شات JSON کل جهان و نکتهٔ ترتیب اجرای `applyPatch` |
| [دیباگ یک بازپخش قطعی](debug-deterministic-replay.md) | `World.step`، `World.toJson`، ثبت ورودی | بررسی‌شده با امضا | یافتن نخستین تیک واگرا، ثبت ورودی و محدودیت‌های اسنپ‌شات |

## حلقهٔ شروع شبیه‌سازی

یک حلقهٔ حداقلی ECS به زبان Dart خالص که می‌توانید در `dart test` اجرا کنید یا درون `Scene.populate` تطبیق دهید (بدون وابستگی به Flutter):

```dart
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  final world = World(width: 800, height: 480);
  registerCoreComponents(world);
  world.addSystem(MovementSystem());

  final player = world.spawnWith([
    Position(100, 120),
    Velocity(60, 0),
  ]);

  // اجرای ۱۰ تیک ثابت ۶۰ هرتز (شبیه‌سازی مستقل از Flutter باقی می‌ماند).
  for (var i = 0; i < 10; i++) {
    world.step(1 / 60);
  }

  final pos = world.getComponent<Position>(player)!;
  print('Player at (${pos.x.toStringAsFixed(1)}, ${pos.y.toStringAsFixed(1)})');
}
```

در یک بازی Flutter که با `zarvan create` ساخته شده است، `GameRunner` پیش از فراخوانی `Scene.populate(world, scenes, state)` مؤلفه‌های هسته و Flutter را ثبت می‌کند؛ بنابراین شما فقط سیستم‌ها را اضافه کرده و موجودیت‌ها را ایجاد می‌کنید.

!!! tip "مراقب مؤلفه‌های غیرثابت (non-const) باشید"
    هرگز پیش از `Position`، `Velocity` یا `Collider` از `const` استفاده نکنید — سازنده‌های این کلاس‌ها `const` نیستند زیرا مؤلفه‌ها وضعیت شبیه‌سازی تغییرپذیر نگه می‌دارند.

## گام‌های بعدی

- [شروع سریع](../getting-started.md) — نصب `zarvan_tools` و ساخت یک پروژهٔ آغازین
- [آموزش‌ها](../tutorials/README.md) — راهنماهای گام‌به‌گام برای ساخت یک بازی کامل به جای یک دستورالعمل تکی
- [مفهوم ECS](../concepts/ecs.md) — آشنایی با شناسه‌های موجودیت، انبارهای مؤلفه و ترتیب قطعی سیستم‌ها
- [برگهٔ تقلب](../reference/cheatsheet.md) — پرکاربردترین فراخوانی‌های ZARVAN در یک صفحه
