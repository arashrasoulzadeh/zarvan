---
title: "zarvan_tools"
description: "ابزار خط فرمان zarvan با Dart خالص برای ساخت پروژه، اعتبارسنجی مرحله، بسته‌بندی اطلس و .zarvanasset، مدیریت پایگاه‌دادهٔ رمزنگاری‌شده و هم‌ارزی ۱:۱ عملیات رجیستری."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">DART خالص · بدون FLUTTER · خط فرمان ۱:۱ عملیات</p>

# Command line tools

ابزار خط فرمان `zarvan`. علاوه بر ایجاد اسکلت پروژه (`create`، `upgrade`)، اعتبارسنجی مرحله (`lint`)، بسته‌بندی sprite sheet (`pack-assets`) و اجرای خط‌لوله‌های اعلانی بیلد (`build`، `build-release`)، بستهٔ `zarvan_tools` هر عملیات غیرفلاتری موجود در رجیستری `zarvan_core` را به صورت ۱:۱ در دسترس قرار می‌دهد — یعنی هر کاری که یک عامل هوش مصنوعی از طریق MCP، REST یا JSON-RPC فراخوانی می‌کند، شما می‌توانید مستقیماً در شل اجرا کنید.

**زمان اجرا:** Dart خالص (`sdk: ^3.9.0`) · **مخاطبان:** بازی‌سازها، خط‌لوله‌های CI، عامل‌های هوش مصنوعی · **وابستگی‌ها:** `zarvan_core`، `zarvan_core/schemas.dart`، `zarvan_core/assets.dart`، `zarvan_tools`
</div>

## نصب

فایل اجرایی `zarvan` را به‌صورت سراسری از Git نصب کنید:

```bash
dart pub global activate --source git https://github.com/arashrasoulzadeh/zarvan.git --git-path packages/zarvan_tools
```

یا هنگام پیکربندی تبدیل دارایی زمان بیلد (build-time asset transformation) آن را در `pubspec.yaml` پروژهٔ Flutter اضافه کنید ([دارایی‌های زمان بیلد](../concepts/build-time-assets.md) را ببینید):

```yaml
dependencies:
  zarvan_tools:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_tools
      ref: main
```

پرچم‌های سراسری در دسترس برای دستورهای رجیستری:

| پرچم سراسری | کارکرد |
|---|---|
| `--project <dir>` | پوشهٔ پروژهٔ بازی هدف (پیش‌فرض: نزدیک‌ترین پوشهٔ والد دارای `pubspec.yaml` به همراه `assets/levels`، `idle_game.json` یا `game_config.json`). |
| `--read-only` | رد کردن هر عملیاتی که فایل‌های پروژه را تغییر دهد. |

## شروع سریع: ساخت پروژه، اعتبارسنجی و بیلد

```bash
# ۱. ساخت بازی جدید از روی قالب آغازین
zarvan create my_game --template default_game --org com.example
cd my_game

# ۲. اعتبارسنجی فایل JSON مرحله و رستر کردن پیش‌نمایش نقشه
zarvan lint assets/levels/main.level.json --render level_preview.png --playable

# ۳. اعتبارسنجی همهٔ مراحل پروژه در برابر `zarvan_core/schemas.dart`
zarvan studio validate .

# ۴. اجرای خط‌لولهٔ zarvan.build.yaml پروژه با خروجی JSONL
zarvan build --json
```

## خلاصهٔ دستورها

| دستور | کارکرد |
|---|---|
| `zarvan create <name>` | ایجاد بازی جدید Flutter (`--template default_game \| topdown_game \| strategy_game \| idle_game`، `--org`، `--output-dir`، `--engine-repo`، `--ref`). |
| `zarvan upgrade --ref <ref>` | مقدار `ref:` وابستگی‌های Git موتور در `pubspec.yaml` را به‌روزرسانی کرده و `flutter pub upgrade` را اجرا می‌کند. |
| `zarvan lint <file>` | یک مرحله را در برابر `Level.validate` اعتبارسنجی می‌کند؛ `--render <png>` نقشهٔ `TileMap` و موجودیت‌ها را رستر می‌کند؛ `--playable` دسترس‌پذیری از نقطهٔ spawn را بررسی می‌نماید. |
| `zarvan pack-assets` | بسته‌بندی MaxRects تصاویر در sprite sheet و مانیفست نواحی (`--input/-i`، `--output-image/-o`، `--output-manifest/-m`، `--scales`، `--format png\|webp`، `--quality`، `--group-by-directory`). |
| `zarvan pack-configured-assets` | اجرای تنظیمات `packedAtlasGroups` در `assets/game_config.json` با اثرانگشت MD5 و کش. |
| `zarvan assets migrate` | فایل‌های پراکندهٔ زیر `assets/` را فهرست کرده و `zarvan.assets.yaml` را پیشنهاد می‌دهد (به‌صورت پیش‌فرض dry-run؛ با `--write` ذخیره می‌شود). |
| `zarvan build` | خط‌لولهٔ `zarvan.build.yaml` را با `zarvan_tools` اجرا می‌کند (`--project-dir/-d`، `--config/-c`، `--json`) و رویدادها را در `.zarvan/build/runs.jsonl` ذخیره می‌نماید. |
| `zarvan build-release` | گام‌های ردیابی‌شدهٔ بیلد انتشار را برای Android AAB امضاشده (`--android`) و/یا iOS IPA (`--ios`) اجرا می‌کند. |
| `zarvan db <verb>` | مدیریت کلید AES-256 پروژه (`keygen`، `key-status`) و مجموعه‌های JSON رمزنگاری‌شده (`create`، `insert`، `find`، `get`، `list`، `upsert`، `delete`، `import`، `export`، `drop`). |
| `zarvan idle validate \| simulate` | اعتبارسنجی `idle_game.json` یا اجرای شبیه‌سازی حریصانه و قطعی تعادل (`--days`، `--prestige-at`، `--[no-]play-challenges`). |
| `zarvan quiz ...` | عملیات اعتبارسنجی، تولید و شبیه‌سازی بانک آزمون از رجیستری. |
| `zarvan studio ...` | ویرایش بی‌صفحهٔ مرحله (`validate`، `add-entity`، `remove-entity`، `move-entity`، `set-field`، `set-layer`، `paint-tile`، `fill-region`، `import-tmx`، `export-tmx`، `save-prefab`، `place-prefab`، `diff`، `lock`، `unlock`، `merge`، `export-levels`، `project-manifest`). |
| `zarvan <group> <verb>` | تمام عملیات غیرفلاتری رجیستری (`project`، `level`، `world`، `graph`، `animation`، `i18n`، `engine`، `undo` و غیره). |

## گردش‌کارهای عملی

### ۱. عملیات رجیستری و ویرایش ایمن فایل‌ها

دستورهای عملیات از `--args <json>`، `--stdin` و `--json` پشتیبانی می‌کنند و دستورهای نوشتن یا مخرب دارای پرچم‌های `--dry-run`، `--apply`، `--yes` و `--confirmation <token>` هستند:

```bash
# بررسی طرح‌وارهٔ یک عملیات
zarvan engine operation level.lint --json

# پیش‌نمایش نوشتن یک فایل UTF-8 و سپس تأیید با توکن خروجی
zarvan project write-file --path assets/notes.txt --args '{"content":"hello"}' --dry-run --json
```

کلیدهای تأیید به‌صورت محلی در `.studio/cli-confirmation-key` نگهداری می‌شوند، بنابراین توکن‌های پیش‌نمایش در فراخوانی‌های بعدی `zarvan` نیز معتبر می‌مانند.

### ۲. پایگاه‌دادهٔ رمزنگاری‌شدهٔ پروژه (`zarvan db`)

```bash
zarvan db keygen
zarvan db key-status --json
zarvan db create
zarvan db insert --collection questions --args '{"document":{"_id":"space.earth","categoryId":"space","answer":"Earth"}}'
zarvan db find --collection questions --field categoryId --value space
zarvan db export --collection questions
```

دستور `keygen` یک کلید ۲۵۶ بیتی در فایل `.env` فهرست‌شده در `.gitignore` ایجاد می‌کند (با مجوز `0600` در macOS/Linux) و هرگز کلید را چاپ نمی‌کند.

### ۳. اطلس‌های گروهی در `assets/game_config.json`

بسته‌بندی خودکار اطلس‌های گروهی را برای `zarvan pack-configured-assets` و `zarvan build-release` پیکربندی کنید:

```json
{
  "autoPackAssets": true,
  "packedAtlasGroups": [
    {"source": "assets/images/collections", "depth": 1, "idPrefix": "collections"},
    {"source": "assets/images/football/world-top-10", "depth": 1, "idPrefix": "football/world-top-10"}
  ],
  "packedAtlasGroupsDirectory": "assets/packed/images",
  "packedAtlasGroupsCatalog": "assets/packed/images/catalog.json",
  "packedAtlasGroupsCacheDirectory": ".zarvan/cache/atlas-packs",
  "packedAtlasGroupsQuality": 95,
  "packedAtlasGroupsMaxSize": 2048,
  "packedAtlasGroupsScales": "1.0",
  "packedAtlasGroupsFormat": "webp",
  "packedAtlasGroupsExclude": ["home", "logo"]
}
```

### ۴. جریان رویداد خط‌لوله (`zarvan build --json`)

`zarvan build` گرداننده‌های `command`، `zarvan.assets.validate`، `zarvan.assets.pack` و `zarvan.assets.remote-manifest` را ثبت می‌کند و در ترمینال تعاملی پیشرفت را روی یک خط نمایش می‌دهد یا با `--json` خطوط JSON ساختاریافته چاپ می‌کند:

```json
{"runId":"local-1733356800","kind":"pipelineStarted","stepId":null,"timestamp":"2026-12-05T00:00:00.000Z","overallProgress":0.0}
{"runId":"local-1733356800","kind":"stepSucceeded","stepId":"validate_assets","timestamp":"2026-12-05T00:00:00.045Z","overallProgress":0.5}
{"runId":"local-1733356800","kind":"pipelineSucceeded","stepId":null,"timestamp":"2026-12-05T00:00:00.090Z","overallProgress":1.0}
```

!!! warning "بررسی دسترس‌پذیری بر پایهٔ اتصال کاشی است نه فیزیک"
    دستور `zarvan lint --playable` دسترس‌پذیری شبکهٔ کاشی را از موجودیت دارای موقعیت که نامش شامل `"player"` یا `"spawn"` باشد بررسی می‌کند. این بررسی اتاق‌ها یا آیتم‌های مسدودشده را می‌یابد، اما جایگزین تست فیزیک پرش یا مکانیک‌های سفارشی نیست.

## گام‌های بعدی

- [مرجع CLI](../reference/cli.md) — جدول کامل گزینه‌های `create`، `build`، `lint`، `pack-assets`، `build-release`، `idle` و `studio` (شامل ادغام سه‌طرفهٔ مراحل در Git)
- [مرجع عملیات](../reference/operations.md) — تمام عملیات یکسان در CLI، MCP، REST و JSON-RPC
- [`zarvan_tools`](../packages/zarvan_tools.md) و [`zarvan_core/assets.dart`](../core/assets.md) — پیکربندی YAML خط‌لوله و ساخت بسته‌های `.zarvanasset`
- [انتشار در فروشگاه‌ها](../releasing.md) — تنظیم keystore اندروید و امضای iOS برای `build-release`
- [کد منبع و README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_tools) · [تغییرات (Changelog)](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_tools/CHANGELOG.md) · [همهٔ بسته‌ها](../packages.md)
