import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

class _TestFlowLogic implements GameFlowLogic {
  const _TestFlowLogic();

  @override
  String get id => 'test_logic';

  @override
  GameFlowSettings apply(GameFlowSettings settings) =>
      settings.copyWith(timeLimit: 30, guided: true, startLives: 5);
}

class _TestGameFlow extends GameFlow {
  const _TestGameFlow();

  @override
  String get id => 'arcade_test';

  @override
  GameFlowKind get kind => GameFlowKind.arcade;

  @override
  List<GameFlowLogic> get logic => const [_TestFlowLogic()];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ScrollListController drag, clamp, update and edgeFade', () {
    final ctrl = ScrollListController(
      itemCount: 10,
      itemHeight: 50,
      viewportHeight: 200,
    );
    expect(ctrl.offset, 0);
    expect(ctrl.dragging, isFalse);

    ctrl.beginDrag();
    expect(ctrl.dragging, isTrue);
    ctrl.dragTo(-100);
    expect(ctrl.targetOffset, 100);
    ctrl.update(0.016);
    expect(ctrl.offset, 100);

    // Clamp upper and lower bounds
    ctrl.dragTo(-9999);
    expect(ctrl.targetOffset, ctrl.model.maxOffset);
    ctrl.dragTo(9999);
    expect(ctrl.targetOffset, 0);
    ctrl.endDrag();
    expect(ctrl.dragging, isFalse);

    expect(ctrl.edgeFade(0, fadeExtent: 48), 0);
    expect(ctrl.edgeFade(60, fadeExtent: 48), 1);
    expect(ctrl.edgeFade(190, fadeExtent: 48), 0);
  });

  test('PlatformAnalyticsProvider, Firebase, GameServices, Attribution', () async {
    final event = AnalyticsEvent(name: 'lvl_up', payload: const {'lvl': 2});
    final fb = FirebaseAnalyticsProvider();
    await fb.initialize(userId: 'u1', userProperties: const {'k': 'v'});
    await fb.logEvent(event);
    await fb.setUserId('u2');
    await fb.setUserProperties(const {'a': 'b'});
    await fb.logScreenView('home', screenClass: 'Home');
    await fb.flush();
    await fb.onPause();
    await fb.onResume();
    await fb.close();

    final gs = GameServicesAnalyticsProvider();
    await gs.logAchievementUnlocked('ach_1');
    await gs.logEvent(event);

    final attr = AttributionAnalyticsProvider();
    await attr.logEvent(event);
    await attr.logPurchase('coins_100', 0.99, 'USD', extra: const {'s': 1});
  });

  test('DefaultGameFlow, custom GameFlow and GameFlowSettings copyWith', () {
    const def = DefaultGameFlow();
    expect(def.id, 'main');
    expect(def.isMain, isTrue);
    expect(def.isArcade, isFalse);
    expect(def.settings.countdown, 3);

    const custom = _TestGameFlow();
    expect(custom.id, 'arcade_test');
    expect(custom.isArcade, isTrue);
    expect(custom.isMain, isFalse);
    expect(custom.settings.timeLimit, 30);
    expect(custom.settings.guided, isTrue);
    expect(custom.settings.startLives, 5);
  });

  test('ResponsiveWorldLayout scale, extraHeight, fromTop, fromBottom', () {
    const layout = ResponsiveWorldLayout(
      designSize: ui.Size(400, 600),
      viewport: ui.Rect.fromLTWH(0, 0, 800, 1400),
    );
    expect(layout.scale, 2);
    expect(layout.extraHeight, 200);
    expect(
      layout.fromTop(const ui.Rect.fromLTWH(10, 20, 100, 50), extraHeightShare: 0.5),
      const ui.Rect.fromLTWH(20, 140, 200, 100),
    );
    expect(
      layout.fromBottom(const ui.Rect.fromLTWH(10, 500, 100, 50)),
      const ui.Rect.fromLTWH(20, 1200, 200, 100),
    );
  });

  test('GamepadController deadzones, capture, HapticPattern, NoOpHaptics', () async {
    final input = InputController();
    final ctrl = GamepadController(input: input, haptics: const NoOpHaptics());
    expect(ctrl.getDeadzone(0), 0.2);
    ctrl.setDeadzone(0, 0.35);
    expect(ctrl.getDeadzone(0), 0.35);
    ctrl.removeDeadzone(0);
    expect(ctrl.getDeadzone(0), 0.2);

    int? captured;
    ctrl.captureNextButtonDown = (id) => captured = id;
    ctrl.handleButtonDown(2);
    expect(captured, 2);
    expect(ctrl.captureNextButtonDown, isNull);

    ctrl.handleButtonDown(0);
    ctrl.handleButtonUp(0);
    ctrl.handleAxis(0, 0.8);
    ctrl.handleAxis(0, -0.8);
    ctrl.handleAxis(0, 0.0);

    expect(HapticPattern.sharpClick().steps, isNotEmpty);
    expect(HapticPattern.doubleClick().steps, isNotEmpty);
    expect(HapticPattern.heavyImpact().steps, isNotEmpty);
    expect(HapticPattern.heartbeat().steps, isNotEmpty);

    await ctrl.haptics!.rumble();
    await ctrl.haptics!.playPattern(HapticPattern.sharpClick());
    await ctrl.haptics!.stop();
  });

  test('GamepadManager & GamepadRemapManager connect, events, save/load, dispose', () async {
    SharedPreferences.setMockInitialValues({});
    final input = InputController();
    final mgr = GamepadManager(input: input);

    final events = <String>[];
    mgr.onGamepadConnectedCallback = (i) => events.add('c:$i');
    mgr.onGamepadDisconnectedCallback = (i) => events.add('d:$i');

    expect(mgr.getController(-1), isNull);
    expect(mgr.getHaptics(-1), isNull);
    expect(mgr.getHapticsFor(-1), isNull);
    expect(mgr.isConnected(0), isFalse);
    expect(mgr.connectedCount, 0);

    mgr.onGamepadConnected(index: 0, gamepad: {}, buttonCount: 16, axisCount: 4);
    expect(mgr.isConnected(0), isTrue);
    expect(mgr.connectedCount, 1);
    expect(mgr.getController(0), isNotNull);
    expect(mgr.getHapticsFor(0), anyOf(isNull, isA<GamepadHaptics>()));

    // Reconnecting disconnects first
    mgr.onGamepadConnected(index: 0, gamepad: {}, buttonCount: 16, axisCount: 4);
    mgr.handleButtonDown(0, 0);
    mgr.handleButtonUp(0, 0);
    mgr.handleAxis(0, 0, 0.9);
    mgr.handleAxis(0, 0, 0.0);

    // Out-of-bounds calls are safe no-ops
    mgr.onGamepadConnected(index: 9, gamepad: {}, buttonCount: 1, axisCount: 1);
    mgr.onGamepadDisconnected(9);

    final remap = GamepadRemapManager(
      inputController: input,
      gamepadManager: mgr,
    );
    remap.startKeyboardRebind('jump');
    remap.startGamepadRebind('jump', 0);
    mgr.handleButtonDown(0, 5);
    expect(mgr.getController(0)!.buttonBindings[5], 'jump');

    await remap.saveGamepadBindings(0);
    await remap.saveGamepadBindings(0, storageKey: 'custom_gp');
    expect(await remap.loadGamepadBindings(0), isTrue);
    expect(await remap.loadGamepadBindings(0, storageKey: 'custom_gp'), isTrue);
    expect(await remap.loadGamepadBindings(3), isFalse);

    mgr.dispose();
    expect(mgr.connectedCount, 0);
    expect(events, containsAll(['c:0', 'd:0']));
  });

  test('SharedPreferencesPlayerOptionsStorage & createPlayerOptionsManager', () async {
    SharedPreferences.setMockInitialValues({});
    final manager = await createPlayerOptionsManager();
    expect(manager.options, isNotNull);

    final prefs = await SharedPreferences.getInstance();
    final storage = SharedPreferencesPlayerOptionsStorage(prefs);
    expect(await storage.load(), isNull);

    await storage.save(PlayerOptions());
    expect(await storage.load(), isNotNull);

    await prefs.setString('player_options', 'not-valid-json{{{');
    expect(await storage.load(), isNull);

    await storage.clear();
    expect(await storage.load(), isNull);
  });

  test('panelFrameAtlas slices 9 regions cleanly', () async {
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawRect(
      const ui.Rect.fromLTWH(0, 0, 32, 32),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    final pic = rec.endRecording();
    final img = await pic.toImage(32, 32);
    pic.dispose();

    final full = SpriteAtlas.fromFullImage(img, region: 'full');
    final sliced = panelFrameAtlas(full, 4);
    expect(sliced.regions.keys.length, 9);
    expect(sliced.regions['f00'], const ui.Rect.fromLTRB(0, 0, 4, 4));
    expect(sliced.regions['f22'], const ui.Rect.fromLTRB(28, 28, 32, 32));
    img.dispose();
  });
}
