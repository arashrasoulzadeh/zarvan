---
title: zarvan_achievements
description: کاتالوگ‌های دستاوردهای داده‌محور و قابل‌استفادهٔ مجدد در Dart خالص با پیگیری پیشرفت، رویدادهای بازشدن و ذخیرهٔ JSON قابل‌حمل.
---

# zarvan_achievements

**زمان اجرا:** Dart خالص · **مخاطب:** بازی‌سازان · **وابستگی‌ها:** ندارد

کاتالوگ‌های دستاوردهای داده‌محور و قابل‌استفادهٔ مجدد بسازید، بدون آنکه ردیاب را به یک بازی، رندرکننده یا کتابخانهٔ ذخیره‌سازی خاص وابسته کنید. بازی شما تغییرات معتبر معیارها را گزارش می‌دهد، وضعیت JSON ردیاب را در کنار فایل ذخیرهٔ خود نگه می‌دارد، و خود تصمیم می‌گیرد چگونه بازشدن دستاوردها را نمایش دهد یا پاداش‌ها را اعطا کند.

## محتویات بسته

| بخش | کاربرد |
|---|---|
| `AchievementCatalog` | اعتبارسنجی تعریف‌های تغییرناپذیر بارگذاری‌شده از JSON یا ساخته‌شده در Dart. |
| `AchievementTracker` | پیگیری شمارنده‌های تعریف‌شده، گرفتن اسنپ‌شات از پیشرفت، بازیابی دادهٔ ذخیره و انتشار رویدادهای بازشدن برای نخستین بار. |
| `AchievementRequirementMode` | ترکیب پیش‌نیازها با حالت تکمیل `all` (پیش‌فرض) یا `any`. |
| `replaceCatalog` | اعمال کاتالوگ جدید در زمان اجرا همراه با حفظ شمارنده‌های سازگار و شناسه‌های کسب‌شده. |
| `AchievementProgress` | گزارش مقدارهای فعلی، هدف‌ها، وضعیت بازشدن و کسر پیشرفت تکمیل. |

## شروع سریع

```dart
import 'dart:convert';

import 'package:zarvan_achievements/zarvan_achievements.dart';

const catalogJson = '{"version":1,"achievements":[{"id":"first_coin","title":"First coin","description":"Collect your first coin.","requirements":[{"metric":"coins_collected","target":1}]}]}';
final saveData = <String, dynamic>{};
void showUnlock(String title) => print('Unlocked: $title');

final catalog = AchievementCatalog.fromJson(jsonDecode(catalogJson));
final tracker = AchievementTracker(
  catalog,
  saveData: saveData['achievements'],
);

tracker.listen((event) => showUnlock(event.achievement.title));
tracker.record('coins_collected');
saveData['achievements'] = tracker.toJson();
```

نام معیارها در اختیار بازی است: پس از یک رویداد اعتبارسنجی‌شده در گیم‌پلی — مانند برداشتن سکه — متد `record` را فراخوانی کنید. هر دستاورد یک یا چند هدف عدد صحیح مثبت دارد. به صورت پیش‌فرض باید همهٔ هدف‌ها برآورده شوند؛ مقدار `"mode": "any"` هنگامی که هر یک از هدف‌ها برآورده شود، دستاورد را تکمیل می‌کند.

```json
{
  "version": 1,
  "achievements": [
    {
      "id": "first_coin",
      "title": "First coin",
      "description": "Collect your first coin.",
      "category": "exploration",
      "icon": "coin",
      "requirements": [{"metric": "coins_collected", "target": 1}]
    },
    {
      "id": "versatile",
      "title": "Versatile",
      "description": "Reach either milestone.",
      "mode": "any",
      "requirements": [
        {"metric": "coins_collected", "target": 20},
        {"metric": "enemies_defeated", "target": 5}
      ]
    }
  ]
}
```

کاتالوگ‌ها را می‌توان در طول بازی برای محتوای فصلی یا دانلودشده جایگزین کرد. ردیاب شمارنده‌هایی را که همچنان در کاتالوگ جایگزین تعریف شده‌اند حفظ می‌کند، شناسه‌های کسب‌شده‌ای را که در کاتالوگ باقی مانده‌اند نگه می‌دارد و هدف‌های جدید را با پیشرفت حفظ‌شده بررسی می‌کند. کد معتبر بازی همچنان تصمیم می‌گیرد کدام معیارها پیش بروند.

```dart
const seasonJson = '{"version":1,"achievements":[]}';
final newlyUnlocked = tracker.replaceCatalog(
  AchievementCatalog.fromJson(jsonDecode(seasonJson)),
);
saveData['achievements'] = tracker.toJson();
```

## مرز اعتماد

اندازهٔ کاتالوگ‌ها، شناسه‌ها، رشته‌ها، هدف‌ها و افزایش معیارها دارای کران و محدودیت هستند. معیارهای ناشناخته رد می‌شوند، تعریف‌های کاتالوگ در اسنپ‌شات‌های تغییرناپذیر کپی می‌شوند، و ذخیره‌های بازیابی‌شده داده‌های ناشناخته را دور می‌ریزند و شناسه‌های بازشده را از روی پیشرفت استخراج می‌کنند. محتوای داده‌ای نمی‌تواند کد اجرا کند یا هندلرهای پاداش را فراخوانی نماید.

این سیستم یک پیشرفت سمت کلاینت است و در برابر دستکاری فایل ذخیره یا کلاینت پچ‌شده مصون نیست. پیش از اعطای امتیازات باارزش آنلاین، پیشرفت را در سرور اعتبارسنجی کنید. این بسته آگاهانه ویجت‌ها، بومی‌سازی، ذخیره‌سازی و تحویل پاداش را به بازی مصرف‌کننده واگذار می‌کند.

## نصب

این بسته هنوز در pub.dev منتشر نشده است. از طریق منبع Git مخزن به آن وابستگی اضافه کنید:

```yaml
dependencies:
  zarvan_achievements:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_achievements
      ref: main
```

برای مثال‌های بیشتر [README بسته](../../../packages/zarvan_achievements/README.md) و برای تغییرات [فهرست تغییرات](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_achievements/CHANGELOG.md) را ببینید.

## ترتیب نمایش دستاوردها

این بسته تابع `sortAchievementProgress` را برای ترتیب نمایش پایدار خروجی می‌دهد: موارد بازشده در ابتدا می‌آیند، پس از آن موارد با کسر پیشرفت بیشتر قرار می‌گیرند، و مواردی که وضعیت برابر دارند ترتیب ورودی خود را حفظ می‌کنند. فراخواننده callbackهای بازشدن و درصد تکمیل را فراهم می‌کند تا مرتب‌سازی با آبجکت‌های وضعیت اختصاصی بازی و بدون وابستگی به هیچ فریم‌ورک رابط کاربری کار کند.

```dart
final sample = [
  (earned: false, progress: .75),
  (earned: true, progress: 1.0),
];
final ordered = sortAchievementProgress(
  sample,
  isUnlocked: (status) => status.earned,
  completion: (status) => status.progress,
);
```

مقدارهای تکمیل در بازهٔ `0..1` محدود می‌شوند؛ مقدارهای نامتناهی به عنوان صفر در نظر گرفته می‌شوند. لیست بازگشتی تغییرناپذیر است.
