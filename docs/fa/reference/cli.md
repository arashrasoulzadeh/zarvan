---
title: مرجع CLI دستور zarvan
description: مرجع کامل دستورها، گزینه‌ها، ساخت، اعتبارسنجی مرحله، بسته‌بندی دارایی و ویرایش خط فرمانی zarvan CLI.
---

# مرجع CLI: `zarvan`

نصب:

```bash
dart pub global activate --source git \
  https://github.com/arashrasoulzadeh/zarvan.git \
  --git-path packages/zarvan_tools
```

هر زمان نیاز بود `zarvan help <command>` را اجرا کنید؛ جدول‌های زیر همان خروجی را بازتاب می‌دهند.

دستورهای عملیاتی `zarvan <group> <verb>` از همان رجیستری مورد استفادهٔ MCP، REST و JSON-RPC تولید می‌شوند. برای فایل‌های متنی پروژه از `zarvan project write-file`، `zarvan project patch-file` و `zarvan project delete-file` استفاده کنید؛ هر کدام یک diff پیش‌نمایش می‌دهند و برای اعمال، توکن `--confirmation` می‌گیرند. برای ارسال محتوای کامل فایل از `--args` یا `--stdin` و برای دریافت قالب نتیجه از `--json` استفاده کنید. برای همهٔ پارامترها [مرجع عملیات](operations.md) و برای رفتارهای اعتبارسنجی و ایمنی [مرکز عامل‌ها](../agents.md) را ببینید.
دارایی‌های دودویی (binary) را می‌توان با `zarvan project write-binary` و ورودی base64 ساخت یا جایگزین کرد؛ `project delete-file` هم فایل‌های متنی و هم فایل‌های دودویی را مدیریت می‌کند. CLI کلید تأیید تصادفی خود را در دایرکتوری نادیده‌گرفته‌شدهٔ `.studio/` نگه می‌دارد، بنابراین توکن حاصل از یک پیش‌نمایش در فرایند بعدی `zarvan` هم کار می‌کند. عملیات فایل نمی‌توانند آن کلید را بخوانند یا بازنویسی کنند.

| دستور | شرح کوتاه |
|---|---|
| [`create`](#create) | ساخت اسکلت یک بازی جدید Flutter |
| [`upgrade`](#upgrade) | پین کردن دوبارهٔ بسته‌های موتور به یک ref جدید git |
| [`lint`](#lint) | اعتبارسنجی یک فایل JSON مرحله |
| [`pack-assets`](#pack-assets) | بسته‌بندی تصاویر در یک اطلس (atlas) |
| [`build`](#build) | ساخت هدف پلتفرم یا اجرای خط لوله |
| [`build-flutter`](#build-flutter) | دریافت وابستگی‌ها و ساخت هدف بسته یا بازی |
| [`build-install`](#build-install) | ساخت هدف موبایل و نصب آن روی دستگاه |
| [`build-release`](#build-release) | ساخت خروجی امضاشدهٔ Android AAB / iOS IPA |
| [`studio`](#studio) | ویرایش و اعتبارسنجی داده‌های مرحله از خط فرمان |

## create

```bash
zarvan create my_game [--template strategy_game] [--org com.acme]
```

| گزینه | پیش‌فرض | معنا |
|---|---|---|
| `--template` | `default_game` | `default_game` — شروع‌کنندهٔ پلتفرمر. `topdown_game` — حرکت چهارجهته و برداشتنی‌ها فقط با هسته و `zarvan_flutter`. `strategy_game` — نبرد نوبتی در برابر هوش مصنوعی (با استفاده از `zarvan_gameplay`). `idle_game` — یک بازی قابل بازی کلیکی/بیکار هدایت‌شده با `assets/idle_game.json` (با استفاده از `zarvan_gameplay`). |
| `--org` | `com.example` | شناسهٔ دامنهٔ معکوس برای باندل‌های Android/iOS. |
| `--output-dir` | `.` | دایرکتوری والد برای پروژهٔ جدید. |
| `--engine-repo` | نشانی این مخزن | نشانی Git که `pubspec.yaml` تولیدشده به آن وابسته است. |
| `--ref` | `main` | شاخه یا برچسب Git برای پین کردن. |

نام پروژه باید `lower_snake_case` باشد. این دستور از بازنویسی یک دایرکتوری موجود خودداری می‌کند.

## build

برای دریافت وابستگی‌ها، اجرای خط لولهٔ اختیاری پروژه و کامپایل بازی با
Flutter یک هدف پلتفرم مشخص کنید.

```bash
zarvan build web --project-dir path/to/game --release
zarvan build android --project-dir path/to/game --release
zarvan build ios --project-dir path/to/game --release
```

هدف‌ها `web`، `android`، `apk`، `appbundle`، `ios`، `ipa`، `macos`، `windows` و
`linux` هستند. `android` خروجی App Bundle می‌سازد. برای APK از `apk` استفاده
کنید. Flutter و سیستم میزبان باید از هدف پشتیبانی کنند. امضا مطابق تنظیمات
پروژهٔ Flutter انجام می‌شود. برای گزینه‌های امضا [ساخت انتشار](../releasing.md)
را ببینید.

حالت ساخت را با `--release`، `--profile` یا `--debug` انتخاب کنید. گزینهٔ
`--entrypoint` ورودی Dart را تعیین می‌کند. گزینه‌های
`--dart-define=KEY=VALUE` و `--flutter-arg=--flag` را می‌توان تکرار کرد.
ساخت وب گزینه‌های `--base-href` و `--pwa-strategy` را می‌پذیرد. با `--no-pub`
از گراف به‌روز بسته‌ها استفاده کنید. گراف قدیمی دوباره دریافت می‌شود.
گزینهٔ `--json` رویدادهای JSON Lines را منتشر می‌کند.

برای انتخاب خودکار هدف در `zarvan build`، بخش `gameBuild` را کنار خط لوله
در `zarvan.build.yaml` اضافه کنید.

```yaml
version: 1
gameBuild:
  defaultTarget: web
pipeline:
  steps: {}
```

هدف صریح بر پیش‌فرض اولویت دارد. گزینه‌های بررسی و نگهداری همچنان روی خط
لوله عمل می‌کنند. `--target` شناسهٔ گام‌های خط لوله را انتخاب می‌کند.
با `--config` می‌توان فایل دیگری انتخاب کرد.

پیش از اجرا با `--plan --json` یا `--preflight --json` ساخت را بررسی کنید.
گزارش تاریخچه با `--diagnose=RUN_ID` و
`--compare=RUN_A --against=RUN_B` در دسترس است. گزینهٔ
`--resume=RUN_ID` برای گام‌های موفق قبلی به کش معتبر نیاز دارد.
محدودیت‌ها و شرایط اعتماد به کش در [راهنمای ساخت](../tools/build.md) آمده‌اند.

بدون هدف یا پیش‌فرض، `zarvan build` فایل `zarvan.build.yaml` را از ریشهٔ پروژه می‌خواند و گراف وابستگی آن را اجرا می‌کند. گام `command` یک فایل اجرایی و آرایهٔ آرگومان‌ها را می‌پذیرد، بنابراین عملگرهای پوسته (shell operators) را تجزیه نمی‌کند. `build-release` از همین اجراکننده برای بررسی پیش‌نیازها (preflight)، آماده‌سازی اطلس پیکربندی‌شده و ساخت پلتفرم‌های انتخابی استفاده می‌کند.

```bash
zarvan build --project-dir path/to/game
```

برای ارسال یک رویداد JSON در هر خط به `stdout` جهت مصرف توسط یک عامل یا پنل ساخت، از `--json` استفاده کنید یا با `--json-summary` یک شیء خلاصهٔ فشردهٔ JSON در پایان اجرا بگیرید. ترمینال‌های تعاملی درصد کلی خط لوله و گام فعال را روی یک خط وضعیت به‌روزشونده نمایش می‌دهند (با پشتیبانی از `--no-color` و `NO_COLOR`)؛ خروجی تغییرمسیریافته به‌صورت متن ساده باقی می‌ماند. همچنین در پایان اجرا یک جدول خلاصه از وضعیت، زمان، کش و انتهای `stderr` گام‌های ناموفق چاپ می‌شود.

پرچم‌های کمکی: `--dry-run --format=mermaid|dot`، `--schema`، `--explain <stepId>`، `--prune-cache` (`--cache-max-age-days` / `--cache-max-bytes`) و فیلترهای `--history` (`--latest`، `--limit`، `--status`، `--step`).

```yaml
version: 1
pipeline:
  maxParallel: 3
  onFailure: stop
  steps:
    check_dart:
      uses: command
      with:
        command: dart
        args: [--version]
    report:
      uses: command
      needs: [check_dart]
      with:
        command: dart
        args: [--version]
      onFailure: continue
```

`needs` شناسه‌های گام‌های پیش‌نیاز را نام می‌برد. اجراکننده گام‌های مستقل را تا سقف `maxParallel` زمان‌بندی می‌کند. مقدار `onFailure` برابر با `stop` یا `continue` است؛ وابستگی‌های شکست‌خورده مسدود می‌شوند، در حالی که کارهای مستقل در سیاست دوم می‌توانند ادامه یابند.
گام‌هایی که هر دو مورد `inputs` و `outputs` را اعلان کنند از حافظهٔ نهان محلی محتوا در `.zarvan/cache/build` استفاده می‌کنند. رویدادهای اجرا و گام‌ها به‌صورت JSON Lines به `.zarvan/build/runs.jsonl` افزوده می‌شوند؛ خروجی‌های اعلان‌شده همراه با اندازه و فرادادهٔ SHA-256 گزارش می‌شوند.

## upgrade

درون یک پروژهٔ ساخته‌شده اجرا کنید:

```bash
zarvan upgrade --ref v0.2.0
```

فیلد `ref:` هر وابستگی پشتیبانی‌شدهٔ موتور زروان را که در `pubspec.yaml` پروژه پیدا کند بازنویسی می‌کند و سپس `flutter pub upgrade` را اجرا می‌نماید. فقط وابستگی‌هایی که پروژهٔ شما واقعاً دارد تغییر داده می‌شوند.

## lint

```bash
zarvan lint assets/levels/main.level.json
zarvan lint level.json --render level.png --playable
```

| گزینه | معنا |
|---|---|
| *(بدون گزینه)* | فایل را در برابر DSL محتوا اعتبارسنجی می‌کند. با کد ۰ و یک خلاصه یا با کد ۱ همراه با مسیر دقیق خطا (مانند `entities[2].components["position"] must be an object`) خارج می‌شود. |
| `--render <png>` | همچنین `TileMap` را رستر می‌کند (بلوک‌های جامد / یک‌طرفه / شیب‌دار با کد رنگ، موجودیت‌ها به‌شکل نقطه). همان پیش‌نمایش `level.lint` با `includeRender` (API به‌صورت base64 برمی‌گرداند). |
| `--[no-]playable` | همچنین از موجودیت شروع (spawn) الگوریتم flood-fill اجرا می‌کند و هر بخش دست‌نیافتنی را گزارش می‌دهد. یک ابتکار محافظه‌کارانهٔ اتصال‌پذیری کاشی است، **نه** یک شبیه‌سازی فیزیک. |

برای CI و برای اینکه یک عامل مرحله‌ای را که تازه نوشته بررسی کند، عالی است.

## pack-assets

```bash
zarvan pack-assets --input art/sprites --output-image assets/packed/atlas.png --scales 1.0,0.5
```

الگوریتم MaxRects تصاویر را در یک یا چند شیت همراه با مانیفست نواحی بسته‌بندی می‌کند. گزینه‌ها: `--input/-i`، `--output-image/-o`، `--output-manifest/-m`، `--padding` (پیش‌فرض ۲)، `--max-width` (پیش‌فرض ۲۰۴۸، یک راهنما نه سقف قطعی)، `--scales` (مثلاً `"1.0,0.5,0.25"` ← `atlas@0.5x.png` …)، `--region-names basename|relative` و `--format png|webp`. گزینهٔ `--quality 1..100` کیفیت WebP با اتلاف را انتخاب می‌کند (پیش‌فرض ۸۵).

از `--group-by-directory` همراه با `--output-directory` و `--catalog` استفاده کنید تا به‌ازای هر دایرکتوری حاوی تصویر، یک اطلس ساخته شود. `--group-depth N` را اضافه کنید تا دایرکتوری‌هایی را انتخاب کنید که دقیقاً N سطح زیر ورودی قرار دارند و محتوای آن‌ها را به‌صورت بازگشتی بسته‌بندی نمایید. `--group-id-prefix` و `--append-catalog` اجازه می‌دهند چند ریشهٔ منبع در یک کاتالوگ بنویسند. `--source-prefix` و `--output-prefix` مسیرهای دارایی نسبت به پروژه را ثبت می‌کنند؛ برای رد کردن دایرکتوری‌ها `--exclude` را تکرار کنید. هنگامی که با `packedAtlasGroups` در `assets/game_config.json` پیکربندی شده باشد، `zarvan build-release` هر گروه منبع را پیش از ساخت Flutter اجرا می‌کند.

برای اجرای همان گام بسته‌بندی پیکربندی‌شده پیش از یک هدف غیرانتشار Flutter، `zarvan pack-configured-assets` را اجرا کنید. هش‌های MD5 منبع و گزینه‌های بسته‌بندی، از جمله کیفیت WebP، در حافظهٔ نهان ذخیره می‌شوند؛ گروه‌های تغییرنیافته شیت‌ها و مانیفست‌های تولیدشدهٔ قبلی خود را بازاستفاده می‌کنند.

## build-release

دستور انتشار، بررسی پیش‌نیازهای پروژه، آماده‌سازی اطلس‌های پیکربندی‌شده و ساخت پلتفرم‌های انتخاب‌شده را به‌صورت گام‌های ردیابی‌شدهٔ خط لوله اجرا می‌کند. پرچم‌های موجود و برنامه‌های انتشار همچنان در دسترس هستند.

```bash
zarvan build-release --android --keystore-path release.jks --keystore-password "$KS_PASS" \
    --key-alias upload --key-password "$KEY_PASS"
zarvan build-release --no-android --ios --team-id ABCDE12345 --dry-run
```

| گزینه | معنا |
|---|---|
| `-a/--[no-]android` | ساخت یک AAB با `flutter build appbundle` (به‌صورت پیش‌فرض روشن). |
| `-i/--[no-]ios` | ساخت یک IPA با `flutter build ipa` (به‌صورت پیش‌فرض خاموش، فقط روی macOS). |
| `--build-name`، `--build-number` | بازنویسی نسخهٔ `pubspec.yaml`. |
| `--keystore-path/-password`، `--key-alias/-password` | امضای اندروید — هر چهار مورد با هم، یا هیچ‌کدام. |
| `--team-id` | iOS: تولید خودکار `ExportOptions.plist` با امضای خودکار برای این تیم. |
| `--export-options-plist` | iOS: فایل گزینه‌های خروجی خودتان (برای امضای دستی لازم است). |
| `--provisioning-profile`، `--codesign-identity` | پذیرفته می‌شوند، اما بدون `--export-options-plist` **خطا** می‌دهند: `flutter build ipa` چنین پرچم‌هایی ندارد، پس آن‌ها را در فایل plist قرار دهید. |
| `--no-codesign` | ساخت iOS بدون امضا برای آزمایش. |
| `--[no-]split-per-abi` | دانلودهای کوچک‌تر به‌ازای هر ABI. |
| `-f/--flavor`، `-t/--target`، `-d/--project-dir` | انتخاب تنظیمات ساخت Flutter. |
| `--[no-]dry-run`، `-v/--[no-]verbose` | چاپ به‌جای اجرا / خروجی جزئی‌تر. |

Flutter پرچم `--keystore` ندارد، بنابراین امضای اندروید از طریق `android/key.properties` کار می‌کند: دستور آن را برای ساخت می‌نویسد (و پس از آن حذف می‌کند، چون حاوی رمزهای عبور است) و **اگر `android/app/build.gradle(.kts)` پروژه آن را نخواند از ساخت خودداری می‌کند** و قطعه کد مورد نیاز برای افزودن را چاپ می‌کند. بدون این امتناع، Flutter با کلید اشکال‌زدایی امضا می‌کرد که Google Play آن را رد می‌کند. ببینید: [انتشار](../releasing.md).

!!! warning
    رمزهای عبور در خط فرمان در تاریخچهٔ پوسته (shell history) باقی می‌مانند. ترجیحاً از متغیرهای محیطی (مانند بالا) یا مخزن رازهای CI خود استفاده کنید.

در ساخت پلتفرم، `--verbose` گزارش پرجزئیات Flutter را فعال می‌کند. هنگام سکوت ساخت، پیام دوره‌ای ادامهٔ اجرا نمایش داده می‌شود.

<a id="build-flutter"></a>
<a id="build-install"></a>

## build-flutter و build-install

برای ساخت بسته‌های Flutter و بازی‌ها از این دستورها استفاده کنید تا دریافت
وابستگی‌ها، خروجی ساخت و خطاها از طریق CLI دستور `zarvan` گزارش شوند:

```bash
zarvan build-flutter web --project-dir path/to/game --release
zarvan build-install apk --project-dir path/to/game --device-id emulator-5554
```

`build-flutter` وابستگی‌ها را دریافت می‌کند، `flutter build <target>` را اجرا
می‌کند، خروجی Flutter را به جریان می‌اندازد و زمان هر مرحله را گزارش می‌کند.
`build-install` همین ساخت را انجام می‌دهد و سپس `flutter install` را روی دستگاه
انتخاب‌شده اجرا می‌کند. برای استفادهٔ دوباره از وابستگی‌های فعلی، `--no-pub`
را به کار ببرید. گزینه‌های `--base-href`، `--pwa-strategy`، `--target`،
`--build-name`، `--build-number` و گزینه‌های تکرارشوندهٔ `--dart-define` به
پرچم‌های Flutter نگاشت می‌شوند. برای پرچم‌های بیشتر، `--flutter-arg` را تکرار کنید.

اگر pub.dev در دسترس نیست، از `--offline` برای اجرای `pub get --offline`
با کش محلی استفاده کنید. همهٔ وابستگی‌ها باید در کش باشند و این گزینه با
`--no-pub` هم‌زمان قابل استفاده نیست.
گزینهٔ `--console=auto|plain|pretty` نمایش خوانا را انتخاب می‌کند. در حالت
خودکار ترمینال نوار پیشرفت و پایپ یا CI رکوردهای خطی دریافت می‌کند.
`--no-color` و `--ascii` ظاهر را تنظیم می‌کنند. این گزینه‌ها در
`build` و `build-release` نیز قابل استفاده‌اند. [راهنمای ساخت](../tools/build.md) را ببینید.

گزینهٔ `--json` رویدادهای JSON Lines خط لوله را با `kind`، `runId`،
`sequence` و جزئیات گام چاپ می‌کند. دریافت وابستگی، آماده‌سازی، ساخت و نصب
اختیاری شناسهٔ اجرای مشترک دارند و در `.zarvan/build/runs.jsonl` ذخیره
می‌شوند. در پایان موفق، رکورد سازگار `buildSucceeded` نیز چاپ می‌شود.
برای انتشار از `zarvan build-release --json` و برای تاریخچه از
`zarvan build --history --json` استفاده کنید.

## idle validate

```bash
zarvan idle validate assets/idle_game.json
```

یک تعریف بازی بیکار (idle) را بررسی می‌کند و هر مشکل را با مسیر آن چاپ می‌نماید (`generators[2].cost.growth must be a number >= 1`) و در صورت وجود خطا با کد ۱ خارج می‌شود؛ در صورت موفقیت `OK` را همراه با تعداد مولدها و ارتقاها چاپ می‌کند. پس از ویرایش JSON، در CI یا از طریق یک عامل آن را اجرا کنید.

## idle simulate

```bash
zarvan idle simulate assets/idle_game.json --days 2 --prestige-at 2
```

یک تعریف بازی بیکار را با یک راهبرد حریصانهٔ قطعی اجرا می‌کند (همیشه بهترین بازگشت سرمایه را می‌خرد، هر لایه‌ای را وقتی `--prestige-at` برابر مقداری که از ارز آن لایه در دست دارید پرداخت کند پرستیژ می‌کند، چالش‌های ناتمام را به ترتیب بازی می‌کند) و زمان عبور درآمد از هر توان ده، هر پرستیژ، شروع/تکمیل هر چالش، هر دستاورد و درآمد نهایی را چاپ می‌نماید. در صورت نامعتبر بودن تعریف با کد ۱ خارج می‌شود و هر مشکل را با مسیرش چاپ می‌کند. ورودی یکسان همیشه گزارش یکسانی چاپ می‌کند.

| گزینه | پیش‌فرض | معنا |
|---|---|---|
| `--days` | `3` | مدت زمان شبیه‌سازی بازی. |
| `--prestige-at` | هرگز | پرستیژ کردن یک لایه هنگامی که دستاورد آن دست‌کم این مضرب از موجودی فعلی باشد. |
| `--play-challenges` / `--no-play-challenges` | روشن | شروع و تکمیل چالش‌های ناتمام. |

## studio

ویرایش اسکریپت‌پذیر مرحله — همان عملیاتی که استودیوی گرافیکی انجام می‌دهد، تا یک عامل بتواند بدون باز کردن رابط کاربری مراحل را ویرایش کند.

| زیردستور | کارکرد |
|---|---|
| `validate` | اعتبارسنجی همهٔ مراحل یک پروژه در برابر طرح‌واره‌های مؤلفه‌ها. |
| `add-entity` / `remove-entity` / `move-entity` | ویرایش‌های موجودیت (`add-entity` مقادیر پیش‌فرض طرح‌واره را پر می‌کند). |
| `set-field` | تنظیم یک فیلد از یک مؤلفه (در صورت نبودن مؤلفه آن را می‌سازد). |
| `set-layer` | تنظیم ترتیب رسم `zIndex` برای یک موجودیت. |
| `paint-tile` / `fill-region` | ویرایش یک `tileMap` (شناسهٔ کاشی `0` پاک می‌کند). |
| `import-tmx` / `export-tmx` | تبدیل نقشهٔ `.tmx` ابزار Tiled به فایل مرحله و برعکس. |
| `save-prefab` / `place-prefab` | ذخیرهٔ یک موجودیت در `prefabs/<name>.json`؛ جای‌گذاری یک پیش‌ساخته در مرحله. |
| `diff` | تفاوت بین دو فایل مرحله بر اساس موجودیت و مؤلفه (`--json`، `--exit-code`). |
| `lock` / `unlock` | تصاحب / آزادسازی یک مرحله در پوشهٔ اشتراکی (`<level>.lock` مشورتی؛ کد خروج ۱ اگر کس دیگری آن را داشته باشد). |
| `merge` | ادغام سه‌طرفهٔ `<base> <ours> <theirs>` بر اساس موجودیت و مؤلفه؛ در صورت تعارض با کد ۱ خارج می‌شود. |
| `export-levels` | بازنویسی فایل‌های مرحله به شکل متعارف (ابتدا اعتبارسنجی می‌شود). |
| `project-manifest` | نوشتن یا به‌روزرسانی `project.json`. |

### ادغام فایل‌های مرحله در git

ادغام خط‌به‌خط برای JSON مرحله بد عمل می‌کند (یک موجودیت جابه‌جاشده و یک نوار سلامت ویرایش‌شده روی خطوط همسایه با هم برخورد می‌کنند). `studio merge` به‌جای آن بر اساس موجودیت و مؤلفه ادغام می‌کند و نتیجه را مطابق انتظار درایور ادغام git روی **ours** می‌نویسد:

```gitattributes
# .gitattributes
*.level.json merge=level
```

```bash
git config merge.level.name "zarvan level merge"
git config merge.level.driver "zarvan studio merge %O %A %B"
```

موجودیت‌ها با `name` تطبیق داده می‌شوند؛ به موجودیت‌های مهم یک نام بدهید. جایی که هر دو طرف یک مؤلفه را به‌شکل متفاوتی تغییر داده باشند، نسخهٔ ours نگه داشته می‌شود و کد خروج ۱ است تا git فایل را به‌عنوان دارای تعارض علامت‌گذاری کند.
