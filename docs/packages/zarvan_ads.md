---
title: "zarvan_ads"
description: "Banner, interstitial, and rewarded mobile ads in ZARVAN behind one AdService interface with AdMob, Tapsell, consent gating, and testing fakes."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · SERVICE PACKAGE · DEPENDS ON google_mobile_ads, tapsell_plus</p>

# zarvan_ads

**Runtime:** Flutter (Android &amp; iOS for real ads; `NoAdsService` on web/desktop) · **Audience:** game makers · **Depends on:** `flutter`, `google_mobile_ads`, `tapsell_plus`

Banner, interstitial, and rewarded ads behind one small `AdService` interface. It is a **leaf package**: it does not depend on any ZARVAN engine package, so your game decides when to display ads and how rewarded completions affect gameplay (such as `IdleSession.doubleOffline` or a quiz continue).

</div>

## What's inside

| Export | Kind | What it does |
|---|---|---|
| `AdService` | Abstract interface | Common contract: `consent`, `requestConsent()`, `initialize()`, `showInterstitial()`, `showRewarded()`, `isRewardedReady`, `buildBanner()`, and `dispose()`. |
| `AdMobAdService` | Mobile service | Google AdMob for Android and iOS. Uses `UmpConsentSource` by default, preloads interstitial/rewarded ads, and reloads after each use. |
| `TapsellAdService` | Android service | Tapsell Plus integration (Android only; no-op elsewhere). Reports `AdConsent.notRequired` and preloads full-screen formats. |
| `FallbackAdService` | Composite service | Chains `primary` then `secondary` (e.g., Tapsell first, AdMob second) for interstitial/rewarded fill fallback. |
| `NoAdsService` | No-op service | Safe `const NoAdsService()` implementation for web, desktop, and players who purchased "remove ads". |
| `FakeAdService` | Test double | Scriptable `AdService` for widget tests and editor previews (`rewardEarned`, `rewardedReady`, `pacing`, `consentSource`, and show counters). |
| `InterstitialPacing` | Rate limiter | Enforces both a minimum wall-clock `minInterval` (default 3 min) and `minMoments` (default 2) between interstitials. |
| `AdUnitIds`, `TapsellIds` | Config loaders | Parse unit/zone IDs from a bundled `.env` asset (`AdUnitIds.load()`, `TapsellIds.load()`), with Google test IDs as fallback for AdMob. |
| `AdConsent`, `ConsentGate`, `ConsentSource`, `UmpConsentSource` | Consent primitives | Shared once-per-session consent gate (`unknown`, `granted`, `denied`, `notRequired`) with `reset()` for privacy settings screens. |

## Quick example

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

## Testing with `FakeAdService` and `NoAdsService`

Use `FakeAdService` in widget tests to verify both the reward-earned and dismissed-early branches without touching native SDKs or the network:

```dart
final fakeAds = FakeAdService(
  rewardEarned: true,
  rewardedReady: true,
  pacing: InterstitialPacing(minMoments: 1, minInterval: Duration.zero),
);
await fakeAds.initialize();

final rewarded = await fakeAds.showRewarded();
// Assert reward granted when rewarded == true and fakeAds.rewardedShown == 1
```

Swap in `const NoAdsService()` on unsupported desktop/web platforms or immediately when a player buys "remove ads" — `buildBanner()` returns `SizedBox.shrink()` and show methods return `false`.

## Caveats and best practices

!!! note "Consent runs before any ad SDK starts"
    `initialize()` runs `requestConsent()` first and waits for the result: no ad SDK starts and no ad is requested until `consent.allowsAds` is `true`. A player who declines (or whose consent check throws) gets `AdConsent.denied`, `isRewardedReady == false`, and continues playing uninterrupted.

!!! warning "Platform setup and Tapsell banner behavior"
    - For AdMob, add `com.google.android.gms.ads.APPLICATION_ID` in `AndroidManifest.xml` and `GADApplicationIdentifier` in `Info.plist`. Keep `AdUnitIds.test` during development to avoid invalid-traffic flags.
    - `TapsellAdService` is Android-only; its banner is rendered natively over the main view, so `buildBanner()` reserves a 50px box and destroys the banner on dispose. Unlike AdMob, Tapsell has no public sample IDs (`TapsellIds.isConfigured` is `false` when `TAPSELL_KEY` is missing).

!!! tip "Use `InterstitialPacing` so full-screen ads never nag"
    Call `pacing.recordMoment()` at natural breaks (level completion, run end) and let `showInterstitial()` check `pacing.canShow` before displaying an ad.

## Install

Not on pub.dev yet (pre-1.0). Depend on it through git, the same way `zarvan create` wires generated projects:

```yaml
dependencies:
  zarvan_ads:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_ads
      ref: main
```

## Next steps

- Read [Ads](../concepts/ads.md) for the full consent flow and `.env` key reference.
- See [ZARVAN Studio](zarvan_studio.md#ads-project-settings) for editing ad `.env` keys inside Studio.
- See [Source and README](../../packages/zarvan_ads/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_ads)), [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_ads/CHANGELOG.md), and [All packages](../packages.md).
