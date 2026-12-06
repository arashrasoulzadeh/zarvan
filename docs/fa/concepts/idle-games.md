---
title: "بازی‌های Idle (افزایشی)"
description: "لایهٔ سبک بازی‌های Idle و افزایشی در موتور زروان: اعداد بزرگ بدون سرریز، پیشرفت آفلاین، اقتصاد داده‌محور، ذخیره‌سازی، نبرد موجی و شبیه‌ساز تعادل."
---

# بازی‌های Idle (افزایشی)

لایهٔ سبک Idle / افزایشی **منتشر شده است**: یک بازی را با
`zarvan create my_game --template idle_game` بسازید، `assets/idle_game.json` را ویرایش کنید،
و ریتم پیشرفت آن را با `zarvan idle simulate` / `idle validate` تنظیم کنید. کد رابط کاربری سبک و
کد نشست (Session) در `zarvan_gameplay` قرار دارد؛ اعداد، محاسبهٔ جبران آفلاین، قوانین اقتصاد و
شبیه‌ساز تعادل در `zarvan_core` (`zarvan_core_idle.dart`) قرار دارند تا خط فرمان (CLI) و
عامل‌ها بتوانند بدون Flutter از آن‌ها استفاده کنند.

نمونه‌ها توسط `packages/zarvan_core/test/doc_examples_idle_test.dart` و
`packages/zarvan_gameplay/test/doc_examples_test.dart` اجرا می‌شوند. کارهای باقی‌ماندهٔ بخش Idle (محک‌زنی روی دستگاه،
راهنمای کامل ذخیرهٔ ابری، بومی‌سازی، رابط کاربری پژوهش و …) در بخش Idle polish درون
[`TODO.md`](https://github.com/arashrasoulzadeh/zarvan/blob/main/TODO.md) قرار دارند.

## بخش مورد نیاز خود را پیدا کنید

| هدف | بخش |
|---|---|
| ساخت بازی یا انتخاب لایهٔ سبک | [ساخت یک بازی Idle جدید](#creating-a-new-idle-game) |
| نمایش مقادیر عظیم و چندین ارز | [اعداد](#numbers-that-do-not-overflow)، [BigTreasury](#resources-bigtreasury) |
| طراحی اقتصاد و پیشرفت داده‌محور | [توصیف یک بازی کامل به‌صورت داده](#describing-a-whole-game-as-data)، [قوانین بیشتر](#more-rules-all-data) |
| مدیریت ماندگاری و پیشرفت آفلاین | [پیشرفت آفلاین](#offline-progress)، [ذخیره‌سازی و بازگشت](#saving-and-returning)، [گزینه‌های ذخیره‌سازی](#storage-choices)، [اعتماد](#trust-the-clock-and-the-save) |
| ساخت منوها و رابط کاربری نبرد | [صفحه‌ها و رابط کاربری](#the-screens)، [نبرد موجی](#wave-combat-portrait-auto-fighter) |
| متعادل‌سازی بازی با یک عامل | [تنظیم و تعادل‌سازی بدون بازی کردن](#tuning-without-playing)، [عملیات idle](../reference/operations.md#idle) |

## ساخت یک بازی Idle جدید {#creating-a-new-idle-game}

```bash
zarvan create bakery --template idle_game
cd bakery && flutter run
```

تمام موارد زیر به‌صورت داده و/یا ویجت در دسترس هستند. قالب پروژه مسیر متداول را به‌صورت پیش‌فرض متصل می‌کند؛ بلوک‌های اختیاری مشخص شده‌اند.

| زیرسیستم | محل قرارگیری | در قالب موجود است؟ |
|---|---|---|
| منابع + تولیدکننده‌ها + ارتقاها | `assets/idle_game.json` | بله |
| منحنی‌های هزینه (`geometric` / `linear` / `table`) | فایل تعریف | بله (هندسی) |
| نقاط عطف (Milestones) روی تولیدکننده‌ها | فایل تعریف | هر زمان خواستید اضافه کنید |
| قفل‌های فناوری (`requires` روی تولیدکننده‌ها/ارتقاها) | فایل تعریف + `TechState` در Dart | اختیاری (opt-in) |
| ضربه‌ها + تقویت‌کننده‌های زمان‌دار | `IdleController.tap` / `BoostSystem` | بله |
| دستاوردها (Achievements) | فایل تعریف + `AchievementList` | بله |
| پرستیژ (تک‌لایه یا چندلایه `prestiges`) | فایل تعریف + `PrestigePanel` | بله (چندلایه) |
| چالش‌ها (Challenges) | فایل تعریف + `ChallengePanel` | بله |
| پیشنهادهای طلایی (Golden offers) | `"golden"` + `GoldenEventSystem` + `GoldenOffer` | بله |
| خریدار خودکار (Auto-buyer) | `"autoBuyer"` + `AutoBuySystem` + `whileAway` | بله |
| ارتقاهای هم‌افزایی (Synergy upgrades) | `"bonusPerOwned"` + `"synergyOf"` | بله (نمونه) |
| جبران آفلاین + چرخهٔ حیات | `IdleSession` + `IdleLifecycleHost` | بله (شروع سرد + ادامه؛ `onDouble` به‌صورت stub) |
| ذخیرهٔ ماندگار | در وب `BrowserSaveStore` / در غیر این صورت `FileSaveStore` | بله |
| کد خروجی / قلاب ابری | `SaveCodePanel` / `CloudSaveStore` | خروجی بله؛ ابری به‌صورت قرارداد است |
| یادآور بازگشت | `ReturnNotifier` | بله (`LogReturnNotifier` به‌صورت stub) |
| آمار | `StatsPanel` | بله |
| قالب‌بندی اعداد | `IdleSettingsPanel` / `PlayerOptions` | بله (ماندگار) |
| توقف / سازندگان / تنظیم صدا | `showIdlePauseMenu`، `showIdleCredits`، نوارهای لغزندهٔ صدا | بله |
| قلاب‌های جلوهٔ صوتی (SFX) | `IdleSfx` روی `IdleController` | بله (stubهای لاگ؛ `AudioManager` را متصل کنید) |
| فروشگاه پرستیژ | `PrestigeShop` / `UpgradeList(costResource:)` | بله (نمونهٔ gem) |
| درخت پژوهش | `"research"` + `ResearchPanel` / `buyResearch` | بله (Mine را قفل‌گشایی می‌کند) |
| جهش زمانی (Time warp) | `"timeWarps"` + `TimeWarpPanel` / `buyTimeWarp` | بله (۱ ساعت به ازای ۱ gem) |
| بلیت فصلی (Season pass) | `"seasonPass"` + `SeasonPassPanel` / `claimSeasonPass` | بله |
| نام‌های بومی‌سازی‌شده | `nameKey` + `StringTable` / `assets/i18n/en.json` | بله |
| JSON Schema فایل تعریف | `schema.idle_game` / `idleGameDefinitionJsonSchema` | بله |
| بررسی تعادل | `zarvan idle simulate` / `idle.validate` | CLI / عامل |
| عملیات بدون رابط کاربری (Headless) برای عامل | `idle.*` روی MCP/REST/CLI | بله |

خودکارسازی به‌صورت پیش‌فرض در قالب فعال است (`"autoBuyer"` + `AutoBuySystem()` پس از
`IdleSystem()`، به‌همراه `whileAway:` که `runAutoBuyer(world, wallet, buyer)` را فراخوانی می‌کند). هنگام قفل‌گشایی توسط بازیکن، مقدار
`AutoBuyer.enabled` را تغییر دهید.

![قالب بازی Idle پس از پنجاه دقیقه بازی شبیه‌سازی‌شده: منابع و درآمد در بالا، یک ردیف دکمهٔ خرید به ازای هر تولیدکننده، و موارد غیرقابل خرید به‌صورت خاکستری](../../img/idle-game.png)

## اعدادی که سرریز نمی‌شوند {#numbers-that-do-not-overflow}

مجموع مقادیر یک بازی افزایشی ظرف چند ساعت از یک عدد صحیح ۶۴ بیتی فراتر می‌رود و نوع `double` در `1e308` متوقف می‌شود. `BigNumber`
مقدار را به‌صورت `mantissa * 10^exponent` ذخیره می‌کند؛ بنابراین بازه عملاً نامحدود است و عملیات حسابی هرگز سرریز نمی‌شوند:

```dart
final a = BigNumber.parse('1.5e300');
final b = BigNumber.from(2000);
a * b;                     // 3e303
a + BigNumber.one;         // بدون تغییر: جمله‌ای که ۱۷ مرتبهٔ بزرگی کوچک‌تر باشد مانند double حذف می‌شود
a.pow(2); a.sqrt(); a.log10(); a.floor();
a > b;                     // ترتیب کامل، همچنین در علامت‌های مختلف و صفر
```

- حدود **۱۵ رقم بامعنی** را نگه می‌دارد. این مصالحه برای یک بازی Idle درست است، اما برای امور مالی اشتباه است.
- تقسیم بر صفر، `NaN` و بی‌نهایت به‌جای انتشار در محاسبات، استثنا پرتاب می‌کنند.
- خروجی JSON به‌صورت رشتهٔ `"1.5e300"` است و رفت‌وبرگشت آن دقیق انجام می‌شود.
- نتایج زنجیره‌های محاسباتی طولانی را با `approxEquals` مقایسه کنید، نه با `==`.

## نمایش اعداد

```dart
formatBigNumber(BigNumber.from(1234567));                                  // 1.23M
formatBigNumber(BigNumber.parse('4.5e12'), style: NumberStyle.scientific); // 4.50e12
formatBigNumber(BigNumber.from(999999));                                   // 1.00M  (گرد کردن به رقم بعدی سرریز می‌کند)
```

سبک‌ها: `suffix` (پسوندهای `K M B T Qa Qi Sx Sp Oc No Dc` و سپس نماد علمی)، `scientific`، `engineering`. اعداد کوچک‌تر از ۱۰۰۰ به‌شکل
ساده چاپ می‌شوند. `decimals` و `decimalSeparator` قابل پیکربندی هستند.

## منابع: `BigTreasury` {#resources-bigtreasury}

`BigTreasury` همتای مقیاس Idle برای `Treasury` در بازی‌های استراتژیک است: منابع نام‌دار و درآمد بر ثانیه در قالب
`BigNumber`.

```dart
final wallet = BigTreasury(
  amounts: {'coins': BigNumber.from(10)},
  incomePerSecond: {'coins': BigNumber.from(5)},
);
wallet.accrue(1.0);                                   // درآمد برابر است با نرخ × زمان
wallet.spend({'coins': BigNumber.from(50000)});       // true، یا false بدون کسر هیچ مقداری
```

`accrue` برای هر اندازهٔ گام دقیق است: یک گام شش‌ساعته دقیقاً همان نتیجهٔ ۲۱٬۶۰۰ گام یک‌ثانیه‌ای را می‌دهد و همین موضوع
جبران آفلاین را کم‌هزینه می‌کند. این کلاس یک مؤلفهٔ (Component) ثبت‌شده (`bigTreasury`) است، بنابراین همراه با جهان ذخیره می‌شود.

## پیشرفت آفلاین {#offline-progress}

```dart
final summary = OfflineProgress.catchUp(
  wallet,
  lastActiveAt: leftAt,       // این را هنگام توقف برنامه ذخیره کنید
  now: DateTime.now(),        // ساعت را از بیرون بدهید؛ موتور خودش هرگز ساعت را نمی‌خواند
);
summary.gained;               // {coins: 54000} برای صفحهٔ «در مدتی که نبودید»
summary.credit.capped;        // true اگر غیبت به سقف تعیین‌شده رسیده باشد
```

`OfflineConfig` **سقف زمانی** (پیش‌فرض ۸ ساعت)، **بازده** (کسری از درآمد عادی که در غیبت به‌دست می‌آید) و
**حداقل** غیبت (پیش‌فرض ۳۰ ثانیه؛ کوتاه‌تر از آن چیزی عاید نمی‌کند و نمایشی ندارد) را تعیین می‌کند. ساعتی که *به عقب* رفته باشد
هیچ مقداری اعطا نمی‌کند. `OfflineProgress.untilCap` به شما می‌گوید چه زمانی به سقف می‌رسد تا یادآور بفرستید.

!!! warning "نرخ‌های ثابت به‌صورت پیش‌فرض"
    جبران آفلاین فرض می‌کند نرخ درآمد شما در زمان غیبت ثابت می‌ماند. اگر بازی شما خودکارسازی دارد که پول را
    صرف خرید ارتقاها می‌کند (خریدارهای خودکار)، `whileAway:` را به `IdleSession` بدهید (یا `OfflineProgress.applyInSlices` را صدا بزنید):
    مدت غیبت در برش‌هایی (به‌صورت پیش‌فرض ۲۰۰ برش) پرداخت می‌شود و callback شما بین آن‌ها اجرا می‌شود تا خریدها را انجام دهد و
    `recomputeIncome` را صدا بزند؛ به‌این‌ترتیب هر برش با نرخ همان لحظه درآمد کسب می‌کند. دقت این روش به اندازهٔ تعداد برش‌هاست.

## توصیف یک بازی کامل به‌صورت داده {#describing-a-whole-game-as-data}

`zarvan_gameplay` یک بازی Idle را از روی یک فایل JSON بارگذاری می‌کند: منابع، **تولیدکننده‌ها (Generators)** (چیزهایی که نسخه‌هایی از آن‌ها می‌خرید تا
هر ثانیه منابع بسازند)، **ارتقاها (Upgrades)** (ضرایب یک‌باره)، **دستاوردها (Achievements)** و یک قانون **پرستیژ (Prestige)**.

```json
{
  "resources": { "coins": { "start": "15" }, "gems": {} },
  "generators": [
    { "id": "cursor", "name": "Cursor",
      "cost": { "type": "geometric", "base": "15", "growth": 1.15 },
      "output": { "coins": "0.1" } }
  ],
  "upgrades": [ { "id": "x2", "target": "cursor", "multiplier": "2", "cost": { "coins": "100" } } ],
  "achievements": [ { "id": "rich", "stat": "lifetime:coins", "atLeast": "100000", "reward": "1.1" } ],
  "prestige": { "currency": "gems", "basedOn": "coins", "divisor": "1e6", "exponent": 0.5, "bonusPerUnit": 0.05 },
  "offline": { "capHours": 8, "efficiency": 0.5 }
}
```

```dart
final game = loadIdleDefinition(world, json);   // در صورت وجود خطا، IdleDefinitionException را با فهرست همهٔ مشکل‌ها پرتاب می‌کند
world.addSystem(IdleSystem());                   // در هر گام درآمد را انباشت می‌کند
buyGenerator(world, game.wallet, cursor);                  // ×1
buyGenerator(world, game.wallet, cursor, count: null);     // به بیشترین تعداد قابل خرید
```

`validateIdleDefinition(json)` مشکل‌ها را بدون پرتاب استثنا برمی‌گرداند که هرکدام مسیر خود را دارند
(`generators[1].cost.growth must be a number >= 1`) تا یک ویرایشگر یا عامل بتواند همهٔ آن‌ها را یک‌جا اصلاح کند. نمونهٔ کامل
در `packages/zarvan_gameplay/example/cookie_clicker.json` قرار دارد.

- **منحنی‌های هزینه:** `geometric` (`base * growth^owned`، رشد ۱.۰۷ تا ۱.۱۵ معمول است) و `linear`. خرید ×۱۰ یا
  «حداکثر (max)» از فرمول‌های بسته استفاده می‌کند؛ بنابراین بودجهٔ `1e200` به‌صورت آنی محاسبه می‌شود.
- **درآمد** برابر است با `owned × output × (ارتقاهای خریداری‌شدهٔ هدف‌گیرنده) × (تغییردهنده‌های سراسری بازی)`. تغییردهنده‌ها منابع نام‌دار
  در `IdleModifiers` هستند (پرستیژ، دستاوردها، تقویت‌کننده‌ها) تا بتوان به بازیکن توضیح داد عدد فعلی از کجا آمده است.
- **پرستیژ:** دستاورد برابر است با `floor((earnedThisRun / divisor) ^ exponent)` از یک ارز دائمی که به ازای هر واحد نگه‌داری‌شده،
  `bonusPerUnit` به یک ضریب سراسری بازی اضافه می‌کند. `performPrestige` منابع، تولیدکننده‌ها و
  (مگر با تنظیم `keepUpgrades`) ارتقاها را بازنشانی می‌کند، اما ارز پرستیژ، آمار کل طول عمر و دستاوردها را نگه می‌دارد.
- **دستاوردها** اهدافی روی آمارها (`lifetime:`، `run:`، `owned:`، `prestiges`، `taps`، `seconds`) با یک
  پاداش ضریبی اختیاری هستند. آن‌ها را پس از خریدها و هر چند ثانیه یک‌بار با `checkAchievements` بررسی کنید.
- **ضربه‌ها و تقویت‌کننده‌ها:** `tapEarn` و `activateBoost` (یک ضریب زمان‌دار؛ شروع مجدد همان تقویت‌کننده زمان آن را تازه می‌کند).

## ذخیره‌سازی و بازگشت {#saving-and-returning}

`IdleSession` کل جهان را همراه با نسخه و مهر زمانی (timestamp) ذخیره می‌کند، فایل‌های ذخیرهٔ قدیمی را مهاجرت (migrate) می‌دهد و هنگام بازگشت به برنامه
پیشرفت آفلاین را پرداخت می‌کند:

```dart
final session = IdleSession(controller: controller, store: FileSaveStore(path),
    migrator: SaveMigrator(currentVersion: 2, migrations: {1: upgradeV1ToV2}),
    offline: game.offline);
final away = session.load();              // بازیابی + جبران آفلاین؛ در اولین اجرا null است
session.startAutosave();                  // هر ۳۰ ثانیه
```

صفحه را درون `IdleLifecycleHost(session: session, onAway: showSummary, child: ...)` بپیچید تا هنگام رفتن برنامه به پس‌زمینه ذخیره کند
و در زمان بازگشت مدت غیبت را تسویه کند. کرش در میانهٔ نوشتن به نسخهٔ قبلی فایل ذخیره بازمی‌گردد؛
`exportCode()` / `importCode()` بازی را بین دستگاه‌ها به‌صورت متن قابل کپی `GSAVE1...` جابه‌جا می‌کنند؛ فایل ذخیرهٔ متعلق به نسخهٔ جدیدتر
بازی با پیامی خوانا رد می‌شود و دست‌نخورده باقی می‌ماند.

## صفحه‌ها و رابط کاربری {#the-screens}

`IdleController` ساعت را می‌چرخاند (حدود ده به‌روزرسانی رابط کاربری در ثانیه) و تنها جایی است که رابط کاربری برای خرید، ضربه زدن یا
پرستیژ صدا می‌زند. ویجت‌های آماده از آن می‌خوانند: `ResourceHeader`، `GeneratorList` (ضرایب ×۱ / ×۱۰ / ×۱۰۰ / Max، غیرفعال
در زمان ناکافی بودن بودجه، ساخته به‌صورت تنبل تا صدها ردیف روان بمانند)، `UpgradeList`، `OfflineSummaryDialog`
(با دکمهٔ اختیاری «دو برابر کن / Double it» برای تبلیغ جایزه‌دار: `onDouble` را بدهید و سپس `IdleSession.doubleOffline` را صدا بزنید)،
`PrestigePanel` (پیش‌نمایش دستاورد را نشان می‌دهد و پیش از بازنشانی تأیید می‌گیرد)، `ChallengePanel`، `AchievementList`،
`StatsPanel` (ضربه‌ها / پرستیژها / زمان بازی / درآمد کل)، `GoldenOffer` و `IdleSettingsPanel`.
`controller.setStyle(NumberStyle.scientific)` همهٔ اعداد را هم‌زمان تغییر می‌دهد (سبک‌ها: `suffix`، `scientific`،
`engineering`، `grouped`).

## گزینه‌های ذخیره‌سازی {#storage-choices}

`FileSaveStore` (اتمیک و همراه با پشتیبان) در موبایل و دسکتاپ؛ `BrowserSaveStore` (`localStorage`) در وب؛
`MemorySaveStore` در آزمون‌ها. برای چند دستگاه، `CloudSaveStore` را روی سرویس پلتفرم خود پیاده‌سازی کنید و
`IdleSession.syncCloud` را فراخوانی کنید: فایل ذخیرهٔ دستگاهی که دیرتر فعال بوده برنده می‌شود، `resolve:` امکان پرسش از بازیکن را می‌دهد
و فایل ذخیرهٔ دریافت‌شده از ابر زمان آفلاین پرداخت نمی‌کند. `SaveCodePanel` به بازیکنان امکان می‌دهد با کپی متن، بازی را منتقل کنند.

### راهنمای گام‌به‌گام ذخیرهٔ ابری

`CloudSaveStore` فقط یک قرارداد است (`fetch` / `push`). بسته به‌همراه
`HttpCloudSaveStore` با HTTP تزریق‌شده عرضه می‌شود تا همان کلاس روی IO، وب و
آزمون‌ها کار کند — شما `getBody` / `putBody` را تأمین می‌کنید:

```dart
final cloud = HttpCloudSaveStore(
  uri: Uri.parse('https://api.example.com/v1/saves/player1'),
  getBody: (uri) async {
    final res = await http.get(uri, headers: {'Authorization': 'Bearer $token'});
    if (res.statusCode == 404) return null;
    return res.body;
  },
  putBody: (uri, body) async {
    await http.put(uri, headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'}, body: body);
  },
);
final result = await session.syncCloud(cloud, resolve: (local, remote) {
  // هنگامی که هر دو پیشرفت دارند، از بازیکن بپرسید کدام ذخیره نگه داشته شود.
  return true; // پذیرش نسخهٔ راه‌دور (remote)
});
```

Game Center / Play Games: APIهای ذخیرهٔ ابری باینری آن‌ها را به همین شکل بپوشانید (خواندن → رشتهٔ JSON
یا null، نوشتن → بایت‌های UTF-8). زمانی که تقلب برای شما اهمیت دارد یک ساعت مرجع واحد نگه دارید
(بخش اعتماد را در ادامه ببینید)؛ `syncCloud` به‌تنهایی برای راحتی کاربر است، نه ضدتقلب.

## قوانین بیشتر، تماماً به‌صورت داده {#more-rules-all-data}

- **نقاط عطف (Milestones)** روی یک تولیدکننده (`"milestones": [{"owned": 25, "multiplier": "2"}]`) خروجی آن را ضرب می‌کنند؛ ردیف مربوطه
  پیشرفت تا نقطهٔ عطف بعدی را نمایش می‌دهد.
- **پرستیژ** می‌تواند تولیدکننده‌های انتخابی (`"keepGenerators": ["farm"]`) و ارتقاها (`keepUpgrades`) را نگه دارد.
- **چالش‌ها (Challenges)** اجراهای محدودی با یک هدف و پاداش ماندگار هستند: `"challenges": [{"id": "frugal", "rules": ["noUpgrades"], "goalStat": "run:coins", "goalAtLeast": "1e6", "reward": "3"}]`. قوانین: `noUpgrades`، `noGenerator:<id>`،
  `incomeMultiplier:<factor>`. شروع یک چالش اجرا را از نو آغاز می‌کند (`startChallenge`)، تکمیل آن (که توسط
  `checkAchievements` تسویه می‌شود) محدودیت‌ها را برمی‌دارد و درآمد را برای همیشه ضرب می‌کند، و `ChallengePanel` آن‌ها را فهرست، آغاز و رها می‌کند.
- **لایه‌های پرستیژ:** به‌جای تک‌کلید `"prestige"` از `"prestiges": [ {...}, {"id": "ascend", "currency": "stars", "basedOn": "gems", "divisor": "100", "resetsCurrencies": ["gems"]} ]` استفاده کنید. دستاورد یک لایه در محاسبهٔ
  `basedOn` لایهٔ بعدی لحاظ می‌شود؛ یک لایه ارزهای لایه‌های دیگر را نگه می‌دارد مگر آنکه در `resetsCurrencies` فهرست شده باشند؛ هر لایه
  پاداش درآمد خود را دارد (`prestige`، `prestige:<id>`). `performPrestige(world, wallet, 'ascend')` را صدا بزنید یا به ازای هر لایه یک
  `PrestigePanel(controller:, ruleId: 'ascend')` نمایش دهید.
- **دستاوردها** می‌توانند رویدادهای اختصاصی شما را بشمارند: `recordIdleEvent(world, wallet, 'dragon_slain')` را فراخوانی کنید و از
  `"stat": "event:dragon_slain"` استفاده کنید.
- **رویدادهای طلایی (Golden events)** تقویت‌کننده‌ها یا پرداخت‌های تصادفی زمان‌دار را ارائه می‌دهند که از روی seed قابل بازتولید هستند: بلوک `"golden": {"meanInterval": 90, "lifetime": 12, "rewards": [{"kind": "boost", "multiplier": "7", "seconds": 30}, {"kind": "payout", "seconds": 300}]}`
  در فایل تعریف، `GoldenEventSystem(DeterministicRandom(seed))` در جهان و ویجت `GoldenOffer(controller:)`
  (یا فراخوانی مستقیم `claimGolden`).
- **خودکارسازی:** یک `AutoBuyer` (در فایل تعریف به‌شکل `"autoBuyer": {"intervalSeconds": 5, "maxPerRun": 10}`) خرید
  قابل‌استطاعت با بهترین بازگشت سرمایه را روی یک تایمر انجام می‌دهد؛ `AutoBuySystem()` را پس از `IdleSystem()` اضافه کنید، هنگام
  قفل‌گشایی توسط بازیکن `enabled` را فعال کنید، و `whileAway:` را طوری بدهید که خریدار را بخواند و `runAutoBuyer(world, wallet, buyer)` را صدا بزند تا
  جبران آفلاین نیز خرید کند. `bestPurchase(world, wallet)` همان پیشنهاد را به‌عنوان یک تابع برمی‌گرداند (برای راهنمای «بعدی این را بخر»).
- **فراپیشرفت (Meta-progression):** یک *درخت استعداد* شامل گره‌های `ResearchNode` است که با ارز پرستیژ قیمت‌گذاری می‌شوند (`cost: {"stars": "1"}`، همراه با `requires` برای زنجیر کردن آن‌ها)
  و با `buyResearch` خریداری می‌شوند؛ دستاوردهای با `reward` بزرگ‌تر از ۱ از قبل ضرایب دائمی می‌دهند. برای حلقه‌های بازگشت روزانه،
  `LoginStreak(rewards: [...])` و `DailyQuests(pool: [...], perDay: 3, seed: s)` داده‌های سادهٔ ذخیره‌شده هستند: `streak.claim(now)` و
  `quests.rollover(now)` را در شروع و بازگشت برنامه صدا بزنید، رویدادهای بازی را با `quests.record('enemy_killed')` ثبت کنید و `Rewards` برگشتی
  را خودتان به کیف‌پول واریز کنید. تاریخ و seed یکسان در هر دستگاه مأموریت‌های یکسانی می‌سازد؛ عقب بردن ساعت هرگز زنجیرهٔ ورود (streak) را نمی‌شکند.
- **خودکارسازی نبرد موجی:** `WaveCombatConfig(automation: WaveAutomation(autoBuy: true, autoCast: true, autoRetry: true, autoAscend: true))` را بدهید.
  خرید خودکار هر `buyIntervalSeconds` ارزان‌ترین ارتقای قابل خرید را برمی‌دارد؛ اجرای خودکار مهارت (auto-cast) ضربه‌ها را هنگام آماده بودن شلیک می‌کند و وقتی جان
  قهرمان زیر `healBelow`/`guardBelow` بیاید درمان یا دفاع می‌کند؛ تلاش مجدد خودکار و صعود خودکار پس از `endingDelaySeconds` صفحهٔ نتیجه را ترک می‌کنند
  (پس از شکست دادن غول آخر، اگر `autoAscend` روشن باشد صعود می‌کند، وگرنه دوباره تلاش می‌کند). این شیء در هر فریم خوانده می‌شود، بنابراین بازی
  هنگام قفل‌گشایی توسط بازیکن کلیدهای آن را تغییر می‌دهد.
- **ارتقاهای هم‌افزایی:** `"bonusPerOwned": "0.01", "synergyOf": "grandma"` روی یک ارتقا، پس از خرید هدف را در
  `1 + bonusPerOwned * owned(synergyOf)` ضرب می‌کند (وقتی هر دو تنظیم شوند با `multiplier` ساده ترکیب می‌شود).
- **پژوهش:** `"research": [{"id": "mining", "cost": {"coins": "5000"}, "unlocks": ["mining"]}]` به‌همراه
  `"requires": ["mining"]` روی تولیدکننده/ارتقا. `ResearchPanel` / `buyResearch` هزینه را پرداخت و فناوری‌های `unlocks` را با `grantTech` فعال می‌کند.
- **جهش زمانی (Time warp):** `"timeWarps": [{"id": "hour", "seconds": 3600, "cost": {"gems": "1"}}]` — `TimeWarpPanel` /
  `buyTimeWarp` معادل همان تعداد ثانیه از درآمد *فعلی* را واریز می‌کند (نه با ضریب بازده آفلاین).
- **بلیت فصلی (Season pass):** `"seasonPass": {"id": "spring", "xpStat": "lifetime:coins", "tiers": [{"at": "100", "grant": {"gems": "1"}}]}`
  — XP از همان کلیدهای آماری دستاوردها استفاده می‌کند؛ `claimSeasonPass` (که از `checkAchievements` هم صدا زده می‌شود)
  منابع / ضرایب / فناوری‌ها را به‌ترتیب اعطا می‌کند. `SeasonPassPanel` پیشرفت را نمایش می‌دهد.
- **نام‌های بومی‌سازی‌شده:** `"nameKey": "gen.cursor"` را روی موجودیت‌ها بگذارید و `StringTable.fromFlatLocale` را از
  `assets/i18n/en.json` بارگذاری کنید؛ آن را به‌صورت `IdleController(strings:)` بدهید. فیلد `name` همچنان به‌عنوان پشتیبان باقی می‌ماند.
- **دو برابر کردن آفلاین:** `onDouble` را به `OfflineSummaryDialog` بدهید (یک تبلیغ جایزه‌دار نمایش دهید؛ در صورت کسب جایزه `true` برگردانید)، سپس وقتی دیالوگ `true` برگرداند
  `IdleSession.doubleOffline(summary)` را صدا بزنید. قالب به‌صورت پیش‌فرض `onDouble: () async => true` را شبیه‌سازی کرده است.
- **ماندگاری قالب‌بندی اعداد:** `IdleSettingsPanel(onStyleChanged:, onDecimalSeparatorChanged:)` — مقادیر را در
  `PlayerOptions` ذخیره کنید (قالب از کلیدهای سفارشی `numberStyle` / `decimalSeparator` استفاده می‌کند) و هنگام راه‌اندازی مجدد اعمال کنید.
- **تحلیل‌ها (Analytics):** (`IdleAnalytics`) خریدها، پرستیژها و بازگشت‌ها را از طریق مدیر آگاه از رضایت کاربر گزارش می‌کند.

## اعتماد: ساعت و فایل ذخیره {#trust-the-clock-and-the-save}

موتور یک انتخاب آگاهانه و ساده انجام داده است: **یک بازی Idle تک‌نفره به دستگاه اعتماد می‌کند**.

- *ساعت.* درآمد آفلاین از تفاضل دو زمان دستگاه به‌دست می‌آید. `OfflineProgress` هرگز
  زمان منفی (عقب رفتن ساعت) یا بیش از سقف پیکربندی‌شده را اعطا نمی‌کند؛ بنابراین جلو بردن ساعت
  در هر بار بازگشت حداکثر به اندازهٔ یک سقف زمانی درآمد می‌دهد که دقیقاً معادل صبر کردن است. زمان فقط از طریق
  `clock`ی که به `IdleSession` می‌دهید وارد می‌شود؛ بنابراین بازی‌ای که به امنیت بیشتری نیاز دارد می‌تواند بدون دست زدن به موتور، یک ساعت همگام‌سازی‌شده با سرور بدهد.
- *فایل ذخیره.* کنترلی‌جمع‌های (Checksums) `SaveCodec` خرابی داده را تشخیص می‌دهند، نه ویرایش دستی را: هر کسی می‌تواند عددی را تغییر دهد و دوباره امضا کند. این برای
  بازی‌ای که وضعیت مشترک ندارد کاملاً مناسب است.
- *وقتی کافی نیست.* جدول امتیازات (Leaderboards)، رویدادهای رقابتی یا خریدهای درون‌برنامه‌ای با پول واقعی نیازمند آن هستند که سرور
  مرجع باشد (زمان سرور، اعتبارسنجی خریدها و امتیازها در سمت سرور). این بخش بیرون از موتور است؛
  اقتصاد را قطعی (Deterministic) نگه دارید (که هست) تا سرور بتواند تاریخچهٔ ادعاشده را بازپخش و راستی‌آزمایی کند.

## نبرد موجی (نبرد خودکار عمودی) {#wave-combat-portrait-auto-fighter}

`zarvan_gameplay` لایهٔ نبرد این سبک را نیز در بر دارد که بر پایهٔ `zarvan_gameplay` قرار می‌گیرد و در بازی به هیچ کد Flutter نیاز ندارد.
`WaveCombatGame.load(levelAsset: ..., combat: ...)` کل بازی را می‌سازد (پیکربندی موتور + JSON مرحله، همراه با letterbox
و مقیاس‌پذیری متناسب با پنجره)؛ بنابراین `main` یک بازی تنها `runGame(await WaveCombatGame.load(...))` است. صحنهٔ آن،
`WaveCombatScene(level: ..., config: ...)`، یک اجرای کامل عمودی است: قهرمان راه می‌رود (پس‌زمینه با اختلاف منظر اسکرول می‌شود)،
به دشمن بعدی موج می‌رسد، به‌صورت خودکار می‌جنگد، پیش می‌رود و در نهایت به غول آخر می‌رسد؛ ضربه زدن پس از برد یا باخت
اجرا را از نو آغاز می‌کند. بازی دو چیز را تأمین می‌کند:

- `WaveCombatConfig` (در کد): محل قرارگیری دارایی‌های هنری (`heroStem`، `enemyRoot`، `backgroundDir`، برگه‌های جلوه)،
  اندازهٔ رسم مبارز، سرعت راه رفتن، پیام‌ها، و `HudLayout` (موقعیت‌ها، اندازه‌ها و رنگ‌های برچسب‌ها و
  نوارهای سلامت؛ همه بر حسب واحدهای جهان، مقادیر پیش‌فرض مناسب یک جهان عمودی `180x320` هستند) و یک `WaveUiArt` (هنر رابط کاربری تولیدشده که هر بخش آن اختیاری است:
  نوارهای سلامت تزئینی `SpriteHealthBar` از `ui_bars`، یک `WavePath` از گره‌های `ui_level_node` با خط جداکننده که پیشرفت در موج‌ها تا غول آخر را نشان می‌دهد، و یک طومار پوستی `ui_dialog_scroll` که پشت زیرنویس باز می‌شود).
  `WaveCombatGame.load` همچنین `splash:` (یک `SplashConfig`، ببینید [صفحهٔ آغازین](splash-screen.md)) و
  `viewportFit:` (`ViewportFit.cover` برای پر کردن صفحه، ببینید [رندرینگ](rendering.md)) را می‌پذیرد.
  `WaveCombatConfig.sun` (یک `SunLight`: نور گرمی که بقیهٔ صحنه را تاریک‌تر می‌کند) و
  `WaveCombatConfig.lights` (`SceneLight`های متصل به قهرمان، دشمن فعلی یا یک نقطهٔ ثابت با سوسو زدن اختیاری) اختیاری و به‌صورت پیش‌فرض خاموش هستند. مقادیر پیش‌فرض ملایم‌اند؛ آثاری که نورپردازی از پیش پخته‌شده دارند معمولاً
  به هیچ‌کدام نیاز ندارند.
- پیشرفت و حس نبرد، تماماً اختیاری روی `WaveCombatConfig`: `upgrades` (`HeroUpgrade`هایی که با سکهٔ حاصل از کشتن دشمنان خریده می‌شوند؛ نیازمند
  `WaveUiArt.buttonImage` یعنی برگهٔ `ui_button_atlas`) به‌همراه `coinsPerKill`/`bossCoins`؛ سکه‌ها و سطح‌ها در
  `WaveCombatGame.progress` نگهداری می‌شوند، بنابراین دکمهٔ **Retry** پس از شکست از موج ۱ با تمام موارد خریداری‌شده دوباره شروع می‌کند.
  `damageNumbers: DamageNumberStyle()` اعداد سبک RPG را روی هدف شناور می‌کند (بزرگ‌تر برای ضربه‌های سنگین‌تر، رنگ‌های گرم‌تر
  بر اساس وزن ضربه، طلایی و بزرگ‌تر برای ضربهٔ بحرانی، و یک کپی تیره در پشت برای خوانایی)؛ `hitFeedback: HitFeedback()` هنگام ضربه خوردن قهرمان
  پس‌رانی (knockback)، فلاش قرمز و لرزش دوربین و در ضربه‌های بحرانی لرزش شدیدتر به همراه جرقه اضافه می‌کند.
- عمق نبرد، باز هم اختیاری: دشمنان بر اساس `powers` و `phases` غول آخر در فایل‌های sidecar خود عمل می‌کنند که موتور
  آن‌ها را می‌شناسد (`EnemyPowers`: خشم زیر کسری از سلامت، جاخالی دادن، ضربهٔ اول قوی‌تر؛ سایر جلوه‌ها
  نادیده گرفته می‌شوند)؛ `windupSeconds` پیش‌درآمد هر حملهٔ دشمن را علامت می‌دهد (درخشش و «!») و `HitFeedback.hitStopSeconds`
  نبرد را روی ضربه‌های سنگین برای لحظه‌ای متوقف می‌کند؛ `comboBonusPerHit` از ضربه‌های پیاپی امتیاز کمبو می‌سازد.
  `random_waves` در JSON مرحله (`RandomWaves`) موج‌ها را درون بلوک‌ها بُر می‌زند، برخی را به دشمنان
  نخبهٔ سرسخت‌تر و بزرگ‌تر با سکهٔ بیشتر تبدیل می‌کند، و می‌تواند یک دشمن گنجینهٔ نادر و تقریباً بی‌خطر (با هنر یک دشمن انتخابی) اضافه کند که
  سکه‌های فراوانی می‌دهد؛ `WaveCombatConfig.waveSeed` یک اجرا را تکرارپذیر می‌کند.
- مهارت بازیکن و دسته‌ها (Squads)، هر دو اختیاری روی `WaveCombatConfig`. `timing: CombatTimingRules()` باعث می‌شود ضربه زدن در زمان
  علامت «!» دشمن، ضربهٔ او را **دفع (parry)** کند (حمله لغو می‌شود، پاداش ضدحمله باز می‌شود و نوار مهارت نهایی پر می‌شود)،
  و ضربه زدن درست پیش از فرود ضربهٔ خود قهرمان، آن را به یک **ضربهٔ زمان‌بندی‌شدهٔ** بحرانی قطعی تبدیل می‌کند. ضربه زدن بیرون از
  هر دو بازه خطا محسوب می‌شود و ضربه‌ها را برای لحظه‌ای قفل می‌کند تا تندتند زدن کار نکند. `squad: SquadRule()` یک یا
  دو دشمن ضعیف‌تر را پشت سر دشمن جلویی از موج‌های انتخابی اضافه می‌کند (غول‌های آخر و دشمنان گنجینه تنها می‌مانند)؛ ردیف پشتی
  کوچک‌تر رسم می‌شود، ضربه زدن روی یک دشمن تمرکز را روی او می‌گذارد و موج وقتی تمام می‌شود که کل دسته شکست بخورد. یک `HeroSkill` با
  `hitsAll: true` به همهٔ دشمنان زنده ضربه می‌زند و مهارتی با `ultimate: true` به‌جای زمان انتظار با نوار پرشونده کنترل می‌شود (دکمهٔ آن تا زمان آماده شدن درصد را نشان می‌دهد).
- چیدمان و حس نبردها، باز هم اختیاری. `UpgradeLayout(menu: true)` همهٔ دکمه‌ها را پشت یک دکمهٔ **Upgrades**
  پنهان می‌کند: ضربه زدن به آن بازی را متوقف کرده و یک کادر قاب‌شده (`WaveUiArt.panelImage`، یک قاب nine-slice؛ صحنهٔ
  پشتی زیر یک پردهٔ تیره محو می‌شود) باز می‌کند که مهارت‌ها و ارتقاها را در بر دارد؛ `iconOnly` دکمه‌های آیکونی را حداکثر با یک
  عدد کوچک رسم می‌کند. `enemyScale` دشمنان را کوچک‌تر از قهرمان رسم می‌کند، در حالی که پاهایشان روی خط زمین قهرمان قرار دارد؛
  `meleeLunge: true` باعث می‌شود دشمنان نزدیک‌زن هنگام پیش‌درآمد به سمت قهرمان هجوم ببرند (تا یک فاصلهٔ تصادفی) و پس از آن به عقب برگردند،
  در حالی که دشمنان دارای قابلیت رگبار تیر سر جایشان می‌مانند؛ اعضای دسته یکی‌یکی حمله می‌کنند؛
  `fightDelaySeconds` پس از توقف حرکت، برای لحظه‌ای ضربهٔ اول را نگه می‌دارد.
- تبدیل آن به یک بازی Idle، تماماً اختیاری روی `WaveCombatConfig`: **ذخیره‌سازی** (`WaveCombatGame.load(saveStore: await PrefsSaveStore.open())` سکه‌ها، ارتقاها، ستاره‌ها، تجهیزات و شمارنده‌ها را از طریق `HeroProgressStore` ماندگار می‌کند) و
  **درآمد آفلاین** (`offline: OfflineRule(...)` که در اجرای بعدی پرداخت و یک‌بار اعلام می‌شود)؛
  **نقاط بازرسی (checkpoints)** (`checkpointEvery: 5` از بهترین موج گردشده به پایین دوباره شروع می‌کند؛ دکمهٔ Retry نام آن را نمایش می‌دهد) و
  **پرستیژ** (`prestigeBonusPerStar`: پس از غول آخر، **Ascend** سکه‌ها و ارتقاها را با یک ستارهٔ دائمی معاوضه می‌کند)؛
  **مهارت‌ها** (`HeroSkill`: دکمه‌های ضربه، درمان یا دفاع با زمان انتظار، نیازمند `WaveUiArt.buttonImage`)؛
  **غنایم (loot)** (`LootTable`: دشمنان نخبه و گنجینه تجهیزاتی برای جایگاه‌های سلاح، زره و طلسم می‌اندازند)؛
  **وضعیت‌ها (conditions)** از قدرت‌های دشمن (خون‌ریزی، سم انباشته‌شونده، گیجی و رگبار کمانداران که بالای سر قهرمان نمایش داده می‌شوند)؛
  **رشته‌ها** (`WaveStrings`: هر واژه‌ای که صحنه رسم می‌کند، برای ترجمه)؛ خلاصهٔ اجرا و راهنماهای یک‌باره.
- آزمون: `metaLoader:` را به `WaveCombatScene` بدهید (و `loadAssets` را بازنویسی کنید) تا یک صحنهٔ کامل را بدون دارایی اجرا کنید.
- `LevelData` (JSON): شناسه‌های `wave` و `boss`، نقاط تکیه‌گاه قهرمان/دشمن، تعادل (`preview_hero_scale`،
  `preview_boss_scale`)، لایه‌های `parallax` با سرعت‌ها، `enemy_ramp` (`{"start": 0.5, "waves": 8}`: دشمنان اولیه ضعیف‌تر شروع می‌کنند و به قدرت کامل می‌رسند)، `hero_crit` (`{"chance": 0.2, "multiplier": 2}`) و `cues` (نشانه‌های انیمیشن به ازای هر وضعیت و فریم، مثلاً لرزش دوربین
  در فریمی که حمله فرود می‌آید).

مبارزان برای هر وضعیت یک برگه دارند (`<id>_idle`، `_attack`، `_death` که هرکدام یک فایل sidecar `.json` دارند) و یک
`history_fa`/`name` اختیاری برای HUD. قطعاتی که می‌توانید به‌تنهایی استفاده کنید: `AutoCombatSystem` (با `enabled` برای نگه داشتن آتش)،
`FighterDeathSystem`، `spawnFighter`، `DialogueCaption` (متنی که توسط `DialogueRunner` موتور تایپ می‌شود، همراه با یک
پس‌زمینهٔ اختیاری که با آن باز و بسته می‌شود)، رویدادهای `FighterHit` با `installCombatFx` (جرقه، خط برش و دود مرگ قرارگرفته
روی سیلوئت مدافع، انفجار ذرات)، `WalkPhase`، `WaveProgress`، `SceneHud`. سازوکارهای عمومی اسپرایت، محور (pivot)،
جلوه و اختلاف منظر در [رندرینگ](rendering.md#animation) قرار دارند.

## تنظیم و تعادل‌سازی بدون بازی کردن {#tuning-without-playing}

`simulateIdle` (همچنین `zarvan idle simulate` و عملیات `idle.simulate` در MCP/REST) یک فایل تعریف را با یک
راهبرد حریصانهٔ قطعی (Deterministic) بازی می‌کند (بهترین بازگشت سرمایه را می‌خرد و دقیقاً به اندازهٔ کافی صبر می‌کند) و گزارش می‌دهد درآمد چه زمانی به هر
توان ده می‌رسد، چه زمانی دستاوردها و پرستیژها رخ می‌دهند و چرا یک طراحی به بن‌بست می‌رسد. وقتی `prestigeAt` تنظیم شده باشد،
**تمام** لایه‌هایی که به آستانه رسیده‌اند پرستیژ می‌کند (ابتدا لایه‌های بالاتر تا صعود آماده به‌خاطر
پرستیژهای ارزان‌تر لایهٔ اول گرسنه نماند)؛ در حالی که یک چالش در حال اجراست پرستیژ نمی‌کند (چون اجرای چالش را پاک می‌کند).
چالش‌های ناتمام به ترتیب تعریف به‌محض آنکه هیچ چالشی فعال نباشد آغاز می‌شوند (`playChallenges: false`
از آن‌ها می‌گذرد):

```bash
zarvan idle validate path/to/bakery/assets/idle_game.json
zarvan idle simulate path/to/bakery/assets/idle_game.json --days 3 --prestige-at 1.0
```

از درون مخزن موتور نیز می‌توانید این دستور را در
`packages/zarvan_gameplay` اجرا کنید:
`dart run tool/simulate.dart example/cookie_clicker.json --days 3 --prestige-at 1.0`. از آن برای بررسی این موضوع استفاده کنید که آغاز بازی به دیوار نخورد و پرستیژ در زمان معقولی
به‌صرفه باشد؛ این شبیه‌ساز یک خط پایهٔ منصفانه است، نه یک بازیکن بهینه.

## دکمه‌های آیکونی و کلیپ راه رفتن

به `WaveUiArt(iconsStem: 'assets/ui/ui_icons')` یک نوار از آیکون‌های مربعی بدهید (یک `<stem>.png` به‌همراه `.json` شامل `cell`/`gap`/`frames`، یک آیکون به ازای هر فریم) و `icon:` را روی یک `HeroUpgrade` یا `HeroSkill` تنظیم کنید تا آن فریم در سمت چپ دکمه‌اش رسم شود؛ دکمه‌های بدون اندیس به‌صورت متنی باقی می‌مانند.

قهرمانی که `<heroStem>_walk.png` + `.json` را همراه داشته باشد، آن کلیپ را به‌صورت حلقه‌ای هنگام جابه‌جایی توسط `WalkPhase` بین نبردها پخش می‌کند و سپس به وضعیت استراحت بازمی‌گردد. بدون آن برگه هیچ تغییری رخ نمی‌دهد.
