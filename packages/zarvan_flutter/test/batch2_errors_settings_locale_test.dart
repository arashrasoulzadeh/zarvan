import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zarvan_core/zarvan_core.dart' hide LocalizedString;
import 'package:zarvan_flutter/zarvan_flutter.dart';

class _ThrowingReporter extends ErrorReporter {
  @override
  Future<void> init() async {}

  @override
  Future<void> report(CapturedError error) async {
    throw StateError('boom');
  }

  @override
  Future<void> setUserContext({
    String? userId,
    String? email,
    String? username,
    Map<String, dynamic>? data,
  }) async {}

  @override
  Future<void> setTags(Map<String, String> tags) async {}

  @override
  Future<void> clearUserContext() async {}

  @override
  Future<void> flush() async {}

  @override
  Future<void> close() async {}
}

class _CountingReporter extends ErrorReporter {
  int reports = 0;
  int userCalls = 0;
  int tagCalls = 0;
  int clearCalls = 0;
  int flushCalls = 0;
  int closeCalls = 0;

  @override
  Future<void> init() async {}

  @override
  Future<void> report(CapturedError error) async {
    reports++;
  }

  @override
  Future<void> setUserContext({
    String? userId,
    String? email,
    String? username,
    Map<String, dynamic>? data,
  }) async {
    userCalls++;
  }

  @override
  Future<void> setTags(Map<String, String> tags) async {
    tagCalls++;
  }

  @override
  Future<void> clearUserContext() async {
    clearCalls++;
  }

  @override
  Future<void> flush() async {
    flushCalls++;
  }

  @override
  Future<void> close() async {
    closeCalls++;
  }
}

class _FakeRtlHost with RTLWidget {}

class _CustomSettingsMenu extends SettingsMenuScene {
  final List<String> changed = [];

  @override
  String? get title => 'Game Settings';

  @override
  List<SettingsWidgetSpec> get widgets => [
    const SettingsSectionSpec(id: 'sec', label: 'Section'),
    const SettingsToggleSpec(
      id: 'mute',
      label: 'Mute',
      optionKey: 'mute',
      useSwitchStyle: false,
    ),
    const SettingsSliderSpec(
      id: 'vol',
      label: 'Volume',
      optionKey: 'vol',
      min: 0,
      max: 1,
      steps: 4,
    ),
    const SettingsSliderSpec(
      id: 'sens',
      label: 'Sensitivity',
      optionKey: 'sens',
      min: 0,
      max: 10,
    ),
    const SettingsDropdownSpec(
      id: 'quality',
      label: 'Quality',
      optionKey: 'quality',
      options: {'low': 'Low', 'high': 'High'},
      placeholder: 'Pick one',
    ),
    const SettingsListSpec(
      id: 'server',
      label: 'Server',
      optionKey: 'server',
      items: {'eu': 'Europe', 'us': 'Americas'},
    ),
    SettingsKeyBindingSpec(
      id: 'bindFire',
      label: 'Fire',
      actionId: 'fire',
      inputType: InputType.gamepad,
    ),
  ];

  @override
  void onValueChanged(String key, dynamic value) {
    changed.add('$key=$value');
  }
}

class _FakeSceneController extends SceneController {
  int pushed = 0;
  int popped = 0;
  @override
  void pushOverlay(Scene overlay) {
    pushed++;
  }

  @override
  void popOverlay() {
    popped++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('error_reporting.dart', () {
    test('CapturedError toJson/toString and ConsoleErrorReporter all severities', () async {
      final err = CapturedError(
        severity: ErrorSeverity.warning,
        error: 'oops',
        stackTrace: StackTrace.current,
        context: 'ctx',
        extra: {'k': 'v'},
        userId: 'u1',
        sessionId: 's1',
        appVersion: '1.0.0',
        buildNumber: '42',
      );
      final json = err.toJson();
      expect(json['severity'], 'warning');
      expect(json['userId'], 'u1');
      expect(err.toString(), contains('CapturedError(warning)'));

      final console = ConsoleErrorReporter(
        printToConsole: true,
        includeStackTrace: true,
      );
      await console.init();
      for (final s in ErrorSeverity.values) {
        await console.report(
          CapturedError(
            severity: s,
            error: 'msg-$s',
            stackTrace: StackTrace.current,
            context: 'test',
            extra: const {'a': 1},
          ),
        );
      }
      await console.reportError('e', context: 'c');
      await console.reportMessage('m', severity: ErrorSeverity.info);
      await console.setUserContext(userId: 'u1');
      await console.setTags({'env': 'test'});
      await console.clearUserContext();
      await console.flush();
      await console.close();

      final silent = ConsoleErrorReporter(printToConsole: false);
      await silent.init();
      await silent.report(err);
      await silent.setUserContext(userId: 'u2');
      await silent.setTags({'a': 'b'});
      await silent.clearUserContext();
      await silent.close();

      final noop = NoOpErrorReporter();
      await noop.init();
      await noop.report(err);
      await noop.setUserContext(userId: 'u');
      await noop.setTags({'a': 'b'});
      await noop.clearUserContext();
      await noop.flush();
      await noop.close();
    });

    test('ErrorReportingManager lifecycle, Flutter/Dart error hooks, helpers', () async {
      final prevFlutter = FlutterError.onError;
      addTearDown(() => FlutterError.onError = prevFlutter);

      final mgr = ErrorReportingManager.instance;
      final counter = _CountingReporter();
      final throwing = _ThrowingReporter();
      await mgr.initialize(
        reporters: [counter, throwing],
        captureFlutterErrors: true,
        captureDartErrors: true,
        flushInterval: const Duration(hours: 1),
      );
      // Calling initialize twice is a no-op
      await mgr.initialize(reporters: [_CountingReporter()]);

      FlutterError.onError?.call(
        FlutterErrorDetails(exception: StateError('flutter err'), library: 'lib'),
      );
      await mgr.reportError('err1', context: 'ctx1');
      await mgr.reportMessage('msg1', severity: ErrorSeverity.warning);
      await 'ext-err'.reportAsError(context: 'ext');
      await mgr.setUserContext(userId: 'u1', email: 'a@b.c', username: 'u');
      await mgr.setTags({'t': '1'});
      await mgr.clearUserContext();
      await mgr.flush();

      // Overflow pending buffer past 100
      for (var i = 0; i < 105; i++) {
        await mgr.reportMessage('overflow-$i');
      }
      expect(mgr.getPendingErrors().length, lessThanOrEqualTo(100));
      mgr.clearPendingErrors();
      expect(mgr.getPendingErrors(), isEmpty);

      expect(await runWithErrorReporting(() async => 7), 7);
      await expectLater(
        () => runWithErrorReporting<void>(() async => throw StateError('async')),
        throwsStateError,
      );
      expect(runSyncWithErrorReporting(() => 9), 9);
      expect(
        () => runSyncWithErrorReporting<void>(() => throw StateError('sync')),
        throwsStateError,
      );

      await mgr.shutdown();
    });
  });

  group('error_reporting_backends.dart', () {
    test('SentryErrorReporter init/report/error/user/tags/close', () async {
      final bad = SentryErrorReporter(dsn: '');
      await expectLater(bad.init, throwsArgumentError);

      var return500 = false;
      final client = MockClient((req) async {
        expect(req.headers['X-Sentry-Auth'], contains('Sentry sentry_key='));
        if (return500) return http.Response('err', 500);
        return http.Response('{}', 200);
      });
      final sentry = SentryErrorReporter(
        dsn: 'https://publickey123456@sentry.example.com/42',
        environment: 'prod',
        release: '1.0.0',
        debug: true,
        httpClient: client,
      );
      await sentry.init();
      await sentry.setUserContext(userId: 'user-1');
      await sentry.setTags({'stage': 'test'});
      await sentry.report(
        CapturedError(
          severity: ErrorSeverity.error,
          error: 'boom',
          stackTrace: StackTrace.current,
          sessionId: 'sess-1',
          extra: const {
            'tags': {'inner': 'ok'},
          },
        ),
      );
      return500 = true;
      await sentry.report(
        CapturedError(
          severity: ErrorSeverity.fatal,
          error: 'fatal',
          userId: 'override',
        ),
      );
      await sentry.clearUserContext();
      await sentry.flush();
      await sentry.close();
    });

    test('FirebaseCrashlyticsReporter, GooglePlayReporter, CustomHttpReporter, MultiErrorReporter', () async {
      final fb = FirebaseCrashlyticsReporter(debug: true);
      await fb.report(CapturedError(severity: ErrorSeverity.info, error: 'pre'));
      await fb.init();
      await fb.report(CapturedError(severity: ErrorSeverity.error, error: 'post'));
      await fb.setUserContext(userId: 'u');
      await fb.setTags({'k': 'v'});
      await fb.clearUserContext();
      await fb.flush();
      await fb.close();

      final gp = GooglePlayReporter(debug: true);
      await gp.init();
      await gp.report(CapturedError(severity: ErrorSeverity.error, error: 'gp'));
      await gp.setUserContext(userId: 'u');
      await gp.setTags({'k': 'v'});
      await gp.clearUserContext();
      await gp.flush();
      await gp.close();

      var status = 200;
      final client = MockClient((req) async => http.Response('ok', status));
      final custom = CustomHttpReporter(
        endpoint: 'https://errors.example.com/ingest',
        httpClient: client,
        debug: true,
      );
      await custom.init();
      await custom.report(CapturedError(severity: ErrorSeverity.error, error: 'c1'));
      status = 502;
      await custom.report(CapturedError(severity: ErrorSeverity.error, error: 'c2'));
      await custom.setUserContext(userId: 'u');
      await custom.setTags({'k': 'v'});
      await custom.clearUserContext();
      await custom.flush();
      await custom.close();

      final c1 = _CountingReporter();
      final c2 = _CountingReporter();
      final multi = MultiErrorReporter(
        reporters: [_ThrowingReporter(), c1, c2],
        stopOnFirstSuccess: true,
      );
      await multi.init();
      await multi.report(CapturedError(severity: ErrorSeverity.warning, error: 'm'));
      expect(c1.reports, 1);
      expect(c2.reports, 0);
      await multi.setUserContext(userId: 'u');
      await multi.setTags({'k': 'v'});
      await multi.clearUserContext();
      await multi.flush();
      await multi.close();
    });
  });

  group('settings_menu.dart', () {
    test('SettingsMenuScene, SettingsMenuExtension & AccessibilitySettingsMenu', () {
      final world = World(width: 400, height: 300);
      final scenes = _FakeSceneController();

      final options = PlayerOptionsManager(InMemoryPlayerOptionsStorage());
      final menu = _CustomSettingsMenu()..optionsManager = options;
      scenes.pushSettingsMenu(menu);
      expect(scenes.pushed, 1);

      final specs = menu.buttons();
      expect(specs.first.actionId, '__title__');
      expect(specs.last.actionId, '__back__');

      // Exercise every widget type
      menu.onButtonPressed('__title__', scenes);
      menu.onButtonPressed('mute', scenes);
      menu.onButtonPressed('vol', scenes);
      menu.onButtonPressed('sens', scenes);
      menu.onButtonPressed('quality', scenes);
      menu.onButtonPressed('server', scenes);
      menu.onButtonPressed('bindFire', scenes);
      final kb = menu.widgets.whereType<SettingsKeyBindingSpec>().first;
      kb.updateBindingLabel('Space');
      expect(kb.currentBindingLabel, 'Space');
      expect(menu.changed, isNotEmpty);

      // Re-build buttons with populated values
      options.setOption('mute', true);
      options.setOption('vol', 0.5);
      options.setOption('quality', 'high');
      options.setOption('server', 'eu');
      expect(menu.buttons().length, specs.length);

      // Back pops overlay
      menu.onButtonPressed('__back__', scenes);

      // AccessibilitySettingsMenu
      final a11y = AccessibilitySettingsMenu()..optionsManager = options;
      expect(a11y.title, 'Accessibility Settings');
      expect(a11y.buttons(), isNotEmpty);
      for (final key in [
        'masterVolume',
        'musicVolume',
        'sfxVolume',
        'textScale',
        'colorblindMode',
        'highContrast',
      ]) {
        a11y.onValueChanged(key, 1);
      }
    });
  });

  group('localization_flutter.dart', () {
    test('initialize, RTL helpers, style, formatting, extensions & mixin', () async {
      await LocalizationFlutter.initialize(
        supportedLocales: const ['en', 'fa'],
        initialLocale: 'fa',
      );
      expect(LocalizationFlutter.currentLocale, 'fa');
      expect(LocalizationFlutter.availableLocales, isNotEmpty);
      expect(LocalizationFlutter.isRTL, isTrue);
      expect(LocalizationFlutter.textDirection, ui.TextDirection.rtl);
      expect(LocalizationFlutter.textDirectionFor('fa'), ui.TextDirection.rtl);
      expect(LocalizationFlutter.textDirectionFor('en'), ui.TextDirection.ltr);
      expect(
        LocalizationFlutter.rtlAwareAlign(ui.TextAlign.left),
        ui.TextAlign.right,
      );
      expect(
        LocalizationFlutter.rtlAwareAlign(ui.TextAlign.right),
        ui.TextAlign.left,
      );
      expect(
        LocalizationFlutter.rtlAwareAlign(ui.TextAlign.start),
        ui.TextAlign.end,
      );
      expect(
        LocalizationFlutter.rtlAwareAlign(ui.TextAlign.end),
        ui.TextAlign.start,
      );
      expect(
        LocalizationFlutter.rtlAwareAlign(ui.TextAlign.center),
        ui.TextAlign.center,
      );

      final host = _FakeRtlHost();
      expect(host.isRTL, isTrue);
      expect(host.textDirection, ui.TextDirection.rtl);
      expect(host.textDirectionForCurrentLocale, ui.TextDirection.rtl);
      expect(host.rtlAwareAlign(ui.TextAlign.left), ui.TextAlign.right);
      expect(
        (Object()).rtlAwareAlign(ui.TextAlign.right),
        ui.TextAlign.left,
      );
      expect(
        (Object()).rtlAwareAlign(ui.TextAlign.start),
        ui.TextAlign.end,
      );
      expect(
        (Object()).rtlAwareAlign(ui.TextAlign.end),
        ui.TextAlign.start,
      );
      expect(
        (Object()).rtlAwareAlign(ui.TextAlign.center),
        ui.TextAlign.center,
      );

      final style = LocalizationFlutter.localeTextStyle(fontSize: 20);
      expect(style, isNotNull);
      expect(LocalizationFlutter.formatNumber(12.345, fractionDigits: 2), '12.35');
      expect(
        LocalizationFlutter.formatDate(DateTime(2026, 1, 2)),
        '2026-01-02',
      );
      expect(LocalizationFlutter.formatCurrency(9.5), '9.50');
      expect(LocalizationFlutter.pluralCategory(0), 'zero');
      expect(LocalizationFlutter.pluralCategory(1), 'one');
      expect(LocalizationFlutter.pluralCategory(2), 'two');
      expect(LocalizationFlutter.pluralCategory(5), 'other');
      expect(LocalizationFlutter.tr('missing_key'), isA<String>());
      expect(LocalizationFlutter.trPlural('missing_key', 2), isA<String>());
      expect(LocalizationFlutter.tr('missing_key'), isA<String>());
      expect(LocalizationFlutter.trPlural('missing_key', 1), isA<String>());

      LocalizationFlutter.setLocale('en');
      expect(LocalizationFlutter.isRTL, isFalse);
      expect(
        LocalizationFlutter.rtlAwareAlign(ui.TextAlign.left),
        ui.TextAlign.left,
      );
    });
  });
}
