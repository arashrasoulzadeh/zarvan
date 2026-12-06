---
title: "گیم‌پلی معمای کارخانه"
description: "ساخت حلقه‌های قطعی نوار نقاله، کلید مسیر، اختلال، موج سرعت و مونتاژ ربات با zarvan_gameplay."
---

# گیم‌پلی معمای کارخانه

کتابخانهٔ `package:zarvan_gameplay/factory_puzzle.dart` قوانین شبیه‌سازی بازی‌های مسیریابی نوار نقاله را فراهم می‌کند. پروژهٔ بازی مسئول تصویر قطعات، تشخیص لمس، تولید چیدمان و صفحه‌هاست؛ این کتابخانه حرکت قطعه، کلید مسیر، دستور ساخت، زمان‌سنج اختلال، اثر موج سرعت و امتیاز موج را مدیریت می‌کند.

## نصب و ترتیب سیستم‌ها

پیش از بارگذاری مرحله یا بازیابی snapshot، مؤلفه‌ها را ثبت کنید. سیستم‌ها را به ترتیب زیر اضافه کنید تا زمان‌سنج‌ها پیش از مسیریابی و مونتاژ به‌روزرسانی شوند:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_gameplay/factory_puzzle.dart';

registerFactoryPuzzleComponents(world);
final named = Level.loadInto(world, levelJson, strict: true);
world.addSystem(const FactorySwitchSystem());
world.addSystem(const FactoryGlitchSystem());
world.addSystem(const FactorySurgeSystem());
world.addSystem(const FactoryPartSpawnerSystem());
world.addSystem(const FactoryPartRoutingSystem());
world.addSystem(const RobotAssemblySystem());
world.validateSystemOrder();

// این توابع را از handler لمسِ بررسی‌شدهٔ بازی فراخوانی کنید.
flipFactoryRouteSwitch(world, named['switch_main']!);
resolveFactoryGlitch(world, named['glitch_point']!);
```

`FactoryTrackNode` گره‌ها را با شناسه‌های پایدار به هم وصل می‌کند. همهٔ شناسه‌های خروجی باید در مرحله وجود داشته باشند. کلیدها یک مسیر خروجی را انتخاب می‌کنند و splitterها با RNG مقداردهی‌شدهٔ `world.random` مسیر برمی‌گزینند؛ بنابراین snapshot بازی می‌تواند همان مسیر را بازپخش کند. گرهٔ reject قطعهٔ ناخواسته را حذف می‌کند و کارایی موج را تغییر نمی‌دهد.

## اختلال و تعمیر

`FactoryGlitchDirector` را به یک موجودیت مدیر اضافه کنید. این مدیر پس از هر cooldown شبیه‌سازی‌شده، با RNG جهان یک شناسهٔ مجاز را انتخاب می‌کند و محدودیت `maxConcurrent` را رعایت می‌کند. رویداد `FactoryGlitchSpawnedEvent` ارسال می‌شود؛ مؤلفه‌های فعال `FactoryGlitch` شمارش معکوس می‌شوند و از اولین `FactoryWaveState` جهان کارایی کم می‌کنند. اختلال منقضی‌شده حذف می‌شود و `FactoryGlitchExpiredEvent` را می‌فرستد. رسیدن کارایی به صفر موج را با شکست پایان می‌دهد.

| نوع | اثر |
|---|---|
| `jammedRoller` | قطعات هنگام حضور در گرهٔ آسیب‌دیده جلو نمی‌روند. |
| `sparkingWire` | اختلال فعال با نرخ تنظیم‌شده کارایی را کاهش می‌دهد. |
| `overheatedBot` | مونتاژ دستور ساخت در ایستگاه آسیب‌دیده متوقف می‌شود. |

پس از بررسی لمس روی خطای قابل مشاهده، `resolveFactoryGlitch` را فراخوانی کنید. این تابع مؤلفهٔ فعال را حذف می‌کند، حداکثر شش امتیاز کارایی را بازمی‌گرداند و `FactoryGlitchResolvedEvent` را می‌فرستد. اگر اختلالی فعال نباشد، مقدار `false` برمی‌گرداند.

## موج سرعت و پاداش مونتاژ

`FactorySurgeDirector` بر پایهٔ زمان شبیه‌سازی، دوره‌های تکراری افزایش سرعت ایجاد می‌کند. وقتی `isSurging` درست است، `FactoryPartRoutingSystem` پیشرفت نوار را در `speedMultiplier` ضرب می‌کند و `RobotAssemblySystem` مقدار `scrapBonusPerBot` را به پاداش هر ربات می‌افزاید. سیستم در هر تغییر وضعیت `FactorySurgeEvent` می‌فرستد. برای اثر یکپارچه در همان tick، سیستم موج را پیش از مسیریابی و مونتاژ قرار دهید.

`RobotAssemblyStation` قطعات دستور ساخت را جمع می‌کند و پس از `assemblySeconds` ربات را تکمیل می‌کند. `FactoryBotAssembledEvent` ربات، combo و پاداش scrap را گزارش می‌دهد. ساخت ربات combo را افزایش می‌دهد و کارایی را بازیابی می‌کند. تحویل قطعهٔ ناسازگار به ایستگاه، کارایی را کم و combo را صفر می‌کند؛ اگر کارایی به صفر برسد، موج پایان می‌یابد. `FactoryWaveEndedEvent` نتیجهٔ موفقیت یا شکست را گزارش می‌کند.

`FactoryUpgradeProgression` را به یک موجودیت پایدار بازیکن متصل کنید. با تکمیل ربات، scrap آن به این موجودی افزوده می‌شود. `purchaseFactoryUpgrade` فقط وقتی همهٔ موج‌ها پایان یافته‌اند scrap را خرج می‌کند؛ هزینهٔ سطح بعدی دو برابر سطح قبلی است.

| ارتقا | اثر هر سطح |
|---|---|
| `glitchTolerance` | زمان تعمیر اختلال را ۱۵٪ افزایش می‌دهد. |
| `switchSnapSpeed` | زمان قفل کلید را ۲۰٪ کاهش می‌دهد؛ حداقل آن ۰٫۰۳ ثانیه است. |
| `surgeBonus` | برای هر ربات تکمیل‌شده در موج سرعت، ۵ scrap اضافه می‌دهد. |

خریدها رویداد `FactoryUpgradePurchasedEvent` را ارسال می‌کنند. برای صفحهٔ ارتقا از `FactoryUpgradeProgression.levels` و برای نمایش قیمت بعدی از `factoryUpgradeCost` استفاده کنید.

## رویدادهای نمایشی

سیستم‌ها رویدادهای نوع‌دار را در `world.events` صف می‌کنند؛ `World.step` پس از اجرای سیستم‌ها آن‌ها را dispatch می‌کند. در کد نمایش بازی به رویدادها گوش کنید، نه در خود سیستم شبیه‌سازی:

```dart
world.events.on<FactorySwitchFlippedEvent>((event) {
  // اهرم را به سمت event.destinationNodeId متحرک کنید.
});
world.events.on<FactoryGlitchSpawnedEvent>((event) {
  // نشانگر تعمیر زمان‌دار را روی event.entity نشان دهید.
});
world.events.on<FactoryGlitchResolvedEvent>((event) {
  // افکت تعمیر مربوط به event.kind را پخش کنید.
});
world.events.on<FactoryBotAssembledEvent>((event) {
  // event.robotKind و پاداش event.scrap را نمایش دهید.
});
world.events.on<FactoryWaveEndedEvent>((event) {
  // پنل نتیجه را با event.cleared و event.efficiency باز کنید.
});
```

## دامنهٔ فعلی

مدیر اختلال پس از هر cooldown سپری‌شده یک بار تلاش می‌کند و از میان گره‌های مجاز و بدون اختلال، به‌صورت یکنواخت انتخاب می‌کند. پروفایل موج مرحله و جدول وزن‌دار نوع اختلال در این کتابخانه وجود ندارد؛ پروژهٔ بازی می‌تواند مقادیر سریال‌شدهٔ مدیر را بین موج‌ها تغییر دهد. تولید چیدمان و زمان‌بندی ویژهٔ هر مرحله در پروژهٔ بازی می‌ماند و شبیه‌سازی مشترک قابل استفادهٔ دوباره است.
