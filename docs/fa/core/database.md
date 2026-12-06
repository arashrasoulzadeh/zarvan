---
title: هسته · پایگاه‌دادهٔ سندمحور قابل‌حمل
description: "بستهٔ پایگاه‌دادهٔ سندمحور JSON با Dart خالص، ایندکس‌های مقدار دقیق، تراکنش‌های سریال‌شده، مهاجرت طرح‌واره و رمزنگاری اختیاری AES-256-GCM."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">DART خالص · بدون FLUTTER · غیر از SQLITE</p>

# پایگاه‌دادهٔ سندمحور قابل‌حمل

`zarvan_core/database.dart` بستهٔ پایگاه‌دادهٔ سندمحور JSON زروان (ZARVAN) به زبان Dart خالص برای وضعیت محلی بازی و کاتالوگ‌های محتوا است. این بسته مجموعه‌های نام‌گذاری‌شده از سندهای JSON با کلید رشته‌ای پایدار `_id` را ذخیره می‌کند، ایندکس‌های مقدار-دقیق (exact-value) در حافظه می‌سازد، تراکنش‌های سریال‌شده با قابلیت بازگشت (rollback) اجرا می‌کند، مهاجرت‌های صریح تک‌مرحله‌ای طرح‌واره را اعمال می‌نماید و از رمزنگاری اختیاری AES-256-GCM پشتیبانی می‌کند. این بسته **SQL نیست و از SQLite استفاده نمی‌کند**.

**زمان اجرا:** Dart خالص (`sdk: ^3.9.0`) · **مخاطبان:** توسعه‌دهندگان، بازی‌سازها، عامل‌ها · **وابستگی‌های داخلی:** ندارد (فقط `cryptography`)
</div>

## نصب و وارد کردن (Import)

این بسته هنوز در pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق Git در `pubspec.yaml` به آن وابسته شوید:

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
```

```dart
import 'package:zarvan_core/database.dart';
```

## شروع سریع: باز کردن، جستجو، تراکنش و مهاجرت

بازی لایهٔ ذخیره‌سازی پایدار (durable backend) را انتخاب کرده و به‌عنوان یک `DatabaseStorage` تزریق می‌کند. کلاس `KeyValueDatabaseStorage` از `package:zarvan_core/zarvan_core_ops.dart` کلاس `KeyValueStore` زروان را تطبیق می‌دهد؛ آداپتورهای سفارشی می‌توانند اسنپ‌شات را در IndexedDB، فایل یا تنظیمات پلتفرم ذخیره کنند و `MemoryDatabaseStorage` برای تست‌ها و پیش‌نمایش‌ها در دسترس است.

```dart
import 'package:zarvan_core/database.dart';

Future<void> main() async {
  final storage = MemoryDatabaseStorage();

  // ۱. باز کردن پایگاه‌دادهٔ نسخهٔ ۱ با یک ایندکس تساوی روی questions.categoryId
  var db = await Database.open(
    name: 'quiz',
    storage: storage,
    schema: const DatabaseSchema(
      version: 1,
      indexedFields: {'questions': {'categoryId'}},
    ),
  );

  // ۲. درج و پرس‌وجو از سندها (خواندن‌ها کپی محافظت‌شده برمی‌گردانند)
  await db.collection('questions').insert({
    '_id': 'space.earth',
    'categoryId': 'space',
    'image': 'assets/images/earth.webp',
  });
  final spaceQuestions = db.collection('questions').findBy('categoryId', 'space');
  print('Found ${spaceQuestions.length} space question(s)');

  // ۳. تراکنش اتمیک چندسندی (در صورت پرتاب خطا بازگردانی می‌شود)
  await db.transaction((tx) {
    tx.upsert('questions', {
      '_id': 'space.mars',
      'categoryId': 'space',
      'image': 'assets/images/mars.webp',
    });
    tx.upsert('meta', {'_id': 'stats', 'count': 2});
  });
  await db.close();

  // ۴. باز کردن مجدد در نسخهٔ ۲ با گام مهاجرت صریح ۱ -> ۲
  db = await Database.open(
    name: 'quiz',
    storage: storage,
    schema: const DatabaseSchema(
      version: 2,
      indexedFields: {'questions': {'categoryId'}},
    ),
    migrations: {
      1: (snapshot) {
        final collections = (snapshot['collections'] as Map).cast<String, Object?>();
        final rows = (collections['questions'] as List).cast<Map>();
        collections['questions'] = [
          for (final row in rows)
            {...row.cast<String, Object?>(), 'difficulty': 'normal'},
        ];
        return snapshot;
      },
    },
  );
  print(db.collection('questions').get('space.earth'));
}
```

هنگام یکپارچه‌سازی با `KeyValueStore` در `zarvan_core`، نمونهٔ `KeyValueDatabaseStorage(saveStore, key: 'quiz-db')` را از `package:zarvan_core/zarvan_core_ops.dart` به عنوان `storage` ارسال کنید.

## APIهای کلیدی صادرشده

| نماد | نقش | اعضای کلیدی |
|---|---|---|
| `Database` | دستهٔ ریشه برای مدیریت چرخهٔ حیات اسنپ‌شات و تراکنش‌ها | `open(...)`، `name`، `storage`، `schema`، `cipher`، `collectionNames`، `collection(name)`، `transaction(action)`، `flush()`، `close()` |
| `DatabaseCollection` | دستهٔ CRUD روی یک مجموعهٔ نام‌گذاری‌شده | `name`، `get(id)`، `findBy(field, value)`، `all({limit, offset})`، `length`، `insert(doc)`، `upsert(doc)`، `delete(id)` |
| `DatabaseTransaction` | نمای تراکنش ایزوله (فقط درون callback معتبر است) | `get(collection, id)`، `insert(collection, doc)`، `upsert(collection, doc)`، `delete(collection, id)` |
| `DatabaseSchema` | نسخهٔ مثبت طرح‌واره و فیلدهای ایندکس‌شده | `DatabaseSchema({version = 1, indexedFields = const {}})` |
| `DatabaseMigration` | تعریف تابع ارتقای تک‌نسخه‌ای اسنپ‌شات | `Map<String, Object?> Function(Map<String, Object?> snapshot)` |
| `DatabaseStorage` | مرز قابل‌تعویض ذخیره‌سازی پایدار اسنپ‌شات | `read()`، `write(String value)`، `clear()` |
| `MemoryDatabaseStorage` | پیاده‌سازی درون‌حافظه‌ای `DatabaseStorage` برای تست و پیش‌نمایش | `MemoryDatabaseStorage([this.value])`، `value` |
| `DatabaseCipher` | مرز رمزنگاری احراز هویت‌شده برای اسنپ‌شات‌ها | `encrypt(String plaintext)`، `decrypt(String ciphertext)` |
| `AesGcmDatabaseCipher` | رمزنگاری AES-256-GCM (قالب `zarvan-db-aesgcm-v1:`) | `AesGcmDatabaseCipher(SecretKey key)`، `AesGcmDatabaseCipher.fromBase64Url(String encodedKey)` |
| `DatabaseException` | خطای ساختاریافته با `code` قابل‌خواندن برای عامل‌ها | `code`، `message` |

## رمزنگاری و گردش‌کار `zarvan db` در CLI

اسنپ‌شات‌ها به‌طور پیش‌فرض JSON ساده هستند. برای داده‌های خصوصی، `AesGcmDatabaseCipher` را با یک کلید ۲۵۶ بیتی دریافت‌شده از مخزن کلید امن پلتفرم ارسال کنید:

```dart
final cipher = AesGcmDatabaseCipher.fromBase64Url(base64UrlKey32Bytes);
final db = await Database.open(
  name: 'player-save',
  storage: mySecureFileStorage,
  cipher: cipher,
);
```

برای تولید محتوای پروژه، CLI و APIهای MCP/HTTP در `zarvan_tools` پایگاه‌داده‌های رمزنگاری‌شده را در مسیر `.zarvan/databases/<name>.json` مدیریت می‌کنند:

```bash
zarvan db keygen
zarvan db key-status --json
zarvan db create
zarvan db insert --collection questions --args '{"document":{"_id":"space.earth","categoryId":"space","answer":"Earth"}}'
zarvan db find --collection questions --field categoryId --value space
zarvan db export --collection questions
```

- دستور `zarvan db keygen` برای هر بازی یک کلید تصادفی در فایل محلی `.env` آن پروژه ایجاد می‌کند، مجوزهای فایل را در macOS/Linux محدود (`0600`) می‌سازد، `.env` را به `.gitignore` اضافه می‌کند و هرگز کلید را چاپ نمی‌کند.
- CLI و MCP متغیر `ZARVAN_DB_KEY` را از `.env` می‌خوانند و تنها در صورت نبود کلید در پروژه به متغیر محیطی فرایند (process environment) بازمی‌گردند.
- بیلدهای برنامه باید کلید خود را از مخزن امن دستگاه دریافت کنند؛ **هرگز `.env` یا کلید را در APK، IPA یا برنامهٔ وب بسته‌بندی نکنید**.

## کدهای خطا (`DatabaseException.code`)

| `code` | زمان وقوع |
|---|---|
| `invalid_name` / `invalid_collection` | نام پایگاه‌داده یا مجموعه خالی یا فقط فاصله باشد. |
| `invalid_schema_version` / `invalid_index` | `schema.version < 1` یا نام مجموعه/فیلد ایندکس‌شده خالی باشد. |
| `invalid_id` / `invalid_document` | `_id` رشته‌ای نامعتبر/خالی باشد یا سند مقدار غیرقابل‌تبدیل به JSON داشته باشد. |
| `duplicate_id` | فراخوانی `insert` با `_id`ای که از قبل در مجموعه وجود دارد. |
| `decrypt_failed` | کلید AES-256-GCM اشتباه یا دادهٔ دستکاری‌شده/آسیب‌دیده. |
| `unsupported_format` | مقدار `formatVersion` در اسنپ‌شات برابر `1` نباشد. |
| `schema_too_new` / `migration_missing` | مقدار ذخیره‌شدهٔ `schemaVersion` از `schema.version` بزرگ‌تر باشد یا گام `v -> v + 1` ثبت نشده باشد. |
| `invalid_limit` / `invalid_offset` | در `all(limit: ...)` مقدار `limit < 1` یا `offset < 0` داده شود. |
| `closed` / `transaction_closed` | تلاش برای عملیات پس از `close()` یا خارج از callback مربوط به `transaction(...)`. |

## رفتار، ایمنی شبیه‌سازی و محدودیت‌ها

- **کپی‌های محافظت‌شده و ترتیب پایدار:** متدهای `get`، `findBy` و `all` کپی عمیق JSON برمی‌گردانند؛ نتایج `findBy` و `all` بر اساس `_id` مرتب می‌شوند و `collectionNames` نیز مرتب‌شده است.
- **تراکنش‌ها:** نوشتن‌ها به‌صورت سریال‌شده و به ترتیب فراخوانی اجرا می‌شوند؛ پرتاب خطا تراکنش را بازگردانی (roll back) می‌کند و ثبت موفق (commit) یک اسنپ‌شات را پایدار می‌سازد.
- **مرز رمزنگاری:** `AesGcmDatabaseCipher` برای هر نوشتن یک nonce جدید ۱۲ بایتی و برچسب احراز هویت ۱۶ بایتی تولید می‌کند، اما برنامهٔ میزبان همچنان مسئول نگهداری کلید، کنترل دسترسی و انتخاب لایهٔ ذخیره‌سازی پایدار است.
- **مرز تیک شبیه‌سازی:** بارگذاری و ذخیره‌سازی را خارج از تیک ثابت شبیه‌سازی انجام دهید؛ عملیات شبکه و ورودی/خروجی فایل را خارج از callbackهای تراکنش نگه دارید.
- **دامنهٔ کاربرد:** برای وضعیت محلی بازی و کاتالوگ‌های محتوا طراحی شده است و سرور پایگاه‌دادهٔ از راه دور، قفل‌گذاری چندفراینده‌ای (multi-process locking)، SQL یا تطبیق معنایی تصویر ارائه نمی‌دهد.

## گام‌های بعدی

- [ویرایشگر پایگاه‌داده در ZARVAN Studio](../studio/database-editor.md) — مشاهده و ویرایش بصری اسنپ‌شات‌های رمزنگاری‌شده در `.zarvan/databases/`
- [`zarvan_tools`](../packages/zarvan_tools.md) و [مرجع عملیات](../reference/operations.md#db) — تمام عملیات `db.*` در CLI، MCP، REST و JSON-RPC
- [README و کد منبع بسته](../../../packages/zarvan_core/README.md#core-modules) · [همهٔ بسته‌ها](../packages.md)
