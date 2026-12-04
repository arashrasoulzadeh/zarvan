---
title: zarvan_studio
description: میزکار دسکتاپ ZARVAN Studio برای ویرایش بصری مراحل، گراف‌ها، انیمیشن، پایگاه‌داده و دارایی‌ها.
---

# zarvan_studio

**زمان اجرا:** Flutter دسکتاپ · **مخاطبان:** بازی‌سازها · **وابستگی‌ها:** بسته‌های موتور، `zarvan_studio_api`، `zarvan_ads_studio`

میزکار دسکتاپ ZARVAN Studio برای ویرایش مراحل و محتوا. صفحهٔ خانهٔ (Home) آن ویرایشگر پروژهٔ بازی، ویرایشگر پایگاه‌داده (Database Editor) و نمایشگر دارایی `.zarvanasset` (Asset Viewer) را باز می‌کند. در اجراکنندهٔ دسکتاپ مستقل، صفحهٔ Home در پنجرهٔ اصلی باقی می‌ماند در حالی که هر پروژه در پنجرهٔ بومی خودش باز می‌شود؛ کنش Home در پروژه روی پنجرهٔ اصلی که هنوز باز است تمرکز می‌کند. برنامهٔ مستقل بستهٔ همراه `zarvan_ads_studio` را در هر پنجره ثبت می‌کند، بنابراین هر پروژه در صورت نصب‌نبودن `zarvan_ads` یک صفحهٔ تنظیمات تبلیغات (Ads) همراه با راهنمای راه‌اندازی دریافت می‌کند. میزبان‌ها همچنین می‌توانند این بسته را به عنوان یک وابستگی Flutter اضافه کرده و ویجت عمومی `ZarvanStudioApp` را اجرا کنند؛ فایل اجرایی دسکتاپ Studio نیز از همین ویجت ریشه استفاده می‌کند. پشتیبانی چندپنجره‌ای از `desktop_multi_window` استفاده می‌کند. ابزارها از `zarvan_ui` به صورت مشترک بهره می‌برند و خواندن آرشیوها از `zarvan_assets` استفاده می‌کند. اسکریپت‌های انتشار macOS، Windows و Linux یک نسخهٔ خوداتکای ZARVAN CLI و قالب‌های آغازین آن را در بسته قرار می‌دهند. Studio آن کپی را برای ویزارد پروژه کشف کرده و به مسیر ترمینال پروژه اضافه می‌کند.

## محتویات داخلی (`lib/src/`)

| بخش | کارکرد |
|---|---|
| `level`، `palette`، `inspector` | ویرایشگر مرحله، پالت موجودیت‌ها و بازرس ویژگی‌ها (inspector). |
| `graph` | ویرایش گراف گره‌ای برای درخت‌های رفتار و دیالوگ. |
| `animation`، `textures`، `assets` | ابزارهای انیمیشن و دارایی‌ها. |
| `preview`، `playtest` | پیش‌نمایش تعبیه‌شده و تست اجرای فرایند جداگانه ([ADR 0003](../adr/0003-play-test-as-separate-process.md)، [ADR 0005](../adr/0005-embedded-preview.md)). |
| `validation`، `diff`، `code`، `lsp` | اعتبارسنجی در برابر `zarvan_schema`، نمایش diff، نمای کد و پشتیبانی language-server. |
| `project`، `prefs`، `plugins`، `bootstrap` | مدیریت پروژه، ترجیحات و افزونه‌ها. |
| `tools` | صفحه‌های دسکتاپ یکپارچهٔ نمایشگر دارایی و ویرایشگر پایگاه‌داده. |

Studio ویرایش‌ها را از طریق همان مدل دستوری قابل‌بازگشت (undoable) که API استفاده می‌کند انجام می‌دهد ([ADR 0002](../adr/0002-command-model-in-engine-core.md))؛ بنابراین کاری که با دست انجام می‌دهید و کاری که یک عامل انجام می‌دهد diffهای یکسانی تولید می‌کنند.

## نقاط توسعه (Extension points)

برنامه‌هایی که Studio را سرهم‌بندی می‌کنند می‌توانند `ZarvanStudioApp` و API توسعه‌پذیری پشتیبانی‌شده را از `package:zarvan_studio/zarvan_studio.dart` وارد کنند. قرارداد افزونه در `zarvan_studio_api` قرار دارد تا بسته‌های همراه بتوانند بدون وابستگی به کل برنامهٔ Studio به آن وابسته شوند. پیش از باز کردن صفحه‌های ویرایشگر، یک `StudioPlugin` را ثبت کنید تا طرح‌واره‌های مؤلفه، انواع گرهٔ گراف، کنترل‌های بازرس، صفحات پروژهٔ متعلق به بسته یا پیکربندی پیش‌نمایش را اضافه کنید. یک افزونه می‌تواند بدون کپی کردن طرح‌وارهٔ کامل مؤلفه، یک طرح‌وارهٔ فیلد را با `'<component>.<field>'` بازنویسی کند؛ افزونه‌های بعدی اولویت دارند. صفحات بسته فقط زمانی در میزکار پروژهٔ باز ظاهر می‌شوند که تابع فراخوان اختیاری `isAvailable` آن‌ها آن پروژه را بپذیرد. سازندهٔ (builder) آن‌ها نام بسته، ریشهٔ پروژه و توابع فراخوانی برای باز کردن یک سند پروژه، آماده‌سازی یک دستور ترمینال یا نمایش مشکلات پروژه را دریافت می‌کند. صفحه مالک چیدمان خودش است و می‌تواند ناوبری و تنظیمات خود را فراهم کند؛ Studio آن را در میزکار اسناد میزبانی می‌کند. باز کردن یک سند از صفحهٔ یک بسته، میزکار را به آن سند تغییر می‌دهد؛ صفحهٔ بسته همچنان از نمای **Packages** در دسترس باقی می‌ماند.

### صفحات پروژهٔ متعلق به بسته { #package-owned-project-pages }

برای نمونه، یک بستهٔ بازی می‌تواند به باردادهٔ (payload) یک trigger شکل مشخصی بدهد در حالی که بقیهٔ طرح‌وارهٔ `triggerZone` موتور را دست‌نخورده نگه می‌دارد:

```dart
import 'package:zarvan_schema/zarvan_schema.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

StudioPlugins.register(
  StudioPlugin(
    name: 'my_game',
    fieldSchemas: {
      'triggerZone.data': FieldSchema(
        'data',
        FieldType.object,
        properties: [
          FieldSchema('checkpointId', FieldType.string, required: true),
          FieldSchema('spawnPoint', FieldType.string),
        ],
      ),
    },
  ),
);
```

این بازنویسی به بازرس معمول، قالب‌های پالت موجودیت‌ها و اعتبارسنجی سطح پروژهٔ Studio جریان پیدا می‌کند. کلید آن باید نام یک فیلد سطح بالای موجود در مؤلفه باشد و نام طرح‌وارهٔ جایگزین باید با آن فیلد مطابقت داشته باشد.

یک فراخوان پیش‌نمایش می‌تواند پیش از بارگذاری مرحله، مؤلفه‌های زمان اجرا را ثبت کند و سیستم‌ها را پیش یا پس از بستهٔ استاندارد سیستم‌های پلتفرمر اضافه نماید. طرح‌واره‌ها فیلدهای ویرایشگر را توصیف می‌کنند؛ فراخوان همچنان باید انواع مؤلفه‌ها و سیستم‌های واقعی زمان اجرا را ثبت کند. در مرحلهٔ پس از سیستم‌ها (post-system)، فراخوان‌ها همچنین می‌توانند `PreviewSetupContext.runtime` را پیکربندی کنند: دوربین صحنه، هدف/ریگ دنبال‌کننده، viewport، پس‌زمینه، نورپردازی محیطی، یک `DayNightCycle` برای نورپردازی زمان/آب‌وهوا، رندر اشکال‌زدایی، به‌روزرسانی‌های هر تیک و گرداننده‌های لمس/اشاره‌گر/کشیدن در فضای جهان. همچنین می‌تواند `InputController` بازی و شدت لرزش دوربین را بگیرد؛ وضعیت کنش آن به موجودیت ورودی انتخاب‌شده (به‌صورت پیش‌فرض `player`) متصل می‌شود تا سیستم‌ها همان نام‌های کنش و نگاشت کلیدها را بخوانند. مقدار `runtime.postFx = game.postFx` را تنظیم کنید تا تنظیمات زندهٔ `ShaderPostFx` بازی از طریق همان رندرکنندهٔ `ShaderPostProcessed` عبور کند. همان وضعیت `DayNightCycle` که بازی از `Scene` فعال خود تأمین می‌کند را اختصاص دهید تا روشنایی و ته‌رنگ محیطی زمان اجرا هماهنگ شود. پیش‌نمایش به‌طور خودکار ریتم رندر و کران‌های جهان را از `assets/game_config.json` می‌خواند. گزینهٔ **Run game** همچنان مسیر زمان اجرای پروژه باقی می‌ماند و راه‌اندازی صحنه و کد خودش را شامل می‌شود.

```dart
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:zarvan_core/zarvan_core.dart' show DayNightCycle;
import 'package:zarvan_flutter/zarvan_flutter.dart'
    show Camera, InputController;
import 'package:zarvan_studio/zarvan_studio.dart';

final gameEditorPlugin = StudioPlugin(
  name: 'my_game',
  previewSetup: (setup) {
    switch (setup.stage) {
      case PreviewSetupStage.beforeLevelLoad:
        registerGameComponents(setup.world); // ثبت متعلق به بازی
      case PreviewSetupStage.beforePlatformerSystems:
        setup.world.addSystem(GameInputSystem());
      case PreviewSetupStage.afterPlatformerSystems:
        setup.world.addSystem(GameEncounterSystem());
        final runtime = setup.runtime;
        if (runtime != null) {
          runtime.camera = Camera(
            x: setup.world.width / 2,
            y: setup.world.height / 2,
          );
          runtime.cameraFollowEntity = setup.namedEntities['hero'];
          runtime.dayNightCycle = DayNightCycle();
          final input = InputController();
          input.bind(LogicalKeyboardKey.keyE, 'interact');
          runtime.inputController = input;
          runtime.inputControls = const [
            PreviewInputControl(action: 'left', label: 'Left'),
            PreviewInputControl(action: 'jump', label: 'Jump'),
            PreviewInputControl(action: 'right', label: 'Right'),
            PreviewInputControl(action: 'interact', label: 'Interact'),
          ];
          runtime.inputEntity = setup.namedEntities['hero'];
          runtime.screenShakeIntensity = 0.6;
          runtime.onWorldTap = (position) =>
              handlePreviewTap(setup.world, position);
          runtime.onPostTick = updateSceneState;
        }
    }
  },
);
StudioPlugins.register(gameEditorPlugin);
```

`registerGameComponents`، `GameInputSystem`، `GameEncounterSystem`، `updateSceneState` و `handlePreviewTap` توسط بازی میزبان تأمین می‌شوند. افزونه را پیش از راه‌اندازی Studio ثبت کنید. پیش‌نمایش برای هر جهان پیش‌نمایش جدید، تابع setup را یک بار در هر مرحله فراخوانی می‌کند. این تنظیمات را با `Scene.createCamera`، `dayNightCycle`، `handleTap` و منطق تیک بازی فعال هم‌راستا نگه دارید.

```dart
import 'package:flutter/material.dart';
import 'package:zarvan_ads_studio/zarvan_ads_studio.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

void main() {
  registerZarvanAdsStudio();
  runApp(const ZarvanStudioApp());
}
```

بستهٔ همراه `zarvan_ads_studio` مالک صفحهٔ تبلیغات (Ads) است و تنظیمات `.env` بستهٔ Ads را ویرایش می‌کند. Studio مستقل آن را به‌صورت پیش‌فرض ثبت می‌کند؛ سایر میزبان‌ها پیش از ساخت نخستین ویرایشگر با ثبت کردن آن، این قابلیت را فعال می‌کنند. صفحهٔ آن در هر پروژه در دسترس است و در صورت نبود `zarvan_ads` توسعه‌دهندگان را برای افزودن آن راهنمایی می‌کند. این کار رابط کاربری قابلیت را در کنار بستهٔ قابلیت نگه می‌دارد، بدون آنکه وابستگی تبلیغات را به موتور اضافه کند. سایر بسته‌ها نیز می‌توانند از همین الگو استفاده کنند: صفحهٔ Studio خود را به عنوان یک بستهٔ همراه وابسته به `zarvan_studio_api` منتشر کنند و سپس میزبان Studio آن را ثبت کند.

درون صفحهٔ خودش، یک بسته می‌تواند فایل‌های پروژه را از طریق `project.openDocument` باز کند و برای کنش‌های مشترک Studio از `project.openTerminalCommand` و `project.openProblems` استفاده نماید. افزونه‌ها کد مورد اعتماد درون‌فرایند هستند، نه یک sandbox.

برای صفحهٔ پیکربندی متعلق به بسته و راه‌اندازی وابستگی، [راهنمای بستهٔ `zarvan_ads_studio`](zarvan_ads_studio.md) را ببینید.

همچنین [راهنمای کاربری Studio](../studio/user-guide.md) و [ساخت نخستین مرحله](../studio/first-level.md) را ببینید.

## پیوندها

- [کد منبع و README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_studio)
- [تغییرات (Changelog)](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_studio/CHANGELOG.md)

- [همهٔ بسته‌ها](../packages.md)
