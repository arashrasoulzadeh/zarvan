---
title: zarvan_tools
description: سرور MCP و APIهای HTTP و JSON-RPC روی رجیستری عملیات در zarvan_core.
---

# Tools API

**زمان اجرا:** Dart خالص · **مخاطبان:** عامل‌ها، اپراتورها · **وابستگی‌ها:** `zarvan_core`، `zarvan_core/schemas.dart`

یک سرور MCP و یک API مبتنی بر HTTP / JSON-RPC روی رجیستری عملیات در `zarvan_core`. هر عملیات یک بار تعریف می‌شود و روی CLI، MCP، REST و JSON-RPC در دسترس است. عملیات وابسته به Flutter (`project.create`، `project.upgrade`، `release.build`) توسط API به فرایند فرزند پیکربندی‌شدهٔ `zarvan` CLI واگذار می‌شوند.

فایل‌های کد منبع پروژه و فایل‌های متنی UTF-8 را می‌توان از طریق عملیات مشترک پروژه با پیش‌نمایش diff و تأییدیه ایجاد، وصله (patch) یا حذف کرد. دارایی‌های باینری Base64 را می‌توان با `project.write_binary` ایجاد یا جایگزین کرد و با `project.delete_file` حذف نمود.

## سطوح دسترسی (Surfaces)

| سطح | مسیر / محل |
|---|---|
| ابزارهای MCP | `stdio`، یا `POST /mcp` |
| REST | `POST /v1/<group>/<verb>`، `GET /v1/engine/operations`، `GET /v1/openapi.json` |
| JSON-RPC | `POST /rpc` (دسته‌ها به ترتیب اجرا می‌شوند؛ `rpc.discover`) |
| بررسی سلامت (Health) | `GET /v1/health` (بدون نیاز به توکن) |

## اجرا

```bash
dart run bin/zarvan_tools.dart --project /path/to/game          # MCP روی stdio
dart run bin/zarvan_tools.dart --http --project /path/to/game   # REST + JSON-RPC + MCP
```

پرچم‌ها: `--read-only`، `--allow <glob>`، `--deny <glob>`، `--log`، `--port`، `--cli-executable`، `--bind`، `--token`، `--rotate-token`، `--max-result-bytes`، `--requests-per-minute`.

## رفتار

- عملیات دسته‌بندی‌شده به عنوان فقط‌خواندنی (Read-classified) محتوای پروژه را نمی‌نویسند، اما `world.build`، `world.step`، `world.patch` و `world.discard` وضعیت درون‌حافظه‌ای را تغییر می‌دهند. `--read-only` جلوی آن‌ها را نمی‌گیرد. برای دسترسی دقیق‌تر و صرفاً مشاهداتی، از فهرست مجاز (allowlist) سرور استفاده کنید.
- نوشتن فایل‌های ثبت‌شده در ژورنال (Journalled) اعتبارسنجی می‌شوند و با `undo.undo` قابل بازگشت (undo) هستند.
- عملیات وابسته به Flutter تا زمانی که `apply:true` ارسال نشود، یک پیش‌نمایش دستور برمی‌گردانند؛ نوشتن‌های انجام‌شده توسط فرایند اجراشده خارج از ژورنال بازگشت هستند. CLI فرزند را با `--cli-executable` پیکربندی کنید.
- عملیات نوشتنی مخرب یک پیش‌نمایش و یک توکن تأیید برمی‌گردانند.
- قالب پاسخ واحد: `{ok, data, warnings, diff?, undoId?, durationMs}` یا `{ok:false, error:{code, message, hint?}}`.
- به‌صورت پیش‌فرض فقط روی loopback، با توکن bearer، بررسی هدر Host و محدودیت‌های اندازه و نرخ درخواست.

ببینید: [عملیات](../reference/operations.md)، [انتقال‌دهنده‌ها (Transports)](../reference/transports.md) و [آموزش ۶](../tutorials/06-agent-api.md).

## نصب

هنوز در pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابسته شوید، به همان روشی که `zarvan create` پروژه‌های ساخته‌شده را متصل می‌کند:

```yaml
dependencies:
  zarvan_tools:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_tools
      ref: main
```

## پیوندها

- [کد منبع و README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_tools)
- [تغییرات (Changelog)](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_tools/CHANGELOG.md)
- [مرجع API تولیدشده](https://meetarash.ir/zarvan/api/zarvan_tools/)
- [همهٔ بسته‌ها](../packages.md)
