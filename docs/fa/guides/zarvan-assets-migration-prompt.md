---
title: "پرامپت مهاجرت به بسته‌های دارایی زروان"
description: "پرامپت آماده (فارسی و انگلیسی) برای عامل هوش مصنوعی جهت مهاجرت یک پروژهٔ موجود به بسته‌های .zarvanasset."
---

# پرامپت: مهاجرت یک بازی به بسته‌های دارایی زروان

برای مهاجرت یک پروژهٔ موجود ZARVAN به بسته‌های `.zarvanasset` بدون شکستن روند فایل‌های آزاد (loose assets)، یکی از پرامپت‌های زیر را به عامل هوش مصنوعی بدهید.

## نسخهٔ فارسی پرامپت

> این بازی را بدون شکستن جریان فعلی دارایی‌های آزاد به بسته‌های دارایی زروان (`.zarvanasset`) مهاجرت بده. ابتدا دستور `zarvan assets migrate --project-dir .` را اجرا کن و فهرست پیشنهادی را بررسی کن. شناسه‌های پایدار صحنه‌ها را از کلاس‌های `Scene` بازی استخراج کن و هر دارایی اختصاصی یک صحنه را زیر ورودی متناظر در `scenes` قرار بده؛ دارایی‌های واقعاً مشترک و راه‌اندازی اولیه را زیر `shared` یا آزاد نگه دار. هیچ فایل منبعی را حذف یا جابه‌جا نکن. گام `zarvan.assets.pack` را پس از `zarvan.assets.validate` به `zarvan.build.yaml` اضافه کن و مطمئن شو Flutter پوشهٔ `assets/packs/` را بسته‌بندی می‌کند. گام‌های بیلد موجود را حفظ کن و گام بسته‌بندی را فقط پیش‌نیاز گام‌هایی کن که خروجی آن را مصرف می‌کنند. تغییرات را مرور کن و دارایی‌هایی را که مالکیتشان مبهم است گزارش بده. توزیع از راه دور نیازمند گام جداگانهٔ `zarvan.assets.remote-manifest` است؛ تا زمانی که درخواست نشده دارایی‌ها را منتشر نکن.

## نسخهٔ انگلیسی پرامپت (برای عامل‌های انگلیسی‌زبان)

```text
Migrate this game to ZARVAN asset packs without breaking the current loose
asset workflow. First run `zarvan assets migrate --project-dir .` and inspect
the proposed inventory. Identify stable scene IDs from the game's scene
classes and move each scene-only asset under the matching `scenes` entry;
keep genuinely shared and bootstrap assets under `shared` or loose as
documented. Do not delete or move source files. Add the `zarvan.assets.pack`
step to `zarvan.build.yaml`, preceded by `zarvan.assets.validate`, then make
sure Flutter bundles `assets/packs/`. Preserve existing build steps and make
the pack step a prerequisite only for build steps that consume its output.
Review the diff and report assets whose ownership is ambiguous. Remote
delivery requires a separate `zarvan.assets.remote-manifest` step and upload
configuration; do not publish assets unless that deployment is requested.
```
