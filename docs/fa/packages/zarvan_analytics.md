---
title: "zarvan_analytics"
description: "کلاینت تحلیلی Dart خالص برای گردآورندهٔ Eye با دسته‌بندی خودکار، صف آفلاین ماندگار، شناسهٔ نصب، سانسور کلیدهای حساس و ابزارهای چرخهٔ حیات بازی."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">DART خالص · بستهٔ سرویس · وابسته به http فقط</p>

# zarvan_analytics

**زمان اجرا:** Dart خالص (بدون Flutter) · **مخاطب:** بازی‌سازان، توسعه‌دهندگان بک‌اند و CLI · **وابستگی‌ها:** فقط `http`

یک کلاینت Dart بدون نیاز به Flutter برای [گردآورندهٔ آنالیتیکس Eye](https://github.com/arashrasoulzadeh/eye). از آن در بازی Flutter، شبیه‌سازی بی‌سر، سرویس بک‌اند یا ابزار CLI استفاده کنید. این بسته نشست‌های شروع، شناسهٔ نصب ناشناس، دسته‌بندی محدود، صف آفلاین ماندگار، پنهان‌سازی کلیدهای حساس و ردیابی فعالیت پیش‌زمینه را مدیریت می‌کند.

</div>

## محتویات بسته

| خروجی | نوع | کاربرد |
|---|---|---|
| `EyeClient` | کلاینت آنالیتیکس | متدهای `EyeClient.init`، `ensureSession`، `track`، `identify`، `login`، `logout`، `clearIdentity`، `flush` و `close`، به‌همراه توابع کمکی بازی (`levelStarted`، `levelCompleted`، `levelFailed`، `purchase`، `adWatched`، `trackError`، `achievementUnlocked`، `quest`، `checkpointReached`، `currencyChanged`، `itemAcquired`، `tutorialStep`). |
| `EyeOptions` | پیکربندی | تنظیم `endpoint`، `apiKey`، `tenantId`، `maxBufferSize` (پیش‌فرض `1000`)، `batchSize` (پیش‌فرض `20`)، `flushInterval` (پیش‌فرض `5s`)، `metadata`، `maxPayloadBytes` (پیش‌فرض `64 KiB`)، `redactKeys`، `installationStore`، `queueStore` و `httpClient` اختیاری. |
| `EyeInstallationStore`، `EyeQueueStore` | رابط‌های ذخیره‌سازی | قراردادهای ذخیره‌سازی که با `shared_preferences` یا فایل JSON محلی پیاده‌سازی می‌کنید؛ `zarvan_analytics` هیچ کتابخانهٔ ذخیره‌سازی را تحمیل نمی‌کند. |
| `MemoryEyeInstallationStore`، `MemoryEyeQueueStore` | مخازن درون‌حافظه‌ای | پیاده‌سازی‌های غیرماندگار مناسب برای تست‌های واحد و فرایندهای کوتاه‌مدت. |
| `GameActivity` | ردیاب چرخهٔ حیات | انتشار رویدادهای `game_focused`، `game_blurred`، `game_idle`، `game_resumed` و `game_time` دوره‌ای/نهایی با تایمرهای `idleAfter` و `heartbeat`. |
| `EyeEvent`، `EyeRequestException` | انواع داده و خطا | مدل سریال‌پذیر رویداد `/ingest` (`toJson`/`fromJson`) و استثنای رد درخواست از سوی گردآورنده. |

## مثال سریع

```dart
import 'package:zarvan_analytics/zarvan_analytics.dart';

Future<void> runWithAnalytics() async {
  final eye = await EyeClient.init(
    EyeOptions(
      endpoint: const String.fromEnvironment('EYE_ENDPOINT'),
      apiKey: const String.fromEnvironment('EYE_API_KEY'),
      tenantId: 'my-game',
      installationStore: MemoryEyeInstallationStore(), // در محیط واقعی از مخزن ماندگار استفاده کنید
      queueStore: MemoryEyeQueueStore(),
      metadata: const {'app_version': '1.0.0', 'platform': 'macos'},
      redactKeys: const {'email', 'token', 'password'},
    ),
  );

  final activity = GameActivity(eye);
  eye.levelStarted('forest_01');
  eye.currencyChanged('gold', 50, spent: false);
  eye.levelCompleted('forest_01', duration: const Duration(seconds: 42));

  // هنگام خروج از بازی:
  activity.close();
  await eye.flush();
  eye.close();
}
```

## نکات مهم و بهترین روش‌ها

!!! warning "در طول عمر فرایند یک `EyeClient` نگه دارید و یک بار مقداردهی کنید"
    در زمان راه‌اندازی و پیش از ساخت صحنه‌ها، `await EyeClient.init(...)` را یک بار صدا بزنید و برای هر صحنه کلاینت جدید نسازید. `init` پیش از بازگشت سه کار انجام می‌دهد: خواندن یا ساخت `anonymous_user_id` پایدار، ایجاد نشست شروع (`ensureSession`) و بازیابی رویدادهای باقی‌مانده در `EyeQueueStore`. فراخوانی `track()` روی `EyeClient(...)` پیش از موفقیت `ensureSession()` خطای `StateError` پرتاب می‌کند.

!!! note "صف‌بندی آفلاین و رفتار `flush`"
    وقتی `EyeQueueStore` ارائه شود، هر فراخوانی `track()` بافر محدود (تا سقف `maxBufferSize` با حذف قدیمی‌ترین رویداد هنگام پر شدن) را ذخیره می‌کند. اگر `flush()` به دلیل قطعی شبکه یا خطای سرور شکست بخورد، دستهٔ ارسال‌نشده دوباره به ابتدای بافر بازگردانده شده و برای تلاش مجدد در `queueStore` نوشته می‌شود؛ رکوردهای خراب هنگام بازیابی نادیده گرفته می‌شوند و فراخوانی‌های هم‌زمان `flush()` ادغام می‌گردند.

!!! tip "سانسور کلیدهای حساس (PII) و محدودیت حجم Payload"
    نام فیلدهای حساس را در `EyeOptions.redactKeys` قرار دهید؛ کلیدهای هم‌نام (بدون حساسیت به حروف کوچک و بزرگ) در `payload` و `dims` پیش از خروج از کلاینت با `'[REDACTED]'` جایگزین می‌شوند. داده‌هایی با حجم بیشتر از `maxPayloadBytes` در `track()` خطای `ArgumentError` می‌دهند. برای مدیریت کاربر احراز هویت‌شده ضمن حفظ `anonymous_user_id` نصب، از `login()` و `logout()` استفاده کنید.

## نصب

هنوز در pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابستگی اضافه کنید، همان‌طور که دستور `zarvan create` پروژه‌های تولیدشده را متصل می‌کند:

```yaml
dependencies:
  zarvan_analytics:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_analytics
      ref: main
```

## گام‌های بعدی

- برای آشنایی با معماری کلان آنالیتیکس و گزارش خطا، [آنالیتیکس و گزارش خطا](../concepts/analytics-and-errors.md) را بخوانید.
- ببینید `zarvan_gameplay` چگونه رویدادهای نشست را با `QuizAnalyticsObserver` متصل می‌کند: [`zarvan_gameplay`](zarvan_gameplay.md).
- ببینید: [سورس و README](../../../packages/zarvan_analytics/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_analytics))، [فهرست تغییرات](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_analytics/CHANGELOG.md) و [همهٔ بسته‌ها](../packages.md).
