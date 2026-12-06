---
title: "ساخت نخستین مرحله"
description: "راهنمای گام‌به‌گام ساخت، بررسی، اعتبارسنجی و پیش‌نمایش نخستین مرحلهٔ زروان در ZARVAN Studio و از طریق zarvan CLI همراه با نمونه JSON معتبر."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_STUDIO · ZARVAN_CLI · راهنمای عملی · LEVEL JSON</p>

# ساخت نخستین مرحله

مرحله (Level) یک فایل JSON از موجودیت‌ها (Entities) است که هر یک دارای مؤلفه‌ها (Components) هستند. در این راهنمای عملی یک مرحلهٔ کوچک می‌سازید: زمینی ساخته‌شده از کاشی‌ها، یک پله برای پریدن روی آن، و بازیکنی که روی آن ایستاده است. این کار را دو بار انجام می‌دهید؛ یک بار در استودیو و یک بار با خط فرمان. هر دو خروجیِ فایل یکسانی تولید می‌کنند و تمام دستورهای CLI زیر توسط `packages/zarvan_tools/test/first_level_tutorial_test.dart` آزمایش می‌شوند.
</div>

## پیش‌نیازها

- یک پروژهٔ بازی زروان که با `zarvan create my_game` ساخته شده (یا در ZARVAN Studio باز شده) و شامل `pubspec.yaml` و پوشهٔ `assets/levels/` است.
- ZARVAN Studio (`cd packages/zarvan_studio && flutter run -d macos`) یا ابزار خط فرمان `zarvan` نصب‌شده روی `PATH`.

## ۱. ساخت فایل

در پروژهٔ بازی خود، فایل `assets/levels/level1.json` را با محتوای زیر ایجاد کنید:

```json
{ "entities": [] }
```

در استودیو، **Project Explorer** را تازه‌سازی کنید (یا مرحله را از همان‌جا بسازید) و روی `assets/levels/level1.json` کلیک کنید تا در ویرایشگر مرحله باز شود.

## ۲. زمین

**استودیو:** مرحله را باز کنید، در پالت عبارت `tileMap` را جست‌وجو کنید، آن را انتخاب کرده و روی بوم کلیک کنید. نام موجودیت را به `ground` تغییر دهید. در بازرس (Inspector)، مقدار `cols` را `8`، `rows` را `3`، `tileWidth` را `16` و `tileHeight` را `16` تنظیم کرده و `1` را به `solidTileIds` اضافه کنید.

**خط فرمان:**

```bash
zarvan studio add-entity assets/levels/level1.json --name ground --component position --component tileMap
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field cols --value 8
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field rows --value 3
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field tileWidth --value 16
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field tileHeight --value 16
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field solidTileIds --value '[1]'
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field tiles \
  --value '[0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 1,1,1,1,1,1,1,1]'
```

`tiles` شبکه‌ای است که سطر به سطر خوانده می‌شود؛ `1` به معنای کاشی توپر (جامد) و `0` به معنای خانهٔ خالی است. در اینجا سطر پایینی (`row = 2`) کف زمین را تشکیل می‌دهد.

## ۳. یک پله

**استودیو:** ابزار قلم‌مو (`Paint`) را انتخاب کنید، کاشی `1` را برگزینید و روی مربعِ بالای کف زمین، چهارمین خانه از سمت چپ (`col = 3`، `row = 1`) کلیک کنید.

**خط فرمان:**

```bash
zarvan studio paint-tile assets/levels/level1.json --entity ground --col 3 --row 1 --tile-id 1
```

## ۴. بازیکن

**استودیو:** در پالت گزینهٔ `position` را انتخاب کنید، در سمت چپ بوم کلیک کنید، نام موجودیت را به `player` تغییر دهید و در بازرس مقدار `x` را `24` و `y` را `16` تنظیم کنید.

**خط فرمان:**

```bash
zarvan studio add-entity assets/levels/level1.json --name player --component position
zarvan studio set-field assets/levels/level1.json --entity player --component position --field x --value 24
zarvan studio set-field assets/levels/level1.json --entity player --component position --field y --value 16
```

!!! tip "چرا نام‌گذاری موجودیت به `player` اهمیت دارد"
    پیش‌نمایش زندهٔ استودیو (`PreviewWorld`) موجودیت `named['player']` را پیدا
    می‌کند، مؤلفهٔ `InputState` را به آن متصل می‌سازد و `cameraFollowEntity` را
    به‌طور خودکار روی آن تنظیم می‌کند. دستور `zarvan lint --playable` نیز به
    دنبال موجودیتی می‌گردد که نامش شامل `player` یا `spawn` باشد.

## نمونهٔ JSON نهایی مرحله

پس از اجرای چهار گام بالا، فایل `assets/levels/level1.json` چنین ساختار کمینه و
معتبری خواهد داشت:

```json
{
  "entities": [
    {
      "name": "ground",
      "components": {
        "position": { "x": 0, "y": 0 },
        "tileMap": {
          "cols": 8,
          "rows": 3,
          "tileWidth": 16,
          "tileHeight": 16,
          "solidTileIds": [1],
          "tiles": [
            0, 0, 0, 0, 0, 0, 0, 0,
            0, 0, 0, 1, 0, 0, 0, 0,
            1, 1, 1, 1, 1, 1, 1, 1
          ]
        }
      }
    },
    {
      "name": "player",
      "components": {
        "position": { "x": 24, "y": 16 }
      }
    }
  ]
}
```

## ۵. بررسی صحت (`validate` و `zarvan lint`)

برای اعتبارسنجی طرح‌واره در کل پروژه دستور `zarvan studio validate` را اجرا کنید:

```bash
zarvan studio validate .
```

خروجی مورد انتظار در صورت معتبر بودن (کد خروج `0`):

```text
assets/levels/level1.json: OK (2 entities)
1 level(s): 0 error(s), 0 warning(s).
```

پرچم `--strict` باعث می‌شود هشدارها نیز خطا محسوب شوند. همچنین می‌توانید یک
فایل مرحله را مستقیماً با `zarvan lint` بررسی کنید، دسترس‌پذیری از نقطهٔ شروع را
بسنجید و پیش‌نمایش PNG بسازید:

```bash
zarvan lint assets/levels/level1.json
zarvan lint assets/levels/level1.json --playable --render preview.png
```

| دستور | بررسی / خروجی | کد خروج |
|---|---|---|
| `zarvan studio validate .` | اعتبارسنجی همهٔ فایل‌های `assets/levels/*.json` بر اساس طرح‌واره‌های `zarvan_core/schemas.dart`. | `0` در صورت نبود خطا (یا با `--strict` بدون هشدار) |
| `zarvan lint <file>` | بررسی ساختار JSON، طرح‌وارهٔ مؤلفه‌ها و قابلیت بارگذاری (`Level.validate`). | `0` هنگام اعتبار کامل |
| `zarvan lint <file> --playable` | بررسی محافظه‌کارانهٔ دسترس‌پذیری با راه رفتن، سقوط و پرش از موجودیت `player`/`spawn` روی `TileMap`. | `1` در صورت غیرقابل‌دسترس بودن هر موجودیت |
| `zarvan lint <file> --render <png>` | رندر کردن `TileMap` و نشانگر موجودیت‌ها در یک تصویر PNG بدون اجرای Flutter. | `0` در صورت رندر موفق |

در استودیو، پنل **Problems** همین بررسی‌ها را به‌صورت زنده هنگام ویرایش انجام
می‌دهد و با کلیک روی هر خطا، موجودیت، مؤلفه و فیلد مربوطه را مشخص می‌کند.

## ۶. نکات پیش‌نمایش زنده (Live Preview)

پس از عبور از اعتبارسنجی، دکمهٔ **Preview** (Play) را در نوار ابزار بالا یا
بخش پایینی بزنید تا مرحله درون `EngineView` تعبیه‌شده در استودیو اجرا شود:

- **بدون نیاز به ذخیره:** `PreviewWorld` مستقیماً از سند درون حافظه ساخته می‌شود؛ بنابراین ویرایش‌های ذخیره‌نشده بلافاصله اجرا می‌شوند.
- **کنترل‌ها:** از کلیدهای **جهت‌نما** یا **A**/**D** برای حرکت و **Space**، **W** یا **Up** برای پرش استفاده کنید یا دکمه‌های روی صفحه (**Left**، **Jump**، **Right**) را نگه دارید.
- **Fit width:** کل عرض `TileMap` (`cols * tileWidth`) را در قاب پیش‌نمایش جا می‌دهد تا مراحل کوچک یا عریض بدون تنظیم دستی دوربین دیده شوند.
- **Textures:** شیت‌های اسپرایت تعریف‌شده در `assets/studio_atlases.json` را خاموش و روشن می‌کند (در نبود اطلس غیرفعال است).
- **Profiler:** زمان‌بندی زندهٔ گام‌های `WorldProfiler`، تعداد موجودیت‌ها و آمار `FrameStats` را در گوشهٔ پیش‌نمایش نشان می‌دهد.
- **Run game (آیکون موشک):** باینری Flutter خود پروژه را در یک فرایند جداگانه با `--dart-define=PLAYTEST_LEVEL=...` اجرا می‌کند تا صحنه‌ها و صداهای اختصاصی بازی را کامل آزمایش کنید.

## گام‌های بعدی

- [راهنمای کاربری استودیو](user-guide.md) — ابزارها، میان‌برها، قلم‌موها، پیش‌ساخته‌ها و قفل‌های مشورتی
- [مرجع مؤلفه‌ها](../reference/components.md) — همهٔ مؤلفه‌های قابل سریال‌سازی و طرح‌وارهٔ فیلدها
- [آموزش ۱: اولین پلتفرمر کوچک](../tutorials/01-hello-world.md)
- [محتوا به‌عنوان داده](../concepts/content-as-data.md)
