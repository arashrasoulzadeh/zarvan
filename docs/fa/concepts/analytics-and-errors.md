---
title: تحلیل‌گر و گزارش خطا
description: سیستم‌های اختیاری تحلیل‌گر (AnalyticsManager و zarvan_analytics) و گزارش خطا (ErrorReportingManager) همراه با چک‌لیست حریم خصوصی در زروان.
---

# تحلیل‌گر و گزارش خطا

دو سیستم جداگانه و اختیاری. هیچ‌کدام تا زمانی که یک **provider** یا **reporter** ثبت نکنید کاری انجام نمی‌دهند و به‌صورت پیش‌فرض هیچ چیزی به جایی ارسال نمی‌شود.

نمونه‌ها توسط `packages/zarvan_flutter/test/doc_examples_error_reporting_test.dart` و
`packages/zarvan_core/test/analytics_test.dart` اجرا می‌شوند.

## تحلیل‌گر (`zarvan_core`)

`AnalyticsManager.instance` رویدادها را به `AnalyticsProvider`های شما پخش می‌کند.

```dart
await AnalyticsManager.instance.initialize(
  providers: [ConsoleAnalyticsProvider()],      // چاپ می‌کند؛ برای بک‌اند واقعی نسخهٔ خودتان را بنویسید
  flushInterval: const Duration(minutes: 5),
);

final analytics = AnalyticsManager.instance;
await analytics.logLevelStart('1-1');
await analytics.logLevelComplete('1-1', score: 1200, stars: 3, time: const Duration(seconds: 94));
await analytics.log('boss_defeated', {'boss': 'warden'});
await analytics.logScreenView('main_menu');
```

- `initialize` متد `initialize` هر provider را اجرا می‌کند، یک شناسهٔ نشست (session id) شروع می‌کند و `session_start` را ثبت می‌کند. فراخوانی دوم نادیده گرفته می‌شود.
- متدهای کمکی (`logLevelStart/Complete/Fail`، `logAchievement`، `logPurchase`) فقط `log` را با نام‌های قراردادی از `AnalyticsEvents` صدا می‌زنند.
- رویدادها همچنین برای دیباگ در یک صف محدود درون‌حافظه‌ای (۱۰۰۰ تایی) نگه داشته می‌شوند: `getQueuedEvents()`. این یک صف آفلاین ماندگار **نیست**؛ با راه‌اندازی مجدد از بین می‌رود.
- `onPause` / `onResume` (آن‌ها را از چرخهٔ حیات برنامه صدا بزنید) ثبت را متوقف و از سر می‌گیرند؛ رویدادهایی که در حالت مکث ثبت شوند دور ریخته می‌شوند.
- providerای که خطا پرتاب کند در کنسول گزارش می‌شود و روی بقیه تأثیری نمی‌گذارد.

### احترام به انتخاب بازیکن

```dart
analytics.setConsent(false);   // هیچ چیزی در صف قرار نمی‌گیرد یا ارسال نمی‌شود؛ هرچه در صف است دور ریخته می‌شود
analytics.setConsent(true);    // از سرگیری
analytics.hasConsent;
```

رضایت به‌صورت پیش‌فرض **روشن** است، زیرا تحلیل‌گر تنها زمانی عمل می‌کند که شما یک provider ثبت کرده باشید. بازی‌ای که باید ابتدا اجازه بگیرد، پیش از `initialize` متد `setConsent(false)` را صدا می‌زند و وقتی بازیکن موافقت کرد `setConsent(true)` را فراخوانی می‌کند. داده‌های شخصی را از payload رویدادها و `userId` دور نگه دارید؛ payloadها به هر provider ارسال می‌شوند.

## کلاینت تحلیل‌گر Eye (`zarvan_analytics`)

[`zarvan_analytics`](../packages/zarvan_analytics.md) یک کلاینت مستقل از Flutter برای جمع‌آوری‌کنندهٔ Eye و مستقل از `AnalyticsManager` است. زمانی از آن استفاده کنید که نشست‌ها، یک شناسهٔ نصب ناشناس پایدار و یک صف تلاش مجدد آفلاین می‌خواهید.

```dart
final eye = await EyeClient.init(EyeOptions(
  endpoint: const String.fromEnvironment('EYE_ENDPOINT'),
  apiKey: const String.fromEnvironment('EYE_API_KEY'),
  tenantId: 'my-game',
  installationStore: myInstallationStore, // شناسه را در اجراهای مختلف نگه می‌دارد
  queueStore: myQueueStore,               // رویدادهای ارسال‌نشده را بازیابی می‌کند
  redactKeys: {'email', 'token', 'password'},
));
eye.levelStarted('forest_01');
eye.levelCompleted('forest_01', duration: const Duration(seconds: 42));
await eye.flush();
```

- یک کلاینت را برای طول عمر پردازش نگه دارید؛ `init` نشست راه‌اندازی را می‌سازد.
- این بسته هیچ کتابخانهٔ ذخیره‌سازی خاصی را تحمیل نمی‌کند: شما `EyeInstallationStore` و `EyeQueueStore` را پیاده‌سازی می‌کنید.
- `GameActivity` رویدادهای focus، idle و `game_time` را از کال‌بک‌های ورودی و چرخهٔ حیات شما منتشر می‌کند.
- `redactKeys` و `maxPayloadBytes` آنچه را از دستگاه خارج می‌شود محدود می‌کنند؛ دسته‌های ناموفق دوباره تلاش می‌شوند.

## گزارش خطا (`zarvan_flutter`)

`ErrorReportingManager.instance` خطاها را به `ErrorReporter`های شما ارسال می‌کند. گزارشگرهای همراه بسته:
`ConsoleErrorReporter`، `NoOpErrorReporter`، `SentryErrorReporter` (به API تحت HTTP سنتری ارسال می‌کند)،
`CustomHttpReporter` (JSON را به نقطهٔ پایانی شما ارسال می‌کند) و `MultiErrorReporter` (به چند گزارشگر پخش می‌کند).

!!! warning "`FirebaseCrashlyticsReporter` و `GooglePlayReporter` جای‌نگهدار (placeholder) هستند"
    آن‌ها شکل درستی دارند اما بدنه‌شان طرح‌های کامنت‌شده است: Firebase یا Google Play را صدا نمی‌زنند، زیرا موتور به آن SDKها وابسته نیست. به‌عنوان الگو از آن‌ها استفاده کنید (در زیرکلاس `ErrorReporter` خودتان `FirebaseCrashlytics.instance.recordError` را صدا بزنید) به جای اینکه انتظار داشته باشید گزارش‌ها ارسال شوند.

```dart
await ErrorReportingManager.instance.initialize(
  reporters: [ConsoleErrorReporter()],
  captureFlutterErrors: true,     // FlutterError.onError
  captureDartErrors: true,        // PlatformDispatcher.onError (خطاهای async گرفته‌نشده، به‌عنوان fatal)
);

final errors = ErrorReportingManager.instance;
await errors.setUserContext(userId: 'player-42');     // یک شناسهٔ کدر (opaque)، نه ایمیل، در صورت امکان
await errors.setTags({'build': 'release'});

await errors.reportError(StateError('boom'), context: 'loading level', severity: ErrorSeverity.warning);
await 'low on memory'.reportAsError(severity: ErrorSeverity.info);

await runWithErrorReporting(() => saveGame(), context: 'save');   // گزارش می‌دهد، سپس دوباره پرتاب می‌کند
```

- سطوح شدت (Severities): `info`، `warning`، `error`، `fatal`.
- هر گزارش شامل مهر زمانی (timestamp)، شناسهٔ نشست و `platform` (`android`، `ios`، `web` و غیره) است. نام پلتفرم روی وب نیز کار می‌کند؛ عمداً از `dart:io` استفاده نمی‌کند.
- گزارشگری که شکست بخورد گرفته شده و لاگ می‌شود؛ بنابراین گزارش‌دهی هرگز نمی‌تواند بازی را کرش کند.
- ۱۰۰ خطای اخیر در حافظه نگه داشته می‌شوند (`getPendingErrors()`) برای دکمهٔ «ارسال گزارش‌ها».
- `initialize` در صورت درخواست، `FlutterError.onError` و `PlatformDispatcher.onError` را جایگزین می‌کند. در تست‌ها مانند نمونه، برای هر دو `false` بفرستید.

## چک‌لیست حریم خصوصی

- در جاهایی که لازم است پیش از فعال‌سازی تحلیل‌گر اجازه بگیرید و پاسخ را به `setConsent` متصل کنید.
- نام، ایمیل یا متن آزاد را در payload رویدادها یا فیلد `extra` خطاها قرار ندهید.
- ردیابی‌های پشته (Stack traces) می‌توانند شامل مسیر فایل‌ها و گاهی داده‌ها باشند؛ اگر اهمیت دارد در یک گزارشگر سفارشی آن‌ها را پاک‌سازی (scrub) کنید.
