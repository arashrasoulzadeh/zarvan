---
title: "برای بازی‌سازها"
description: "گردش کار کامل بازی‌سازی در ZARVAN: ساخت پروژه با zarvan create، ویرایش مراحل و پایگاه‌داده در Studio، اعتبارسنجی با lint، بسته‌بندی اطلس، اجرا و انتشار."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">بازی‌سازها · خط فرمان و استودیو · داده‌محور</p>

# برای بازی‌سازها

می‌خواهید با استفاده از خط فرمان (`zarvan` CLI) و **ZARVAN Studio** یک بازی دوبعدی بسازید و منتشر کنید، بدون اینکه نیاز به نوشتن کد Dart زیادی داشته باشید. این صفحه کل مسیر را از ساخت پروژهٔ اولیه تا خروجی نهایی فروشگاه‌ها توضیح می‌دهد.
</div>

## پیش‌نیازها

| نیاز | حداقل نسخه | بررسی |
|---|---|---|
| Flutter SDK (شامل Dart) | Dart `^3.9.0` (برای اجرای Studio از سورس: `^3.10.8`) | `flutter --version` |
| Git | هر نسخهٔ اخیر | `git --version` |
| ابزار خط فرمان `zarvan` | نصب سراسری از `packages/zarvan_tools` | `zarvan --help` |

نصب (یا به‌روزرسانی) یک‌بارهٔ ابزار خط فرمان `zarvan`:

```bash
dart pub global activate --source git \
  https://github.com/arashrasoulzadeh/zarvan.git \
  --git-path packages/zarvan_tools
```

!!! note
    اگر پس از نصب، دستور `zarvan` شناخته نشد، مسیر `~/.pub-cache/bin` (یا `%LOCALAPPDATA%\Pub\Cache\bin` در ویندوز) را به `PATH` سیستم خود اضافه کنید.

## چه چیزهایی می‌توانید بسازید

| نوع بازی | مقدار `--template` | دادهٔ اصلی قابل ویرایش | نخستین مطالعه |
|---|---|---|---|
| پلتفرمر | `default_game` *(پیش‌فرض)* | `assets/levels/main.level.json` | [آموزش ۱](../tutorials/01-hello-world.md) |
| بالا-به-پایین (حرکت چهارجهته، آیتم‌های برداشتی) | `topdown_game` | فایل JSON مرحله + صحنه‌های هسته/Flutter | [آموزش ۷](../tutorials/07-top-down-game.md) |
| استراتژی نوبتی | `strategy_game` | `assets/levels/skirmish.level.json` | [آموزش ۲](../tutorials/02-turn-based-strategy.md) |
| Idle / افزایشی | `idle_game` | `assets/idle_game.json` | [آموزش ۵](../tutorials/05-idle-game.md) |
| آزمون و معما (Quiz) | بدون الگوی اختصاصی؛ از `zarvan_gameplay` استفاده کنید | مجموعه‌های JSON پرسش / بانک سوال | [آموزش ۸](../tutorials/08-quiz-game.md) |

## گردش کار سرتاسری

```mermaid
flowchart LR
    A["۱. zarvan create"] --> B["۲. ویرایش در Studio\n(مراحل و پایگاه‌داده)"]
    B --> C["۳. zarvan lint و\nstudio validate"]
    C --> D["۴. zarvan pack-assets"]
    D --> E["۵. flutter run /\nzarvan build-release"]
```

### ۱. ساخت اسکلت پروژه (`zarvan create`)

یک پروژهٔ جدید با نام `lower_snake_case` و یکی از قالب‌های شروع بسازید:

```bash
zarvan create my_game --template default_game --org com.yourcompany
```

خروجی مورد انتظار:

```text
Running flutter create...
Wiring up zarvan_core...
Fetching packages...

Done! Your game is ready at ./my_game

  cd my_game
  flutter run

Run `zarvan upgrade` inside the project later to pull engine updates.
```

پرچم‌های کاربردی دستور ساخت:

| گزینه | پیش‌فرض | کاربرد |
|---|---|---|
| `--template` | `default_game` | یکی از `default_game`، `topdown_game`، `strategy_game` یا `idle_game` |
| `--org` | `com.example` | شناسهٔ معکوس دامنه برای Android و iOS |
| `--output-dir` | `.` | پوشهٔ والدی که دایرکتوری پروژه در آن ساخته می‌شود |
| `--ref` | `main` | شاخه یا تگ Git برای پین کردن بسته‌های موتور |

راهنمای کامل گام‌به‌گام: [شروع سریع](../getting-started.md).

### ۲. ویرایش مراحل و پایگاه‌داده در ZARVAN Studio

استودیو را از مخزن کلون‌شدهٔ موتور (یا نسخهٔ دسکتاپ ساخته‌شده) اجرا کنید:

```bash
cd packages/zarvan_studio && flutter run -d macos
```

درون [ZARVAN Studio](../desktop-apps.md) سه ابزار یکپارچه در اختیار دارید:

- **ویرایشگر پروژه و مرحله**: رنگ‌آمیزی لایه‌های `TileMap`، قرار دادن موجودیت‌ها با فیلدهای کنترل‌شده توسط طرح‌واره، پیش‌نمایش اسپرایت و پارالاکس، ویرایش گراف دیالوگ و کلیپ‌های انیمیشن، و تست زنده. ببینید: [راهنمای کاربر استودیو](../studio/user-guide.md) و [ساخت اولین مرحله](../studio/first-level.md).
- **ویرایشگر پایگاه‌داده (Database Editor)**: مرور مجموعه‌ها (collections)، فیلتر کردن اسناد، ویرایش فیلدهای JSON با پشتیبان‌گیری خودکار هنگام نوشتن، و ذخیرهٔ اسنپ‌شات‌های `zarvan_core/database.dart` یا محتوای آزمون. ببینید: [راهنمای Database Editor](../studio/database-editor.md).
- **نمایشگر دارایی (Asset Viewer)**: باز کردن بسته‌های `.zarvanasset` برای بررسی فایل‌های آرشیو، نواحی برش اطلس و هش‌های یکپارچگی. ببینید: [بسته‌های دارایی](../concepts/zarvan-assets.md).

اگر بازی شما از پایگاه‌دادهٔ محلی رمزنگاری‌شده (`zarvan_core/database.dart`) استفاده می‌کند، پیش از ویرایش در Studio یک کلید پروژه بسازید و داده‌های اولیه را وارد کنید:

```bash
cd my_game
zarvan db keygen
zarvan db create
zarvan db insert --collection questions --args '{"document":{"_id":"space.earth","categoryId":"space","answer":"Earth"}}'
zarvan db find --collection questions --field categoryId --value space
```

خروجی `zarvan db keygen`:

```text
Generated a unique 256-bit database key for this game.
Stored in .env (owner-only permissions).
```

!!! warning
    هرگز فایل `.env` را کامیت نکنید و کلید `ZARVAN_DB_KEY` را به‌صورت متن ساده در کد بازی قرار ندهید. کلید داخل `.env` مخصوص ابزارهای محلی CLI، MCP و Studio است؛ یک بازی منتشرشده باید از ذخیره‌سازی امن پلتفرم استفاده کند.

### ۳. اعتبارسنجی محتوا پیش از اجرا (`zarvan lint` و `zarvan studio validate`)

دستور `zarvan lint` را روی یک فایل مرحله اجرا کنید تا خطاهای ساختاری را بیابید، یک تصویر PNG سریع از `TileMap` رندر کنید و دسترس‌پذیری کاشی‌ها از نقطهٔ شروع بازیکن را بسنجید:

```bash
zarvan lint assets/levels/main.level.json --render level_preview.png --playable
```

وقتی مرحله معتبر و قابل دسترس باشد، خروجی شبیه این است:

```text
/path/to/my_game/assets/levels/main.level.json: OK (14 entities)
--playable: all 13 positioned entities are reachable from spawn
/path/to/my_game/level_preview.png: rendered (40x15 tiles, 14 entity markers)
```

اگر مشکلی وجود داشته باشد (مثلاً فیلد نامعتبر در یک مؤلفه یا سکهٔ محبوس پشت دیوار)، دستور با کد `1` خارج می‌شود و مسیر دقیق خطا را چاپ می‌کند (مانند `entities[2].components["position"] must be an object` یا `--playable: ... unreachable`).

برای اعتبارسنجی **تمامی** مراحل پروژه بر اساس طرح‌واره‌های مؤلفه‌ها به‌صورت یکجا (و خطا گرفتن از هشدارها در CI):

```bash
zarvan studio validate --strict
```

برای بازی‌های Idle، فایل اقتصاد بازی JSON را پیش از اجرا اعتبارسنجی و شبیه‌سازی توازن کنید:

```bash
zarvan idle validate assets/idle_game.json
zarvan idle simulate assets/idle_game.json --days 2 --prestige-at 2
```

### ۴. بسته‌بندی اسپرایت‌ها در اطلس (`zarvan pack-assets`)

تصاویر پراکنده را در یک برگهٔ اسپرایت (atlas) و مانیفست نواحی بسته‌بندی کنید تا رندرر آن‌ها را بهینه بکشد:

```bash
zarvan pack-assets --input art/sprites --output-image assets/packed/atlas.png --scales 1.0,0.5
```

خروجی مورد انتظار (یک خط به ازای هر صفحهٔ مقیاس):

```text
assets/packed/atlas.png: 24 images in 512x512 (manifest: assets/packed/atlas.json)
assets/packed/atlas@0.5x.png: 24 images in 256x256 (manifest: assets/packed/atlas@0.5x.json)
```

برای پروژه‌های بزرگ‌تر با دسته‌های متعدد، هر پوشه را جداگانه به اطلس WebP همراه با کاتالوگ نسخهٔ ۲ (`catalog.json`) بسته‌بندی کنید:

```bash
zarvan pack-assets --input assets/images \
  --group-by-directory \
  --group-depth 1 --group-id-prefix collections \
  --output-directory assets/packed/images \
  --catalog assets/packed/images/catalog.json \
  --source-prefix assets/images --output-prefix assets/packed/images \
  --format webp --scales 1.0 --max-atlas-size 2048
```

اگر `packedAtlasGroups` و `"autoPackAssets": true` را در `assets/game_config.json` تنظیم کرده باشید، پیش از `flutter run` دستور `zarvan pack-configured-assets` را اجرا کنید (یا بگذارید `zarvan build-release` این کار را خودکار انجام دهد).

### ۵. اجرای آزمایشی و ساخت نسخهٔ انتشار (`flutter run` و `zarvan build-release`)

اجرای محلی روی دسکتاپ، موبایل یا مرورگر:

```bash
flutter run            # یا: flutter run -d chrome
```

وقتی آمادهٔ ساخت فایل‌های امضاشده برای فروشگاه‌ها بودید، `zarvan build-release` را اجرا کنید:

```bash
# ابتدا dry-run برای بررسی نقشهٔ انتشار بدون بیلد واقعی:
zarvan build-release --no-android --ios --team-id ABCDE12345 --dry-run

# ساخت Android App Bundle امضاشده (.aab):
zarvan build-release --android \
  --keystore-path release.jks \
  --keystore-password "$KS_PASS" \
  --key-alias upload \
  --key-password "$KEY_PASS"
```

!!! tip
    رمزها را از طریق متغیرهای محیطی (`"$KS_PASS"`، `"$KEY_PASS"`) بدهید نه به‌صورت متن مستقیم، تا در تاریخچهٔ شل ذخیره نشوند. برای جزئیات تنظیم `key.properties` در Gradle اندروید و `ExportOptions.plist` در iOS، صفحهٔ [انتشار در فروشگاه‌ها](../releasing.md) را ببینید.

## ابزارهایی که استفاده خواهید کرد

| ابزار | کاربرد | مستندات |
|---|---|---|
| `zarvan create` / `upgrade` | ساخت اسکلت اولیهٔ یک بازی و ارتقای نسخهٔ موتور آن | [CLI](../reference/cli.md) |
| `zarvan lint` | بررسی یک فایل مرحله پیش از اجرای بازی | [CLI](../reference/cli.md#lint) |
| `zarvan pack-assets` | بسته‌بندی تصاویر در یک اطلس واحد یا کاتالوگ گروهی | [CLI](../reference/cli.md#pack-assets) |
| `zarvan build` | اجرای گراف خط‌لولهٔ `zarvan.build.yaml` | [CLI](../reference/cli.md#build) |
| `zarvan build-release` | خروجی امضاشدهٔ Android AAB / iOS IPA | [انتشار در فروشگاه‌ها](../releasing.md) |
| `zarvan studio` | اعتبارسنجی بدون رابط گرافیکی، ورود/خروج TMX و ادغام مرحله در git | [CLI](../reference/cli.md#studio) |
| ZARVAN Studio | ویرایش بصری مراحل، پایگاه‌داده و بسته‌های `.zarvanasset` | [راهنمای کاربر استودیو](../studio/user-guide.md) · [ساخت اولین مرحله](../studio/first-level.md) |

## محتوا همان داده است

مراحل، تعریف‌های بازی Idle، گراف‌های دیالوگ و جدول‌های رشتهٔ بومی‌سازی فایل‌های JSON هستند که آن‌ها را ویرایش می‌کنید، نه کدی که کامپایل کنید. ببینید: [محتوا به‌عنوان داده](../concepts/content-as-data.md)، [دیالوگ](../concepts/dialogue.md)، [بومی‌سازی](../concepts/localization.md) و [تنظیمات و دسترس‌پذیری](../concepts/settings.md).

## وقتی چیزی از کار می‌افتد

ابتدا [پرسش‌های متداول و عیب‌یابی](../faq.md) و سپس اگر واژه‌ای ناآشنا بود [واژه‌نامه](../reference/glossary.md) را ببینید. از داخل پروژهٔ بازی می‌توانید تمام خطاهای محتوا و پیکربندی را با یک دستور بررسی کنید:

```bash
zarvan project problems --json
zarvan project doctor --json
```

دستور `zarvan project problems --json` یک خروجی JSON شامل `ok` و فهرست یکدست `problems` (`file`، `severity`، `message`) برمی‌گرداند که اعتبارسنجی مراحل، گراف‌های دیالوگ/رفتار و تعریف Idle را یکجا بررسی می‌کند. برای یک نشست حالت‌مند MCP/HTTP، در صورت نیاز از `project.open` استفاده کنید (ببینید: [برای عامل‌های هوش مصنوعی](for-ai-agents.md)).

## گام‌های بعدی

- با [شروع سریع](../getting-started.md) یا [آموزش ۱](../tutorials/01-hello-world.md) اولین مرحلهٔ قابل بازی خود را بسازید.
- گردش کار بصری را در [ساخت اولین مرحله](../studio/first-level.md) یاد بگیرید.
- با [انتشار در فروشگاه‌ها](../releasing.md) خروجی نهایی را آمادهٔ عرضه کنید.
