---
title: "ویرایشگر پایگاه‌داده زروان (ZARVAN Database Editor)"
description: "راهنمای ویرایشگر گرافیکی دسکتاپ و گردش‌کار CLI برای اسنپ‌شات‌های سند JSON در `zarvan_core/database.dart`، فایل‌های محتوای آزمون و ذخیره‌سازی اتمیک همراه با پشتیبان."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_STUDIO · ZARVAN_DATABASE · اسنپ‌شات‌ها · ذخیرهٔ ایمن</p>

# ویرایشگر پایگاه‌داده زروان

ویرایشگر پایگاه‌داده زروان (ZARVAN DB Editor) ابزار گرافیکی دسکتاپ درون
ZARVAN Studio برای مرور، فیلتر کردن و ویرایش اسنپ‌شات‌های سند JSON مورد استفاده
در [`zarvan_core/database.dart`](../core/database.md) و همچنین فایل‌های JSON
رمزنگاری‌نشدهٔ محتوای آزمون (`schemaVersion`، `categories` و `questions`) است.
</div>

## قالب‌های JSON پشتیبانی‌شده

ویرایشگر پایگاه‌داده **دو قالب JSON متنی (plaintext)** را باز و ذخیره می‌کند و
هنگام ذخیره‌سازی ساختار اصلی فایل بارگذاری‌شده را حفظ می‌نماید:

### ۱. اسنپ‌شات عمومی پایگاه‌داده زروان (`formatVersion: 1`)

این ساختار خروجی سریال‌سازی‌شدهٔ کلاس `Database` در بستهٔ `zarvan_core/database.dart` در
حالت بدون رمزنگاری است:

```json
{
  "formatVersion": 1,
  "schemaVersion": 1,
  "collections": {
    "items": [
      {
        "_id": "potion.small",
        "name": { "en": "Small Potion", "fa": "معجون کوچک" },
        "heal": 25,
        "stackable": true
      }
    ],
    "quests": [
      {
        "_id": "quest.intro",
        "title": "First Steps",
        "rewardCoins": 50
      }
    ]
  }
}
```

هر سند در یک کالکشن باید یک شیء JSON با فیلد متنی یکتا و غیرخالی `_id` باشد.

### ۲. قالب JSON محتوای آزمون (`schemaVersion`، `categories`، `questions`)

هنگامی که ویرایشگر یک فایل بانک پرسش آزمون (`schemaVersion` عددی همراه با
آرایه‌های `categories` و `questions`) را باز می‌کند، شناسهٔ `id` هر مورد را در
حافظه به `_id` نگاشت می‌دهد تا مرور و ویرایش به‌شکل یکنواخت انجام شود و هنگام
ذخیره روی دیسک دوباره `id` را بازیابی و `formatVersion`/`collections` را حذف
می‌کند.

!!! note "این ابزار ویرایشگر SQL نیست و اسنپ‌شات‌های رمزنگاری‌شده محافظت‌شده باقی می‌مانند"
    ویرایشگر پایگاه‌داده ابزار SQLite یا SQL **نیست**. اسنپ‌شات‌های رمزنگاری‌شده
    با `AesGcmDatabaseCipher` (مانند `.zarvan/databases/*.json` که توسط
    `zarvan db` مدیریت می‌شوند) پیش از باز شدن در رابط گرافیکی باید خروجی
    گرفته یا رمزگشایی شوند.

## امکانات

- باز کردن یک اسنپ‌شات با انتخابگر فایل بومی سیستم‌عامل (`.json`، `.db`)، وارد کردن مستقیم مسیر، یا ساخت یک اسنپ‌شات جدید (`formatVersion: 1`، `schemaVersion: 1`).
- مرور کالکشن‌ها به ترتیب الفبا و مشاهدهٔ تعداد اسناد.
- فیلتر کردن اسناد با جست‌وجوی زیررشته درون JSON آن‌ها یا تطبیق دقیق مقدار فیلد (`field == value`).
- ایجاد، ویرایش، اعتبارسنجی و حذف اسناد در ویرایشگر JSON همراه با اجبار یکتایی `_id` متنی غیرخالی (یا `id` در فایل‌های آزمون).
- افزودن یا حذف کالکشن‌ها و ذخیرهٔ تغییرات با قالب فایل مبدأ.
- جلوگیری از دور ریختن ویرایش‌های اعمال‌شده یا پیش‌نویس‌های اعمال‌نشده هنگام تغییر سند، ساخت کالکشن، باز کردن فایل دیگر یا بستن صفحه.

## رفتار ذخیره‌سازی محافظت‌شده با پشتیبان

ذخیره‌سازی در `DatabaseEditorScreen` در برابر تداخل ویرایش‌ها و نوشتن‌های ناقص محافظت می‌کند:

۱. **بررسی پیش‌نویس اعمال‌نشده:** اگر JSON سند فعال تغییرات اعمال‌نشده داشته باشد، استودیو می‌خواهد پیش از ذخیره آن را اعمال کنید.
۲. **تشخیص تغییر بیرونی:** استودیو زمان آخرین تغییر و اندازهٔ فایل مبدأ را با وضعیت زمان بارگذاری مقایسه می‌کند؛ اگر ابزار دیگری فایل روی دیسک را تغییر داده باشد، ذخیره مسدود می‌شود تا تغییرات جدیدتر از بین نروند.
۳. **تأیید جایگزینی فایل:** هنگام ذخیره در مسیر جدیدی که از قبل وجود دارد، پیش از جایگزینی تأیید گرفته می‌شود.
۴. **نوشتن اتمیک همراه با بازیابی پشتیبان:**
   - کل JSON در `<target>.studio-<timestamp>.tmp` نوشته و روی دیسک flush می‌شود.
   - فایل قبلی `<target>` به `<target>.studio-<timestamp>.bak` تغییر نام پیدا می‌کند.
   - فایل `.tmp` به `<target>` تغییر نام می‌یابد و **در صورت شکست تغییر نام نهایی، فایل `.bak` دوباره به `<target>` بازگردانده می‌شود**.
   - پس از ثبت موفق فایل جدید، فایل‌های موقت و پشتیبان پاک می‌شوند.

## گردش‌کار CLI (`zarvan db`) و استودیو

برای پایگاه‌داده‌های رمزنگاری‌شدهٔ پروژه زیر `.zarvan/databases/` و کارهای اسکریپتی/عاملی از `zarvan db` (در [`zarvan_tools`](../packages/zarvan_tools.md) و رجیستری مشترک عملیات) و برای ویرایش بصری اسنپ‌شات‌های JSON ساده و بانک‌های آزمون از ویرایشگر استودیو استفاده کنید:

| کار | ویرایشگر استودیو (DB Editor) | خط فرمان (`zarvan db`) / MCP |
|---|---|---|
| ساخت کلید AES-256 پروژه | — | `zarvan db keygen` (نوشتن `ZARVAN_DB_KEY` در `.env` با دسترسی `0600` و افزودن `.env` به `.gitignore`) |
| بررسی وضعیت کلید | — | `zarvan db key-status` (`db.key_status`) |
| ایجاد پایگاه‌داده | **New database** (اسنپ‌شات JSON متنی) | `zarvan db create [--database game]` (`db.create`، رمزنگاری AES-256-GCM زیر `.zarvan/databases/`) |
| فهرست کالکشن‌ها / اسناد | نوار کناری کالکشن‌ها + فهرست صفحه‌بندی‌شده | `zarvan db collection-names`، `zarvan db list --collection <name>` |
| خواندن یا جست‌وجوی فیلد | نوار فیلتر متنی و جست‌وجوی دقیق فیلد | `zarvan db get --collection <name> <id>`، `zarvan db find --collection <name> --field <k> --value <v>` |
| درج / به‌روزرسانی / حذف | ویرایشگر JSON + **Apply** + **Save** | `zarvan db insert`، `zarvan db upsert`، `zarvan db delete` (نیازمند توکن تأیید) |
| ورود گروهی / خروجی متنی | باز کردن و ذخیرهٔ مستقیم اسنپ‌شات JSON | `zarvan db import` / `zarvan db export --collection <name>` |

!!! warning "هرگز فایل `.env` توسعه را در بیلد نهایی قرار ندهید"
    دستور `zarvan db keygen` کلید `ZARVAN_DB_KEY` را برای ابزارهای CLI و MCP در
    `.env` محلی ذخیره می‌کند. نسخه‌های منتشرشدهٔ موبایل و دسکتاپ باید کلید
    رمزنگاری را از مخزن امن کلید سیستم‌عامل بخوانند و هرگز `.env` را همراه
    اپلیکیشن بسته‌بندی نکنند.

## پیش‌نیازها

- Flutter SDK با پشتیبانی فعال دسکتاپ macOS.
- macOS 12 یا جدیدتر برای اجرای بیلد macOS.
- پشتیبانی دسکتاپ Windows یا Linux را می‌توان روی پلتفرم متناظر بیلد کرد.

## اجرا از سورس

از ریشهٔ مخزن (Repository):

```sh
cd packages/zarvan_studio
flutter pub get
flutter run -d macos
```

در Linux یا Windows، به‌جای `macos` شناسهٔ دستگاه دسکتاپ Flutter متناظر
(`linux` یا `windows`) را جایگزین کنید. ویرایشگر پایگاه‌داده را از صفحهٔ اصلی
استودیو باز کنید.

## ساخت فایل اجرایی (Binary)

ساخت بستهٔ اپلیکیشن macOS در حالت انتشار (Release):

```sh
cd packages/zarvan_studio
zarvan build-flutter macos --project-dir . --release
```

بستهٔ اپلیکیشن استودیو در مسیر
`build/macos/Build/Products/Release/zarvan_studio.app` ساخته می‌شود؛ ویرایشگر
پایگاه‌داده را از صفحهٔ اصلی آن باز کنید. برای بیلد توسعه (Development)، از
`zarvan build-flutter macos --project-dir . --debug` استفاده کنید؛ خروجی در مسیر
`build/macos/Build/Products/Debug/` قرار می‌گیرد.

برای ساخت فایل اجرایی Windows یا بستهٔ Linux، دستور بیلد متناظر را روی همان
سیستم‌عامل اجرا کنید:

```sh
zarvan build-flutter windows --project-dir packages/zarvan_studio --release
zarvan build-flutter linux --project-dir packages/zarvan_studio --release
```

Flutter فایل‌های دسکتاپ را به‌صورت cross-compile نمی‌سازد: پس از فعال‌سازی
پشتیبانی دسکتاپ برای هر پلتفرم، هر دستور را روی سیستم‌عامل مقصد اجرا کنید.

## گام‌های بعدی

- [راهنمای بستهٔ `zarvan_core/database.dart`](../core/database.md)
- [مفهوم بازی‌های آزمون](../concepts/quiz-games.md)
- [راهنمای کاربری استودیو](user-guide.md)
- [نمای کلی برنامه‌های دسکتاپ](../desktop-apps.md)
