---
title: "مرجع API"
description: "فهرست کامل URIهای ایمپورت عمومی، محیط اجرا و نقاط ورود کلیدی همهٔ ۱۹ بستهٔ ZARVAN به همراه مستندات HTML و جداول مرجع."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">مرجع API · همهٔ ۱۹ بسته · نقاط ورود عمومی</p>

# مرجع API

مرجع اصلی و معتبر، **کامنت‌های مستندسازی در کد منبع** هستند — هر کلاس، فیلد و تابع عمومی دارای مستنداتی است که علاوه بر «چیستی»، دلیل و «چرایی» آن را هم توضیح می‌دهد. از این صفحه برای یافتن URI دقیق ایمپورت `package:`، نوع محیط اجرا و نقاط ورود اصلی تمامی ۱۹ بستهٔ زروان (ZARVAN) استفاده کنید.
</div>

## ۱. همهٔ ۱۹ بسته و URIهای ایمپورت عمومی

تنها نمادهایی که از کتابخانهٔ سطح بالای هر بسته (`lib/<package>.dart`) و کتابخانه‌های همراه مستندشده export می‌شوند جزو API عمومی هستند؛ هر چیزی زیر `lib/src/` جزئیات پیاده‌سازی داخلی محسوب می‌شود.

### هسته و داده (Dart خالص)

| بسته | URI ایمپورت عمومی | محیط اجرا | نقاط ورود کلیدی عمومی | مستندات |
|---|---|---|---|---|
| `zarvan_core` | `package:zarvan_core/zarvan_core.dart` | Dart خالص (`^3.9.0`) | `World`، `GameBuilder`، `GameLoop`، `WorldQuery`، `WorldCommands`، `EventBus`، `Position`، `Velocity`، `Collider`، `TileMap`، `Level`، `WorldView`، `Behavior`، `BehaviorRegistry`، `registerCoreComponents` | [بسته](packages/zarvan_core.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_core/) |
| `zarvan_schema` | `package:zarvan_schema/zarvan_schema.dart` | Dart خالص (`^3.9.0`) | `FieldSchema`، `FieldType`، `ComponentSchema`، `allComponentSchemas`، `didYouMean` | [بسته](packages/zarvan_schema.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_schema/) |
| `zarvan_database` | `package:zarvan_database/zarvan_database.dart` | Dart خالص (`^3.9.0`) | `Database`، `DatabaseStorage`، `DatabaseSchema`، `DatabaseCipher`، `DatabaseMigration` | [بسته](packages/zarvan_database.md) |
| `zarvan_assets` | `package:zarvan_assets/zarvan_assets.dart` | Dart خالص (`^3.9.0`) | `ZarvanAssetArchive`، `ZarvanAssetArchiveFile`، `ZarvanAssetPackBuilder`، `ZarvanAssetManifest`، `RemotePackClient` | [بسته](packages/zarvan_assets.md) |
| `zarvan_achievements` | `package:zarvan_achievements/zarvan_achievements.dart` | Dart خالص (`^3.9.0`) | `Achievement`، `AchievementCatalog`، `AchievementTracker`، `AchievementUnlocked` | [بسته](packages/zarvan_achievements.md) |

### پوسته، رابط کاربری و ژانرها (Flutter)

| بسته | URI ایمپورت عمومی | محیط اجرا | نقاط ورود کلیدی عمومی | مستندات |
|---|---|---|---|---|
| `zarvan_flutter` | `package:zarvan_flutter/zarvan_flutter.dart` | Flutter (`^3.9.0`) | `Game`، `Scene`، `EngineView`، `Camera`، `CameraRig`، `InputController`، `AudioManager`، `SaveGame`، `SpriteAtlas`، `SpriteAtlasCatalog`، `Light2D`، `ShaderPostFx`، `registerFlutterComponents` | [بسته](packages/zarvan_flutter.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_flutter/) |
| `zarvan_ui` | `package:zarvan_ui/zarvan_ui.dart` | Flutter دسکتاپ UI (`^3.9.0`) | `ZarvanUiComponents`، `ZarvanUiScope`، `ZarvanDesktopComponents`، `ZarvanDesktopApp`، `ZarvanDesktopThemeData`، `ZarvanDesktopPalette` | [بسته](packages/zarvan_ui.md) |
| `zarvan_platformer` | `package:zarvan_platformer/zarvan_platformer.dart` | Flutter (`^3.9.0`) | `installPlatformerSystems`، `registerPlatformerComponents`، `Gravity`، `PlatformBody`، `PlatformerController`، `Health`، `Weapon`، `TileCollisionSystem`، `PatrolBehavior`، `FollowBehavior` | [بسته](packages/zarvan_platformer.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_platformer/) |
| `zarvan_strategy` | `package:zarvan_strategy/zarvan_strategy.dart` | Flutter (`^3.9.0`) | `installStrategySystems`، `spawnStrategyUnit`، `TurnGame`، `MoveRangeHighlightSystem`، `FogShadeSystem` | [بسته](packages/zarvan_strategy.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_strategy/) |
| `zarvan_idle` | `package:zarvan_idle/zarvan_idle.dart` | Flutter (`^3.9.0`) | `IdleController`، `IdleSession`، صفحات و ویجت‌های idle، به همراه خروجی `zarvan_core_idle.dart` از طریق `zarvan_idle_logic.dart` | [بسته](packages/zarvan_idle.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_idle/) |
| `zarvan_quiz` | `package:zarvan_quiz/zarvan_quiz.dart` | Flutter (`^3.9.0`) | `QuizSession`، `QuizEvent`، `QuizContentRepository`، `QuizContentDatabase`، صفحات آزمون رسم‌شده توسط موتور، و `zarvan_core_quiz.dart` | [بسته](packages/zarvan_quiz.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_quiz/) |

### ابزارهای عامل، بیلد و خط فرمان (Dart خالص)

| بسته | URI ایمپورت عمومی / نقطه ورود | محیط اجرا | نقاط ورود کلیدی عمومی | مستندات |
|---|---|---|---|---|
| `zarvan_api` | `package:zarvan_api/zarvan_api.dart` | Dart خالص (`^3.9.0`) | سرور MCP stdio/session، سرور HTTP REST و JSON-RPC، تولیدکنندهٔ OpenAPI، `buildServerParser` | [بسته](packages/zarvan_api.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_api/) |
| `zarvan_cli` | فایل اجرایی `zarvan` (`bin/zarvan.dart`) | Dart خالص (`^3.9.0`) | به‌صورت کتابخانه import نمی‌شود — دستورات `zarvan create`، `upgrade`، `lint`، `pack-assets`، `pack-configured-assets`، `build`، `build-release`، `idle`، `db`، `studio` و هم‌ارزی ۱:۱ عملیات‌ها را ارائه می‌دهد | [بسته](packages/zarvan_cli.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_cli/) |
| `zarvan_build` | `package:zarvan_build/zarvan_build.dart` | Dart خالص (`^3.9.0`) | `PipelineRunner`، `PipelineStepHandler`، `PipelineStepContext`، `PipelineConfig`، `PipelineCache`، `PipelineEvent` | [بسته](packages/zarvan_build.md) |

### استودیو و افزونه‌ها (Flutter دسکتاپ)

| بسته | URI ایمپورت عمومی | محیط اجرا | نقاط ورود کلیدی عمومی | مستندات |
|---|---|---|---|---|
| `zarvan_studio` | `package:zarvan_studio/zarvan_studio.dart` | برنامهٔ Flutter دسکتاپ (`^3.10.8`) | `ZarvanStudioApp`، به همراه export افزونه‌ها (`studio_extensions.dart`) و `main.dart` دسکتاپ | [بسته](packages/zarvan_studio.md) · [برنامه‌های دسکتاپ](desktop-apps.md) |
| `zarvan_studio_api` | `package:zarvan_studio_api/zarvan_studio_api.dart` | Flutter (`^3.10.8`) | `FieldEditorContext`، `FieldEditorBuilder`، `StudioProjectPageContext`، `PreviewSetup`، قرارداد افزونه‌های Studio | [بسته](packages/zarvan_studio_api.md) |
| `zarvan_ads_studio` | `package:zarvan_ads_studio/zarvan_ads_studio.dart` | ابزار Flutter دسکتاپ (`^3.10.8`) | `registerZarvanAdsStudio` (صفحهٔ تنظیمات تبلیغات متعلق به `zarvan_ads` در میزبان‌های Studio) | [بسته](packages/zarvan_ads_studio.md) |

### سرویس‌ها (آنالیتیکس و تبلیغات)

| بسته | URI ایمپورت عمومی | محیط اجرا | نقاط ورود کلیدی عمومی | مستندات |
|---|---|---|---|---|
| `zarvan_eye` | `package:zarvan_eye/zarvan_eye.dart` | Dart خالص (`^3.9.0`) | `EyeClient`، `EyeInstallationStore`، `EyeQueueStore`، `EyeRequestException`، `GameActivity` | [بسته](packages/zarvan_eye.md) · [HTML API](https://meetarash.ir/zarvan/api/zarvan_eye/) |
| `zarvan_ads` | `package:zarvan_ads/zarvan_ads.dart` | Flutter (`^3.9.0`) | `AdService`، `AdMobAdService`، `TapsellAdService`، `FakeAdService`، `NoAdsService`، `FallbackAdService`، `InterstitialPacing` | [بسته](packages/zarvan_ads.md) |

## ۲. نقاط ورود تخصصی و همراه

چند بسته APIهای اختیاری، مخصوص یک ژانر یا وابسته به پلتفرم را در کتابخانه‌های مجزا قرار داده‌اند تا ایمپورت اصلی تمیز و قابل کامپایل برای وب بماند:

| بسته | URI ایمپورت همراه | کاربرد |
|---|---|---|
| `zarvan_core` | `package:zarvan_core/zarvan_core_essentials.dart` | زیرمجموعهٔ جمع‌وجور روزمره (`World`، `GameBuilder`، `WorldQuery`، `Level`، `Position`، `Velocity`، `Collider`، `Behavior`) |
| `zarvan_core` | `package:zarvan_core/zarvan_core_idle.dart` | قوانین شبیه‌سازی Idle/افزایشی بدون Flutter، `BigNumber` و شبیه‌ساز توازن |
| `zarvan_core` | `package:zarvan_core/zarvan_core_quiz.dart` | بانک سوال، کارخانهٔ سوال، دورها، امتیازدهی و شبیه‌ساز آزمون بدون Flutter |
| `zarvan_core` | `package:zarvan_core/zarvan_core_ops.dart` | رجیستری عملیات مبتنی بر `dart:io` (`buildRegistry()`)، گزارش undo و ابزارهای ایمنی پروژه |
| `zarvan_core` | `package:zarvan_core/zarvan_core_io.dart` | شبکهٔ `dart:io` (`WebSocketEndpoint`، `WebSocketListener`)، انتقال UDP، ذخیرهٔ اتمیک و قفل فایل |
| `zarvan_core` | `package:zarvan_core/zarvan_core_web.dart` | پیاده‌سازی مرورگر `NetEndpoint` (`BrowserWebSocketEndpoint`، `connectBrowserWebSocket`) |
| `zarvan_core` | `package:zarvan_core/zarvan_core_testing.dart` | ابزارهای تست بی‌صفحه (`GameTester` و تست‌های golden؛ از `dart:io` استفاده می‌کند) |
| `zarvan_assets` | `package:zarvan_assets/zarvan_assets_runtime.dart` | آرشیو دارایی زمان اجرا سازگار با وب، کلاینت مانیفست/پک از راه دور و helperهای worker |
| `zarvan_assets` | `package:zarvan_assets/zarvan_assets_cache.dart` | کش دایرکتوری پک انتخاب‌شده بر اساس پلتفرم (`dart:io` در نیتیو، stub در وب) |
| `zarvan_idle` | `package:zarvan_idle/zarvan_idle_logic.dart` | بازصادرات `package:zarvan_core/zarvan_core_idle.dart` بدون ویجت‌های Flutter |
| `zarvan_ui` | `package:zarvan_ui/zarvan_ui_base.dart` | قراردادهای بی‌تم UI دسکتاپ (`ZarvanUiComponents`، `ZarvanUiScope`) |
| `zarvan_ui` | `package:zarvan_ui/zarvan_ui_desktop.dart` | پیاده‌سازی ویجت‌های دسکتاپ زروان و تم‌های روشن/تیره (`ZarvanDesktopApp`) |
| `zarvan_studio` | `package:zarvan_studio/studio_extensions.dart` | بازصادرات `package:zarvan_studio_api/zarvan_studio_api.dart` برای میزبان‌های Studio |

## ۳. مستندات تولیدشدهٔ API (HTML)

مستندات HTML میزبانی‌شده به‌صورت خودکار توسط workflow مستندات از شاخهٔ `main` بازسازی می‌شوند. برای ساخت محلی هر یک از آن‌ها:

```bash
cd packages/zarvan_flutter      # یا هر بستهٔ دیگر
flutter pub get                 # یا: dart pub get (برای بسته‌های Dart خالص)
dart doc .                      # -> doc/api/index.html
```

## ۴. فایل‌های README بسته‌ها

برای بررسی وابستگی‌ها و انتخاب بستهٔ مناسب از [نمای کلی بسته‌ها](packages.md) استفاده کنید. Studio یک برنامهٔ دسکتاپ است (با یک API اختیاری توسعه در `zarvan_studio_api`) که ویرایشگر پروژه، Database Editor و Asset Viewer را یکپارچه می‌کند؛ برای آشنایی کلی به [برنامه‌های دسکتاپ](desktop-apps.md) مراجعه کنید. چند README منتخب در GitHub:
[zarvan_core](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_core/README.md) ·
[zarvan_flutter](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_flutter/README.md) ·
[zarvan_platformer](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_platformer/README.md) ·
[zarvan_strategy](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_strategy/README.md) ·
[zarvan_cli](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_cli/README.md)

## ۵. جداول مرجع در همین وب‌سایت

- [مرجع مؤلفه‌ها (Component reference)](reference/components.md) — ساختار JSON هر مؤلفه (تولیدشده از `zarvan_schema`).
- [مرجع عملیات‌ها](reference/operations.md) و [انتقال‌ها](reference/transports.md) — طرح‌واره‌های تولیدشده برای CLI، MCP، REST و JSON-RPC.
- [رویدادها](reference/events.md) · [برگهٔ تقلب (Cheat sheet)](reference/cheatsheet.md) · [CLI](reference/cli.md) · [واژه‌نامه](reference/glossary.md)

## پایداری API

تمامی بسته‌ها در نسخهٔ `0.x` هستند: تغییرات ناسازگار (breaking changes) ممکن است رخ دهد. پس از رسیدن یک بسته به نسخهٔ `1.0`، تنها مواردی که در کتابخانهٔ سطح بالای آن export شده‌اند (`zarvan_core.dart`، …) مشمول نسخه‌بندی معنایی (semver) خواهند بود؛ هر چیزی که زیر `lib/src/` قرار دارد داخلی (internal) محسوب می‌شود. بخش «API stability» را در README اصلی پروژه ببینید.

## گام‌های بعدی

- گراف یک‌سویهٔ وابستگی‌ها را در [بسته‌ها](packages.md) بررسی کنید.
- یک تست شبیه‌سازی بی‌صفحه را در [برای توسعه‌دهندگان](guides/for-developers.md) بسازید.
- عملیات‌های قابل خواندن برای ماشین را در [مرجع عملیات‌ها](reference/operations.md) ببینید.
