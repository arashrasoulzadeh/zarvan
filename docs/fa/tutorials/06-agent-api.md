---
title: "آموزش ۶: هدایت موتور از طریق یک عامل هوش مصنوعی (MCP، REST، CLI)"
description: اتصال عامل‌های هوش مصنوعی و سرویس‌ها به رجیستری عملیات زروان از طریق MCP، REST، JSON-RPC و CLI و کار با جهان‌های سندباکس در حافظه.
---

# ۶ · هدایت موتور از طریق یک عامل هوش مصنوعی (MCP، REST، CLI)

هر کاری که استودیو و CLI می‌توانند روی یک پروژه انجام دهند، یک **عملیات (operation)** نیز هست که یک عامل می‌تواند آن را فراخوانی کند: ساخت یک مرحله، اعتبارسنجی آن، پیش‌بردن یک گام از جهان یا بازگرداندن یک اشتباه. یک رجیستری واحد، چهار درگاه ورودی:

| درگاه | کاربرد |
|---|---|
| `zarvan <group> <verb>` | اسکریپت‌ها، CI، و کاربران انسانی در ترمینال |
| ابزارهای MCP (`zarvan_tools`، از طریق stdio یا HTTP) | Claude Desktop، Claude Code و سایر کلاینت‌های MCP |
| REST `POST /v1/<group>/<verb>` | سرویس‌های اختصاصی خودتان |
| JSON-RPC `POST /rpc` | فراخوانی‌های دسته‌ای و کلاینت‌های دارای نوع ایستا |

فهرست کامل به‌همراه تک‌تک پارامترها در صفحهٔ تولیدشدهٔ [مرجع عملیات](../reference/operations.md) آمده است.

## ۱. راه‌اندازی سرور

از داخل یک کلون مخزن موتور:

```bash
cd packages/zarvan_tools
dart run bin/zarvan_tools.dart --project /path/to/your/game
```

این دستور MCP را روی stdio اجرا می‌کند که روش استاندارد کلاینت‌های MCP است. برای استفاده از آن در Claude Desktop، این پیکربندی را به فهرست سرورهای MCP کلاینت اضافه کنید:

```json
{
  "mcpServers": {
    "game-engine": {
      "command": "dart",
      "args": ["run", "/path/to/engine/packages/zarvan_tools/bin/zarvan_tools.dart", "--project", "/path/to/your/game"]
    }
  }
}
```

پرچم‌های کاربردی سرور: `--read-only` (نوع عملیات غیرخواندنی را مسدود می‌کند، اما مانع تغییرات جهان در حافظه نمی‌شود)، `--deny 'release.*'` و `--allow 'level.*'`.

## ۲. یک عامل چه کارهایی انجام می‌دهد

برای کشف دقیق طرح‌واره‌ها (schema) و مجوزها با `engine.capabilities`، `engine.operations` و `engine.operation` شروع کنید. برای عملیات جهانِ وضعیت‌دار یک فرایند واحد MCP/HTTP را زنده نگه دارید؛ فراخوانی‌های جداگانهٔ CLI جهان‌های داخل حافظه را به اشتراک نمی‌گذارند.

یک نشست معمول در قالب فراخوانی ابزارها:

1. `project.info`، `schema.components` — اینجا چه خبر است و یک موجودیت چه مؤلفه‌هایی می‌تواند داشته باشد؟
2. `level.create`، `level.add_entity`، `level.move_entity`، `level.paint_tile` — ساخت مرحله.
3. `level.validate` / `level.lint` با `playable: true` / `project.problems` — بررسی آن و رفع خطاهای گزارش‌شده.
4. `world.build` و سپس `world.step` و `world.query` — اجرای مرحله به‌صورت بی‌صفحه (headless) و مشاهدهٔ نتیجه؛ هیچ فایلی روی دیسک نوشته نمی‌شود.
5. `undo.undo` — بازگرداندن آخرین تغییر. ویرایش‌های فایل ثبت‌شده در ژورنال در `.studio/undo/` نگهداری می‌شوند (۱۰۰ تغییر آخر).

حذف کردن موارد (`level.remove_entity`، `graph.remove_node` و...) یک عملیات **تخریبی (destructive)** است: فراخوانی اول یک پیش‌نمایش و یک توکن `confirmation` برمی‌گرداند، و فراخوانی دوم همراه با آن توکن تغییر را اعمال می‌کند. توکن‌ها به همان فرایند سرور وابسته‌اند و پس از پنج دقیقه منقضی می‌شوند.

## ۳. همین کارها از طریق پوسته (Shell)

```bash
zarvan level add-entity assets/levels/forest.json --name coin --components position
zarvan level lint assets/levels/forest.json --playable
zarvan undo undo
zarvan --read-only level list --json     # پوشش دقیق نتیجه (envelope)
```

دستورهای مبتنی بر رجیستری گزینه‌های `--json` (چاپ envelope)، `--stdin` یا `--args '{...}'` (پارامترها به‌صورت JSON) را می‌پذیرند و دستورهای نوشتن فایل برای پیش‌نمایش از `--dry-run` پشتیبانی می‌کنند. عملیات `world.patch` به‌جای آن پارامتر `dryRun: true` را درون JSON ورودی خود دریافت می‌کند.

## ۴. از طریق HTTP

```bash
dart run bin/zarvan_tools.dart --http --project /path/to/your/game
TOKEN=$(cat /path/to/your/game/.studio/api-token)
curl -H "Authorization: Bearer $TOKEN" -X POST localhost:7421/v1/level/list
curl -H "Authorization: Bearer $TOKEN" localhost:7421/v1/openapi.json
```

سرور به‌صورت پیش‌فرض روی localhost گوش می‌دهد، برای همه‌چیز به‌جز `GET /v1/health` به توکن نیاز دارد، اندازهٔ درخواست و پاسخ و همچنین نرخ درخواست‌ها را محدود می‌کند و هر فراخوانی را (بدون آرگومان‌ها و بدون نتایج) در `.studio/api-requests.jsonl` ثبت می‌کند. برای امن کردن تلاش‌های مجدد (retries)، همراه درخواست‌های نوشتنی هدر `Idempotency-Key` بفرستید. پیکربندی سرور می‌تواند در فایل `zarvan_tools.yaml` داخل پروژه قرار بگیرد.

## ۵. یک گردش‌کار کامل با جهان سندباکس

پس از راه‌اندازی سرور HTTP بالا و تنظیم `TOKEN`، این دستورها را در Bash (با نصب بودن `curl` و `jq`) اجرا کنید. این مثال تنها یک جهان در حافظه می‌سازد. برای تمام فراخوانی‌ها از یک فرایند سرور یکسان استفاده کنید.

```bash
set -euo pipefail

api() {
  curl -fsS -H "Authorization: Bearer $TOKEN" \
    -H 'Content-Type: application/json' \
    -X POST "http://127.0.0.1:7421/v1/$1" -d "$2"
}

built=$(api world/build '{"json":{"entities":[{"name":"probe","components":{"position":{"x":0,"y":0},"velocity":{"x":1,"y":0}}}]},"systems":["movement"]}')
world_id=$(jq -er 'select(.ok).data.worldId' <<< "$built")
entity_id=$(jq -er '.data.named.probe' <<< "$built")

patch=$(jq -n --arg w "$world_id" --argjson id "$entity_id" \
  '{worldId:$w,strict:true,dryRun:true,patch:{entities:[{id:$id,components:{position:{x:10,y:20}}}]}}')

# اعتبارسنجی پیشنهاد بدون تغییر دادن وضعیت.
api world/patch "$patch" | jq -e '.ok and .data.ok'

# اعمال همان patch بررسی‌شده و مشاهدهٔ مؤلفهٔ حاصل.
api world/patch "$(jq '.dryRun = false' <<< "$patch")" | jq -e '.ok and .data.applied'
query=$(jq -n --arg w "$world_id" '{worldId:$w,component:"position"}')
api world/query "$query" | jq '.data'

# آزادسازی جهان داخل حافظه.
api world/discard "$(jq -n --arg w "$world_id" '{worldId:$w}')" | jq -e '.ok'
```

پرس‌وجوی موقعیت باید موجودیت `probe` را در مختصات `x: 10, y: 20` نشان دهد. این جهان یک بازی در حال اجرای Flutter نیست؛ فقط سیستم‌های بی‌صفحه‌ای که در زمان ساخت انتخاب شده‌اند روی آن نصب شده‌اند. این عملیات جهان محتوای پروژه را روی دیسک نمی‌نویسند، بنابراین حتی روی یک سرور فقط‌خواندنی هم مجازند مگر اینکه سیاست `allow`/`deny` آن‌ها را مستثنی کرده باشد. پیش از اعمال نهایی، هم مقدار `ok` بیرونی و هم نتایج اعتبارسنجی درونی را بررسی کنید.

## کارهایی که عامل نمی‌تواند انجام دهد

عملیاتی که به Flutter SDK نیاز دارند (`project.create`، `project.upgrade`، `release.build`) زمانی از طریق MCP، REST و JSON-RPC در دسترس‌اند که میزبان API ابزار CLI `zarvan` را نصب داشته باشد. سرور این عملیات را به آن فرایند فرزند واگذار می‌کند؛ مسیر آن را با `--cli-executable` تنظیم کنید. این عملیات تا زمانی که با `apply:true` صدا زده نشوند فقط پیش‌نمایش دستور را برمی‌گردانند. دستورهای اعمال‌شده بیرون از ژورنال بازگشت API اجرا می‌شوند، بنابراین پیش از ادامه دادن خروجی و اثرات آن‌ها روی فایل‌سیستم را بررسی کنید.
