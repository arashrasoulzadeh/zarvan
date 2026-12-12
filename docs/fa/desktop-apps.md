---
title: "برنامه‌های دسکتاپ"
description: "میزکار دسکتاپ ZARVAN Studio — ویرایشگر بصری مرحله، ویرایشگر گراف، ویرایشگر پایگاه‌داده، نمایشگر دارایی ‎.zarvanasset و دستورهای ساخت و CLI."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">MACOS · WINDOWS · LINUX · FLUTTER DESKTOP</p>

# برنامه‌های دسکتاپ و ZARVAN Studio

ZARVAN Studio میزکار بومی دسکتاپ است که رابط کاربری مشترک و یک نسخهٔ همراه از `zarvan` CLI را در بستهٔ `zarvan_studio` ارائه می‌کند. صفحهٔ اصلی آن ویرایشگر بصری پروژه، ویرایشگر پایگاه‌داده (Database Editor) و نمایشگر دارایی `.zarvanasset` را در یک پوستهٔ واحد گرد هم می‌آورد.
</div>

<div class="zv-window-frame" markdown>
<div class="zv-window-bar"><span class="zv-window-dots"><i></i><i></i><i></i></span><span>ZARVAN Studio — platformer_demo / level1.json</span></div>

![ویرایشگر مرحلهٔ دسکتاپ ZARVAN Studio](../img/studio-level-editor.png)
</div>

## ZARVAN Studio

محیط تولید بصری برای بازی‌های زروان (ZARVAN). این ابزار مراحل (Levels)، گراف‌ها، انیمیشن‌ها و دارایی‌های پروژه را ویرایش می‌کند، محتوا را اعتبارسنجی می‌کند و از اجرای آزمایشی زنده (live play-test) پشتیبانی می‌کند. در اجراکنندهٔ مستقل دسکتاپ، صفحهٔ Home در پنجرهٔ اصلی باقی می‌ماند و هر پروژه در پنجرهٔ بومی خودش باز می‌شود (`desktop_multi_window`)؛ صفحهٔ راه‌اندازی Ads داخلی به‌صورت پیش‌فرض ثبت می‌شود. آن را روی سیستم‌عامل هدف خودش بسازید؛ Flutter نسخه‌های دسکتاپ را به‌صورت متقاطع (cross-compile) کامپایل نمی‌کند.

- بسته: [`zarvan_studio`](packages/zarvan_studio.md)
- قرارداد افزونه: کتابخانهٔ `studio_extensions.dart` در [`zarvan_studio`](packages/zarvan_studio.md)
- راهنمای کاربر: [راهنمای کاربر Studio](studio/user-guide.md)
- سیستم‌عامل‌های هدف: macOS، Windows و Linux (ساخت روی سیستم‌عامل متناظر)
- دستور اجرا از سورس: `cd packages/zarvan_studio && flutter run -d macos`

## ابزارهای دسکتاپ داخل Studio

هر ابزار از داخل میزکار Studio باز می‌شود و از پوسته و کامپوننت‌های UI مشترک همان بسته استفاده می‌کند.

<div class="zv-agent-grid" markdown>

<div class="zv-agent-card" markdown>
### ویرایشگر پروژهٔ بازی
یک پروژهٔ بازی را باز کنید یا بسازید تا کاشی‌ها را نقاشی کنید، موجودیت‌ها را با پیش‌نمایش اسپرایت اطلس و پارالاکس قرار دهید، لایه‌های صحنه را گروه‌بندی و قفل کنید، گراف‌های دیالوگ و کلیپ‌های انیمیشن را ویرایش کنید، محتوا را اعتبارسنجی نمایید و آزمایش زنده اجرا کنید.

[راهنمای کاربر ←](studio/user-guide.md)
</div>

<div class="zv-agent-card" markdown>
### ویرایشگر پایگاه‌داده (Database Editor)
مجموعه‌ها (collections) را مرور کنید، سندها را فیلتر کنید، فیلدهای JSON را با نوشتن محافظت‌شده همراه با پشتیبان ویرایش کنید و اسنپ‌شات‌های پایگاه‌دادهٔ زروان یا JSON محتوای آزمون را ذخیره کنید. اسنپ‌شات‌های جدید بسازید و مجموعه‌ها را به‌شکلی تمیز مدیریت کنید.

[راهنمای ویرایشگر پایگاه‌داده ←](studio/database-editor.md)
</div>

<div class="zv-agent-card" markdown>
<a id="asset-viewer"></a>

### نمایشگر دارایی (Asset Viewer)
بسته‌های `.zarvanasset` را باز کنید تا ورودی‌های آرشیو، پیش‌نمایش تصاویر، نواحی برش اطلس، JSON و متن، پیش‌نمایش‌های باینری، اندازه‌ها و هش‌های یکپارچگی را بررسی کنید. Finder در macOS می‌تواند فایل‌های ثبت‌شدهٔ `.zarvanasset` را مستقیماً در Studio باز کند.

[مفهوم بسته‌های دارایی ←](concepts/zarvan-assets.md)
</div>

</div>

## اجرا و ساخت در macOS، Windows و Linux

استودیو را از کد منبع روی سیستم‌عامل دسکتاپ متناظر اجرا کنید (نسخهٔ `Dart ^3.10.8` در `packages/zarvan_studio`):

```bash
cd packages/zarvan_studio
flutter pub get

# دستور متناظر با سیستم‌عامل میزبان را انتخاب کنید:
flutter run -d macos
flutter run -d windows
flutter run -d linux
```

برای ساخت نسخهٔ انتشار (release) یا بستهٔ قابل توزیع (هر اسکریپت انتشار، نسخهٔ خوداتکای `zarvan` CLI و قالب‌های آغازین را با `tool/bundle_zarvan_cli.sh` درون بسته قرار می‌دهد):

| هدف | دستور انتشار ZARVAN | اسکریپت بسته‌بندی | خروجی‌های تولیدشده |
|---|---|---|---|
| macOS (12+) | `zarvan build-flutter macos --project-dir packages/zarvan_studio --release` | `./tool/package_macos.sh` | `build/dist/EngineStudio-<version>.dmg` (+ `.sha256`)، `build/macos/Build/Products/Release/zarvan_studio.app` |
| Windows | `zarvan build-flutter windows --project-dir packages/zarvan_studio --release` | `./tool/package_windows.sh` | `build/dist/EngineStudio-<version>-windows.zip` (+ `.sha256` و `.msi` اختیاری با WiX) |
| Linux | `zarvan build-flutter linux --project-dir packages/zarvan_studio --release` | `./tool/package_linux.sh` | `build/dist/EngineStudio-<version>.AppDir.tar.gz` (+ `.sha256` و `.AppImage` اختیاری با `appimagetool`) |

!!! note "کامپایل متقاطع دسکتاپ پشتیبانی نمی‌شود"
    Flutter ساخت باینری هر پلتفرم دسکتاپ را روی همان سیستم‌عامل با ابزارهای دسکتاپ فعال نیاز دارد. اسکریپت‌های انتشار در `packages/zarvan_studio/tool/` به‌صورت پیش‌فرض امضای کد (code-sign) یا notarize نشده‌اند.

## گردش کار CLI برای `.zarvanasset` و دارایی‌ها

در حالی که **Asset Viewer** در Studio آرشیوهای `.zarvanasset` را به‌صورت بصری (ورودی‌ها، پیش‌نمایش تصویر، مستطیل‌های برش اطلس، JSON/متن، پیش‌نمایش باینری و هش‌های SHA-256) بازرسی می‌کند، ابزار `zarvan_tools` مهاجرت مانیفست، بسته‌بندی و بررسی اطلس را از ترمینال انجام می‌دهد:

```bash
# ۱. فهرست‌برداری آزمایشی دارایی‌های آزاد و سپس نوشتن zarvan.assets.yaml
zarvan assets migrate --project-dir .
zarvan assets migrate --project-dir . --write

# ۲. اجرای مراحل zarvan.build.yaml (zarvan.assets.validate + zarvan.assets.pack)
#    تولید assets/packs/shared.zarvanasset، scenes/*.zarvanasset، groups/*.zarvanasset و catalog.json
zarvan build

# ۳. بررسی اطلس‌های پروژه و نواحی برش نام‌گذاری‌شده
zarvan asset index
zarvan asset atlas-regions hero

# ۴. بسته‌بندی مستقیم شیت‌های اسپرایت (یا گروه‌های پیکربندی‌شده در assets/game_config.json)
zarvan pack-assets --input art/sprites --output-image assets/packed/atlas.png
zarvan pack-configured-assets
```

## گردش کار CLI برای پایگاه‌داده

**Database Editor** در Studio اسنپ‌شات‌های JSON رمزنگاری‌نشدهٔ `zarvan_core/database.dart` و JSON محتوای آزمون را به‌صورت بصری ویرایش می‌کند. برای پایگاه‌داده‌های رمزنگاری‌شدهٔ بازی با AES-256-GCM در مسیر `.zarvan/databases/` از دستورهای متناظر `zarvan db` در خط فرمان استفاده کنید:

```bash
# تولید یک کلید ۲۵۶ بیتی یکتا (ZARVAN_DB_KEY) در فایل .env (با دسترسی فقط مالک و ثبت در .gitignore)
zarvan db keygen
zarvan db key-status --json

# ساخت پایگاه‌دادهٔ رمزنگاری‌شده و مدیریت مجموعه‌ها و سندها
zarvan db create
zarvan db insert --collection questions \
  --args '{"document":{"_id":"space.earth","categoryId":"space","answer":"Earth"}}'
zarvan db find --collection questions --field categoryId --value space
zarvan db list --collection questions --limit 20
zarvan db collection-names
zarvan db export --collection questions
```

!!! warning "اسنپ‌شات‌های رمزنگاری‌شده در رابط گرافیکی"
    ویرایشگر پایگاه‌داده تنها اسنپ‌شات‌های سادهٔ ZARVAN و JSON رمزنگاری‌نشدهٔ محتوای آزمون را باز می‌کند. دارایی‌های آزمون رمزنگاری‌شده یا اسنپ‌شات‌های `.zarvan/databases/` باید پیش از باز کردن در رابط گرافیکی رمزگشایی شوند (یا با `zarvan db export` استخراج گردند).

## گام‌های بعدی

- [راهنمای کاربر Studio](studio/user-guide.md) — ابزارهای ویرایشگر مرحله، بازرس، گراف‌ها، کلیپ‌های انیمیشن، ویرایشگر کد و اجرای آزمایشی
- [وضعیت استودیو و کارهای باز](studio/studio.md) — قابلیت‌های تحویل‌شده در برابر کارهای باقی‌مانده و نحوهٔ اجرای آزمون‌های `zarvan_studio`
- [راهنمای ویرایشگر پایگاه‌داده](studio/database-editor.md) — ویرایش JSON با حفاظت پشتیبان و مدیریت مجموعه‌ها
- [بسته‌های دارایی زروان](concepts/zarvan-assets.md) — قالب مانیفست، بسته‌های گروهی تنبل و دریافت باینری از راه دور
- [نقشهٔ بسته‌ها](packages.md) — بسته‌های زمان اجرا و گراف وابستگی یک‌طرفهٔ موتور
