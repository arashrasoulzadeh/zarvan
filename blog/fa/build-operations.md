---
title: "عملیات بیلد برای انتشار تکرارپذیر: قفل ابزارها، SBOM و provenance"
description: "قفل‌کردن نسخهٔ Dart و Flutter، مقایسهٔ دو بیلد مستقل، تولید SBOM و provenance و مدیریت محلی انتشار و rollback در زروان."
date: "2026-03-19"
---

# عملیات بیلد برای انتشار تکرارپذیر: قفل ابزارها، SBOM و provenance

یک‌بار منتشرکردن بازی کافی نیست؛ وقتی شش ماه بعد برای رفع یک باگ فوری نیاز به همان بیلد قبلی دارید، تغییر نسخهٔ SDK یا جاافتادن یک فلگ خیلی راحت پروژه را زمین می‌زند. دستورات `build-ops` و `release` زروان این کنترل‌ها را مستقیم داخل CLI می‌آورند.

## قفل‌کردن زنجیرهٔ ابزار و بررسی تفاوت‌ها

```bash
zarvan build-ops lock --tool dart=dart --tool flutter=flutter
zarvan build --doctor
zarvan build-ops reproduce --platform web --release --artifact build/web
zarvan build --profile-report
```

- **`build-ops lock`:** نسخهٔ دقیق ابزارها را ثبت می‌کند تا پیش از شروع بیلد انتشار، تغییر ناخواسته مشخص شود.
- **`build --doctor`:** سلامت محیط و پیش‌نیازهای پروژه را بررسی می‌کند.
- **`build-ops reproduce`:** دو بیلد مستقل را مقایسه می‌کند تا خروجی‌های غیرقطعی پیدا شوند.
- **`build --profile-report`:** مشخص می‌کند زمان بیلد دقیقاً کجا صرف شده است.

## تولید SBOM و provenance بدون امضا

در کنار فایل‌های خروجی می‌توانید یک **SBOM وابستگی‌های Dart** و یک رکورد **provenance بدون امضا** (شامل کامیت Git، هش ورودی‌ها و هش خروجی) بسازید. این فایل‌ها برای بررسی یکپارچگی عالی‌اند و هر جا احراز هویت ناشر لازم باشد باید کنار فرآیند امضای مستقل شما قرار بگیرند.

## مدیریت محلی انتشار و rollback

```bash
zarvan release record --file build/game.zip
zarvan release promote ARTIFACT_SHA256 --env staging
zarvan release rollback --env staging
```

## چک‌لیست پیشنهادی برای انتشار

۱. نسخهٔ ابزارها را با `zarvan build-ops lock` ثبت کنید و همراه تگ انتشار نگه دارید.
۲. پیش از ارتقا به production، تکرارپذیری خروجی را با `zarvan build-ops reproduce` بررسی کنید.
۳. هش SHA-256 فایل نهایی را با `zarvan release record` ثبت کنید تا rollback همیشه روی نسخهٔ تاییدشده انجام شود.

این دستورها سابقهٔ محلی انتشارها را بر اساس SHA-256 نگه می‌دارند. هر مرحله‌ای که به ابزار امضا، تست دستگاه، پلاگین خارجی یا worker ریموت وصل شود نیازمند تایید صریح میزبان است. جزئیات کامل در [راهنمای بیلد](../../docs/fa/tools/build.md) و [مستندات انتشار](../../docs/fa/releasing.md) آمده است.
