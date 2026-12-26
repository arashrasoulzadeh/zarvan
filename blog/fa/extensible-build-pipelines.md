---
title: "ساخت گسترش‌پذیر با پروفایل، هوک و بررسی کیفیت"
description: "گام‌های ساخت زروان را ترکیب کنید، کیفیت را بسنجید و خروجی‌ها را بسته‌بندی کنید."
date: "2026-03-19"
---

# ساخت گسترش‌پذیر با پروفایل، هوک و بررسی کیفیت

اکنون می‌توان پروفایل ساخت را انتخاب کرد، یک گام را برای ترکیب‌های مختلف
اجرا کرد و پس از شکست یا لغو، گام پاک‌سازی را اجرا کرد. نام‌های نسخه‌دار افزونه
گرداننده‌های ثبت‌شده و گزینه‌های پیش‌فرض آن‌ها را دوباره به کار می‌گیرند.

```yaml
version: 1
pipeline:
  plugins:
    analyze@1: {uses: zarvan.quality, with: {tool: dart, check: analyze}}
  hooks:
    before: [start]
    finally: [finish]
  steps:
    start: {uses: zarvan.notify, with: {message: Build starting}}
    analyze: {uses: analyze@1}
    finish: {uses: zarvan.notify, with: {message: Build finished}}
profiles:
  ci: {maxParallel: 2}
```

با `zarvan build --build-profile ci --json` خط لوله را اجرا کنید. بررسی کیفیت،
پوشش و بنچمارک می‌تواند پیش از ساخت ZIP و فهرست هش انجام شود. انتشار به فعال‌سازی
صریح میزبان نیاز دارد و از نام‌های محرمانه برای ابزار یا مقصد HTTPS پشتیبانی می‌کند.

برای شرط‌ها، ماتریس و محدودیت‌های انتشار، [راهنمای ساخت](../../docs/fa/tools/build.md)
را بخوانید.
