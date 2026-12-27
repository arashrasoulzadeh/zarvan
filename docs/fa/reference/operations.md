---
title: مرجع عملیات (۱۲۳ عملیات در ۱۹ گروه)
description: مرجع کامل تمام ۱۲۳ عملیات موتور ZARVAN روی CLI، MCP، REST و JSON-RPC.
---

# مرجع عملیات (CLI، MCP، REST و JSON-RPC)

<!-- ترجمهٔ docs/reference/operations.md (۱۲۳ عملیات در ۱۹ گروه). -->

تمام عملیات موتور به‌صورت یکسان روی **CLI**، **MCP**، **REST** و **JSON-RPC** در دسترس هستند. عملیات وابسته به Flutter توسط سرور API به ابزار نصب‌شدهٔ `zarvan` CLI (`--cli-executable`) سپرده می‌شوند. عملیات خواندنی (`read`) فایل‌های پروژه را تغییر نمی‌دهند اما ممکن است وضعیت نشست یا جهان داخل حافظه را تغییر دهند. نوشتن‌های ثبت‌شده در ژورنال با `undo.undo` قابل بازگشت‌اند و عملیات مخرب (`destructive`) نیازمند پیش‌نمایش و توکن تأیید هستند. خروجی هر عملیات در قالب `{ok, data, warnings, diff?, undoId?, durationMs}` یا `{ok:false, error:{code, message, hint?}}` برگردانده می‌شود.

بلوک‌های CLI نحو دستور را نشان می‌دهند. برای ارسال پارامترهای بیشتر از `--args` (شیء JSON) یا `--stdin` و برای دریافت خروجی ساختاریافته از `--json` استفاده کنید. برای کشف دقیق طرح‌واره و مثال‌های زنده از `engine.operation` استفاده کنید. جریان‌های حالت‌دار `world.*` به یک فرایند پایدار MCP/HTTP نیاز دارند.

## animation

### `animation.clear_events`

نشانه‌های frameEvents را در یک فریم از فایل JSON کلیپ پاک می‌کند.

بدون `type`، تمام نشانه‌های آن فریم را پاک می‌کند. با `type`، تنها نشانه‌های منطبق را حذف می‌کند. قابل بازگشت است.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | string؛ الزامی | مسیر فایل JSON کلیپ انیمیشن نسبت به پروژه. |
| `frame` | integer؛ الزامی | اندیس فریم برای ویرایش (با شروع از صفر). |
| `clip` | string | نام کلیپ، زمانی که فایل شامل چند کلیپ است. |
| `type` | string | نوع اختیاری نشانهٔ رویداد برای پاک کردن؛ در صورت حذف، همهٔ انواع پاک می‌شوند. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan animation clear-events <path>
```

REST: `POST /v1/animation/clear_events` · ابزار MCP: `animation.clear_events` · متد JSON-RPC: `animation.clear_events`

### `animation.read`

فایل JSON مربوط به AnimationClip را از یک مسیر پروژه بارگذاری می‌کند.

یک شیء کلیپ تکی، یک نگاشت name→clip، یا `{ "clips": [ … ] }` را می‌پذیرد. خروجی `{ form, clips, names }` را برمی‌گرداند که در آن `clips` از نوع نگاشت name→clip است.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | string؛ الزامی | مسیر فایل JSON کلیپ انیمیشن نسبت به پروژه. |

خطاها: `not_found`, `validation_failed`.

```bash
zarvan animation read <path>
```

REST: `POST /v1/animation/read` · ابزار MCP: `animation.read` · متد JSON-RPC: `animation.read`

### `animation.set_event`

یک نشانهٔ frameEvents را به فایل JSON کلیپ متصل می‌کند.

از وجود `frameEvents` اطمینان حاصل می‌کند و سپس `{type, data}` را به فریم مشخص‌شده در `frame` (با شروع از صفر) اضافه می‌کند. با `replaceType: true`، ابتدا نشانه‌های موجود از همان نوع را در آن فریم حذف می‌کند. قابل بازگشت است.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | string؛ الزامی | مسیر فایل JSON کلیپ انیمیشن نسبت به پروژه. |
| `frame` | integer؛ الزامی | اندیس فریم برای ویرایش (با شروع از صفر). |
| `type` | string؛ الزامی | نوع نشانهٔ رویداد برای الصاق. |
| `clip` | string | نام کلیپ، زمانی که فایل شامل بیش از یک کلیپ است. |
| `data` | object | محمولهٔ (payload) اختیاری نشانه (برای مثال {"id":"swing"}). |
| `replaceType` | boolean | جایگزینی نشانه‌های موجود از این نوع در فریم. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

خطاها: `not_found`, `validation_failed`, `invalid_params`.

```bash
zarvan animation set-event <path>
```

REST: `POST /v1/animation/set_event` · ابزار MCP: `animation.set_event` · متد JSON-RPC: `animation.set_event`

### `animation.set_pivot`

مقادیر frameOffsetsX/Y را برای یک فریم از فایل JSON کلیپ تنظیم می‌کند.

آفست‌های پیوت (pivot) هر فریم را (در فضای پیکسل اطلس) می‌نویسد. پارامترهای `offsetX` و/یا `offsetY` را ارسال کنید. قابل بازگشت است.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | string؛ الزامی | مسیر فایل JSON کلیپ انیمیشن نسبت به پروژه. |
| `frame` | integer؛ الزامی | اندیس فریم برای ویرایش (با شروع از صفر). |
| `clip` | string | نام کلیپ، زمانی که فایل شامل بیش از یک کلیپ است. |
| `offsetX` | number | آفست افقی پیوت بر حسب پیکسل اطلس. |
| `offsetY` | number | آفست عمودی پیوت بر حسب پیکسل اطلس. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

خطاها: `not_found`, `invalid_params`.

```bash
zarvan animation set-pivot <path>
```

REST: `POST /v1/animation/set_pivot` · ابزار MCP: `animation.set_pivot` · متد JSON-RPC: `animation.set_pivot`

### `animation.validate`

فایل JSON مربوط به AnimationClip را روی دیسک اعتبارسنجی می‌کند.

مشکلات هر کلیپ را گزارش می‌دهد. زمانی که همهٔ کلیپ‌ها معتبر باشند، مقدار `ok` برابر با true است.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | string؛ الزامی | مسیر فایل JSON کلیپ انیمیشن نسبت به پروژه. |

خطاها: `not_found`.

```bash
zarvan animation validate <path>
```

REST: `POST /v1/animation/validate` · ابزار MCP: `animation.validate` · متد JSON-RPC: `animation.validate`

## asset

### `asset.atlas_regions`

نواحی نام‌گذاری‌شدهٔ یک اطلس به همراه مستطیل‌های آن‌ها.

اطلس را بر اساس شناسه‌ای که `asset.index` نمایش می‌دهد جستجو کنید. اشیای ناحیه دقیقاً به همان شکلی که در مانیفست ذخیره شده‌اند برگردانده می‌شوند.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `atlas` | string؛ الزامی | شناسهٔ اطلس بازگردانده‌شده توسط asset.index. |

خطاها: `not_found`.

```bash
zarvan asset atlas-regions <atlas>
```

REST: `POST /v1/asset/atlas_regions` · ابزار MCP: `asset.atlas_regions` · متد JSON-RPC: `asset.atlas_regions`

### `asset.index`

اطلس‌ها، تصاویر، فایل‌های صوتی، فایل‌های داده و پریفب‌های پروژه را فهرست می‌کند.

اطلس‌ها از `assets/studio_atlases.json` (که شناسه‌ای در اختیارشان می‌گذارد تا مراحل بتوانند به‌عنوان `atlasId` استفاده کنند) و از هر فایل `X.json` دارای نگاشت `regions` در کنار `X.png` (خروجی `zarvan pack-assets` / `asset.pack`) خوانده می‌شوند. تصاویری که از قبل بخشی از یک اطلس هستند، دوباره زیر `images` فهرست نمی‌شوند.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan asset index
```

REST: `POST /v1/asset/index` · ابزار MCP: `asset.index` · متد JSON-RPC: `asset.index`

### `asset.pack`

تصاویر را در صفحات اطلس اسپرایت با اندازهٔ محدود و مانیفست‌های ناحیه بسته‌بندی می‌کند.

تصاویر زیر مسیر `input` را به‌صورت بازگشتی بارگذاری می‌کند، آن‌ها را با الگوریتم MaxRects بسته‌بندی می‌کند (با سطوح وضوح اختیاری از طریق `scales`)، و شیت(های) PNG به همراه مانیفست(های) JSON قابل خواندن توسط `SpriteAtlas.fromManifest` را پیشنهاد می‌دهد. برای تقسیم ورودی‌های بزرگ به صفحات شماره‌گذاری‌شده بدون تغییر اندازهٔ تصاویر منبع، `maxAtlasSize` را تنظیم کنید. APIهای CLI و MCP در `zarvan_tools`، [ImageCodec] را به زمینه تزریق می‌کنند؛ بدون آن `unsupported` برمی‌گرداند. رفتاری مشابه `zarvan pack-assets` دارد.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `input` | path؛ الزامی | پوشهٔ تصاویر منبع (به‌صورت بازگشتی پویش می‌شود). |
| `outputImage` | path; default `"assets/packed/atlas.png"` | مسیر فایل PNG بسته‌بندی‌شده نسبت به پروژه. |
| `outputManifest` | path | به‌طور پیش‌فرض همان outputImage با پسوند .json است. |
| `padding` | integer; default `2`; 0 to 64 | فاصلهٔ پیکسلی بین نواحی بسته‌بندی‌شده. |
| `maxWidth` | integer; default `2048`; 1 to 16384 | حداکثر عرض درخواستی اطلس بر حسب پیکسل. |
| `scales` | string; default `"1.0"` | سطوح مقیاس جداشده با ویرگول، مثلاً "1.0,0.5,0.25". |
| `regionNames` | string; default `"basename"` | استفاده از نام پایهٔ فایل (basename) یا مسیرهای تصویر نسبت به input به‌عنوان نام نواحی اطلس. |
| `recursive` | boolean; default `true` | پویش پوشه‌های تودرتو در مسیر input. |
| `format` | string; default `"png"` | قالب خروجی اطلس: png یا webp. |
| `quality` | integer; default `85`; 1 to 100 | کیفیت کدگذاری بااتلاف WebP (برای PNG نادیده گرفته می‌شود). |
| `maxAttempts` | integer; default `20`; 1 to 100 | تعداد تلاش‌های افزایش ابعاد و تکرار پیش از توقف. |
| `maxAtlasSize` | integer; default `0`; 0 to 16384 | حد قطعی مربع اطلس بر حسب پیکسل. مقدار صفر رفتار قدیمی تک‌شیت را حفظ می‌کند. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

خطاها: `unsupported`, `not_found`, `validation_failed`, `internal`.

```bash
zarvan asset pack
```

REST: `POST /v1/asset/pack` · ابزار MCP: `asset.pack` · متد JSON-RPC: `asset.pack`

## db

### `db.collection_names`

کالکشن‌های موجود در یک پایگاه دادهٔ بازی را فهرست می‌کند.

نام کالکشن‌ها را با ترتیب الفبایی پایدار برمی‌گرداند.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |

```bash
zarvan db collection-names
```

REST: `POST /v1/db/collection_names` · ابزار MCP: `db.collection_names` · متد JSON-RPC: `db.collection_names`

### `db.create`

یک اسنپ‌شات رمزنگاری‌شده از پایگاه دادهٔ بازی ایجاد می‌کند.

یک پایگاه دادهٔ خالی محافظت‌شده با AES-256-GCM در مسیر `.zarvan/databases/` می‌سازد. کلید پروژه از `ZARVAN_DB_KEY` در متغیرهای محیطی فرایند یا فایل `.env` محلی خوانده می‌شود. این عملیات از طریق خط لولهٔ عادی پیشنهاد تغییرات قابل بازگشت است.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

خطاها: `already_exists`, `forbidden`.

```bash
zarvan db create
```

REST: `POST /v1/db/create` · ابزار MCP: `db.create` · متد JSON-RPC: `db.create`

### `db.delete`

یک سند را پس از پیش‌نمایش و تأیید حذف می‌کند.

مخرب. ابتدا پیش‌نمایش سند هدف را ببینید، سپس عملیات را با توکن تأیید آن تکرار کنید تا حذف نهایی شود.

*مخرب / نیازمند تأیید (destructive)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `collection` | string؛ الزامی | نام کالکشن. |
| `id` | string؛ الزامی | شناسهٔ پایدار سند (`_id`) برای حذف. |
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan db delete <id>
```

REST: `POST /v1/db/delete` · ابزار MCP: `db.delete` · متد JSON-RPC: `db.delete`

### `db.drop`

یک پایگاه دادهٔ رمزنگاری‌شده را پس از پیش‌نمایش و تأیید حذف می‌کند.

مخرب. این کار کل اسنپ‌شات پایگاه داده را حذف می‌کند؛ پیش از حذف آن را پیش‌نمایش و تأیید کنید.

*مخرب / نیازمند تأیید (destructive)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan db drop
```

REST: `POST /v1/db/drop` · ابزار MCP: `db.drop` · متد JSON-RPC: `db.drop`

### `db.export`

یک کالکشن را به‌صورت اسناد JSON خروجی می‌گیرد.

داده‌های رمزگشایی‌شدهٔ اسناد را برای پشتیبان‌گیری یا مهاجرت برمی‌گرداند. فراخوانندگان MCP باید برای دریافت محتوا مورد اعتماد باشند.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `collection` | string؛ الزامی | نام کالکشن. |
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |
| `limit` | integer; default `1000`; 1 to 1000 | حداکثر تعداد اسناد بازگشتی (۱ تا ۱۰۰۰). |
| `offset` | integer; default `0`; 0 to ∞ | تعداد اسناد قبلی مرتب‌شده بر اساس `_id` که باید نادیده گرفته شوند. |

```bash
zarvan db export
```

REST: `POST /v1/db/export` · ابزار MCP: `db.export` · متد JSON-RPC: `db.export`

### `db.find`

اسناد را بر اساس مقدار دقیق یک فیلد پیدا می‌کند.

عملیات عامل (agent) کالکشن انتخاب‌شده را برای تطابق دقیق پویش می‌کند. کد بازی می‌تواند از API پکیج با ایندکس‌های تعریف‌شده برای جستجوهای تکراری سریع استفاده کند. هر مقدار JSON را می‌توانید ارسال کنید؛ مقدار null با فیلدهای غایب نیز تطابق دارد.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `collection` | string؛ الزامی | نام کالکشن. |
| `field` | string؛ الزامی | فیلد سند برای مقایسه. |
| `value` | json؛ الزامی | مقدار دقیق JSON برای تطبیق. |
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |

```bash
zarvan db find
```

REST: `POST /v1/db/find` · ابزار MCP: `db.find` · متد JSON-RPC: `db.find`

### `db.get`

یک سند را بر اساس `_id` پایدار می‌خواند.

یک سند یا `not_found` را برمی‌گرداند.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `collection` | string؛ الزامی | نام کالکشن. |
| `id` | string؛ الزامی | شناسهٔ پایدار سند (`_id`). |
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |

خطاها: `not_found`.

```bash
zarvan db get <id>
```

REST: `POST /v1/db/get` · ابزار MCP: `db.get` · متد JSON-RPC: `db.get`

### `db.import`

اسناد را بر اساس `_id` پایدار به یک کالکشن وارد می‌کند.

هر سند JSON را در یک تراکنش درج یا جایگزین (upsert) می‌کند. این کار شناسه‌های داده‌شده را ادغام می‌کند و سایر اسناد را دست‌نخورده باقی می‌گذارد.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `collection` | string؛ الزامی | نام کالکشن. |
| `documents` | array؛ الزامی | آرایه‌ای از اشیای سند JSON. برای ارسال اشیا از --args یا MCP استفاده کنید. |
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan db import
```

REST: `POST /v1/db/import` · ابزار MCP: `db.import` · متد JSON-RPC: `db.import`

### `db.insert`

یک سند JSON با `_id` یکتا درج می‌کند.

اگر `_id` پایدار از قبل در کالکشن وجود داشته باشد، تراکنش با خطای `already_exists` ناموفق می‌شود.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `collection` | string؛ الزامی | نام کالکشن. |
| `document` | object؛ الزامی | شیء JSON دارای یک `_id` رشته‌ای غیرخالی و یکتا. |
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

خطاها: `already_exists`.

```bash
zarvan db insert
```

REST: `POST /v1/db/insert` · ابزار MCP: `db.insert` · متد JSON-RPC: `db.insert`

### `db.key_status`

بررسی می‌کند که آیا برای این بازی کلید پایگاه داده پیکربندی شده است یا خیر.

تنها در دسترس بودن `ZARVAN_DB_KEY` را گزارش می‌دهد و خود کلید هرگز بازگردانده نمی‌شود. آن را با `zarvan db keygen` یا متغیرهای محیطی سرور MCP پیکربندی کنید.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan db key-status
```

REST: `POST /v1/db/key_status` · ابزار MCP: `db.key_status` · متد JSON-RPC: `db.key_status`

### `db.list`

اسناد موجود در یک کالکشن پایگاه داده را فهرست می‌کند.

اسناد را به ترتیب پایدار `_id` برمی‌گرداند. تعداد نتایج به‌طور پیش‌فرض ۱۰۰ سند است و برای محدود نگه داشتن پاسخ‌های MCP حداکثر تا ۱۰۰۰ سند محدود شده است. برای دریافت صفحهٔ بعدی از `offset` استفاده کنید.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `collection` | string؛ الزامی | نام کالکشن. |
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |
| `limit` | integer; default `100`; 1 to 1000 | حداکثر تعداد اسناد بازگشتی (۱ تا ۱۰۰۰). |
| `offset` | integer; default `0`; 0 to ∞ | تعداد اسناد قبلی مرتب‌شده بر اساس `_id` که باید نادیده گرفته شوند. |

```bash
zarvan db list
```

REST: `POST /v1/db/list` · ابزار MCP: `db.list` · متد JSON-RPC: `db.list`

### `db.upsert`

یک سند را بر اساس `_id` پایدار درج یا جایگزین می‌کند.

به‌صورت اتمیک سند موجود با همان `_id` را جایگزین می‌کند.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `collection` | string؛ الزامی | نام کالکشن. |
| `document` | object؛ الزامی | شیء JSON دارای یک `_id` رشته‌ای غیرخالی و پایدار. |
| `database` | string; default `"game"` | نام پایگاه داده؛ مقدار پیش‌فرض `game` است. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan db upsert
```

REST: `POST /v1/db/upsert` · ابزار MCP: `db.upsert` · متد JSON-RPC: `db.upsert`

## engine

### `engine.capabilities`

فهرست گروه‌های عملیات، عملیات پشتیبانی‌نشده و محدودیت‌های فعال.

پیش از فراخوانی هر عملیاتی به کلاینت نشان می‌دهد چه انتظاری داشته باشد: هر گروه چند عملیات دارد، کدام عملیات در زمان اجرای این سرور در دسترس نیستند (برای مثال وقتی آداپتور CLI مورد نیاز وجود ندارد)، آیا سرور فقط‌خواندنی (read-only) است و فهرست‌های مجاز/مسدود (allow/deny) کدام عملیات را پنهان کرده‌اند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan engine capabilities
```

REST: `POST /v1/engine/capabilities` · ابزار MCP: `engine.capabilities` · متد JSON-RPC: `engine.capabilities`

### `engine.docs`

فهرست صفحه‌های مستندات، یا برگرداندن یک صفحه به‌صورت Markdown.

در صورت وجود ریشهٔ مستندات (`zarvan_tools --docs-root` / `OpContext.docsRoot`)، درخت محلی `docs/` را می‌خواند: برای دریافت فهرست فایل‌های `.md` قابل خواندن، `page` را وارد نکنید (پیش‌نویس‌های زیر `proposals/` و چک‌لیست تضمین کیفیت استودیو حذف می‌شوند)؛ با وارد کردن `page` مقدار `{page, markdown, source: local}` برگردانده می‌شود. بدون ریشهٔ مستندات، بستهٔ گلچین‌شدهٔ پکیج (`source: bundled`، متن Markdown برای `kRemoteDocsPages`) ارائه می‌شود تا عامل‌ها در حالت آفلاین هم صفحه‌های کامل را دریافت کنند؛ `url` / `docsUrl` همچنان برای وب‌سایت باقی می‌مانند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `page` | string | مسیر نسبی در مستندات (پسوند `.md` اختیاری است)، مثلاً `concepts/ecs`. |

خطاها: `not_found`.

```bash
zarvan engine docs <page>
```

REST: `POST /v1/engine/docs` · ابزار MCP: `engine.docs` · متد JSON-RPC: `engine.docs`

### `engine.health`

گزارش زنده بودن سرور، نسخه‌های آن و باز بودن یا نبودن پروژه.

بررسی سبک و کم‌هزینهٔ زنده‌بودن و هویت سرور. در هر زمانی قابل فراخوانی است و هیچ تغییری ایجاد نمی‌کند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan engine health
```

REST: `POST /v1/engine/health` · ابزار MCP: `engine.health` · متد JSON-RPC: `engine.health`

### `engine.operation`

توصیف یک عملیات: پارامترها در قالب JSON Schema، خطاها و مثال‌ها.

هر آنچه برای فراخوانی درست یک عملیات لازم است، از جمله JSON Schema ورودی آن.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `name` | string؛ الزامی | نام عملیات در قالب `group.verb` |

خطاها: `not_found`.

```bash
zarvan engine operation <name>
```

REST: `POST /v1/engine/operation` · ابزار MCP: `engine.operation` · متد JSON-RPC: `engine.operation`

### `engine.operations`

فهرست تمامی عملیات (نام، نوع، دامنه، خلاصه)، با امکان فیلتر کردن.

کاتالوگ عملیات. بر اساس `group` یا `kind` فیلتر کنید؛ عملیاتی که توسط فهرست‌های مجاز/مسدود (allow/deny) پنهان شده‌اند فهرست نمی‌شوند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `group` | string | فقط این گروه، مثلاً `level`. |
| `kind` | enumeration; one of `read`, `write`, `destructive` | محدود کردن کاتالوگ به نوع عملیات مشخص‌شده. |

```bash
zarvan engine operations
```

REST: `POST /v1/engine/operations` · ابزار MCP: `engine.operations` · متد JSON-RPC: `engine.operations`

## game

### `game.build`

ساخت یا بررسی بازی با خط لولهٔ ساخت زروان.

این عملیات به zarvan build واگذار می‌شود. کامپایل پلتفرم، دریافت وابستگی‌ها
و آماده‌سازی پروژه در یک اجرا با رویدادهای ساختاریافته و تاریخچه ثبت می‌شوند.
برای بررسی بدون ساخت از inspect=plan یا preflight استفاده کنید. ابتدا
پیش‌نمایش بگیرید و سپس با apply:true دستور CLI را اجرا کنید.

*نوشتنی (write)*، نیازمند پروژهٔ باز و Flutter؛ API اجرا را به CLI زروان واگذار می‌کند.

| پارامتر | نوع | توضیح |
|---|---|---|
| `platform` | enumeration؛ الزامی؛ یکی از `web`، `android`، `apk`، `appbundle`، `ios`، `ipa`، `macos`، `windows`، `linux` | پلتفرم بازی. |
| `mode` | enumeration؛ پیش‌فرض `release`؛ یکی از `release`، `profile`، `debug` | حالت ساخت Flutter. |
| `inspect` | enumeration؛ پیش‌فرض `build`؛ یکی از `build`، `plan`، `preflight` | اجرا یا بررسی ساخت. |
| `entrypoint` | string | مسیر ورودی Dart. |
| `apply` | boolean | اجرا یا پیش‌نمایش. |
| `confirmation` | string | توکن تأیید عملیات مخرب. |

```bash
zarvan build <platform>
```

REST: `POST /v1/game/build` · ابزار MCP: `game.build` · متد JSON-RPC: `game.build`

## graph

### `graph.add_node`

افزودن یک گره از یک نوع مشخص؛ اولین گره به گره ورودی (entry) تبدیل می‌شود.

شناسه به‌صورت پیش‌فرض `<kind><index>` است. پارامترها با مقادیر پیش‌فرض نوع گره آغاز می‌شوند (در گراف‌های غیردیالوگ) و `params` آن‌ها را بازنویسی می‌کند. مشکلات فعلی گراف به‌صورت هشدار برگردانده می‌شوند.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON گراف با مسیر نسبی نسبت به پروژه. |
| `kind` | string؛ الزامی | نوع گره از `graph.node_kinds`. |
| `id` | string | شناسهٔ اختیاری برای گره جدید؛ در صورت نبود، یک شناسه تولید می‌شود. |
| `params` | object | مقادیر پارامترهای گره که مقادیر پیش‌فرض نوع را بازنویسی می‌کنند. |
| `x` | number; default `0` | مختصات افقی گره روی بوم (canvas). |
| `y` | number; default `0` | مختصات عمودی گره روی بوم (canvas). |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan graph add-node <path>
```

REST: `POST /v1/graph/add_node` · ابزار MCP: `graph.add_node` · متد JSON-RPC: `graph.add_node`

### `graph.compile`

کامپایل کردن یک گراف درخت رفتار (behavior tree) یا ماشین حالت (state machine) به JSON موتور.

فرزندان درخت رفتار ترتیب چپ‌به‌راست روی بوم را دنبال می‌کنند. گراف‌های دیالوگ در اینجا شکل کامپایل‌شدهٔ واحدی ندارند (`compiled` مقدار `null` دارد). با تعیین `output`، خروجی JSON در آن مسیر نیز نوشته می‌شود.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON گراف با مسیر نسبی نسبت به پروژه. |
| `output` | path | مسیر نسبی اختیاری در پروژه برای ذخیرهٔ فایل JSON کامپایل‌شده. |
| `id` | string; default `"fsm"` | شناسه‌ای که به ماشین حالت کامپایل‌شده اختصاص می‌یابد. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

خطاها: `validation_failed`.

```bash
zarvan graph compile <path>
```

REST: `POST /v1/graph/compile` · ابزار MCP: `graph.compile` · متد JSON-RPC: `graph.compile`

### `graph.connect`

اتصال یک پورت خروجی به یک پورت ورودی هم‌نوع.

پورت‌ها با انواع گره بررسی می‌شوند؛ در صورت عدم تطابق، خطای `validation_failed` رخ می‌دهد و هیچ تغییری نوشته نمی‌شود.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON گراف با مسیر نسبی نسبت به پروژه. |
| `from` | string؛ الزامی | شناسهٔ گره مبدأ. |
| `fromPort` | string؛ الزامی | پورت خروجی روی گره مبدأ. |
| `to` | string؛ الزامی | شناسهٔ گره مقصد. |
| `toPort` | string؛ الزامی | پورت ورودی روی گره مقصد. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan graph connect <path>
```

REST: `POST /v1/graph/connect` · ابزار MCP: `graph.connect` · متد JSON-RPC: `graph.connect`

### `graph.create`

ایجاد یک فایل گراف خالی.

فایل‌ها در مسیر `graphs/` قرار می‌گیرند. اگر فایل از قبل وجود داشته باشد با خطای `conflict` متوقف می‌شود.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON گراف با مسیر نسبی نسبت به پروژه. |
| `type` | enumeration; default `"dialogue"`; one of `dialogue`, `behaviorTree`, `stateMachine` | نوع گراف که انواع گره‌های مجاز و قوانین اعتبارسنجی را تعیین می‌کند. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

خطاها: `conflict`.

```bash
zarvan graph create <path>
```

REST: `POST /v1/graph/create` · ابزار MCP: `graph.create` · متد JSON-RPC: `graph.create`

### `graph.disconnect`

حذف یک اتصال.

تطبیق دقیق در هر دو سر اتصال؛ در صورت نبود چنین یالی خطای `not_found` برگردانده می‌شود.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON گراف با مسیر نسبی نسبت به پروژه. |
| `from` | string؛ الزامی | شناسهٔ گره مبدأ. |
| `fromPort` | string؛ الزامی | پورت خروجی روی گره مبدأ. |
| `to` | string؛ الزامی | شناسهٔ گره مقصد. |
| `toPort` | string؛ الزامی | پورت ورودی روی گره مقصد. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan graph disconnect <path>
```

REST: `POST /v1/graph/disconnect` · ابزار MCP: `graph.disconnect` · متد JSON-RPC: `graph.disconnect`

### `graph.list`

فهرست گراف‌های پروژه همراه با نوع و تعداد گره‌های هر یک.

همهٔ فایل‌های `graphs/*.json`.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan graph list
```

REST: `POST /v1/graph/list` · ابزار MCP: `graph.list` · متد JSON-RPC: `graph.list`

### `graph.node_kinds`

انواع گره‌های موجود برای یک نوع گراف، همراه با پورت‌ها و پارامترها.

پورت‌ها دارای نوع هستند (`flow`، `string`، `number`، `boolean`، `entity`، `event`)؛ عملیات `connect` فقط نوع‌های یکسان را به هم متصل می‌کند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `type` | enumeration; default `"dialogue"`; one of `dialogue`, `behaviorTree`, `stateMachine` | نوع گراف که انواع گره‌های مجاز و قوانین اعتبارسنجی را تعیین می‌کند. |

```bash
zarvan graph node-kinds <type>
```

REST: `POST /v1/graph/node_kinds` · ابزار MCP: `graph.node_kinds` · متد JSON-RPC: `graph.node_kinds`

### `graph.read`

خواندن یک فایل گراف.

فایل به همان شکلی که ذخیره شده است: نوع، گراف (گره‌ها، یال‌ها، متغیرها، `entryNodeId`) و چیدمان بوم.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON گراف با مسیر نسبی نسبت به پروژه. |

```bash
zarvan graph read <path>
```

REST: `POST /v1/graph/read` · ابزار MCP: `graph.read` · متد JSON-RPC: `graph.read`

### `graph.remove_node`

حذف یک گره و تمام یال‌های متصل به آن.

عملیات مخرب: ابتدا پیش‌نمایش ارائه می‌دهد. اگر گره ورودی همین گره باشد، آن را پاک می‌کند.

*مخرب / نیازمند تأیید (destructive)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON گراف با مسیر نسبی نسبت به پروژه. |
| `id` | string؛ الزامی | شناسهٔ گره‌ای که باید حذف شود. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan graph remove-node <path>
```

REST: `POST /v1/graph/remove_node` · ابزار MCP: `graph.remove_node` · متد JSON-RPC: `graph.remove_node`

### `graph.set_param`

تنظیم یکی از پارامترهای یک گره.

آزاد (Free-form): مقدار دقیقاً همان‌طور که داده شده ذخیره می‌شود. برای دیدن مقادیر مورد انتظار هر نوع گره از `graph.node_kinds` استفاده کنید.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON گراف با مسیر نسبی نسبت به پروژه. |
| `node` | string؛ الزامی | شناسهٔ گره برای ویرایش. |
| `param` | string؛ الزامی | نام پارامتر گره. |
| `value` | json؛ الزامی | مقدار JSON برای ذخیره در پارامتر. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan graph set-param <path>
```

REST: `POST /v1/graph/set_param` · ابزار MCP: `graph.set_param` · متد JSON-RPC: `graph.set_param`

### `graph.validate`

بررسی گراف از نظر انواع ناشناخته، پورت‌های ناهمخوان، گره‌های غیرقابل دسترس و حلقه‌ها.

از بررسی‌های مختص نوع گراف استفاده می‌کند (درخت‌ها ساختار را بررسی می‌کنند، ماشین‌های حالت حلقه را مجاز می‌دانند). در صورت وجود هرگونه خطا، `ok` برابر `false` است.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON گراف با مسیر نسبی نسبت به پروژه. |

```bash
zarvan graph validate <path>
```

REST: `POST /v1/graph/validate` · ابزار MCP: `graph.validate` · متد JSON-RPC: `graph.validate`

## i18n

### `i18n.keys`

گزارش تمام کلیدهای بومی‌سازی (i18n)، اینکه در کدام زبان‌ها وجود دارند و ناهماهنگی‌های جای‌نگهدارها (placeholder).

فایل‌های `assets/i18n/<locale>.json` را می‌خواند (نگاشت‌های مسطح `{ "key": "text" }`؛ همان قالبی که استودیو برای کاتالوگ‌های خود استفاده می‌کند). بدون `locale` همهٔ فایل‌ها مقایسه می‌شوند؛ با تعیین `locale`، آن فایل با اجتماع کلیدهای همهٔ زبان‌ها بررسی می‌شود. `missing` کلیدهای غایب در یک زبان را فهرست می‌کند؛ `placeholderMismatches` کلیدهایی را نشان می‌دهد که جای‌نگهدارهای `{name}` آن‌ها بین زبان‌ها متفاوت است. وقتی هر دو خالی باشند، `ok` برابر `true` است.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `locale` | string | تمرکز گزارش موارد مفقود روی این زبان/محل (مثلاً `fa`). |

```bash
zarvan i18n keys
```

REST: `POST /v1/i18n/keys` · ابزار MCP: `i18n.keys` · متد JSON-RPC: `i18n.keys`

### `i18n.set`

تنظیم متن یک کلید در کاتالوگ یک زبان.

در `assets/i18n/<locale>.json` می‌نویسد (در صورت نبودن فایل، آن را می‌سازد). کلیدها هنگام نوشتن مرتب می‌شوند تا تغییرات (diff) پایدار بمانند. قابل بازگردانی از طریق `undo.undo`.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `locale` | string؛ الزامی | شناسهٔ زبان/محل مطابق با نام فایل کاتالوگ. |
| `key` | string؛ الزامی | کلید ترجمه برای ایجاد یا به‌روزرسانی. |
| `text` | string؛ الزامی | متن بومی‌سازی‌شده برای این کلید. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan i18n set <locale>
```

REST: `POST /v1/i18n/set` · ابزار MCP: `i18n.set` · متد JSON-RPC: `i18n.set`

## idle

### `idle.best_purchase`

خریدی که مشاور حریصانه (greedy advisor) در گام بعدی انجام می‌دهد، به‌همراه هزینه و افزایش درآمد آن.

تعریف بازی را در وضعیت شروع بارگذاری می‌کند (به‌صورت اختیاری با اعمال تعداد `owned` روی مولدها) و از همان مشاوری که خریدار خودکار و شبیه‌ساز توازن به کار می‌برند می‌پرسد. دادهٔ `null` به این معناست که هیچ موردی به درآمد اضافه نمی‌کند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path | فایل تعریف بازی idle نسبت به مسیر پروژه؛ به‌عنوان جایگزین، `json` را ارائه دهید. |
| `json` | json | تعریف درون‌خطی (inline) بازی idle به‌جای `path`. |
| `owned` | object | شناسهٔ مولد -> تعداد نسخه‌هایی که از قبل در اختیار دارید. |
| `mainResource` | string; default `"coins"` | شناسهٔ منبع مورد استفاده برای گزارش درآمد و موجودی. |

Errors: `validation_failed`.

```bash
zarvan idle best-purchase <path>
```

REST: `POST /v1/idle/best_purchase` · ابزار MCP: `idle.best_purchase` · متد JSON-RPC: `idle.best_purchase`

### `idle.format_number`

یک عدد بزرگ را به همان شکلی که بازی نمایش می‌دهد می‌نویسد (1.5M، 1.5e6، 1,500,000).

مقادیر به‌صورت رشته‌هایی مانند "1.5e300" هستند، زیرا در یک `double` جا نمی‌شوند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `value` | string؛ الزامی | رشتهٔ عدد بزرگ در قالب اعشاری یا نماد علمی. |
| `style` | enumeration; default `"suffix"`; one of `suffix`, `scientific`, `engineering`, `grouped` | نمادگذاری نمایش عدد. |
| `decimals` | integer; default `2`; 0 to 10 | تعداد رقم‌های اعشار برای نمایش. |

```bash
zarvan idle format-number <value>
```

REST: `POST /v1/idle/format_number` · ابزار MCP: `idle.format_number` · متد JSON-RPC: `idle.format_number`

### `idle.simulate`

یک بازی idle را با راهبرد حریصانهٔ قطعی (deterministic greedy) بازی می‌کند و ریتم پیشرفت آن را گزارش می‌دهد.

همیشه خریدی با بهترین بازگشت سرمایه را انجام می‌دهد و دقیقاً به اندازهٔ تأمین هزینهٔ آن صبر می‌کند، و هر لایه را زمانی پرستیژ (prestige) می‌کند که دستاورد آن به `prestigeAt` برابرِ مقدار فعلی ارز همان لایه برسد (ابتدا لایه‌های بالاتر). چالش‌های ناتمام به ترتیب انجام می‌شوند مگر اینکه `playChallenges` برابر با `false` باشد. ورودی یکسان، گزارش یکسان تولید می‌کند. از آن برای تنظیم منحنی‌های هزینه بدون نیاز به بازی کردن استفاده کنید.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path | فایل تعریف بازی idle نسبت به مسیر پروژه؛ به‌عنوان جایگزین، `json` را ارائه دهید. |
| `json` | json | تعریف درون‌خطی (inline) بازی idle به‌جای `path`. |
| `days` | number; default `3`; 0.01 to 3650 | تعداد روزهای درون‌بازی برای شبیه‌سازی. |
| `prestigeAt` | number; 0.01 to ∞ | پرستیژ کردن یک لایه هنگامی که دستاورد آن به این تعداد برابرِ موجودی فعلی ارز همان لایه برسد. |
| `playChallenges` | boolean; default `true` | شروع و تکمیل چالش‌های ناتمام به ترتیب تعریف‌شده. |
| `mainResource` | string; default `"coins"` | شناسهٔ منبع مورد استفاده برای گزارش درآمد و موجودی. |

Errors: `validation_failed`.

```bash
zarvan idle simulate <path>
```

REST: `POST /v1/idle/simulate` · ابزار MCP: `idle.simulate` · متد JSON-RPC: `idle.simulate`

### `idle.state`

موجودی کیف پول، درآمد و تعداد موارد خریداری‌شدهٔ یک بازی idle پس از یک بازهٔ شبیه‌سازی‌شده از بازی.

تعریف بازی را بارگذاری می‌کند و هنگامی که `afterSeconds` بالاتر از صفر باشد، آن را به همان مدت با شبیه‌ساز توازن حریصانه بازی می‌کند (بدون پرستیژ). اعداد به‌صورت رشته‌های قالب‌بندی‌شده هستند، زیرا از یک `double` فراتر می‌روند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path | فایل تعریف بازی idle نسبت به مسیر پروژه؛ به‌عنوان جایگزین، `json` را ارائه دهید. |
| `json` | json | تعریف درون‌خطی (inline) بازی idle به‌جای `path`. |
| `afterSeconds` | integer; default `0`; 0 to 31536000 | تعداد ثانیه‌های شبیه‌سازی‌شده پیش از خواندن وضعیت. |
| `mainResource` | string; default `"coins"` | شناسهٔ منبع مورد استفاده برای گزارش درآمد و موجودی. |

Errors: `validation_failed`.

```bash
zarvan idle state <path>
```

REST: `POST /v1/idle/state` · ابزار MCP: `idle.state` · متد JSON-RPC: `idle.state`

### `idle.validate`

تعریف یک بازی idle را بررسی می‌کند و هر مشکل را به‌همراه مسیر آن فهرست می‌کند.

مقدار `path` (یک فایل پروژه مانند assets/idle_game.json) یا `json` درون‌خطی بدهید. هیچ چیزی اجرا یا نوشته نمی‌شود.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path | فایل تعریف بازی idle نسبت به مسیر پروژه؛ به‌عنوان جایگزین، `json` را ارائه دهید. |
| `json` | json | تعریف بازی، به‌جای فایل. |

```bash
zarvan idle validate <path>
```

REST: `POST /v1/idle/validate` · ابزار MCP: `idle.validate` · متد JSON-RPC: `idle.validate`

## level

### `level.add_component`

افزودن یک کامپوننت با مقادیر پیش‌فرض اسکیما، با امکان بازنویسی اختیاری فیلدها.

در صورت وجود داشتن این کامپوننت روی موجودیت، خطای تداخل می‌دهد؛ برای تغییر آن از level.set_field استفاده کنید.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `entity` | string؛ الزامی | نام موجودیت برای ویرایش. |
| `component` | string؛ الزامی | نام کامپوننت ثبت‌شده. |
| `values` | object | نگاشت فیلدها برای بازنویسی روی کامپوننت جدید. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `conflict`.

```bash
zarvan level add-component <path>
```

REST: `POST /v1/level/add_component` · ابزار MCP: `level.add_component` · متد JSON-RPC: `level.add_component`

### `level.add_entity`

افزودن یک موجودیت که کامپوننت‌های آن با مقادیر پیش‌فرض اسکیما مقداردهی می‌شوند.

`components` نام کامپوننت‌هایی را مشخص می‌کند که با مقادیر الگوی خود متصل می‌شوند؛ `values` فیلدها را به‌صورت `{component: {field: value}}` بازنویسی می‌کند. `index` در موقعیت مشخصی درج می‌کند که پیش‌فرض آن انتهای لیست است.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `name` | string | نام اختیاری برای موجودیت جدید. |
| `components` | array | نام کامپوننت‌های ثبت‌شده برای اتصال با مقادیر پیش‌فرض اسکیما. |
| `index` | integer; 0 to ∞ | اندیس درج با پایهٔ صفر در لیست موجودیت‌های مرحله. |
| `values` | object | نگاشت نام کامپوننت‌ها به مقادیر بازنویسی فیلدها. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level add-entity <path>
```

REST: `POST /v1/level/add_entity` · ابزار MCP: `level.add_entity` · متد JSON-RPC: `level.add_entity`

### `level.create`

ایجاد یک فایل مرحلهٔ جدید، به‌صورت خالی یا از طریق موجودیت‌های درون‌خطی.

اگر فایل از قبل وجود داشته باشد با خطای `conflict` متوقف می‌شود. `entities` لیست موجودیت‌های مرحله است؛ برای ایجاد مرحلهٔ خالی آن را حذف کنید.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `entities` | json | لیست موجودیت‌ها. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `conflict`.

```bash
zarvan level create <path>
```

REST: `POST /v1/level/create` · ابزار MCP: `level.create` · متد JSON-RPC: `level.create`

### `level.diff`

مقایسه و نمایش تفاوت‌های بین دو مرحله بر اساس موجودیت و کامپوننت.

موجودیت‌ها بر اساس نام تطبیق داده می‌شوند. هر طرف یک فایل پروژه (`a`، `b`) یا JSON درون‌خطی (`aJson`، `bJson`) است. خروجی شامل تفاوت ساختاریافته و همان متنی است که `zarvan studio diff` چاپ می‌کند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `a` | path | مسیر نسبی به پروژهٔ مرحلهٔ اول. |
| `b` | path | مسیر نسبی به پروژهٔ مرحلهٔ دوم. |
| `aJson` | json | JSON درون‌خطی برای مرحلهٔ اول به جای a. |
| `bJson` | json | JSON درون‌خطی برای مرحلهٔ دوم به جای b. |

```bash
zarvan level diff <a> <b>
```

REST: `POST /v1/level/diff` · ابزار MCP: `level.diff` · متد JSON-RPC: `level.diff`

### `level.export_canonical`

بازنویسی مراحل در قالب استاندارد (تورفتگی و ترتیب کلیدها).

تنها قالب‌بندی تغییر می‌کند. مرحله‌ای که بارگذاری نشود نادیده گرفته شده و در `skipped` فهرست می‌شود. بدون `paths` تمام مراحل پروژه پردازش می‌شوند.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `paths` | array | لیست اختیاری مسیرهای مراحل؛ برای پردازش همهٔ مراحل آن را حذف کنید. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level export-canonical
```

REST: `POST /v1/level/export_canonical` · ابزار MCP: `level.export_canonical` · متد JSON-RPC: `level.export_canonical`

### `level.export_tmx`

نوشتن نقشهٔ کاشی یک مرحله به‌صورت فایل Tiled .tmx.

تنها کاشی‌ها و چهار مجموعهٔ برخورد (solid، یک‌طرفه، شیب‌ها) حفظ می‌شوند؛ نردبان‌ها، نوار نقاله‌ها، اصطکاک، لایه‌های اضافی، انیمیشن‌ها و اتصال اطلس در `lost` فهرست می‌شوند. مسیر خروجی پیش‌فرض در کنار فایل مرحله است.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل مرحلهٔ نسبی به پروژه که حاوی نقشهٔ کاشی است. |
| `entity` | string | موجودیت دارندهٔ tileMap؛ پیش‌فرض اولین موجودیت دارای آن است. |
| `output` | path | مسیر اختیاری نسبی به پروژه برای فایل TMX خروجی. |
| `image` | string; default `"tiles.png"` | نام فایل تصویر تایل‌ست که در نقشهٔ خروجی ارجاع داده می‌شود. |
| `tileset` | string; default `"tiles"` | نام تایل‌ست در نقشهٔ خروجی. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level export-tmx <path>
```

REST: `POST /v1/level/export_tmx` · ابزار MCP: `level.export_tmx` · متد JSON-RPC: `level.export_tmx`

### `level.fill_region`

پرکردن سیلابی کاشی‌های متصل منطبق با کاشی در مختصات col,row.

پرکردن چهارجهته، مشابه ابزار سطل رنگ در استودیو. تعداد کاشی‌های تغییریافته را برمی‌گرداند.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `entity` | string؛ الزامی | نام موجودیت برای ویرایش. |
| `col` | integer؛ الزامی; 0 to ∞ | ستون کاشی با پایهٔ صفر. |
| `row` | integer؛ الزامی; 0 to ∞ | ردیف کاشی با پایهٔ صفر. |
| `tileId` | integer؛ الزامی; 0 to ∞ | شناسهٔ کاشی برای نوشتن؛ مقدار 0 کاشی را پاک می‌کند. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level fill-region <path>
```

REST: `POST /v1/level/fill_region` · ابزار MCP: `level.fill_region` · متد JSON-RPC: `level.fill_region`

### `level.import_tmx`

ایجاد یک مرحله از روی نقشهٔ Tiled .tmx.

یک مرحلهٔ جدید می‌سازد که تنها موجودیت آن، tileMap واردشده را نگه می‌دارد. اگر فایل خروجی از قبل وجود داشته باشد با خطای `conflict` متوقف می‌شود. نقشه‌هایی با چند لایهٔ کاشی به `layer` (نام لایه برای وارد کردن) نیاز دارند. چندین تایل‌ست و تایل‌ست‌های خارجی `.tsx` (که در کنار نقشه بازیابی می‌شوند) پشتیبانی می‌شوند. نقشه‌های پشتیبانی‌نشده (داده‌های لایهٔ فشرده‌شده با zlib/gzip، عناصر XML کاشی) با خطای `validation_failed` به همراه دلیل آن رد می‌شوند؛ لایه را مجدداً به‌صورت CSV یا base64 فشرده‌نشده خروجی بگیرید.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `tmx` | path؛ الزامی | فایل ورودی Tiled TMX نسبی به مسیر پروژه. |
| `output` | path | پیش‌فرض: assets/levels/<tmx name>.json. |
| `entity` | string; default `"ground"` | نام موجودیت دارندهٔ tileMap واردشده. |
| `layer` | string | نام لایهٔ کاشی برای وارد کردن؛ زمانی که نقشه بیش از یک لایه دارد الزامی است. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `conflict`.

```bash
zarvan level import-tmx <tmx>
```

REST: `POST /v1/level/import_tmx` · ابزار MCP: `level.import_tmx` · متد JSON-RPC: `level.import_tmx`

### `level.lint`

بررسی بارگذاری صحیح مرحله و به‌طور اختیاری، اطمینان از دسترس‌پذیر بودن تمام موجودیت‌ها از نقطهٔ شروع (spawn).

همواره ساختار را مشابه بارگذار موتور بررسی می‌کند. با `playable:true` همچنین حرکت، سقوط و پرش روی tileMap را از نقطهٔ شروع (موجودیت دارای موقعیت با نام شامل "player" یا "spawn") به سمت سایر موجودیت‌های دارای موقعیت بررسی می‌کند — همان روش ابتکاری که اعتبارسنج استودیو استفاده می‌کند. این یک مدل محافظه‌کارانه است و نه شبیه‌سازی فیزیک: ممکن است مرحله‌ای که به پرش از دیوار یا نردبان نیاز دارد را تأیید کند. با `includeRender:true` و وجود یک [ImageCodec] در بافت (context)، نتیجه شامل یک پیش‌نمایش ساختاری PNG در قالب base64 (`pngBase64`) نیز خواهد بود — همان تصویری که `zarvan lint --render` می‌نویسد. بدون کدک، `includeRender` به‌جای ناموفق کردن کل فراخوانی، یک خطا به لیست مشکلات اضافه می‌کند. در صورت بروز مشکل، `ok` برابر false است و `problems` علت را شرح می‌دهد.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path | فایل JSON مرحله نسبی به مسیر پروژه؛ به‌عنوان جایگزین می‌توانید json را ارائه دهید. |
| `json` | json | JSON درون‌خطی مرحله به جای path. |
| `playable` | boolean; default `false` | اجرای بررسی ابتکاری دسترس‌پذیری اتصال کاشی‌ها علاوه بر بررسی‌های ساختاری. |
| `includeRender` | boolean; default `false` | افزودن پیش‌نمایش ساختاری PNG در قالب base64 از tileMap (نیازمند ImageCodec). |

```bash
zarvan level lint <path>
```

REST: `POST /v1/level/lint` · ابزار MCP: `level.lint` · متد JSON-RPC: `level.lint`

### `level.list`

فهرست فایل‌های مرحلهٔ پروژه به همراه تعداد موجودیت‌ها و وضعیت قفل آن‌ها.

تمامی فایل‌های `.json` در مسیر `assets/levels` به‌جز اسنپ‌شات آزمون بازی (play-test snapshot). فیلد `lockedBy` زمانی ظاهر می‌شود که شخصی قفل مشورتی را در اختیار داشته باشد.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan level list
```

REST: `POST /v1/level/list` · ابزار MCP: `level.list` · متد JSON-RPC: `level.list`

### `level.lock`

در اختیار گرفتن قفل مشورتی ویرایش روی یک مرحله.

فایل `<level>.lock` را با نام این نشست به‌عنوان مالک می‌نویسد. تا زمانی که قفل فعال برقرار باشد، سایر نویسندگان رد می‌شوند؛ قفلی که بیش از دو ساعت از آن گذشته باشد رهاشده محسوب می‌شود. اگر شخص دیگری آن را در اختیار داشته باشد، خطای تداخل می‌دهد.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `locked`.

```bash
zarvan level lock <path>
```

REST: `POST /v1/level/lock` · ابزار MCP: `level.lock` · متد JSON-RPC: `level.lock`

### `level.lock_status`

مشخص می‌کند در صورت وجود، چه کسی قفل مشورتی یک مرحله را در اختیار دارد.

فایل `<level>.lock` را می‌خواند. قفلی که بیش از دو ساعت از آن گذشته باشد رهاشده تلقی شده و به‌عنوان باز (unlocked) گزارش می‌شود.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |

```bash
zarvan level lock-status <path>
```

REST: `POST /v1/level/lock_status` · ابزار MCP: `level.lock_status` · متد JSON-RPC: `level.lock_status`

### `level.merge`

ادغام سه‌طرفهٔ دو ویرایش از یک مرحله.

به ازای هر موجودیت و کامپوننت: تغییرات یک‌طرفه اعمال می‌شوند، تغییرات یکسان یک بار اعمال می‌شوند و تغییرات متفاوت تعارض محسوب می‌شوند (در نتیجه، نسخهٔ ours حفظ می‌شود). بدون `output` تنها مرحلهٔ ادغام‌شده برگردانده می‌شود. با `output` فایل نوشته می‌شود، اما نه تا زمانی که تعارض‌ها باقی مانده باشند.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `base` | path؛ الزامی | فایل مرحلهٔ مبنای مشترک نسبی به پروژه. |
| `ours` | path؛ الزامی | فایل مرحلهٔ نسبی به پروژه شامل ویرایش‌های ما. |
| `theirs` | path؛ الزامی | فایل مرحلهٔ نسبی به پروژه شامل ویرایش‌های طرف مقابل. |
| `output` | path | مسیر مقصد اختیاری نسبی به پروژه برای مرحلهٔ ادغام‌شده. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `conflict`.

```bash
zarvan level merge
```

REST: `POST /v1/level/merge` · ابزار MCP: `level.merge` · متد JSON-RPC: `level.merge`

### `level.move_entity`

تنظیم موقعیت یک موجودیت.

کامپوننت `position` را می‌نویسد (در صورت نبودن ایجاد می‌شود).

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `name` | string؛ الزامی | نام موجودیت فعلی. |
| `x` | number؛ الزامی | موقعیت افقی در فضای جهان. |
| `y` | number؛ الزامی | موقعیت عمودی در فضای جهان. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level move-entity <path>
```

REST: `POST /v1/level/move_entity` · ابزار MCP: `level.move_entity` · متد JSON-RPC: `level.move_entity`

### `level.paint_tile`

تنظیم یک کاشی در tileMap یک موجودیت (مقدار 0 پاک می‌کند).

موجودیت باید دارای کامپوننت `tileMap` باشد؛ `col`/`row` باید درون شبکهٔ آن قرار داشته باشند.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `entity` | string؛ الزامی | نام موجودیت برای ویرایش. |
| `col` | integer؛ الزامی; 0 to ∞ | ستون کاشی با پایهٔ صفر. |
| `row` | integer؛ الزامی; 0 to ∞ | ردیف کاشی با پایهٔ صفر. |
| `tileId` | integer؛ الزامی; 0 to ∞ | شناسهٔ کاشی برای نوشتن؛ مقدار 0 کاشی را پاک می‌کند. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level paint-tile <path>
```

REST: `POST /v1/level/paint_tile` · ابزار MCP: `level.paint_tile` · متد JSON-RPC: `level.paint_tile`

### `level.read`

خواندن یک مرحله، یکی از موجودیت‌های آن یا کامپوننت‌های انتخاب‌شده.

JSON مرحله را برمی‌گرداند. `entity` خروجی را به یک موجودیت با نام مشخص محدود می‌کند؛ `components` تنها همان کامپوننت‌ها را از هر موجودیت برگردانده‌شده نگه می‌دارد. مراحل بزرگ را می‌توان با `entityOffset` و `entityLimit` صفحه‌بندی کرد.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `entity` | string | تنها موجودیت دارای این نام. |
| `components` | array | تنها این کامپوننت‌ها. |
| `entityOffset` | integer; default `0`; 0 to ∞ | شروع جابه‌جایی (offset) با پایهٔ صفر در لیست موجودیت‌های فیلترشده. |
| `entityLimit` | integer; default `1000`; 1 to 5000 | حداکثر تعداد موجودیت‌های برگردانده‌شده در این صفحه. |

Errors: `not_found`.

```bash
zarvan level read <path>
```

REST: `POST /v1/level/read` · ابزار MCP: `level.read` · متد JSON-RPC: `level.read`

### `level.remove_component`

جدا کردن یک کامپوننت از موجودیت.

مخرب: ابتدا پیش‌نمایش می‌دهد و برای اعمال نیازمند `apply` به همراه توکن تأیید است.

*مخرب / نیازمند تأیید (destructive)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `entity` | string؛ الزامی | نام موجودیت برای ویرایش. |
| `component` | string؛ الزامی | نام کامپوننت ثبت‌شده. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level remove-component <path>
```

REST: `POST /v1/level/remove_component` · ابزار MCP: `level.remove_component` · متد JSON-RPC: `level.remove_component`

### `level.remove_entity`

حذف یک موجودیت مشخص از مرحله.

مخرب: ابتدا پیش‌نمایش می‌دهد و برای اعمال نیازمند `apply` به همراه توکن تأیید است.

*مخرب / نیازمند تأیید (destructive)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `name` | string؛ الزامی | نام موجودیت فعلی. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level remove-entity <path>
```

REST: `POST /v1/level/remove_entity` · ابزار MCP: `level.remove_entity` · متد JSON-RPC: `level.remove_entity`

### `level.set_field`

تنظیم یک فیلد از یک کامپوننت متعلق به یک موجودیت.

در صورت نبود کامپوننت آن را ایجاد می‌کند. مرحلهٔ ویرایش‌شده همچنان باید معتبر باشد.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `entity` | string؛ الزامی | نام موجودیت برای ویرایش. |
| `component` | string؛ الزامی | نام کامپوننت ثبت‌شده. |
| `field` | string؛ الزامی | نام فیلد کامپوننت برای تنظیم. |
| `value` | json؛ الزامی | مقدار JSON جدید برای فیلد. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level set-field <path>
```

REST: `POST /v1/level/set_field` · ابزار MCP: `level.set_field` · متد JSON-RPC: `level.set_field`

### `level.set_layer`

تنظیم ترتیب رسم (zIndex) یک کامپوننت از یک موجودیت.

کامپوننت باید از قبل روی موجودیت وجود داشته باشد.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `entity` | string؛ الزامی | نام موجودیت برای ویرایش. |
| `component` | string؛ الزامی | نام کامپوننت ثبت‌شده. |
| `z` | integer؛ الزامی | ترتیب رسم برای اختصاص به کامپوننت. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan level set-layer <path>
```

REST: `POST /v1/level/set_layer` · ابزار MCP: `level.set_layer` · متد JSON-RPC: `level.set_layer`

### `level.unlock`

آزادسازی قفل مشورتی ویرایش روی یک مرحله.

تنها مالک می‌تواند قفل فعال را آزاد کند، مگر آنکه `force` برابر true باشد.

*نوشتنی (write)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | فایل JSON مرحله نسبی به مسیر پروژه. |
| `force` | boolean; default `false` | اجازهٔ شکستن قفل فعالی که در اختیار نشست دیگری است. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `locked`.

```bash
zarvan level unlock <path>
```

REST: `POST /v1/level/unlock` · ابزار MCP: `level.unlock` · متد JSON-RPC: `level.unlock`

### `level.validate`

بررسی یک مرحله (فایل پروژه یا JSON درون‌خطی) در برابر اسکیماهای کامپوننت‌ها.

خطاها و هشدارهای اسکیما را گزارش می‌دهد. یکی از `path` یا `json` را ارائه دهید. هیچ تغییری نوشته نمی‌شود. برای بررسی هم‌زمان همهٔ مراحل از `project.validate` استفاده کنید.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path | فایل JSON مرحله نسبی به مسیر پروژه. |
| `json` | json | محتوای مرحله، به جای فایل. |

```bash
zarvan level validate <path>
```

REST: `POST /v1/level/validate` · ابزار MCP: `level.validate` · متد JSON-RPC: `level.validate`

## prefab

### `prefab.list`

فهرست پریفب‌های پروژه.

تمامی فایل‌های `prefabs/*.json` همراه با تعداد موجودیت‌های هر یک.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan prefab list
```

REST: `POST /v1/prefab/list` · ابزار MCP: `prefab.list` · متد JSON-RPC: `prefab.list`

### `prefab.place`

قرار دادن یک پریفب در مرحله در مختصات x و y.

نسخه‌های جدید به انتهای مرحله اضافه می‌شوند؛ نام موجودیت‌ها یکتا می‌شود (برای نمونه `torch` به `torch2` تبدیل می‌شود).

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | مسیر نسبی فایل JSON مرحله در پروژه. |
| `prefab` | string؛ الزامی | نام پریفب برای قرار دادن. |
| `x` | number; default `0` | مختصات افقی قرارگیری در فضای جهان. |
| `y` | number; default `0` | مختصات عمودی قرارگیری در فضای جهان. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan prefab place <path>
```

REST: `POST /v1/prefab/place` · ابزار MCP: `prefab.place` · متد JSON-RPC: `prefab.place`

### `prefab.read`

خواندن یک پریفب.

فایل JSON پریفب: نام و موجودیت‌های آن با موقعیت‌های نسبی نسبت به مبدأ.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `name` | string؛ الزامی | نام پریفب برای شناسایی فایل JSON ذخیره‌شدهٔ آن. |

Errors: `not_found`.

```bash
zarvan prefab read <name>
```

REST: `POST /v1/prefab/read` · ابزار MCP: `prefab.read` · متد JSON-RPC: `prefab.read`

### `prefab.save`

ثبت موجودیت‌های نام‌بردهٔ یک مرحله به‌عنوان پریفب.

موقعیت‌ها نسبت به گوشهٔ بالا-چپ گروه ذخیره می‌شوند تا پریفب در هر نقطه‌ای قابل قرار دادن باشد. پریفب موجود با همین نام جایگزین می‌شود (قابل بازگشت).

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | مسیر نسبی فایل JSON مرحله در پروژه. |
| `name` | string؛ الزامی | نام پریفب برای شناسایی فایل JSON ذخیره‌شدهٔ آن. |
| `entities` | array؛ الزامی | نام موجودیت‌های مرحله برای ثبت در پریفب. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan prefab save <path>
```

REST: `POST /v1/prefab/save` · ابزار MCP: `prefab.save` · متد JSON-RPC: `prefab.save`

## project

### `project.close`

بستن پروژهٔ باز.

پروژهٔ باز را از حافظه پاک می‌کند؛ عملیات پروژه تا زمان باز شدن پروژهٔ دیگر ناموفق خواهند بود.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

Errors: `forbidden`.

```bash
zarvan project close
```

REST: `POST /v1/project/close` · ابزار MCP: `project.close` · متد JSON-RPC: `project.close`

### `project.create`

ایجاد یک پروژهٔ بازی جدید از روی قالب اولیه (نیازمند Flutter SDK).

دستور `zarvan create` را اجرا می‌کند زیرا متکی به اجرای `flutter create` و `pub get` است. سرور API این کار را به `zarvan` CLI نصب‌شده واگذار می‌کند؛ برای اجرا با `apply:true` فراخوانی کنید، در غیر این صورت پیش‌نمایش دستور را برمی‌گرداند. نوشتن‌های این فرآیند برای بازگشت (undo) ثبت نمی‌شوند.

*نوشتنی (write)*, **needs Flutter; API delegates to the zarvan CLI**.

| پارامتر | نوع | توضیح |
|---|---|---|
| `name` | string؛ الزامی | نام پروژهٔ Flutter ایجادشده. |
| `template` | enumeration; default `"default_game"`; one of `default_game`, `topdown_game`, `strategy_game`, `idle_game` | قالب اولیهٔ پروژه برای ساخت. |
| `org` | string; default `"com.example"` | شناسهٔ دامنهٔ معکوس برای بسته‌های برنامه. |
| `outputDir` | string; default `"."` | پوشه‌ای که پروژهٔ جدید در آن ایجاد می‌شود. |
| `ref` | string; default `"main"` | مرجع Git موتور برای پین کردن؛ مراجع وابستگی‌های داخلی باید یکسان باشند. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan create <name>
```

REST: `POST /v1/project/create` · ابزار MCP: `project.create` · متد JSON-RPC: `project.create`

### `project.delete_file`

حذف یک فایل متنی یا باینری از پروژهٔ باز.

فایل‌های متنی UTF-8 تا ۱ مگابایت (MiB) و دارایی‌های باینری تا ۱۶ مگابایت (MiB) قابل حذف هستند. این عملیات پیش‌نمایش تغییرات (diff) را نشان می‌دهد و نیازمند توکن تأیید است. برای بررسی فایل‌های متنی ابتدا از project.tree و project.read_file استفاده کنید.

*مخرب / نیازمند تأیید (destructive)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | مسیر نسبی فایل متنی UTF-8 در پروژه برای حذف. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `not_found`, `forbidden`, `too_large`, `confirmation_required`.

```bash
zarvan project delete-file <path>
```

REST: `POST /v1/project/delete_file` · ابزار MCP: `project.delete_file` · متد JSON-RPC: `project.delete_file`

### `project.doctor`

بررسی سلامت پروژه: مشکلات محتوا و اتصال وابستگی‌های موتور.

بررسی‌هایی را اجرا می‌کند که بدون اجرای بازی قابل انجام هستند: تمامی مراحل، گراف‌ها و بازی idle (مشابه یافته‌های `project.problems`)، ساختار پوشه‌های پروژه، و یکسان بودن وابستگی‌های `zarvan_*` در `pubspec.yaml` (نشانی git و ref یکسان، بدون ترکیب git و path). فهرستی از بررسی‌ها با `status` برابر با `ok`، `warn` یا `error` برمی‌گرداند؛ وقتی هیچ خطایی نباشد، `ok` برابر با true است. بررسی‌هایی که به کد بازی نیاز دارند (مانند `World.validateSystemOrder`) باید در تست‌های بازی قرار گیرند: `GameTester` در `zarvan_core_testing` را ببینید.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan project doctor
```

REST: `POST /v1/project/doctor` · ابزار MCP: `project.doctor` · متد JSON-RPC: `project.doctor`

### `project.git_status`

فایل‌هایی که git به‌عنوان تغییریافته می‌بیند (اگر پروژه در مخزن git نباشد خالی است).

M ویرایش‌شده، A اضافه‌شده، D حذف‌شده، R تغییرنام‌یافته، ? ردیابی‌نشده، ! دارای تعارض. مسیرها نسبت به پروژه هستند.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan project git-status
```

REST: `POST /v1/project/git_status` · ابزار MCP: `project.git_status` · متد JSON-RPC: `project.git_status`

### `project.info`

نام، نسخه، مراجع موتور و آمار شمارشی پروژهٔ باز.

از `pubspec.yaml` و پوشه‌های پروژه خوانده می‌شود. تعداد مراحل، گراف‌ها، پریفب‌ها و فایل‌های Dart را می‌شمارد.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan project info
```

REST: `POST /v1/project/info` · ابزار MCP: `project.info` · متد JSON-RPC: `project.info`

### `project.manifest`

نوشتن یا به‌روزرسانی `project.json` (نام، نسخهٔ موتور، مراحل).

در فایل موجود `project.json` ادغام می‌شود و کلیدهای ناشناخته (یادداشت‌ها) را حفظ می‌کند. `name` و `engineVersion` از `pubspec.yaml` خوانده می‌شوند؛ `levels` تمام فایل‌های JSON زیر `assets/levels` را فهرست می‌کند. قابل بازگشت. دارای بار دادهٔ یکسان با `zarvan studio project-manifest`.

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan project manifest
```

REST: `POST /v1/project/manifest` · ابزار MCP: `project.manifest` · متد JSON-RPC: `project.manifest`

### `project.open`

باز کردن پوشهٔ یک پروژهٔ بازی؛ پس از آن تمامی عملیات پروژه در آن انجام می‌شوند.

تنها پروژهٔ باز این نشست را تنظیم می‌کند. پوشه باید شامل `pubspec.yaml` و دارایی‌های بازی (`assets/levels`، `assets/idle_game.json` و/یا `assets/game_config.json`) باشد. این تنها عملیاتی است که مسیر مطلق می‌پذیرد. سرورهایی که با `--project` ثابت اجرا شده‌اند آن را رد می‌کنند.

*خواندنی (read)*.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | string؛ الزامی | مسیر مطلق یا نسبی به پوشهٔ کاری برای پوشهٔ پروژه. |

Errors: `not_found`, `forbidden`.

```bash
zarvan project open <path>
```

REST: `POST /v1/project/open` · ابزار MCP: `project.open` · متد JSON-RPC: `project.open`

### `project.patch_file`

جایگزینی یک قطعه متن دقیق در یک فایل پروژه.

یک فایل متنی UTF-8 را می‌خواند و تعداد درخواستی از تطابق‌های دقیق را جایگزین می‌کند. تغییر پیشنهادی diff و اعتبارسنجی می‌شود و پیش از نوشتن نیازمند توکن تأیید است. ابتدا از project.read_file استفاده کنید تا تطابق بر اساس محتوای فعلی باشد.

*مخرب / نیازمند تأیید (destructive)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | مسیر نسبی فایل متنی UTF-8 در پروژه برای وصله کردن. |
| `find` | string؛ الزامی | متن دقیق غیرخالی برای جستجو. |
| `replace` | string؛ الزامی | متنی که جایگزین هر تطابق می‌شود؛ می‌تواند خالی باشد. |
| `occurrences` | integer; default `1`; 1 to 10000 | تعداد مورد انتظار تطابق‌های دقیق؛ در صورت عدم تطابق بدون نوشتن ناموفق می‌شود. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `not_found`, `validation_failed`, `forbidden`, `too_large`, `confirmation_required`.

```bash
zarvan project patch-file <path>
```

REST: `POST /v1/project/patch_file` · ابزار MCP: `project.patch_file` · متد JSON-RPC: `project.patch_file`

### `project.problems`

تمامی مشکلات مراحل، گراف‌ها و بازی idle پروژه در قالب یک فهرست مسطح.

ترکیب `project.validate` (مراحل)، اعتبارسنج‌های گراف و بررسی تعریف بازی idle. هر مورد شامل فایل، سطح اهمیت (`error` یا `warning`) و پیام است؛ ابتدا خطاها را برطرف کنید. خالی بودن به معنای بدون مشکل بودن پروژه است.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan project problems
```

REST: `POST /v1/project/problems` · ابزار MCP: `project.problems` · متد JSON-RPC: `project.problems`

### `project.read_file`

خواندن یک فایل متنی از پروژه.

هر فایل متنی UTF-8 درون پروژه تا ۱ مگابایت (MiB). فایل‌های باینری، اطلاعات احراز هویت، فایل‌های امضا، فرادادهٔ مخزن و کل پوشهٔ `.studio/` رد می‌شوند.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | مسیر نسبی فایل متنی UTF-8 در پروژه برای خواندن. |

Errors: `not_found`, `too_large`, `forbidden`.

```bash
zarvan project read-file <path>
```

REST: `POST /v1/project/read_file` · ابزار MCP: `project.read_file` · متد JSON-RPC: `project.read_file`

### `project.search`

یافتن متن در فایل‌های کد، مرحله، گراف و دادهٔ پروژه.

جستجوی زیررشته بدون حساسیت به بزرگی و کوچکی حروف، مشابه ابزار Find in project در استودیو. فایل، شماره خط و متن خط را برمی‌گرداند.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `query` | string؛ الزامی | زیررشتهٔ متنی برای جستجو بدون حساسیت به حروف بزرگ و کوچک. |
| `limit` | integer; default `200`; 1 to 2000 | حداکثر تعداد نتایج منطبق بازگشتی. |

```bash
zarvan project search <query>
```

REST: `POST /v1/project/search` · ابزار MCP: `project.search` · متد JSON-RPC: `project.search`

### `project.symbols`

نام‌های تعریف‌شده در پروژه: کلاس‌ها، شناسه‌های اطلس، نام موجودیت‌ها و کامپوننت‌های موتور.

با پویش `lib/*.dart` برای اعلان کلاس‌ها، `assets/studio_atlases.json`، نام موجودیت‌های تمام مراحل و طرحواره‌های کامپوننت به دست می‌آید. برای دریافت تکمیل‌های خودکار (حساس به حروف بزرگ و کوچک) به جای فهرست کامل، از `prefix` استفاده کنید.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `prefix` | string | فقط نام‌هایی که با این پیشوند آغاز می‌شوند. |

```bash
zarvan project symbols
```

REST: `POST /v1/project/symbols` · ابزار MCP: `project.symbols` · متد JSON-RPC: `project.symbols`

### `project.tree`

فهرست فایل‌های پروژه (بدون پوشه‌های تولیدشده و مخفی)، به‌صورت اختیاری بر اساس نوع.

همان درختی که استودیو نمایش می‌دهد. `filter` تنها یک نوع فایل را نگه می‌دارد: code، level، graph، image، data یا other.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `filter` | enumeration; default `"all"`; one of `all`, `code`, `level`, `graph`, `image`, `data`, `other` | دستهٔ فایل برای گنجاندن در درخت پروژه. |
| `limit` | integer; default `2000`; 1 to 20000 | حداکثر تعداد نتایج منطبق بازگشتی. |

```bash
zarvan project tree
```

REST: `POST /v1/project/tree` · ابزار MCP: `project.tree` · متد JSON-RPC: `project.tree`

### `project.upgrade`

ارتقای پروژه به نسخهٔ فعلی موتور (نیازمند Flutter SDK).

دستور `zarvan upgrade` را اجرا می‌کند زیرا متکی به اجرای `flutter pub upgrade` است. سرور API این کار را به `zarvan` CLI نصب‌شده واگذار می‌کند؛ برای اجرا با `apply:true` فراخوانی کنید، در غیر این صورت پیش‌نمایش دستور را برمی‌گرداند. نوشتن‌های این فرآیند برای بازگشت (undo) ثبت نمی‌شوند.

*نوشتنی (write)*, نیازمند پروژهٔ باز, **needs Flutter; API delegates to the zarvan CLI**.

| پارامتر | نوع | توضیح |
|---|---|---|
| `ref` | string; default `"main"` | مرجع Git (شاخه یا برچسب) برای ارتقای بسته‌های موتور به آن. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan upgrade
```

REST: `POST /v1/project/upgrade` · ابزار MCP: `project.upgrade` · متد JSON-RPC: `project.upgrade`

### `project.validate`

بررسی تمامی مراحل پروژه در برابر طرحواره‌های کامپوننت.

هر فایل زیر `assets/levels` (نه تصویر لحظه‌ای تست بازی) را بارگذاری می‌کند و خطاها و هشدارهای طرحواره را برای هر فایل گزارش می‌دهد، مشابه `zarvan studio validate`. گزینهٔ `strict` هشدارها را نیز در `ok` به‌عنوان خطا محسوب می‌کند.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `strict` | boolean; default `false` | در نظر گرفتن هشدارها به‌عنوان خطا. |

```bash
zarvan project validate
```

REST: `POST /v1/project/validate` · ابزار MCP: `project.validate` · متد JSON-RPC: `project.validate`

### `project.write_binary`

ایجاد یا جایگزینی یک دارایی باینری در پروژهٔ باز.

یک دارایی کدگذاری‌شده با base64 مانند تصویر، کلیپ صوتی یا فونت را می‌نویسد. فایل رمزگشایی‌شده محدود به ۱۶ مگابایت (MiB) است. تغییرات یک diff شامل هش و اندازهٔ بایتی را نمایش می‌دهند و نیازمند توکن تأیید برگشتی هستند. اطلاعات احراز هویت API، کلیدهای امضا، فرادادهٔ مخزن و اهداف پیوند نمادین مستثنا هستند.

*مخرب / نیازمند تأیید (destructive)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | مسیر نسبی دارایی باینری در پروژه. |
| `contentBase64` | string؛ الزامی | محتوای کامل جدید دارایی با کدگذاری base64، حداکثر ۱۶ مگابایت (MiB) پس از رمزگشایی. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `forbidden`, `invalid_params`, `too_large`, `confirmation_required`.

```bash
zarvan project write-binary <path>
```

REST: `POST /v1/project/write_binary` · ابزار MCP: `project.write_binary` · متد JSON-RPC: `project.write_binary`

### `project.write_file`

ایجاد یا جایگزینی یک فایل متنی UTF-8 در پروژهٔ باز.

برای کد بازی و پیکربندی‌هایی که عملیات ساختاریافتهٔ اختصاصی ندارند از این گزینه استفاده کنید. فایل محدود به ۱ مگابایت (MiB) است. تغییرات همیشه یک diff نمایش می‌دهند و نیازمند توکن تأیید برگشتی هستند. فایل JSON مرحله همچنان از اعتبارسنج معمول مرحله عبور می‌کند. اطلاعات احراز هویت API، کلیدهای امضا، فرادادهٔ مخزن و فایل‌های باینری از طریق این عملیات قابل نوشتن نیستند.

*مخرب / نیازمند تأیید (destructive)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path؛ الزامی | مسیر نسبی فایل متنی UTF-8 در پروژه برای ایجاد یا جایگزینی. |
| `content` | string؛ الزامی | محتوای کامل جدید فایل، حداکثر ۱ مگابایت (MiB) متن UTF-8. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `forbidden`, `too_large`, `confirmation_required`.

```bash
zarvan project write-file <path>
```

REST: `POST /v1/project/write_file` · ابزار MCP: `project.write_file` · متد JSON-RPC: `project.write_file`

## quiz

### `quiz.answer`

پاسخ به پرسش فعلی؛ دریافت اجرای جدید، نتیجه و پرسش بعدی.

همان بانک و حالت استفاده‌شده در quiz.start و مقدار `run` برگردانده‌شده را بدهید. با `hint`، ابتدا راهنما گرفته می‌شود (یک بار برای هر پرسش؛ در حالت race مجاز نیست). اجرای برگردانده‌شده از پیش پرسش بعدی را در خود دارد، مگر اینکه دور به پایان رسیده باشد.

*خواندنی (read)*.

| پارامتر | نوع | توضیح |
|---|---|---|
| `bank` | path | فایل بانک در پروژه (bank.json). |
| `json` | json | محتوای بانک به‌صورت درون‌خطی، به‌جای فایل. |
| `stopwords` | path | فایل ایست‌واژه‌ها (`{"words": [...]}`). |
| `stopWords` | array | ایست‌واژه‌ها به‌صورت درون‌خطی. |
| `mode` | json؛ الزامی | stage، endless، race، daily یا یک شیء حالت مانند `{"type": "endless", "lives": 5}`. |
| `run` | json؛ الزامی | JSON اجرا که توسط quiz.start یا quiz.answer قبلی برگردانده شده است. |
| `choice` | integer؛ الزامی; 0 to 3 | اندیس صفرمبنای گزینهٔ انتخاب‌شده. |
| `hint` | boolean; default `false` | استفاده از راهنما پیش از پاسخ دادن، در صورت در دسترس بودن. |

Errors: `invalid_params`, `conflict`.

```bash
zarvan quiz answer
```

REST: `POST /v1/quiz/answer` · ابزار MCP: `quiz.answer` · متد JSON-RPC: `quiz.answer`

### `quiz.generate`

تولید پرسشی که بازیکن برای یک آیتم، سطح و بذر مشاهده خواهد کرد.

دقیقاً مشابه خود بازی: بانک، ایست‌واژه‌ها، آیتم، سطح و بذر یکسان همواره یک `Question` یکسان می‌دهند. مقدار پیش‌فرض `tier` همان سطح خود آیتم است.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `bank` | path | فایل بانک در پروژه (bank.json). |
| `json` | json | محتوای بانک به‌صورت درون‌خطی، به‌جای فایل. |
| `stopwords` | path | فایل ایست‌واژه‌ها (`{"words": [...]}`). |
| `stopWords` | array | ایست‌واژه‌ها به‌صورت درون‌خطی. |
| `itemId` | string؛ الزامی | شناسهٔ یک آیتم در بانک. |
| `tier` | enumeration; one of `easy`, `medium`, `hard`, `literary` | درجهٔ سختی پرسش؛ پیش‌فرض همان سطح آیتم است. |
| `seed` | integer; default `0` | بذر قطعی برای تولید پرسش. |

Errors: `not_found`, `validation_failed`.

```bash
zarvan quiz generate
```

REST: `POST /v1/quiz/generate` · ابزار MCP: `quiz.generate` · متد JSON-RPC: `quiz.generate`

### `quiz.simulate`

اجرای چندین دور بازی با یک سیاست ثابت و گزارش امتیاز، ستاره‌ها و نرخ قبولی.

مقدار `policy` می‌تواند `always_correct`، `random` (یکنواخت روی گزینه‌ها) یا `accuracy:<p>` باشد. دور r در یک stage برابر با تلاش r+1 است؛ حالت‌های endless و race از `<seedBase>:<r>` استفاده می‌کنند؛ حالت daily از `date` به‌اضافهٔ r روز استفاده می‌کند. در حالت race، هر پرسش ساعت را به اندازهٔ `secondsPerQuestion` جلو می‌برد. ورودی یکسان، گزارش یکسان تولید می‌کند. از آن برای تنظیم درجهٔ سختی و اقتصاد سکه بدون بازی کردن استفاده کنید.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `bank` | path | فایل بانک در پروژه (bank.json). |
| `json` | json | محتوای بانک به‌صورت درون‌خطی، به‌جای فایل. |
| `stopwords` | path | فایل ایست‌واژه‌ها (`{"words": [...]}`). |
| `stopWords` | array | ایست‌واژه‌ها به‌صورت درون‌خطی. |
| `mode` | json؛ الزامی | stage، endless، race، daily یا یک شیء حالت مانند `{"type": "endless", "lives": 5}`. |
| `author` | string | مرحله (Stage): فصل (پیش‌فرض: اولین نویسنده). |
| `tier` | enumeration; one of `easy`, `medium`, `hard`, `literary` | مرحله (Stage): سطح سختی (پیش‌فرض: easy). |
| `attempt` | integer; 1 to ∞ | مرحله (Stage): شمارهٔ تلاش؛ تعیین می‌کند کدام واژه پنهان شود. |
| `date` | string | روزانه (Daily): تاریخ محلی با قالب YYYY-MM-DD. |
| `seedBase` | string | بی‌پایان (Endless) و مسابقه (Race): متنی که بذرهای پرسش از آن گرفته می‌شوند. |
| `policy` | string; default `"always_correct"` | سیاست پاسخ‌دهی اسکریپت‌شده: always_correct، random یا accuracy:<p>. |
| `runs` | integer; default `100`; 1 to 10000 | تعداد دورها برای شبیه‌سازی. |
| `seed` | integer; default `1` | بذر قطعی برای سیاست پاسخ‌دهی شبیه‌سازی‌شده. |
| `secondsPerQuestion` | integer; default `4`; 0 to ∞ | زمان شبیه‌سازی‌شده به ازای هر پرسش در حالت race. |

```bash
zarvan quiz simulate
```

REST: `POST /v1/quiz/simulate` · ابزار MCP: `quiz.simulate` · متد JSON-RPC: `quiz.simulate`

### `quiz.start`

شروع یک دور در یک حالت و بازگرداندن اجرا به همراه نخستین پرسش آن.

اجرا یک JSON ساده (`QuizRun`) است: آن را نگه دارید و به quiz.answer بدهید. حالت stage به `author` و `tier` نیاز دارد، daily به `date` نیاز دارد و endless و race می‌توانند `seedBase` دریافت کنند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `bank` | path | فایل بانک در پروژه (bank.json). |
| `json` | json | محتوای بانک به‌صورت درون‌خطی، به‌جای فایل. |
| `stopwords` | path | فایل ایست‌واژه‌ها (`{"words": [...]}`). |
| `stopWords` | array | ایست‌واژه‌ها به‌صورت درون‌خطی. |
| `mode` | json؛ الزامی | stage، endless، race، daily یا یک شیء حالت مانند `{"type": "endless", "lives": 5}`. |
| `author` | string | مرحله (Stage): فصل (پیش‌فرض: اولین نویسنده). |
| `tier` | enumeration; one of `easy`, `medium`, `hard`, `literary` | مرحله (Stage): سطح سختی (پیش‌فرض: easy). |
| `attempt` | integer; 1 to ∞ | مرحله (Stage): شمارهٔ تلاش؛ تعیین می‌کند کدام واژه پنهان شود. |
| `date` | string | روزانه (Daily): تاریخ محلی با قالب YYYY-MM-DD. |
| `seedBase` | string | بی‌پایان (Endless) و مسابقه (Race): متنی که بذرهای پرسش از آن گرفته می‌شوند. |

Errors: `invalid_params`.

```bash
zarvan quiz start
```

REST: `POST /v1/quiz/start` · ابزار MCP: `quiz.start` · متد JSON-RPC: `quiz.start`

### `quiz.state`

خلاصه‌سازی یک اجرا: امتیاز، زنجیرهٔ پاسخ درست، جان‌ها، ساعت، ستاره‌ها و پایان یافتن یا نیافتن آن.

بانک، حالت و اجرا را می‌خواند؛ هیچ چیزی را تغییر نمی‌دهد.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `bank` | path | فایل بانک در پروژه (bank.json). |
| `json` | json | محتوای بانک به‌صورت درون‌خطی، به‌جای فایل. |
| `stopwords` | path | فایل ایست‌واژه‌ها (`{"words": [...]}`). |
| `stopWords` | array | ایست‌واژه‌ها به‌صورت درون‌خطی. |
| `mode` | json؛ الزامی | stage، endless، race، daily یا یک شیء حالت مانند `{"type": "endless", "lives": 5}`. |
| `run` | json؛ الزامی | JSON اجرا که توسط quiz.start یا quiz.answer قبلی برگردانده شده است. |

```bash
zarvan quiz state
```

REST: `POST /v1/quiz/state` · ابزار MCP: `quiz.state` · متد JSON-RPC: `quiz.state`

### `quiz.validate_bank`

بررسی یک بانک پرسش: شناسه‌ها، سطوح، واژه‌های قابل جای‌خالی‌شدن، موجودی گزینه‌های نادرست و اندازهٔ مراحل.

خطاهای (`errors`) غیرقابل‌استفاده‌کنندهٔ بانک (شناسهٔ تکراری، سطرهای خالی، سطح نامعتبر، آیتمی بدون واژه برای پنهان‌کردن) و هشدارها (`warnings`) (آیتمی که گزینه‌های نادرست آن به جایگزینی با هر واژهٔ تصادفی نیاز دارد؛ نویسنده و سطحی با آیتم‌های کمتر از نیاز یک مرحله) را به‌همراه تعداد آیتم‌ها به ازای هر نویسنده و سطح گزارش می‌دهد (هرگز استثنا پرتاب نمی‌کند). در صورت وجود خطا، `ok` برابر false است و دستور با کد ۱ خارج می‌شود.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `bank` | path | فایل بانک در پروژه (bank.json). |
| `json` | json | محتوای بانک به‌صورت درون‌خطی، به‌جای فایل. |
| `stopwords` | path | فایل ایست‌واژه‌ها (`{"words": [...]}`). |
| `stopWords` | array | ایست‌واژه‌ها به‌صورت درون‌خطی. |
| `stageSize` | integer; default `25`; 1 to ∞ | تعداد آیتم‌های مورد نیاز هر مرحله. |

```bash
zarvan quiz validate-bank
```

REST: `POST /v1/quiz/validate_bank` · ابزار MCP: `quiz.validate_bank` · متد JSON-RPC: `quiz.validate_bank`

## release

### `release.build`

ساخت یک Android AAB و/یا iOS IPA امضاشده (نیازمند Flutter SDK).

دستور `zarvan build-release` را اجرا می‌کند، زیرا به Flutter SDK نیاز دارد و اجرای آن چند دقیقه طول می‌کشد. سرور API کار را به ابزار خط فرمان نصب‌شدهٔ `zarvan` واگذار می‌کند؛ برای اجرا با `apply:true` فراخوانی کنید، در غیر این صورت پیش‌نمایش دستور را برمی‌گرداند. خروجی‌های انتشار و فایل‌های موقت امضا خارج از ژورنال بازگشت (undo) API هستند. گذرواژه‌های امضا از طریق متغیرهای محیطی ارسال می‌شوند.

نتیجه شامل شناسهٔ اجرا و فهرست محدودی از رویدادهای خط لوله است. گزارش کامل در تاریخچهٔ ساخت ذخیره می‌شود.

*نوشتنی (write)*, نیازمند پروژهٔ باز, **needs Flutter; API delegates to the zarvan CLI**.

| پارامتر | نوع | توضیح |
|---|---|---|
| `android` | boolean; default `true` | ساخت Android App Bundle. |
| `ios` | boolean; default `false` | ساخت iOS IPA (نیازمند macOS). |
| `flavor` | string | flavor اختیاری برای ساخت Flutter. |
| `target` | string; default `"lib/main.dart"` | نقطهٔ ورود Flutter. |
| `buildName` | string | نام نسخهٔ برنامه؛ پیش‌فرض از pubspec.yaml خوانده می‌شود. |
| `buildNumber` | string | شمارهٔ ساخت فروشگاه؛ پیش‌فرض از pubspec.yaml خوانده می‌شود. |
| `keystorePath` | string | مسیر keystore امضای اندروید. |
| `keystorePassword` | string | گذرواژهٔ keystore اندروید. |
| `keyAlias` | string | نام مستعار (alias) کلید امضای اندروید. |
| `keyPassword` | string | گذرواژهٔ کلید امضای اندروید. |
| `teamId` | string | شناسهٔ تیم توسعه‌دهندهٔ اپل. |
| `provisioningProfile` | string | مسیر پروفایل تدارک (provisioning profile) iOS. |
| `codesignIdentity` | string | هویت امضای کد (code signing identity) iOS. |
| `exportOptionsPlist` | string | مسیر ExportOptions.plist برای iOS. |
| `noCodesign` | boolean; default `false` | ساخت بستهٔ بدون امضای iOS. |
| `splitPerAbi` | boolean; default `false` | تفکیک خروجی اندروید بر اساس ABI. |
| `verbose` | boolean; default `false` | نمایش خروجی کامل (verbose) ساخت Flutter. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

```bash
zarvan build-release
```

REST: `POST /v1/release/build` · ابزار MCP: `release.build` · متد JSON-RPC: `release.build`

### `release.plan`

برنامه‌ریزی یک ساخت انتشار اندروید یا iOS (دستور، فایل‌ها، مشکلات) بدون اجرای آن.

همان برنامه‌ریزی که `zarvan build-release` انجام می‌دهد: خط دستور دقیق `flutter build`، فایل‌هایی که ایجاد خواهد کرد (فقط مسیر آن‌ها؛ محتوا ممکن است حاوی اطلاعات محرمانه باشد و هرگز برگردانده نمی‌شود)، خطاهایی مانند نبود تنظیمات امضا و هشدارها. فیلدهای مرتبط با android یا ios را ارسال کنید.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `platform` | enumeration؛ الزامی; one of `android`, `ios` | پلتفرم فروشگاه هدف برای برنامهٔ انتشار. |
| `target` | string; default `"lib/main.dart"` | نقطهٔ ورود برنامهٔ Flutter. |
| `buildName` | string; default `"1.0.0"` | نسخهٔ برنامه قابل مشاهده برای کاربر. |
| `buildNumber` | string; default `"1"` | شمارهٔ ساخت فروشگاه. |
| `flavor` | string | flavor اختیاری برای ساخت Flutter. |
| `keystorePath` | string | مسیر keystore امضای اندروید. |
| `keystorePassword` | string | گذرواژهٔ keystore اندروید؛ به‌صورت امن ارسال شود. |
| `keyAlias` | string | نام مستعار (alias) کلید امضای اندروید. |
| `keyPassword` | string | گذرواژهٔ کلید امضای اندروید؛ به‌صورت امن ارسال شود. |
| `gradleText` | string | محتوای android/app/build.gradle(.kts)؛ برای بررسی وجود key.properties. |
| `teamId` | string | شناسهٔ تیم توسعه‌دهندهٔ اپل. |
| `exportOptionsPlist` | string | مسیر فایل property list گزینه‌های خروجی iOS. |
| `noCodesign` | boolean; default `false` | برنامه‌ریزی برای یک ساخت بدون امضای iOS. |

```bash
zarvan release plan <platform>
```

REST: `POST /v1/release/plan` · ابزار MCP: `release.plan` · متد JSON-RPC: `release.plan`

## save

### `save.decode`

خواندن متن یک ذخیره و بازگرداندن آن به قالب JSON.

اگر متن آسیب دیده باشد یا کد ذخیره نباشد، با `validation_failed` و یک پیام قابل فهم برای بازیکن ناموفق می‌شود.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `code` | string؛ الزامی | کد ذخیرهٔ قابل اشتراک‌گذاری برای رمزگشایی و اعتبارسنجی. |

Errors: `validation_failed`.

```bash
zarvan save decode <code>
```

REST: `POST /v1/save/decode` · ابزار MCP: `save.decode` · متد JSON-RPC: `save.decode`

### `save.encode`

تبدیل یک ذخیره به متن قابل اشتراک‌گذاری که بازیکن می‌تواند کپی کند (GSAVE1...).

این متن شامل JSON در قالب base64 امن برای URL به همراه یک جمع کنترلی (checksum) است، تا خطای تایپی هنگام وارد کردن شناسایی شود.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `save` | object؛ الزامی | شیء JSON ذخیره. |

```bash
zarvan save encode
```

REST: `POST /v1/save/encode` · ابزار MCP: `save.encode` · متد JSON-RPC: `save.encode`

### `save.migrate`

بررسی امکان ارتقای یک ذخیره به یک نسخه و ثبت مهر نسخه روی آن.

مهاجرت‌های ثبت‌شده را از `saveVersion` ذخیره (۱ در صورت نبود) تا `toVersion` اجرا می‌کند. موتور هیچ مهاجرتی از خود ندارد، بنابراین برای هر فاصلهٔ نسخه‌ای `validation_failed` گزارش می‌دهد و تنها برای ذخیره‌ای که از پیش در `toVersion` باشد موفق می‌شود؛ بازی‌ها مهاجرت‌های خود را با `SaveMigrator` ثبت می‌کنند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `save` | object؛ الزامی | شیء JSON ذخیره. |
| `toVersion` | integer؛ الزامی; 1 to ∞ | نسخهٔ هدف شمای ذخیره. |

```bash
zarvan save migrate
```

REST: `POST /v1/save/migrate` · ابزار MCP: `save.migrate` · متد JSON-RPC: `save.migrate`

## schema

### `schema.component`

توضیح یک مؤلفه: فیلدها، نوع‌ها، بازه‌ها، مقادیر پیش‌فرض و JSON Schema آن.

شامل الگوی پیش‌فرض است که دقیقاً همان چیزی است که `level.add_entity` یک مؤلفه را با آن شروع می‌کند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `name` | string؛ الزامی | نام مؤلفهٔ ثبت‌شده از schema.components. |

Errors: `not_found`.

```bash
zarvan schema component <name>
```

REST: `POST /v1/schema/component` · ابزار MCP: `schema.component` · متد JSON-RPC: `schema.component`

### `schema.components`

فهرست تمام مؤلفه‌هایی که موتور می‌شناسد، همراه با تعداد فیلدهای هرکدام.

نام‌های قابل استفاده در `level.add_entity` و `level.set_field`. پارامتر `filter` نام‌هایی را نگه می‌دارد که شامل آن متن باشند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `filter` | string | زیررشتهٔ بدون حساسیت به بزرگی و کوچکی حروف از نام. |

```bash
zarvan schema components
```

REST: `POST /v1/schema/components` · ابزار MCP: `schema.components` · متد JSON-RPC: `schema.components`

### `schema.idle_game`

JSON Schema برای کل یک فایل تعریف `assets/idle_game.json`.

طرحوارهٔ Draft 2020-12 برای سندی که [validateIdleDefinition] می‌پذیرد. طرحواره‌های فیلد مؤلفه‌ها همچنان زیر `schema.component` قرار دارند (generator، upgrade، …).

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan schema idle-game
```

REST: `POST /v1/schema/idle_game` · ابزار MCP: `schema.idle_game` · متد JSON-RPC: `schema.idle_game`

### `schema.template`

JSON پیش‌فرض یک مؤلفه (هر فیلد در مقدار پیش‌فرض خود).

هنگام ساخت دستی یک مؤلفه از این الگو شروع کنید.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `name` | string؛ الزامی | نام مؤلفهٔ ثبت‌شده از schema.components. |

```bash
zarvan schema template <name>
```

REST: `POST /v1/schema/template` · ابزار MCP: `schema.template` · متد JSON-RPC: `schema.template`

### `schema.validate_component`

بررسی یک مقدار مؤلفه در برابر طرحوارهٔ آن بدون دست زدن به هیچ فایلی.

همان اعتبارسنجِ اعتبارسنجی مرحله را روی یک مرحلهٔ تک‌موجودیتی اجرا می‌کند، بنابراین پاسخ‌ها با `level.validate` هم‌خوانی دارند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `name` | string؛ الزامی | نام مؤلفهٔ ثبت‌شده از schema.components. |
| `value` | json؛ الزامی | JSON مؤلفه برای اعتبارسنجی در برابر طرحوارهٔ آن. |

```bash
zarvan schema validate-component <name>
```

REST: `POST /v1/schema/validate_component` · ابزار MCP: `schema.validate_component` · متد JSON-RPC: `schema.validate_component`

## strategy

### `strategy.rules`

توضیح مؤلفه‌ها، فرمان‌ها، سیستم‌ها و انواع هوش مصنوعی نوبتی که موتور ارائه می‌دهد.

یک کاتالوگ ایستا برای عامل‌هایی که مراحل استراتژی را می‌نویسند یا `strategy.simulate_turns` را فراخوانی می‌کنند. هیچ چیزی بارگذاری یا اجرا نمی‌شود.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

```bash
zarvan strategy rules
```

REST: `POST /v1/strategy/rules` · ابزار MCP: `strategy.rules` · متد JSON-RPC: `strategy.rules`

### `strategy.simulate_turns`

اجرای یک نبرد نوبتی بدون رابط گرافیکی (headless) برای چند نوبتِ تیمی و بازگرداندن گزارش رویدادها.

یک مرحله (`path` یا `json` درون‌خطی) را با موجودیت‌های team/grid/AP/unitStats بارگذاری می‌کند، سیستم‌های `OrderSystem` + `AITurnSystem` + برد/مبارزه را متصل می‌کند و گام به گام پیش می‌رود تا `turns` نوبتِ تیمی به پایان برسد (یا یک تیم برنده شود). پارامتر `ai` برای همهٔ تیم‌ها AggressiveAI یا TacticalAI را انتخاب می‌کند. در صورت وجود TileMap در مرحله از ناوبر آن استفاده می‌کند وگرنه یک شبکهٔ باز متناسب با اندازهٔ واحدها می‌سازد. برای مرحله و آرگومان‌های یکسان قطعی (deterministic) است. هیچ فایلی نوشته نمی‌شود.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path | فایل مرحلهٔ نسبی به پروژه که نبرد را توصیف می‌کند. |
| `json` | json | JSON درون‌خطی مرحلهٔ نبرد به‌جای path. |
| `turns` | integer; default `1` | تعداد نوبت‌های تیمی (TurnEndedEvent) که پیش از توقف اجرا می‌شوند. |
| `ai` | enumeration; default `"aggressive"`; one of `aggressive`, `tactical` | سیاست هوش مصنوعی داخلی برای تیم‌های شبیه‌سازی‌شده. |

Errors: `validation_failed`.

```bash
zarvan strategy simulate-turns <path>
```

REST: `POST /v1/strategy/simulate_turns` · ابزار MCP: `strategy.simulate_turns` · متد JSON-RPC: `strategy.simulate_turns`

## undo

### `undo.list`

فهرست نوشتن‌های اخیر قابل واگرد (undo)، از جدیدترین به قدیمی‌ترین.

ژورنال موجود در `.studio/undo/` را می‌خواند. هر مدخل شامل عملیات، انجام‌دهنده، زمان و فایل‌هایی است که تغییر داده‌ است.

*خواندنی (read)*, نیازمند پروژهٔ باز, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `limit` | integer; default `20`; 1 to 100 | حداکثر تعداد مدخل‌های ژورنال بازگردانده‌شده، از جدیدترین به قدیمی‌ترین. |

```bash
zarvan undo list
```

REST: `POST /v1/undo/list` · ابزار MCP: `undo.list` · متد JSON-RPC: `undo.list`

### `undo.redo`

اجرای مجدد (redo) جدیدترین نوشتنِ واگردشده (یا یک مدخل مشخص).

یک مدخل ژورنال واگردشده را دوباره اعمال می‌کند، به شرط آنکه فایل‌های آن هنوز در همان وضعیتی باشند که واگرد به جا گذاشته است (یا با `force`).

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `id` | string | شناسهٔ مدخل از undo.list؛ پیش‌فرض جدیدترین مدخلِ واگردشده است. |
| `force` | boolean; default `false` | اجازهٔ بازیابی مدخل ژورنال با وجود تغییرات متعارض در فایل. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `not_found`, `conflict`.

```bash
zarvan undo redo
```

REST: `POST /v1/undo/redo` · ابزار MCP: `undo.redo` · متد JSON-RPC: `undo.redo`

### `undo.undo`

واگرد (undo) جدیدترین نوشتن (یا یک مدخل مشخص) با بازیابی فایل‌هایی که تغییر داده است.

فایل‌های یک مدخل ژورنال را به محتوای پیش از آن نوشتن بازمی‌گرداند. اگر فایلی پس از آن مدخل تغییر کرده باشد از انجام کار خودداری می‌کند (تا ویرایش بعدی از دست نرود)، مگر اینکه `force` برابر true باشد. یک مدخل واگردشده را می‌توان دوباره اعمال کرد (redo).

*نوشتنی (write)*, نیازمند پروژهٔ باز.

| پارامتر | نوع | توضیح |
|---|---|---|
| `id` | string | شناسهٔ مدخل از undo.list؛ پیش‌فرض جدیدترین مدخلی است که هنوز واگرد نشده است. |
| `force` | boolean; default `false` | اجازهٔ بازیابی مدخل ژورنال با وجود تغییرات متعارض در فایل. |
| `apply` | boolean | اعمال فوری (پیشفرض برای عملیات نوشتن) یا صرفاً پیشنمایش (پیشفرض برای عملیات مخرب). |
| `confirmation` | string | توکن تأیید برگشتی از پیشنمایش عملیات مخرب؛ دقیقاً همان تغییر را اعمال میکند. |

Errors: `not_found`, `conflict`.

```bash
zarvan undo undo
```

REST: `POST /v1/undo/undo` · ابزار MCP: `undo.undo` · متد JSON-RPC: `undo.undo`

## variable

### `variable.bind`

یک موجودیت زنده را به الگوی متغیر در جهان آزمایشی متصل می‌کند. مقادیر مستقل مقداردهی می‌شوند.

*خواندنی (read)*، تغییر فقط در حافظه است.

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسهٔ جهان از world.build |
| `entity` | integer؛ الزامی | شناسهٔ موجودیت زنده |
| `template` | string؛ الزامی | نام الگوی موجودیت |

```bash
zarvan variable bind <worldId>
```

REST: `POST /v1/variable/bind` · MCP: `variable.bind` · JSON-RPC: `variable.bind`

### `variable.list`

تعریف‌ها و مقادیر متصل در جهان آزمایشی را بازمی‌گرداند.

*خواندنی (read)*.

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسهٔ جهان از world.build |

```bash
zarvan variable list <worldId>
```

REST: `POST /v1/variable/list` · MCP: `variable.list` · JSON-RPC: `variable.list`

### `variable.preview`

نوشتن را بدون تغییر جهان پیش‌نمایش می‌کند. مجوز و محدودیت بررسی می‌شوند و هوک قبل اجرا نمی‌شود. مقدار `requiresHooks` نشان می‌دهد که مقدار نهایی قابل پیش‌بینی نیست.

*خواندنی (read)*.

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسهٔ جهان |
| `id` | string؛ الزامی | شناسهٔ پایدار تعریف |
| `entity` | integer | شناسهٔ موجودیت برای دامنهٔ موجودیت |
| `value` | json؛ الزامی | مقدار پیشنهادی |

```bash
zarvan variable preview <worldId>
```

REST: `POST /v1/variable/preview` · MCP: `variable.preview` · JSON-RPC: `variable.preview`

### `variable.read`

یک متغیر را با شناسهٔ تعریف و در صورت نیاز شناسهٔ موجودیت می‌خواند.

*خواندنی (read)*، تکرارپذیر.

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسهٔ جهان |
| `id` | string؛ الزامی | شناسهٔ تعریف |
| `entity` | integer | شناسهٔ موجودیت |

```bash
zarvan variable read <worldId>
```

REST: `POST /v1/variable/read` · MCP: `variable.read` · JSON-RPC: `variable.read`

### `variable.write`

مقدار را با بررسی نوع، مجوز و هوک‌ها در جهان داخل حافظه تغییر می‌دهد. هویت نویسنده از زمینهٔ عملیات گرفته می‌شود.

*خواندنی (read)*، تغییر فقط در حافظه است.

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسهٔ جهان |
| `id` | string؛ الزامی | شناسهٔ تعریف |
| `entity` | integer | شناسهٔ موجودیت |
| `value` | json؛ الزامی | مقدار جدید |

```bash
zarvan variable write <worldId>
```

REST: `POST /v1/variable/write` · MCP: `variable.write` · JSON-RPC: `variable.write`

### `variable.preview_batch`

پیش‌نمایش یک دسته نوشتن متغیر.

مجوز و محدودیت هر نوشتن بررسی می‌شود و هوک‌ها اجرا نمی‌شوند.

*خواندنی (read)*، تغییر فقط در حافظه است.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | شناسهٔ جهان از world.build |
| `writes` | json; required | آرایهٔ نوشتن‌ها با id، entity اختیاری و value. |

```bash
zarvan variable preview-batch <worldId>
```

REST: `POST /v1/variable/preview_batch` · MCP tool: `variable.preview_batch` · JSON-RPC method: `variable.preview_batch`
### `variable.write_batch`

اعمال اتمی یک دسته نوشتن متغیر.

هر نوشتن شامل شناسه، موجودیت اختیاری و مقدار است.

*خواندنی (read)*، تغییر فقط در حافظه است.

| Parameter | Type | Description |
|---|---|---|
| `worldId` | string; required | شناسهٔ جهان از world.build |
| `writes` | json; required | آرایهٔ نوشتن‌ها با id، entity اختیاری و value. |

```bash
zarvan variable write-batch <worldId>
```

REST: `POST /v1/variable/write_batch` · MCP tool: `variable.write_batch` · JSON-RPC method: `variable.write_batch`
## world

### `world.build`

یک مرحله را در یک جهان بدون رابط گرافیکی (headless) در حافظه بارگذاری می‌کند و شناسهٔ آن را برمی‌گرداند.

`path` (مسیر یک مرحلهٔ پروژه) یا `json` درون‌خطی را بدهید. `systems` تعیین می‌کند چه سیستم‌هایی در هر گام اجرا شوند (movement، collision، pushable، tileAnimation، tween، particles)؛ پیش‌فرض movement و collision است. حداکثر ۴ جهان به‌طور هم‌زمان می‌توانند وجود داشته باشند و یک جهان بلااستفاده پس از ۱۰ دقیقه منقضی می‌شود. هیچ چیز در دیسک نوشته نمی‌شود.

*خواندنی (read)*.

| پارامتر | نوع | توضیح |
|---|---|---|
| `path` | path | فایل مرحله نسبت به مسیر پروژه؛ به‌جای آن می‌توانید json بدهید. |
| `json` | json | JSON درون‌خطی مرحله به‌جای path. |
| `variables` | json | آرایهٔ اختیاری تعریف‌های متغیر برای جهان آزمایشی. |
| `systems` | array | زیرمجموعه‌ای از: movement، collision، pushable، tileAnimation، tween، particles. |

Errors: `rate_limited`, `validation_failed`.

```bash
zarvan world build <path>
```

REST: `POST /v1/world/build` · ابزار MCP: `world.build` · متد JSON-RPC: `world.build`

### `world.describe`

آنچه در جهان وجود دارد: شمارش‌ها، مؤلفه‌ها همراه با فیلدهایشان، سیستم‌ها و هشدارها.

شکل داده‌ای خلاصهٔ جهان: تیک، بذر تصادفی (seed)، اندازه، تعداد موجودیت‌ها، هر مؤلفهٔ در حال استفاده به‌همراه تعداد و فیلدهای طرح‌واره‌اش، ترتیب سیستم‌ها (با پرچم‌های فعال‌بودن)، دستورهای در صف، مشکلات ترتیب و هشدارهای اشکال‌زدایی. زمانی که فقط می‌خواهید بدانید چه چیزهایی وجود دارند، کم‌هزینه‌تر از گرفتن اسنپ‌شات است.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسه‌ای که world.build در همین فرایند سرور برگردانده است. |

```bash
zarvan world describe <worldId>
```

REST: `POST /v1/world/describe` · ابزار MCP: `world.describe` · متد JSON-RPC: `world.describe`

### `world.discard`

حذف یک جهان از حافظه.

یک جایگاه را آزاد می‌کند؛ شناسه‌های ناشناخته خطای `not_found` می‌دهند.

*خواندنی (read)*.

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسه‌ای که world.build در همین فرایند سرور برگردانده است. |

```bash
zarvan world discard <worldId>
```

REST: `POST /v1/world/discard` · ابزار MCP: `world.discard` · متد JSON-RPC: `world.discard`

### `world.patch`

تغییر موجودیت‌های یک جهان با وصله‌ای هم‌شکل اسنپ‌شات.

همان وصله‌ای که `World.applyPatch` می‌پذیرد: `{entities: [{id, components: {name: json}}]}`. فقط بر جهان داخل حافظه اثر می‌گذارد. به‌طور پیش‌فرض موجودیت‌های مرده و نام‌های ناشناختهٔ مؤلفه بی‌سروصدا نادیده گرفته می‌شوند؛ `strict` هر مشکلی را به خطا تبدیل می‌کند (هیچ تغییری اعمال نمی‌شود) و `dryRun` فقط مشکلات را با مسیرهایشان گزارش می‌دهد و چیزی اعمال نمی‌کند.

*خواندنی (read)*.

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسه‌ای که world.build در همین فرایند سرور برگردانده است. |
| `patch` | json؛ الزامی | JSON هم‌شکل اسنپ‌شات شامل فهرست entities و نگاشت‌های مؤلفه. |
| `strict` | boolean; default `false` | رد کردن وصله‌های نامعتبر پیش از اعمال هرگونه تغییر. |
| `dryRun` | boolean; default `false` | اعتبارسنجی بدون اعمال تغییر؛ بررسی data.ok و data.problems. |

```bash
zarvan world patch <worldId>
```

REST: `POST /v1/world/patch` · ابزار MCP: `world.patch` · متد JSON-RPC: `world.patch`

### `world.query`

موجودیت‌هایی که یک مؤلفه را دارند و به‌صورت اختیاری مقادیر فیلدهایشان مطابقت دارد.

`where` به‌صورت `{field: value}` است و برای برابری با JSON مؤلفه مقایسه می‌شود.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسه‌ای که world.build در همین فرایند سرور برگردانده است. |
| `component` | string؛ الزامی | نام مؤلفهٔ ثبت‌شده، برای مثال position. |
| `where` | object | فیلترهای اختیاری برابری فیلد/مقدار مؤلفه. |

```bash
zarvan world query <worldId>
```

REST: `POST /v1/world/query` · ابزار MCP: `world.query` · متد JSON-RPC: `world.query`

### `world.snapshot`

جهان در قالب JSON ساده (تیک، موجودیت‌ها و مؤلفه‌هایشان).

`entities` خروجی را به همان شناسه‌های موجودیت محدود می‌کند. `components` و `region` نمایهٔ جزئی موجودیت‌ها را با نام مؤلفه‌ها و محدودهٔ بستهٔ مختصات جهان انتخاب می‌کنند.

*خواندنی (read)*, تکرارپذیر بدون اثر جانبی (idempotent).

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسه‌ای که world.build در همین فرایند سرور برگردانده است. |
| `entities` | array | شناسه‌های اختیاری موجودیت برای گنجاندن در اسنپ‌شات. |
| `components` | array | نام مؤلفه‌های ثبت‌شده برای خروجی جزئی. |
| `region` | object | مستطیل اختیاری جهان با x، y، width و height. |

```bash
zarvan world snapshot <worldId>
```

REST: `POST /v1/world/snapshot` · ابزار MCP: `world.snapshot` · متد JSON-RPC: `world.snapshot`

### `world.step`

پیش‌بردن یک جهان به اندازهٔ تعدادی گام ثابت.

هر گام به اندازهٔ `dt` ثانیه است (پیش‌فرض ۱/۶۰). تیک جدید و تعداد موجودیت‌ها به تفکیک هر مؤلفه را برمی‌گرداند.

*خواندنی (read)*.

| پارامتر | نوع | توضیح |
|---|---|---|
| `worldId` | string؛ الزامی | شناسه‌ای که world.build در همین فرایند سرور برگردانده است. |
| `ticks` | integer; default `1`; 1 to 100000 | تعداد گام‌های شبیه‌سازی ثابت برای اجرا. |
| `dt` | number; default `0.016666666666666666`; 0.0001 to 1 | مدت‌زمان هر گام شبیه‌سازی برحسب ثانیه. |

```bash
zarvan world step <worldId>
```

REST: `POST /v1/world/step` · ابزار MCP: `world.step` · متد JSON-RPC: `world.step`
