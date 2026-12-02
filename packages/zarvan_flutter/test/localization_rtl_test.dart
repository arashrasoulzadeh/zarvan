import 'dart:ui' as ui;
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    // Reset to English so later suites don't inherit fa.
    LocalizationManager.instance.setLocale('en');
  });

  test('fa locale marks RTL and drives TextPainter direction', () async {
    await LocalizationFlutter.initialize(
      supportedLocales: const ['en', 'fa'],
      initialLocale: 'fa',
    );
    expect(LocalizationFlutter.isRTL, isTrue);
    expect(LocalizationFlutter.textDirection, ui.TextDirection.rtl);

    final painter = ui.ParagraphBuilder(
      ui.ParagraphStyle(textDirection: LocalizationFlutter.textDirection),
    )..addText('مبارز');
    final paragraph = painter.build()
      ..layout(const ui.ParagraphConstraints(width: 200));
    expect(paragraph.width, greaterThan(0));
  });

  test('en locale stays LTR', () async {
    await LocalizationFlutter.initialize(
      supportedLocales: const ['en', 'fa'],
      initialLocale: 'en',
    );
    expect(LocalizationFlutter.isRTL, isFalse);
    expect(LocalizationFlutter.textDirection, ui.TextDirection.ltr);
  });

  test(
    'localization loading step reads the scene bundle before setting locale',
    () async {
      final world = World(width: 20, height: 20);
      final network = GameNetwork();
      final loading = LoadingController(enabled: false);
      final context = GameLoadingContext(
        scene: _LocalizationScene(),
        world: world,
        gameState: GameState(),
        assetBundle: _TranslationBundle(),
        network: network,
        cancellation: GameLoadingCancellation(),
      );
      final step = LocalizationFlutter.loadStep(
        id: 'translation-data',
        assetPath: 'assets/i18n.json',
        supportedLocales: const ['en', 'fa'],
        initialLocale: 'fa',
      );

      await GameLoadingPipeline(
        maxParallelSteps: 2,
      ).run(steps: [step], context: context, loadingController: loading);

      expect(LocalizationFlutter.currentLocale, 'fa');
      expect(LocalizationFlutter.tr('pipeline.hello'), 'سلام');

      LocalizationFlutter.setLocale('en');
      await GameLoadingPipeline(
        maxParallelSteps: 2,
      ).run(steps: [step], context: context, loadingController: loading);
      expect(LocalizationFlutter.currentLocale, 'en');

      network.dispose();
      loading.dispose();
    },
  );
}

class _LocalizationScene extends Scene {
  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {}
}

class _TranslationBundle extends CachingAssetBundle {
  static final _translations = utf8.encode(
    '{"pipeline.hello":{"translations":{"en":"Hello","fa":"سلام"}}}',
  );

  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(Uint8List.fromList(_translations));
}
