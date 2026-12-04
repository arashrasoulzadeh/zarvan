---
title: "Ads"
description: "Integrate banner, interstitial, and rewarded ads in ZARVAN games behind the AdService interface with pacing, consent, and test fakes."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_ADS · CONSENT · PACING · TESTABLE</p>

# Ads

[`zarvan_ads`](../packages/zarvan_ads.md) puts banner, interstitial, and rewarded
ads behind one interface, `AdService`. It has zero dependency on engine simulation
packages: your game decides when to request an ad, when pacing allows a break,
and what an earned reward grants.
</div>

## Choosing a service

Pick an `AdService` implementation per platform, store build, or test suite:

| Service | Platform / Use Case | Behavior |
|---|---|---|
| `AdMobAdService` | Android and iOS | Runs Google UMP consent first, preloads interstitial and rewarded ads, and reloads after each display. |
| `TapsellAdService` | Android only | Reports `AdConsent.notRequired`. Preloads zones from `TapsellIds`; `buildBanner()` reserves `50` px because the SDK draws over the main view. |
| `FallbackAdService(primary, secondary)` | Multi-network waterfall | Tries `primary` first and falls back to `secondary` when `primary` has no ad ready. |
| `NoAdsService` | Web, desktop, and ad-free IAP | Never initializes an ad SDK, returns `false` from show methods, and renders `SizedBox.shrink()` for banners. |
| `FakeAdService` | Widget tests and previews | Scriptable `rewardEarned`, `rewardedReady`, `ConsentSource`, and `InterstitialPacing` without network or SDK calls. |

## Interstitial pacing

`InterstitialPacing` enforces **two independent gates** so full-screen ads never
interrupt players back to back:

1. **Minimum moments (`minMoments`)** — natural gameplay breaks recorded with `pacing.recordMoment()` (such as finishing a level or ending a run). The first interstitial also waits for `minMoments` so a fresh install is never interrupted immediately.
2. **Minimum interval (`minInterval`)** — elapsed wall-clock time since the last `markShown()` call.

| Parameter / Member | Default | Purpose |
|---|---|---|
| `minInterval` | `Duration(minutes: 3)` | Minimum time between interstitials after one is shown. |
| `minMoments` | `2` | Minimum `recordMoment()` calls required before `canShow` turns `true`. |
| `now` | `DateTime.now` | Injectable clock for deterministic pacing tests. |
| `recordMoment()` | — | Increments the natural-break counter. |
| `canShow` | `bool` | `true` only when both `minMoments` and `minInterval` are satisfied. |
| `markShown()` | — | Updates the last-shown timestamp and resets the moment counter to `0`. |

## Consent flow (`AdConsent` & `ConsentGate`)

`initialize()` always awaits `requestConsent()` before starting any ad SDK or
preloading ads. `ConsentGate` runs the `ConsentSource` once and caches the
result for all callers:

| `AdConsent` value | `allowsAds` | Meaning |
|---|---|---|
| `AdConsent.unknown` | `false` | Consent has not been resolved yet. |
| `AdConsent.granted` | `true` | Player accepted personalized or non-personalized ads via UMP/ATT. |
| `AdConsent.denied` | `false` | Player declined, or the consent check threw/failed. Gameplay continues without ads (`isRewardedReady` is `false`, show methods return `false`). |
| `AdConsent.notRequired` | `true` | Region, platform, or network (`TapsellAdService`, `NoAdsService`) does not require a consent prompt. |

`AdMobAdService` defaults to `UmpConsentSource`, which handles Google UMP on
Android and iOS (driving the iOS ATT prompt when an IDFA message is configured in
your AdMob console). To re-open a privacy choice form from a Settings button,
drive your own `ConsentGate` and call `gate.reset()`.

## Complete wiring example

The snippet below initializes `AdService`, gates a rewarded button on
`isRewardedReady`, grants the bonus only when `showRewarded()` returns `true`,
paces interstitials at natural breaks, and logs `AnalyticsEvents.adViewed`:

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
        // Grant the reward strictly when showRewarded() completes with true.
        if (await ads.showRewarded()) {
          onGrantReward();
          await AnalyticsManager.instance.log(
            AnalyticsEvents.adViewed,
            {'format': 'rewarded'},
          );
        }
      },
      child: const Text('Watch ad for 2x reward'),
    );
  }
}
```

You can also place `ads.buildBanner()` directly inside your menu or HUD widget tree.

## Testing with `FakeAdService`

Use `FakeAdService` in unit and widget tests to verify both the earned and
dismissed-early reward flows, consent denial, and pacing rules without any
native ad SDK:

```dart
final ads = FakeAdService(
  rewardEarned: true,
  rewardedReady: true,
  pacing: InterstitialPacing(minMoments: 2, minInterval: Duration.zero),
  consentSource: const NoConsentRequired(),
);

await ads.initialize();
expect(ads.consent.allowsAds, isTrue);

// Rewarded ad: earned vs dismissed early.
expect(await ads.showRewarded(), isTrue);
ads.rewardEarned = false;
expect(await ads.showRewarded(), isFalse);
expect(ads.rewardedShown, 2);

// Interstitial pacing: waits for 2 recorded moments.
expect(await ads.showInterstitial(), isFalse);
ads.pacing.recordMoment();
expect(await ads.showInterstitial(), isFalse);
ads.pacing.recordMoment();
expect(await ads.showInterstitial(), isTrue);
expect(ads.interstitialsShown, 1);
```

## Unit IDs and `.env` configuration

Put a `.env` file in your game root and declare it under `flutter: assets:` in
`pubspec.yaml` (or manage it visually via [`zarvan_ads_studio`](../packages/zarvan_ads_studio.md) in ZARVAN Studio):

```dotenv
# AdMob unit IDs
ADMOB_BANNER_ANDROID=ca-app-pub-xxx/111
ADMOB_INTERSTITIAL_ANDROID=ca-app-pub-xxx/222
ADMOB_REWARDED_ANDROID=ca-app-pub-xxx/333
ADMOB_BANNER_IOS=ca-app-pub-xxx/444
ADMOB_INTERSTITIAL_IOS=ca-app-pub-xxx/555
ADMOB_REWARDED_IOS=ca-app-pub-xxx/666

# Optional Tapsell keys (Android only)
TAPSELL_KEY=your-tapsell-app-key
TAPSELL_BANNER_ZONE=zone-banner
TAPSELL_INTERSTITIAL_ZONE=zone-interstitial
TAPSELL_REWARDED_ZONE=zone-rewarded
```

Unit IDs are not secrets. If `.env` or any `ADMOB_*` key is missing,
`AdUnitIds.load()` falls back to Google's published sample IDs (`AdUnitIds.androidTest`
and `AdUnitIds.iosTest`) so development builds never risk invalid-traffic flags.
For Tapsell, an omitted `TAPSELL_KEY` leaves `TapsellIds.isConfigured` as `false`.

## Platform checklist

Before building a release for Android or iOS, verify every item below in your
**app project** (not inside `zarvan_ads`):

- [ ] `.env` is listed under `flutter: assets:` in `pubspec.yaml` if you bundle production IDs.
- [ ] `AndroidManifest.xml` defines `com.google.android.gms.ads.APPLICATION_ID` with your AdMob App ID.
- [ ] `Info.plist` defines `GADApplicationIdentifier` (and `NSUserTrackingUsageDescription` if using ATT).
- [ ] AdMob console has a UMP / IDFA consent message published for iOS and EEA/UK regions.
- [ ] Test builds keep Google sample IDs (`AdUnitIds.test`) until final release signing.
- [ ] Ad impressions and completions are paired with [analytics](analytics-and-errors.md) (`AnalyticsEvents.adViewed`, previously referred to as `adWatched` in early notes).

!!! warning "Never ship real ad IDs with debug builds"
    Clicking real ads in development builds can trigger AdMob invalid-traffic
    enforcement. Keep `AdUnitIds.test` active until your release flavor or CI
    pipeline injects production `.env` values.

## Next steps

- [`zarvan_ads` package reference](../packages/zarvan_ads.md)
- [`zarvan_ads_studio` Studio integration](../packages/zarvan_ads_studio.md)
- [Analytics and error reporting](analytics-and-errors.md)
- [Releasing to the stores](../releasing.md)
