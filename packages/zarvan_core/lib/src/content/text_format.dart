import 'dart:math' as math;

const _persianDigits = '۰۱۲۳۴۵۶۷۸۹';

/// Rewrites ASCII digits in [text] as Persian digits when [persian] is true;
/// everything else (operators, letters, punctuation) is left untouched.
String localizeDigits(String text, {bool persian = true}) {
  if (!persian) return text;
  return text.replaceAllMapped(
    RegExp(r'\d'),
    (m) => _persianDigits[int.parse(m.group(0)!)],
  );
}

/// Formats an integer percentage with proper BiDi isolation for RTL/LTR.
String formatPercent(int value, {bool persian = true}) =>
    persian ? '\u200F${localizeDigits('$value')}٪\u200F' : '$value%';

/// Computes a font size that keeps [length] characters comfortably inside a
/// circle of [radius].
double fitFontSize(int length, double radius, {double fill = 2.4}) =>
    math.min(radius * 0.95, radius * fill / math.max(2, length));
