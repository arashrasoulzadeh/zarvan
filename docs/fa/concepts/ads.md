---
title: "تبلیغات"
description: "یکپارچه‌سازی تبلیغات بنری، میان‌صفحه‌ای و جایزه‌دار در بازی‌های زروان پشت واسط AdService همراه با کنترل زمان‌بندی، رضایت کاربر و تست‌پذیری."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_ADS · رضایت کاربر · زمان‌بندی · تست‌پذیر</p>

# تبلیغات

بستهٔ [`zarvan_ads`](../packages/zarvan_ads.md) تبلیغات بنری، میان‌صفحه‌ای (interstitial) و جایزه‌دار (rewarded) را پشت یک واسط واحد به نام `AdService` قرار می‌دهد. این بسته هیچ وابستگی به بسته‌های شبیه‌سازی موتور ندارد: بازی شما خودش تصمیم می‌گیرد چه زمانی تبلیغ درخواست شود، چه زمانی زمان‌بندی اجازهٔ وقفه بدهد و پاداش کسب‌شده چه کاری انجام دهد.
</div>

## انتخاب سرویس

بر اساس پلتفرم، نسخهٔ فروشگاه یا محیط تست، یک پیاده‌سازی از `AdService` انتخاب کنید:

| سرویس | پلتفرم / کاربرد | رفتار |
|---|---|---|
| `AdMobAdService` | اندروید و iOS | ابتدا رضایت UMP گوگل را دریافت می‌کند، تبلیغات میان‌صفحه‌ای و جایزه‌دار را از پیش بارگذاری کرده و پس از هر بار نمایش دوباره بارگذاری می‌کند. |
| `TapsellAdService` | فقط اندروید | مقدار `AdConsent.notRequired` را گزارش می‌دهد. نواحی را از `TapsellIds` از پیش بارگذاری می‌کند؛ `buildBanner()` فضایی به ارتفاع `50` پیکسل رزرو می‌کند زیرا SDK تپسل بنر را روی نمای اصلی رسم می‌کند. |
| `FallbackAdService(primary, secondary)` | آبشار چندشبکه‌ای | ابتدا `primary` را امتحان می‌کند و در صورت آماده نبودن تبلیغ، سراغ `secondary` می‌رود. |
| `NoAdsService` | وب، دسکتاپ و خرید «حذف تبلیغات» | هیچ SDKای را راه‌اندازی نمی‌کند، متدهای نمایش `false` برمی‌گردانند و بنر آن `SizedBox.shrink()` رندر می‌کند. |
| `FakeAdService` | تست‌های ویجت و پیش‌نمایش‌ها | فیلدهای `rewardEarned`، `rewardedReady`، `ConsentSource` و `InterstitialPacing` قابل اسکریپت‌نویسی بدون تماس با شبکه یا SDK. |

## زمان‌بندی میان‌صفحه‌ای (`InterstitialPacing`)

کلاس `InterstitialPacing` **دو دروازهٔ مستقل** را اعمال می‌کند تا تبلیغات تمام‌صفحه هیچ‌گاه پشت‌سرهم نمایش داده نشوند:

۱. **حداقل لحظه‌های طبیعی (`minMoments`)** — وقفه‌های طبیعی گیم‌پلی که با `pacing.recordMoment()` ثبت می‌شوند (مانند پایان مرحله یا پایان یک دست). نخستین تبلیغ میان‌صفحه‌ای نیز منتظر `minMoments` می‌ماند تا بازیکن در نصب تازه بلافاصله با تبلیغ روبه‌رو نشود.
۲. **حداقل بازهٔ زمانی (`minInterval`)** — زمان واقعی سپری‌شده از آخرین فراخوانی `markShown()`.

| پارامتر / عضو | پیش‌فرض | کاربرد |
|---|---|---|
| `minInterval` | `Duration(minutes: 3)` | حداقل فاصلهٔ زمانی میان دو تبلیغ میان‌صفحه‌ای پس از نمایش تبلیغ قبلی. |
| `minMoments` | `2` | حداقل تعداد فراخوانی `recordMoment()` پیش از آنکه `canShow` برابر `true` شود. |
| `now` | `DateTime.now` | ساعت قابل تزریق برای تست‌های قطعی زمان‌بندی. |
| `recordMoment()` | — | شمارندهٔ وقفه‌های طبیعی را یک واحد افزایش می‌دهد. |
| `canShow` | `bool` | تنها زمانی `true` است که هر دو شرط `minMoments` و `minInterval` برقرار باشند. |
| `markShown()` | — | زمان آخرین نمایش را ثبت کرده و شمارندهٔ لحظه‌ها را به `0` بازنشانی می‌کند. |

## جریان رضایت کاربر (`AdConsent` و `ConsentGate`)

متد `initialize()` پیش از راه‌اندازی هر SDK تبلیغاتی یا پیش‌بارگذاری تبلیغ، همیشه منتظر اتمام `requestConsent()` می‌ماند. کلاس `ConsentGate` منبع `ConsentSource` را یک بار اجرا کرده و نتیجه را برای همهٔ فراخوان‌ها ذخیره می‌کند:

| مقدار `AdConsent` | `allowsAds` | معنا |
|---|---|---|
| `AdConsent.unknown` | `false` | وضعیت رضایت هنوز مشخص نشده است. |
| `AdConsent.granted` | `true` | بازیکن از طریق UMP/ATT با نمایش تبلیغات موافقت کرده است. |
| `AdConsent.denied` | `false` | بازیکن مخالفت کرده یا بررسی رضایت با خطا مواجه شده است. بازی بدون تبلیغ ادامه می‌یابد (`isRewardedReady` برابر `false` و متدهای نمایش `false` برمی‌گردانند). |
| `AdConsent.notRequired` | `true` | منطقه، پلتفرم یا شبکه (`TapsellAdService`، `NoAdsService`) نیازی به دریافت رضایت ندارد. |

`AdMobAdService` به‌طور پیش‌فرض از `UmpConsentSource` استفاده می‌کند که UMP گوگل را روی اندروید و iOS مدیریت می‌کند (و روی iOS در صورت تنظیم پیام IDFA در کنسول AdMob، پنجرهٔ ATT را نیز هدایت می‌کند). برای باز کردن مجدد فرم حریم خصوصی از دکمهٔ تنظیمات، از `ConsentGate` اختصاصی خود استفاده کرده و `gate.reset()` را صدا بزنید.

## مثال کامل پیاده‌سازی

قطعه کد زیر سرویس `AdService` را مقداردهی اولیه می‌کند، دکمهٔ تبلیغ جایزه‌دار را به `isRewardedReady` مقید می‌سازد، پاداش را دقیقاً زمانی می‌دهد که `showRewarded()` مقدار `true` برگرداند، تبلیغات میان‌صفحه‌ای را در وقفه‌های طبیعی زمان‌بندی می‌کند و رویداد `AnalyticsEvents.adViewed` را ثبت می‌نماید:

```dart
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:zarvan_ads/zarvan_ads.dart';
import 'package:zarvan_core/zarvan_core.dart';

Future<AdService> createAdService({required bool adsRemoved}) async {
  if (adsRemoved || kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
    return const NoAdsService();
  }

  final pacing = InterstitialPacing(
    minInterval: const Duration(minutes: 3),
    minMoments: 2,
  );
  final admob = AdMobAdService(
    ids: await AdUnitIds.load(),
    pacing: pacing,
  );

  final tapsellIds = await TapsellIds.load();
  final AdService service = (Platform.isAndroid && tapsellIds.isConfigured)
      ? FallbackAdService(
          TapsellAdService(ids: tapsellIds, pacing: pacing),
          admob,
        )
      : admob;

  await service.initialize();
  return service;
}

Future<void> onLevelFinished(AdService ads) async {
  if (ads case final AdMobAdService admob) {
    admob.pacing.recordMoment();
  } else if (ads case final TapsellAdService tapsell) {
    tapsell.pacing.recordMoment();
  }

  if (await ads.showInterstitial()) {
    await AnalyticsManager.instance.log(
      AnalyticsEvents.adViewed,
      {'format': 'interstitial'},
    );
  }
}

class DoubleRewardButton extends StatelessWidget {
  const DoubleRewardButton({
    super.key,
    required this.ads,
    required this.onGrantReward,
  });

  final AdService ads;
  final VoidCallback onGrantReward;

  @override
  Widget build(BuildContext context) {
    if (!ads.isRewardedReady) return const SizedBox.shrink();

    return ElevatedButton(
      onPressed: () async {
        // پاداش را دقیقاً زمانی بدهید که showRewarded() مقدار true برگرداند.
        if (await ads.showRewarded()) {
          onGrantReward();
          await AnalyticsManager.instance.log(
            AnalyticsEvents.adViewed,
            {'format': 'rewarded'},
          );
        }
      },
      child: const Text('تماشای تبلیغ برای ۲ برابر پاداش'),
    );
  }
}
```

همچنین می‌توانید `ads.buildBanner()` را مستقیماً در درخت ویجت منو یا HUD قرار دهید.

## تست با `FakeAdService`

در تست‌های واحد و ویجت از `FakeAdService` استفاده کنید تا هر دو مسیر دریافت پاداش و بستن زودهنگام تبلیغ، عدم رضایت و قوانین زمان‌بندی را بدون نیاز به SDK بومی آزمایش کنید:

```dart
final ads = FakeAdService(
  rewardEarned: true,
  rewardedReady: true,
  pacing: InterstitialPacing(minMoments: 2, minInterval: Duration.zero),
  consentSource: const NoConsentRequired(),
);

await ads.initialize();
expect(ads.consent.allowsAds, isTrue);

// تبلیغ جایزه‌دار: دریافت پاداش در برابر بستن زودهنگام.
expect(await ads.showRewarded(), isTrue);
ads.rewardEarned = false;
expect(await ads.showRewarded(), isFalse);
expect(ads.rewardedShown, 2);

// زمان‌بندی میان‌صفحه‌ای: منتظر ۲ لحظهٔ ثبت‌شده می‌ماند.
expect(await ads.showInterstitial(), isFalse);
ads.pacing.recordMoment();
expect(await ads.showInterstitial(), isFalse);
ads.pacing.recordMoment();
expect(await ads.showInterstitial(), isTrue);
expect(ads.interstitialsShown, 1);
```

## شناسه‌های واحد تبلیغاتی و پیکربندی `.env`

یک فایل `.env` در ریشهٔ بازی قرار دهید و آن را زیر `flutter: assets:` در `pubspec.yaml` فهرست کنید (یا آن را به‌صورت بصری از طریق [`zarvan_ads_studio`](../packages/zarvan_ads_studio.md) در استودیوی زروان مدیریت نمایید):

```dotenv
# شناسه‌های واحد AdMob
ADMOB_BANNER_ANDROID=ca-app-pub-xxx/111
ADMOB_INTERSTITIAL_ANDROID=ca-app-pub-xxx/222
ADMOB_REWARDED_ANDROID=ca-app-pub-xxx/333
ADMOB_BANNER_IOS=ca-app-pub-xxx/444
ADMOB_INTERSTITIAL_IOS=ca-app-pub-xxx/555
ADMOB_REWARDED_IOS=ca-app-pub-xxx/666

# کلیدهای اختیاری تپسل (فقط اندروید)
TAPSELL_KEY=your-tapsell-app-key
TAPSELL_BANNER_ZONE=zone-banner
TAPSELL_INTERSTITIAL_ZONE=zone-interstitial
TAPSELL_REWARDED_ZONE=zone-rewarded
```

شناسه‌های واحد تبلیغاتی محرمانه نیستند. اگر فایل `.env` یا هر کلید `ADMOB_*` وجود نداشته باشد، `AdUnitIds.load()` به‌طور خودکار به شناسه‌های نمونهٔ گوگل (`AdUnitIds.androidTest` و `AdUnitIds.iosTest`) بازگشت می‌کند تا بیلدهای توسعه هرگز درگیر جریمهٔ ترافیک نامعتبر نشوند. برای تپسل، نبود `TAPSELL_KEY` باعث می‌شود `TapsellIds.isConfigured` برابر `false` شود.

## چک‌لیست پلتفرم

پیش از ساخت نسخهٔ انتشار برای اندروید یا iOS، همهٔ موارد زیر را در **پروژهٔ اپلیکیشن خود** (نه درون بستهٔ `zarvan_ads`) بررسی کنید:

- [ ] فایل `.env` هنگام بسته‌بندی شناسه‌های واقعی، زیر `flutter: assets:` در `pubspec.yaml` ثبت شده است.
- [ ] فایل `AndroidManifest.xml` مقدار `com.google.android.gms.ads.APPLICATION_ID` را با شناسهٔ اپ AdMob شما دارد.
- [ ] فایل `Info.plist` مقدار `GADApplicationIdentifier` (و در صورت استفاده از ATT مقدار `NSUserTrackingUsageDescription`) را دارد.
- [ ] در کنسول AdMob پیام رضایت UMP / IDFA برای مناطق iOS و EEA/UK منتشر شده است.
- [ ] بیلدهای آزمایشی تا زمان امضای نسخهٔ نهایی از شناسه‌های نمونهٔ گوگل (`AdUnitIds.test`) استفاده می‌کنند.
- [ ] نمایش‌ها و تکمیل تبلیغات با [آنالیتیکس](analytics-and-errors.md) (`AnalyticsEvents.adViewed` که در یادداشت‌های اولیه با نام `adWatched` اشاره شده بود) همراه شده‌اند.

!!! warning "هرگز شناسه‌های تبلیغ واقعی را در بیلدهای دیباگ استفاده نکنید"
    کلیک روی تبلیغات واقعی در بیلدهای توسعه می‌تواند منجر به اخطار ترافیک نامعتبر AdMob شود. تا زمان تزریق مقادیر نهایی `.env` در فرایند انتشار یا CI، `AdUnitIds.test` را فعال نگه دارید.

## گام‌های بعدی

- [مرجع بستهٔ `zarvan_ads`](../packages/zarvan_ads.md)
- [یکپارچه‌سازی استودیو در `zarvan_ads_studio`](../packages/zarvan_ads_studio.md)
- [آنالیتیکس و گزارش خطا](analytics-and-errors.md)
- [انتشار در فروشگاه‌ها](../releasing.md)
