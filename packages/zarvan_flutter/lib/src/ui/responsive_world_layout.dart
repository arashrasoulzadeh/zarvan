import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

/// Maps rectangles authored in a design canvas onto a wider or taller world.
///
/// The layout scales by width and exposes surplus vertical space so screens
/// can keep content attached to the top, centre, or bottom without stretching.
class ResponsiveWorldLayout {
  /// Creates a layout from a logical [designSize] and the actual [viewport].
  const ResponsiveWorldLayout({required this.designSize, required this.viewport});

  /// Size used when the source rectangles were authored.
  final Size designSize;

  /// World-space area receiving the layout.
  final Rect viewport;

  /// Uniform scale that keeps the authored width aligned to the viewport.
  double get scale => viewport.width / designSize.width;

  /// Extra vertical space after scaling, clamped to zero for shorter screens.
  double get extraHeight =>
      math.max(0, viewport.height - designSize.height * scale);

  /// Scales [rect] from the top edge and distributes extra height by share.
  Rect fromTop(Rect rect, {double extraHeightShare = 0}) => Rect.fromLTWH(
    viewport.left + rect.left * scale,
    viewport.top + rect.top * scale + extraHeight * extraHeightShare,
    rect.width * scale,
    rect.height * scale,
  );

  /// Scales [rect] while keeping its top edge the same distance from bottom.
  Rect fromBottom(Rect rect, {double? canvasHeight}) {
    final bottom = canvasHeight ?? designSize.height;
    return Rect.fromLTWH(
      viewport.left + rect.left * scale,
      viewport.bottom - (bottom - rect.top) * scale,
      rect.width * scale,
      rect.height * scale,
    );
  }
}
