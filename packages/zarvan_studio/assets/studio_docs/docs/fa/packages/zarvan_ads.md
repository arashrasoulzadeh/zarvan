---
title: "zarvan_ads"
description: "تبلیغات بنری، میان‌صفحه‌ای و جایزه‌دار در Flutter پشت یک رابط یکپارچهٔ AdService با پشتیبانی از AdMob، Tapsell، مدیریت رضایت کاربر و سرویس‌های تست."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · بستهٔ سرویس · وابسته به google_mobile_ads و tapsell_plus</p>

# zarvan_ads

**زمان اجرا:** Flutter (در Android و iOS برای تبلیغات واقعی؛ `NoAdsService` در وب و دسکتاپ) · **مخاطب:** بازی‌سازان · **وابستگی‌ها:** `flutter`، `google_mobile_ads`، `tapsell_plus`

تبلیغات بنری، میان‌صفحه‌ای (interstitial) و جایزه‌دار (rewarded) پشت یک رابط کوچک `AdService`. این یک **بستهٔ برگ (leaf package)** است: به هیچ بستهٔ دیگری از موتور زروان وابسته نیست، بنابراین خود بازی تصمیم می‌گیرد چه زمانی تبلیغ نمایش داده شود و پاداش آن چه تأثیری روی گیم‌پلی بگذارد (مانند `IdleSession.doubleOffline` یا ادامه در آزمون).

</div>

## محتویات بسته

| خروجی | نوع | کاربرد |
|---|---|---|
| `AdService` | رابط انتزاعی | قرارداد مشترک: `consent`، `requestConsent()`، `initialize()`، `showInterstitial()`، `showRewarded()`، `isRewardedReady`، `buildBanner()` و `dispose()`. |
| `AdMobAdService` | سرویس موبایل | پیاده‌سازی Google AdMob برای Android و iOS. به‌صورت پیش‌فرض از `UmpConsentSource` استفاده می‌کند، تبلیغات را پیش‌بارگذاری کرده و پس از هر بار نمایش دوباره بارگذاری می‌نماید. |
| `TapsellAdService` | سرویس Android | یکپارچه‌سازی Tapsell Plus (فقط Android؛ در سایر پلتفرم‌ها بدون اثر). وضعیت `AdConsent.notRequired` را گزارش می‌دهد و فرمت‌های تمام‌صفحه را پیش‌بارگذاری می‌کند. |
| `FallbackAdService` | سرویس ترکیبی | ابتدا `primary` و در صورت نبود تبلیغ، `secondary` را امتحان می‌کند (مثلاً ابتدا تپسل و سپس AdMob). |
| `NoAdsService` | سرویس بدون تبلیغ | پیاده‌سازی امن `const NoAdsService()` برای وب، دسکتاپ و بازیکنانی که «حذف تبلیغات» را خریده‌اند. |
| `FakeAdService` | سرویس تست | پیاده‌سازی قابل اسکریپت‌نویسی از `AdService` برای تست‌های ویجت و پیش‌نمایش ویرایشگر (`rewardEarned`، `rewardedReady`، `pacing`، `consentSource` و شمارنده‌های نمایش). |
| `InterstitialPacing` | محدودکنندهٔ نرخ | حداقل بازهٔ زمانی `minInterval` (پیش‌فرض ۳ دقیقه) و حداقل تعداد موقعیت `minMoments` (پیش‌فرض ۲) بین تبلیغات میان‌صفحه‌ای را اعمال می‌کند. |
| `AdUnitIds`، `TapsellIds` | بارگذار پیکربندی | خواندن شناسه‌ها از فایل دارایی `.env` (`AdUnitIds.load()` و `TapsellIds.load()`) همراه با بازگشت خودکار به شناسه‌های تست گوگل برای AdMob. |
| `AdConsent`، `ConsentGate`، `ConsentSource`، `UmpConsentSource` | ابزارهای رضایت کاربر | درگاه مشترک یک‌باره‌پرسش رضایت (`unknown`، `granted`، `denied`، `notRequired`) همراه با `reset()` برای دکمهٔ حریم خصوصی در تنظیمات. |

## مثال سریع

```dart
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:zarvan_ads/zarvan_ads.dart';

Future<AdService> createAdService({required bool adsRemoved}) async {
  if (adsRemoved || kIsWeb) return const NoAdsService();

  if (defaultTargetPlatform == TargetPlatform.android) {
    final tapsellIds = await TapsellIds.load();
    final admob = AdMobAdService(ids: await AdUnitIds.load());
    final service = tapsellIds.isConfigured
        ? FallbackAdService(TapsellAdService(ids: tapsellIds), admob)
        : admob;
    await service.initialize();
    return service;
  }

  if (defaultTargetPlatform == TargetPlatform.iOS) {
    final service = AdMobAdService(ids: await AdUnitIds.load());
    await service.initialize();
    return service;
  }

  return const NoAdsService();
}

Future<void> onLevelFinished(AdMobAdService ads) async {
  ads.pacing.recordMoment();
  await ads.showInterstitial();
}
```

## تست با `FakeAdService` و `NoAdsService`

در تست‌های ویجت از `FakeAdService` برای بررسی هر دو مسیر دریافت پاداش و بستن زودهنگام تبلیغ، بدون نیاز به SDK بومی یا شبکه استفاده کنید:

```dart
final fakeAds = FakeAdService(
  rewardEarned: true,
  rewardedReady: true,
  pacing: InterstitialPacing(minMoments: 1, minInterval: Duration.zero),
);
await fakeAds.initialize();

final rewarded = await fakeAds.showRewarded();
// بررسی اعطای پاداش هنگام rewarded == true و fakeAds.rewardedShown == 1
```

در پلتفرم‌های وب و دسکتاپ یا پس از خرید «حذف تبلیغات»، `const NoAdsService()` را جایگزین کنید؛ `buildBanner()` یک `SizedBox.shrink()` برمی‌گرداند و متدهای نمایش `false` می‌دهند.

## نکات مهم و بهترین روش‌ها

!!! note "پرسش رضایت پیش از شروع هر SDK تبلیغاتی اجرا می‌شود"
    متد `initialize()` ابتدا `requestConsent()` را اجرا و منتظر نتیجه می‌ماند: تا زمانی که `consent.allowsAds` برابر `true` نباشد، هیچ SDK تبلیغاتی راه‌اندازی نمی‌شود و هیچ تبلیغی درخواست نمی‌گردد. بازیکنی که موافقت نکند (یا بررسی رضایت با خطا مواجه شود) وضعیت `AdConsent.denied` و `isRewardedReady == false` می‌گیرد و بدون وقفه به بازی ادامه می‌دهد.

!!! warning "تنظیمات پلتفرم و رفتار بنر Tapsell"
    - برای AdMob باید `com.google.android.gms.ads.APPLICATION_ID` را در `AndroidManifest.xml` و `GADApplicationIdentifier` را در `Info.plist` اضافه کنید. در زمان توسعه برای جلوگیری از اخطار ترافیک نامعتبر از `AdUnitIds.test` استفاده نمایید.
    - `TapsellAdService` فقط روی Android کار می‌کند؛ بنر آن توسط SDK بومی روی نمای اصلی رسم می‌شود، بنابراین `buildBanner()` فضایی به ارتفاع ۵۰ پیکسل رزرو کرده و هنگام dispose آن را آزاد می‌کند. برخلاف AdMob، تپسل شناسهٔ نمونهٔ عمومی ندارد (در نبود `TAPSELL_KEY` مقدار `TapsellIds.isConfigured` برابر `false` است).

!!! tip "از `InterstitialPacing` استفاده کنید تا تبلیغات آزاردهنده نباشند"
    در وقفه‌های طبیعی بازی (پایان مرحله یا باخت) متد `pacing.recordMoment()` را صدا بزنید و اجازه دهید `showInterstitial()` پیش از نمایش تبلیغ، `pacing.canShow` را بررسی کند.

## نصب

هنوز در pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابستگی اضافه کنید، همان‌طور که دستور `zarvan create` پروژه‌های تولیدشده را متصل می‌کند:

```yaml
dependencies:
  zarvan_ads:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_ads
      ref: main
```

## گام‌های بعدی

- برای جریان کامل رضایت کاربر و کلیدهای `.env`، [تبلیغات](../concepts/ads.md) را بخوانید.
- برای ویرایش کلیدهای `.env` تبلیغات درون Studio، [ZARVAN Studio](zarvan_studio.md#ads-project-settings) را ببینید.
- ببینید: [سورس و README](../../../packages/zarvan_ads/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_ads))، [فهرست تغییرات](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_ads/CHANGELOG.md) و [همهٔ بسته‌ها](../packages.md).
