---
title: "عملیات ساخت برای انتشار تکرارپذیر زروان"
description: "ابزارها را بررسی کنید، ساخت‌های مستقل را مقایسه کنید و خروجی‌های انتشار را مدیریت کنید."
date: "2026-03-19"
---

# عملیات ساخت برای انتشار تکرارپذیر زروان

زروان نسخه ابزارها را قفل می‌کند، زمان ساخت را گزارش می‌دهد و خروجی دو ساخت
مستقل را مقایسه می‌کند. فایل قفل اختلاف نسخه SDK را پیش از ساخت تشخیص می‌دهد.

```bash
zarvan build-ops lock --tool dart=dart --tool flutter=flutter
zarvan build --doctor
zarvan build-ops reproduce --platform web --release --artifact build/web
zarvan build --profile-report
```

فهرست وابستگی‌های Dart و گزارش منشأ بدون امضا را کنار خروجی انتشار بسازید.
کارگرهای مورد اعتماد می‌توانند کش را از سرویس دارای احراز هویت دریافت کنند.
گام کارگر، ساخت از نسخه مشخص Git را اجرا می‌کند و فایل‌های دارای هش معتبر را
دریافت می‌کند.

```bash
zarvan release record --file build/game.zip
zarvan release promote ARTIFACT_SHA256 --env staging
zarvan release rollback --env staging
```

این فرمان‌ها رکوردهای محلی انتشار را مدیریت می‌کنند. انتشار نزد ارائه‌دهنده،
امضا و آزمون دستگاه به ابزارهای مورد اعتماد و مجوز صریح نیاز دارند.
جزئیات در [راهنمای ساخت](../../docs/fa/tools/build.md) آمده است.
