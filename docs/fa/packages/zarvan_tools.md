---
title: "zarvan_tools"
description: "ابزارهای خالص Dart برای توسعه‌دهندگان و عامل‌ها: CLI، APIهای MCP/HTTP، عملیات مشترک و خط‌لوله‌های ساخت."
---

# zarvan_tools

`zarvan_tools` در یک بستهٔ Dart خالص، ورودی‌های توسعه‌دهنده و عامل را گرد هم می‌آورد. CLI، انتقال‌های API، گرداننده‌های عملیات مشترک و خط‌لولهٔ ساخت در کتابخانه‌های متمرکز نگهداری می‌شوند.

| نیاز | import / دستور | راهنما |
|---|---|---|
| MCP، HTTP، JSON-RPC و عملیات API | `package:zarvan_tools/api.dart` | [API ابزارها](../tools/api.md) |
| دستورهای CLI و اجرایی `zarvan` | `package:zarvan_tools/cli.dart` / `zarvan` | [ابزارهای خط فرمان](../tools/cli.md) |
| خط‌لولهٔ ساخت پروژه | `package:zarvan_tools/build.dart` | [خط‌لولهٔ ساخت](../tools/build.md) |

همچنین `package:zarvan_tools/zarvan_tools.dart` برای واردسازی یک‌جای همهٔ سطوح موجود است. CLI و API از رجیستری عملیات و گرداننده‌های مشترک استفاده می‌کنند.
