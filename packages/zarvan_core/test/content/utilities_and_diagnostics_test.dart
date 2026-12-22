import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  group('calendar_dates', () {
    test('dayKey formats YYYY-MM-DD with zero padding', () {
      expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
      expect(dayKey(DateTime(2026, 12, 22)), '2026-12-22');
    });

    test('parseDayKey parses valid keys and rejects invalid ones', () {
      final parsed = parseDayKey('2026-12-22');
      expect(parsed, DateTime.utc(2026, 12, 22));
      expect(parseDayKey(null), isNull);
      expect(parseDayKey('2026/12/22'), isNull);
      expect(parseDayKey('not-a-date'), isNull);
    });

    test('daysBetween counts whole calendar days', () {
      expect(daysBetween(DateTime(2026, 12, 20), DateTime(2026, 12, 22)), 2);
      expect(daysBetween(DateTime(2026, 12, 22), DateTime(2026, 12, 20)), -2);
    });

    test('jalaliDayKey converts Gregorian dates to Solar Hijri', () {
      expect(jalaliDayKey(DateTime(2026, 3, 21)), '1405/01/01');
      expect(jalaliDayKey(DateTime(2026, 12, 22)), '1405/10/01');
    });
  });

  group('text_format', () {
    test('localizeDigits converts ASCII digits to Persian when requested', () {
      expect(localizeDigits('Wave 102', persian: true), 'Wave ۱۰۲');
      expect(localizeDigits('Wave 102', persian: false), 'Wave 102');
    });

    test('formatPercent isolates Persian percent sign for BiDi', () {
      expect(formatPercent(75, persian: true), '\u200F۷۵٪\u200F');
      expect(formatPercent(75, persian: false), '75%');
    });

    test('fitFontSize shrinks for longer strings inside a circle', () {
      final shortSize = fitFontSize(2, 40);
      final longSize = fitFontSize(10, 40);
      expect(shortSize, greaterThan(longSize));
      expect(longSize, greaterThan(0));
    });
  });

  group('diagnostics', () {
    test('PerformanceDiagnostics records valid frames and resets', () {
      final d = PerformanceDiagnostics();
      expect(d.averageFps, 0);
      d.record(double.nan);
      d.record(-1);
      d.record(0.02);
      d.record(0.04);
      expect(d.frames, 2);
      expect(d.worstFrameTime, 0.04);
      expect(d.averageFrameTimeMs, closeTo(30, 0.01));
      expect(d.snapshot['frames'], 2);
      d.reset();
      expect(d.frames, 0);
      expect(d.averageFps, 0);
    });

    test('AudioDiagnostics tracks lifecycle counters', () {
      final a = AudioDiagnostics(sfxAssets: {'click', 'coin'});
      expect(a.hasAssets, isTrue);
      a.playbackRequests = 3;
      a.lastSound = 'coin';
      expect(a.snapshot['sfxAssets'], 2);
      expect(a.snapshot['playbackRequests'], 3);
      expect(a.snapshot['lastSound'], 'coin');
    });
  });
}
