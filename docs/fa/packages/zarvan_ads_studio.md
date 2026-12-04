---
title: zarvan_ads_studio
description: بستهٔ همراه ZARVAN Studio برای ارائهٔ صفحهٔ تنظیمات تبلیغات پروژه و ویرایش ایمن فایل .env از طریق قرارداد zarvan_studio_api.
---

# zarvan_ads_studio

**زمان اجرا:** ابزار دسکتاپ Flutter · **مخاطب:** میزبان‌های Studio استفاده‌کننده از `zarvan_ads` · **وابستگی‌ها:** `zarvan_studio_api`، `zarvan_ui`، `zarvan_ads`

این بستهٔ همراه، صفحهٔ پروژهٔ تبلیغات (Ads) را از طریق قرارداد عمومی افزونهٔ `zarvan_studio_api` به ZARVAN Studio اضافه می‌کند. پیاده‌سازی صفحه و رفتار ویرایش `.env` در اینجا و در کنار یکپارچه‌سازی Ads قرار دارد تا میزبان تنها این بسته را فعال کند و مالک رابط کاربری آن نباشد.

## افزودن به یک میزبان Studio

```yaml
dependencies:
  zarvan_studio:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_studio
      ref: main
  zarvan_studio_api:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_studio_api
      ref: main
  zarvan_ads_studio:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_ads_studio
      ref: main
```

بسته را پیش از آنکه اپلیکیشن Studio نخستین صفحهٔ خود را بسازد ثبت کنید:

```dart
import 'package:flutter/material.dart';
import 'package:zarvan_ads_studio/zarvan_ads_studio.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

void main() {
  registerZarvanAdsStudio();
  runApp(const ZarvanStudioApp());
}
```

صفحهٔ Ads در هر پروژهٔ باز در دسترس است. اگر `zarvan_ads` در `pubspec.yaml` پروژه فهرست نشده باشد، صفحه راهنمای راه‌اندازی را نمایش می‌دهد و همچنان به توسعه‌دهنده اجازه می‌دهد فایل `.env` را آماده کند؛ پس از افزودن وابستگی، از گزینهٔ Refresh برای به‌روزرسانی وضعیت صفحه استفاده کنید. Studio مستقل، بستهٔ همراه Ads را در هر پنجرهٔ Studio ثبت می‌کند. میزبان‌های دیگر نیز می‌توانند خودشان همین بسته را ثبت کنند. Studio کد افزونهٔ موجود در `pubspec` یک بازی را در زمان اجرا اجرا نمی‌کند.

## پیکربندی تبلیغات

این صفحه فایل `.env` را در ریشهٔ پروژهٔ بازی ویرایش می‌کند و شناسه‌های واحد بنری، میان‌صفحه‌ای و جایزه‌دار AdMob برای Android و iOS را در کنار کلید اپ و شناسه‌های zone در Tapsell دسته‌بندی می‌کند. توضیح‌های موجود و کلیدهای محیطی نامرتبط حفظ می‌شوند. شناسه‌های آزمایشی منتشرشدهٔ گوگل را می‌توان به ازای هر پلتفرم درج کرد. مقدارهای خالی AdMob همچنان از شناسه‌های نمونهٔ `zarvan_ads` استفاده می‌کنند؛ مقدارهای خالی Tapsell نیز Tapsell را پیکربندی‌نشده باقی می‌گذارند.

برای آنکه بازی بتواند فایل را با `AdUnitIds.load()` یا `TapsellIds.load()` بارگذاری کند، `.env` را زیر بخش `flutter: assets:` در `pubspec.yaml` بازی معرفی کنید. صفحه این مورد را بررسی می‌کند و در صورت نبودن، به مانیفست پیوند می‌دهد. یک دارایی بسته‌بندی‌شدهٔ تغییریافته نیازمند بیلد مجدد یا راه‌اندازی دوبارهٔ بازی است تا پیکربندی زمان اجرای آن به‌روز شود. ویرایش فرم، صفحهٔ بسته را به‌عنوان ذخیره‌نشده علامت‌گذاری می‌کند؛ Studio پیش از دور انداختن این ویرایش‌ها هنگام ترک صفحهٔ Ads یا پروژه پرس‌وجو می‌کند. هنگام ذخیره بررسی می‌شود که آیا `.env` در خارج از Studio تغییر کرده است یا خیر و از شما خواسته می‌شود پیش از ذخیره آن را دوباره بارگذاری کنید تا به‌روزرسانی‌های ابزار دیگر ناخواسته بازنویسی نشوند. نوشتن فایل با استفاده از یک فایل موقت و یک نسخهٔ پشتیبان قابل بازیابی انجام می‌شود.

## پیوندها

- [راهنمای بستهٔ Studio](zarvan_studio.md#package-owned-project-pages)
- [بستهٔ زمان اجرای zarvan_ads](zarvan_ads.md)
- [همهٔ بسته‌ها](../packages.md)
