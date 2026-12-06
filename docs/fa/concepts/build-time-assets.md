---
title: بهینه‌سازی دارایی‌ها در زمان ساخت
description: تبدیل خودکار PNG به WebP بی‌افت و بسته‌بندی اطلس اسپرایت در زمان ساخت با zarvan_tools و zarvan pack-assets.
---

# بهینه‌سازی دارایی‌ها در زمان ساخت

تبدیل تصاویر و بسته‌بندی اطلس **در طول ساخت (build)** انجام می‌شوند. هیچ‌کس آن‌ها را به‌صورت دستی اجرا نمی‌کند و فایل‌های هنری منبع شما هرگز تغییر داده نمی‌شوند.

## تبدیل PNG به WebP بی‌افت (lossless)

`zarvan_tools` یک [تبدیل‌گر دارایی (asset transformer)](https://docs.flutter.dev/ui/assets/asset-transformation) برای Flutter است.
آن را به دارایی‌هایی که می‌خواهید کوچک‌تر شوند اضافه کنید:

```yaml
dev_dependencies:
  zarvan_tools: ...        # همان وابستگی CLI

flutter:
  assets:
    - path: assets/art/
      transformers:
        - package: zarvan_tools
```

هر فایل `.png` در آن ورودی هنگام بسته‌بندی برنامه توسط Flutter دوباره به فرمت WebP بی‌افت کدگذاری می‌شود. دارایی نام `.png` خود را حفظ می‌کند: Flutter فرمت تصویر را از روی بایت‌ها تشخیص می‌دهد، بنابراین نیازی به تغییر کد یا مانیفست نیست. هنگامی که فایلی PNG نباشد، `cwebp` نصب نباشد یا WebP کوچک‌تر از نسخهٔ اصلی نشود، فایل دست‌نخورده باقی می‌ماند؛ بنابراین این مرحله هرگز ساخت را خراب نمی‌کند و حجم را بیشتر نمی‌کند. کدگذار را با `brew install webp` یا `apt install webp` نصب کنید.

هر تبدیل پیش از نگه داشتن بررسی می‌شود: نسخهٔ WebP رمزگشایی و پیکسل به پیکسل با PNG مقایسه می‌شود و اگر هر تفاوت قابل مشاهده‌ای وجود داشته باشد، از PNG اصلی استفاده می‌شود. فایل‌های PNG هشت‌بیتی باید دقیقاً مطابقت داشته باشند (به‌جز رنگ پنهان پیکسل‌های کاملاً شفاف)؛ فایل‌های PNG شانزده‌بیتی در ۸ بیت مقایسه می‌شوند که همان چیزی است که Flutter به آن رمزگشایی می‌کند و بیشینهٔ ظرفیتی است که WebP می‌تواند نگه دارد. کدگذاری از بیشترین تلاش بی‌افت `cwebp` (`-z 9`) استفاده می‌کند.

پروژه‌های ساخته‌شده با `zarvan create` از قبل این تبدیل‌گر را روی `assets/images/` دارند؛ کافی است فایل‌های PNG را آنجا قرار دهید.

اندازه‌گیری روی `mobarez`: ۱۲۴ دارایی PNG به WebP تبدیل شدند و حجم APK نسخهٔ انتشار از ۲۴٫۴ مگابایت به ۲۱٫۳ مگابایت کاهش یافت، با رندر یکسان روی گوشی.

## بسته‌بندی اطلس اسپرایت (Sprite atlas)

پوشهٔ منبع را به `assets/game_config.json` اضافه کنید:

```json
{
  "packedAtlasId": "art",
  "packedAtlasSource": "art",
  "packedAtlasImage": "assets/packed/atlas.png",
  "packedAtlasManifest": "assets/packed/atlas.json"
}
```

سپس `zarvan build-release` پیش از ساخت، دستور `zarvan pack-assets` را روی `art/` اجرا می‌کند (`--dry-run` فقط آن را گزارش می‌دهد). `packedAtlasSource` در زمان اجرا نادیده گرفته می‌شود.
`flutter run` معمولی بسته‌بندی را انجام نمی‌دهد؛ هنگام تغییر تصاویر، از `zarvan pack-assets` یا `build-release` استفاده کنید.

برای بازی‌های بزرگ‌تر، به‌جای یک اطلس واحد از گروه‌های پوشه‌ای استفاده کنید:

```json
{
  "autoPackAssets": true,
  "packedAtlasGroupsDirectory": "assets/packed/images",
  "packedAtlasGroupsCatalog": "assets/packed/images/catalog.json",
  "packedAtlasGroupsCacheDirectory": ".zarvan/cache/atlas-packs",
  "packedAtlasGroupsQuality": 85,
  "packedAtlasGroups": [
    {"source": "assets/images/collections", "depth": 1, "idPrefix": "collections"},
    {"source": "assets/images/football/world-top-10", "depth": 1, "idPrefix": "football/world-top-10"}
  ],
  "packedAtlasGroupsScales": "1.0",
  "packedAtlasGroupsFormat": "webp",
  "packedAtlasGroupsExclude": ["home", "logo"]
}
```

`zarvan build-release` ریشه‌های گروه پیکربندی‌شده را بسته‌بندی می‌کند و یک کاتالوگ می‌نویسد.
مقدار `depth` هر کار را طوری تنظیم کنید که پوشه‌های دسته‌بندی را انتخاب کند و تصاویر آن‌ها را به‌صورت بازگشتی در بر بگیرد. برای اجرای محلی Flutter، ابتدا با `zarvan pack-assets --group-by-directory` بسته‌بندی کنید. پوشهٔ خروجی را به `flutter.assets` اضافه کنید و تصاویر منبع را تنها پس از اطمینان از اینکه همهٔ ارجاع‌های زمان اجرا از طریق کاتالوگ حل می‌شوند از آن بسته حذف کنید. در کد بازی، `SpriteAtlasCatalog.loadFromAssets` کاتالوگ را بدون رمزگشایی تصاویر بافت (texture) می‌خواند، `loadGroup` یک لایه را در صورت نیاز رمزگشایی می‌کند و `unloadGroup` تصویر آن را آزاد می‌کند. هر دو بارگذار اطلس `targetPixelSize` را می‌پذیرند؛ مانیفست ابعاد منبع را ثبت می‌کند تا مستطیل‌های ناحیه همراه با رمزگشایی نمونه‌برداری‌شدهٔ کوچک‌تر (downsampled) مقیاس‌بندی شوند.

`zarvan build-release` کارهای پیکربندی‌شده را به‌صورت خودکار اجرا می‌کند. برای سایر اهداف ساخت Flutter، دستور `zarvan pack-configured-assets` همین مرحلهٔ ساخت را اجرا می‌کند. این دستور فایل‌های گروه تولیدشده و فراداده را در پوشهٔ کش پیکربندی‌شده ذخیره می‌کند، محتوای تصاویر منبع را با MD5 هش می‌کند و هنگامی که محتوای منبع و گزینه‌های بسته‌بندی از جمله کیفیت WebP تغییر نکرده باشند، از بسته‌بندی مجدد صرف‌نظر می‌کند.
