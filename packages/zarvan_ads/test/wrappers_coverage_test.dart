import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tapsell_plus/tapsell_plus.dart';
import 'package:zarvan_ads/zarvan_ads.dart';

class _FakeTapsellSdk implements TapsellPlus {
  bool initResult = true;
  String bannerResult = 'b1';
  bool destroyed = false;
  TapsellKind? lastShown;

  @override
  Future<bool> initialize(String appKey) async => initResult;

  @override
  Future<String> requestInterstitialAd(String zoneId) async => 'int-$zoneId';

  @override
  Future<String> requestRewardedVideoAd(String zoneId) async => 'rew-$zoneId';

  @override
  Future<bool> showInterstitialAd(
    String responseId, {
    dynamic Function(Map<String, String>)? onOpened,
    dynamic Function(Map<String, String>)? onClosed,
    dynamic Function(Map<String, String>)? onRewarded,
    dynamic Function(Map<String, String>)? onError,
  }) async {
    lastShown = TapsellKind.interstitial;
    onRewarded?.call({'id': responseId});
    onClosed?.call({'id': responseId});
    onError?.call({'id': responseId});
    return true;
  }

  @override
  Future<bool> showRewardedVideoAd(
    String responseId, {
    dynamic Function(Map<String, String>)? onOpened,
    dynamic Function(Map<String, String>)? onClosed,
    dynamic Function(Map<String, String>)? onRewarded,
    dynamic Function(Map<String, String>)? onError,
  }) async {
    lastShown = TapsellKind.rewarded;
    onRewarded?.call({'id': responseId});
    onClosed?.call({'id': responseId});
    onError?.call({'id': responseId});
    return true;
  }

  @override
  Future<String> requestStandardBannerAd(
    String zoneId,
    TapsellPlusBannerType bannerType, {
    bool isContent = false,
  }) async => bannerResult;

  @override
  Future<bool> showStandardBannerAd(
    String responseId,
    TapsellPlusHorizontalGravity horizontalGravity,
    TapsellPlusVerticalGravity verticalGravity, {
    EdgeInsets? margin,
    dynamic Function(Map<String, String>)? onOpened,
    dynamic Function(Map<String, String>)? onError,
  }) async => true;

  @override
  Future<bool> destroyStandardBanner(String responseId) async {
    destroyed = true;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FixedConsent implements ConsentSource {
  const _FixedConsent(this.answer);
  final AdConsent answer;
  @override
  Future<AdConsent> request() async => answer;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TapsellPlusClient delegates all SDK operations and callbacks', () async {
    final sdk = _FakeTapsellSdk();
    final client = TapsellPlusClient(sdk);

    expect(await client.initialize('key'), isTrue);
    expect(await client.request(TapsellKind.interstitial, 'z1'), 'int-z1');
    expect(await client.request(TapsellKind.rewarded, 'z2'), 'rew-z2');

    var rewarded = 0;
    var closed = 0;
    var errored = 0;
    final callbacks = TapsellShowCallbacks(
      onRewarded: () => rewarded++,
      onClosed: () => closed++,
      onError: () => errored++,
    );
    await client.show(TapsellKind.interstitial, 'int-z1', callbacks);
    expect(sdk.lastShown, TapsellKind.interstitial);
    await client.show(TapsellKind.rewarded, 'rew-z2', callbacks);
    expect(sdk.lastShown, TapsellKind.rewarded);
    expect(rewarded, 2);
    expect(closed, 2);
    expect(errored, 2);

    expect(await client.showBanner('bz'), 'b1');
    sdk.bannerResult = '';
    expect(await client.showBanner('bz'), '');

    await client.destroyBanner('b1');
    expect(sdk.destroyed, isTrue);
  });

  testWidgets('AdMobAdService initialize with granted consent and banner slot', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/google_mobile_ads');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'MobileAds#initialize':
          return null;
        case 'loadInterstitialAd':
        case 'loadRewardedAd':
        case 'loadBannerAd':
        case 'disposeAd':
          return null;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final svc = AdMobAdService(
      consentSource: const _FixedConsent(AdConsent.granted),
    );
    await svc.requestConsent();
    expect(svc.consent, AdConsent.granted);

    final banner = svc.buildBanner();
    expect(banner, isNot(isA<SizedBox>()));
    svc.dispose();
  });
}
