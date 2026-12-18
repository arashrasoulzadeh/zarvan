import 'dart:math' as math;
import 'dart:ui' show TextDirection;

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

/// Measures text and finds a font size that fits a fixed world-space box.
///
/// Games can use this for changing labels, prices, and localized copy whose
/// length varies. It uses Flutter's font metrics, respects text direction and
/// can either keep text on one line or fit wrapped text to both dimensions.
class WorldTextFitter {
  const WorldTextFitter({
    required this.width,
    required this.height,
    required this.fontSize,
    required this.rtl,
    this.fontFamily,
    this.wrap = false,
  });

  final double width;
  final double height;
  final double fontSize;
  final bool rtl;
  final String? fontFamily;
  final bool wrap;

  /// Replaces whitespace controls with spaces for a single-line label.
  static String singleLine(String label) =>
      label.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();

  /// Returns the largest readable size at or below [fontSize] that fits.
  double fit(String label) {
    final value = wrap ? label.trim() : singleLine(label);
    if (value.isEmpty) return fontSize;

    // Leave room for the drop shadow and rounding at fractional camera zoom.
    final availableW = math.max(1.0, width - 2);
    final availableH = math.max(1.0, height - 2);
    var size = fontSize;
    final painter = TextPainter(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      maxLines: wrap ? null : 1,
    );
    try {
      if (wrap) {
        bool fits(double candidate) {
          painter.text = TextSpan(
            text: value,
            style: TextStyle(fontSize: candidate, fontFamily: fontFamily),
          );
          painter.layout(maxWidth: availableW);
          return painter.height <= availableH;
        }

        if (fits(fontSize)) return fontSize;
        var low = 1.0;
        var high = fontSize;
        for (var attempt = 0; attempt < 8; attempt++) {
          final middle = (low + high) / 2;
          if (fits(middle)) {
            low = middle;
          } else {
            high = middle;
          }
        }
        return low;
      }

      // Font metrics are not perfectly linear at very small sizes. Recheck
      // the result rather than assuming a character count or average width.
      for (var attempt = 0; attempt < 6; attempt++) {
        painter.text = TextSpan(
          text: value,
          style: TextStyle(fontSize: size, fontFamily: fontFamily),
        );
        painter.layout();
        final factor = math.min(
          availableW / math.max(1.0, painter.width),
          availableH / math.max(1.0, painter.height),
        );
        if (factor >= 1.0) break;
        size = math.max(1.0, size * factor * 0.97);
      }
      return size;
    } finally {
      painter.dispose();
    }
  }
}
