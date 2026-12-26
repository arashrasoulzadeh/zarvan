---
title: فراخوانی عملیات (CLI · MCP · REST · JSON-RPC)
description: نحوه فراخوانی عملیات موتور زروان (ZARVAN) از طریق چهار بستر انتقال CLI، MCP، REST و JSON-RPC.
---

# فراخوانی عملیات (CLI · MCP · REST · JSON-RPC)

<!-- تولیدشده توسط `dart run tool/gen_api_docs.dart --transports` در packages/zarvan_tools. به‌صورت دستی ویرایش نکنید. -->

عملیات زمانی که زمان اجرای مورد نیاز آن‌ها در دسترس باشد، از چهار طریق قابل دسترس هستند. عملیات وابسته به Flutter از فرایند فرزند پیکربندی‌شدهٔ `zarvan` CLI استفاده می‌کنند. جدول کامل پارامترها: [مرجع عملیات](operations.md). راهنمای گام‌به‌گام: [آموزش ۶](../tutorials/06-agent-api.md).

## مثال: `level.list`

فهرست فایل‌های مرحلهٔ (level) پروژه را همراه با تعداد موجودیت‌ها و وضعیت قفل آن‌ها برمی‌گرداند.

### CLI

```bash
zarvan level list
zarvan level list --json
```

### MCP (`stdio` یا `POST /mcp`)

```json
{
  "jsonrpc": "2.0",
  "id": 1,
  "method": "tools/call",
  "params": {
    "name": "level.list",
    "arguments": {}
  }
}
```

### REST

```bash
curl -H "Authorization: Bearer $TOKEN" -X POST http://127.0.0.1:7421/v1/level/list
```

### JSON-RPC

```bash
curl -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"level.list","params":{}}' http://127.0.0.1:7421/rpc
```

## اندازهٔ کاتالوگ

این رجیستری دارای **۱۲۳** عملیات است. API زمانی که `zarvan` CLI پیکربندی‌شده و Flutter SDK در دسترس باشند، همهٔ آن‌ها را روی MCP/HTTP ارائه می‌دهد؛ عملیات وابسته به CLI (`game.build`، `project.create`، `project.upgrade`، `release.build`) به‌صورت فرایندهای فرزند اجرا می‌شوند.
