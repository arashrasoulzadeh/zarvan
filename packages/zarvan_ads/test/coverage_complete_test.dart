import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_ads/zarvan_ads.dart';

class _FixedConsent implements ConsentSource {
  const _FixedConsent(this.answer);
  final AdConsent answer;

  @override
  Future<AdConsent> request() async => answer;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AdMobAdService respects declined consent and handles empty state', () async {
    final svc = AdMobAdService(consentSource: const _FixedConsent(AdConsent.denied));
    expect(svc.consent, AdConsent.unknown);
    expect(svc.isRewardedReady, isFalse);
    expect(svc.buildBanner(), isA<SizedBox>());

    await svc.initialize();
    expect(svc.consent, AdConsent.denied);
    // Second initialize is a no-op
    await svc.initialize();
    expect(await svc.showInterstitial(), isFalse);
    expect(await svc.showRewarded(), isFalse);
    expect(svc.buildBanner(), isA<SizedBox>());
    svc.dispose();
  });

  test('FallbackAdService covers initialize, show, ready, banner, dispose and unknown consent', () async {
    final primary = FakeAdService(
      consentSource: const _FixedConsent(AdConsent.unknown),
    );
    final secondary = FakeAdService(rewardEarned: false, rewardedReady: true);
    final fb = FallbackAdService(primary, secondary);

    expect(fb.consent, AdConsent.unknown);
    await fb.initialize();
    expect(await fb.showInterstitial(), isTrue);
    expect(fb.isRewardedReady, isTrue);
    expect(await fb.showRewarded(), isFalse);

    // Primary not ready -> falls back to secondary
    final p2 = FakeAdService(rewardedReady: false);
    final s2 = FakeAdService(rewardedReady: true, rewardEarned: true);
    final fb2 = FallbackAdService(p2, s2);
    expect(await fb2.showRewarded(), isTrue);
    expect(fb2.buildBanner(), isA<SizedBox>());
    fb2.dispose();
    expect(p2.disposed, isTrue);
    expect(s2.disposed, isTrue);
    fb.dispose();
  });

  test('NoConsentRequired, ConsentGate, FakeAdService and NoAdsService extras', () async {
    const noConsent = NoConsentRequired();
    expect(await noConsent.request(), AdConsent.notRequired);

    final gate = ConsentGate.resolved(AdConsent.granted);
    expect(gate.allowsAds, isTrue);
    expect(gate.state, AdConsent.granted);
    expect(await gate.resolve(), AdConsent.granted);

    final fake = FakeAdService();
    expect(fake.consent, AdConsent.notRequired);
    expect(fake.buildBanner(), isA<SizedBox>());
    fake.dispose();
    expect(fake.disposed, isTrue);

    final none = NoAdsService();
    await none.initialize();
    none.dispose();
  });

  test('TapsellIds.load falls back to unconfigured when asset missing', () async {
    final ids = await TapsellIds.load(asset: 'assets/does_not_exist.env');
    expect(ids.isConfigured, isFalse);
  });
}
