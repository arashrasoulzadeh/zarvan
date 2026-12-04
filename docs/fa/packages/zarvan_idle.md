---
title: "zarvan_idle"
description: "بستهٔ بازی‌های idle و افزایشی زروان (ZARVAN) با اقتصاد داده‌محور JSON، ریاضی BigNumber، پیشرفت آفلاین، پرستیژ، ویجت‌های Flutter و مبارزهٔ موجی."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · بستهٔ ژانر · وابسته به zarvan_core، zarvan_flutter، zarvan_platformer و zarvan_schema</p>

# zarvan_idle

**محیط اجرا:** Flutter (به‌همراه خروجی Dart خالص در `zarvan_idle_logic.dart`) · **مخاطب:** توسعه‌دهندگان، بازی‌سازان · **وابسته به:** `zarvan_core`، `zarvan_flutter`، `zarvan_platformer`، `zarvan_schema`، `shared_preferences`

بازی‌های idle و افزایشی مبتنی بر یک تعریف JSON واحد (منابع، تولیدکننده‌ها، ارتقاها، دستاوردها، لایه‌های پرستیژ، چالش‌ها، پیشنهادهای طلایی، قوانین آفلاین و خریدار خودکار اختیاری). قوانین مستقل از Flutter در `zarvan_core` (`package:zarvan_core/zarvan_core_idle.dart`) قرار دارند تا شبیه‌ساز تعادل CLI به‌صورت بی‌سر اجرا شود؛ `zarvan_idle` آن‌ها را بازصدور کرده و کنترلرهای Flutter، ذخیره‌سازی، ویجت‌ها، صحنه‌های منو و مبارزهٔ موجی عمودی را می‌افزاید.

</div>

## محتویات بسته

| بخش | خروجی‌های کلیدی | کاری که انجام می‌دهد |
|---|---|---|
| قوانین هسته (بازصدورشده) | `loadIdleDefinition`، `validateIdleDefinition`، `IdleSystem`، `AutoBuySystem`، `BoostSystem`، `BigNumber`، `BigTreasury`، `OfflineProgress`، `simulateIdle`، `IdleAnalytics` | محاسبات اقتصاد، پشتهٔ ضرایب، پرستیژ، چالش‌ها، رویدادهای طلایی، درآمد آفلاین و شبیه‌ساز تعادل (`zarvan_idle_logic.dart`). |
| نشست و کنترلر | `IdleController`، `IdleSession`، `IdleLifecycleHost`، `IdleSfx` | `IdleController` جهان را حدود ۱۰ بار در ثانیه پیش می‌برد و بازسازی UI را کنترل می‌کند؛ `IdleSession` ذخیره/بارگذاری، مهاجرت نسخه، جبران آفلاین، ذخیرهٔ خودکار، کدهای خروجی/ورودی، همگام‌سازی ابری و یادآور بازگشت را مدیریت می‌کند. |
| ذخیره‌سازها | `FileSaveStore`، `BrowserSaveStore`، `PrefsSaveStore`، `MemorySaveStore`، `CloudSaveStore`، `HttpCloudSaveStore` | ذخیره‌سازی محلی و ابری HTTP(S) در IO، وب، موبایل و تست‌ها. |
| ویجت‌های Flutter | `ResourceHeader`، `GeneratorList`، `UpgradeList`، `PrestigePanel`، `PrestigeShop`، `ResearchPanel`، `SeasonPassPanel`، `TimeWarpPanel`، `OfflineSummaryDialog`، `AchievementList`، `ChallengePanel`، `StatsPanel`، `GoldenOffer`، `IdleSettingsPanel`، `SaveCodePanel`، `ThrottledListenableBuilder`، `showIdlePauseMenu`، `showIdleCredits` | پنل‌های آماده متصل به `IdleController` با قالب‌بندی اعداد محلی (`NumberStyle`، `decimalSeparator`) و بازسازی فوری هنگام کنش بازیکن. |
| صحنه‌های منو | `HomeScene`، `LevelSelectScene`، `GlossaryScene`، `MenuButton` | صفحهٔ عنوان مبتنی بر داده (`HomeConfig`) و کاروسل انتخاب مرحله (`LevelSelectConfig`). |
| مبارزهٔ موجی | `WaveCombatScene`، `WaveCombatConfig`، `LevelData`، `AutoCombatSystem`، `FighterDeathSystem`، `spawnFighter`، `installCombatFx`، `StatusBadges`، `WalkPhase`، `WaveProgress` | لایهٔ اکشن-نقش‌آفرینی عمودی (walk-and-fight) روی `zarvan_platformer` و `zarvan_flutter`. |

## مثال سریع

```dart
import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_idle/zarvan_idle.dart';

Future<(IdleController, IdleSession)> startIdleSession() async {
  final world = World(width: 10, height: 10);
  registerCoreComponents(world);

  final json = jsonDecode(await rootBundle.loadString('assets/idle_game.json'))
      as Map<String, dynamic>;
  final game = loadIdleDefinition(world, json);

  world
    ..addSystem(IdleSystem())
    ..addSystem(AutoBuySystem())
    ..addSystem(BoostSystem());

  final controller = IdleController(world: world)..start();
  final session = IdleSession(
    controller: controller,
    store: MemorySaveStore(), // در محیط واقعی از FileSaveStore، BrowserSaveStore یا PrefsSaveStore استفاده کنید
    offline: game.offline,
    whileAway: () {
      final buyers = world.componentsOf<AutoBuyer>();
      if (buyers.length > 0) {
        runAutoBuyer(world, controller.wallet, buyers.denseAt(0));
      }
    },
  )
    ..load()
    ..startAutosave();

  return (controller, session);
}
```

## شبیه‌سازی تعادل از CLI

پروژهٔ نمونه بسازید یا ریتم رشد و پرستیژ بازی را بدون اجرای اپلیکیشن Flutter از خط فرمان بررسی کنید:

```bash
zarvan create bakery --template idle_game
cd bakery && flutter run

zarvan idle validate assets/idle_game.json
zarvan idle simulate assets/idle_game.json --days 2 --prestige-at 2
```

## نکات مهم و بهترین روش‌ها

!!! note "تفکیک هسته از Flutter"
    تمام قوانین اقتصاد به صورت Dart خالص، `BigNumber` و `simulateIdle` در `zarvan_core/zarvan_core_idle.dart` (و بازصدور در `zarvan_idle_logic.dart`) قرار دارند. تست‌های تعادل بازی و منطق سمت سرور را به `zarvan_core_idle.dart` وابسته کنید تا با `dart test` بدون Flutter اجرا شوند.

!!! warning "`IdleController` نیازمند وجود `BigTreasury` در `world` است"
    `IdleController.wallet` در هر بار دسترسی، نخستین `BigTreasury` جهان را به‌صورت پویا می‌خواند (تا بازگردانی `WorldSnapshot` باعث اشاره به نسخهٔ قدیمی نشود). فراخوانی `loadIdleDefinition` آن را خودکار می‌سازد؛ اگر جهان را دستی می‌سازید، پیش از ساخت `IdleController` یک `BigTreasury` اضافه کنید.

!!! tip "هنگام فعال بودن خریدار خودکار در غیاب بازیکن از برش‌های `whileAway` استفاده کنید"
    به‌طور پیش‌فرض `IdleSession.load()` پیشرفت آفلاین را با نرخ درآمد فعلی حساب می‌کند. اگر بازیکنان `AutoBuyer` را باز کرده‌اند، `whileAway` را ارسال کنید تا `OfflineProgress.applyInSlices` مدت غیبت را به `awaySlices` (پیش‌فرض ۲۰۰) بخش تقسیم کند و خریدار خودکار در میانهٔ غیبت سرمایه‌گذاری مجدد انجام دهد. همچنین پنل‌های سنگین را درون `ThrottledListenableBuilder` قرار دهید تا تیک‌های ۱۰ هرتز باعث بازسازی بی‌مورد صدها سطر نشوند.

## نصب

هنوز روی pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابسته شوید، همان‌طور که `zarvan create` پروژه‌های ساخته‌شده را متصل می‌کند:

```yaml
dependencies:
  zarvan_idle:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_idle
      ref: main
```

## گام‌های بعدی

- برای آشنایی با ساختار JSON، لایه‌های پرستیژ، ذخیرهٔ ابری و مبارزهٔ موجی، [بازی‌های idle](../concepts/idle-games.md) را بخوانید.
- برای آموزش گام‌به‌گام، [آموزش ۵: بازی idle](../tutorials/05-idle-game.md) را دنبال کنید.
- ببینید: [کد منبع و README](../../../packages/zarvan_idle/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_idle))، [تغییرات نسخه (Changelog)](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_idle/CHANGELOG.md) و [مرجع API تولیدشده](https://meetarash.ir/zarvan/api/zarvan_idle/).
- مشاهدهٔ [همهٔ بسته‌ها](../packages.md).
