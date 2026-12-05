import 'dart:ui' as ui;

/// How source pixels are fitted into an image-card viewport.
enum CardImageFit { cover, contain }

/// Reusable rendering options for a masked, fixed-size image card.
class ImageCardArtworkStyle {
  /// Creates image-card options. Use a non-zero [bottomOverlayFraction] to
  /// pre-render a frosted caption band into the output image.
  const ImageCardArtworkStyle({
    this.fit = CardImageFit.cover,
    this.cornerRadius = 0,
    this.backgroundColor = const ui.Color(0x00000000),
    this.bottomOverlayFraction = 0,
    this.bottomBlurSigma = 0,
    this.bottomOverlayColors = const [
      ui.Color(0x00180B2C),
      ui.Color(0xB51B0D34),
      ui.Color(0xE61A0B2E),
    ],
    this.bottomOverlayStops = const [0, .38, 1],
  });

  /// Crop outside pixels to fill the card, or preserve the whole image.
  final CardImageFit fit;

  /// Rounded mask radius in output pixels.
  final double cornerRadius;

  /// Fill behind a contained image and any transparent source pixels.
  final ui.Color backgroundColor;

  /// Fraction of card height covered by the bottom caption treatment.
  final double bottomOverlayFraction;

  /// Blur radius for the caption treatment in output pixels.
  final double bottomBlurSigma;

  /// Top-to-bottom tint colors for the caption treatment.
  final List<ui.Color> bottomOverlayColors;

  /// Stops corresponding to [bottomOverlayColors].
  final List<double> bottomOverlayStops;
}

/// Crops or contains [source] into a rounded, fixed-size image card.
///
/// The returned image is a new raster and must be disposed by its caller. A
/// bottom overlay is baked into that raster once, avoiding a live blur effect
/// on every rendered frame. [sourceRect] can select a region such as one half
/// of a source sheet before fitting.
Future<ui.Image> composeImageCardArtwork({
  required ui.Image source,
  required ui.Size size,
  ui.Rect? sourceRect,
  ui.ColorFilter? colorFilter,
  ImageCardArtworkStyle style = const ImageCardArtworkStyle(),
}) async {
  if (size.width <= 0 || size.height <= 0) {
    throw ArgumentError.value(
      size,
      'size',
      'Both dimensions must be positive.',
    );
  }
  if (style.cornerRadius < 0 ||
      style.bottomBlurSigma < 0 ||
      style.bottomOverlayFraction < 0 ||
      style.bottomOverlayFraction > 1) {
    throw ArgumentError(
      'Image-card radii and overlay values are out of range.',
    );
  }
  if (style.bottomOverlayColors.length < 2 ||
      style.bottomOverlayColors.length != style.bottomOverlayStops.length) {
    throw ArgumentError('Overlay colors and stops must have matching lengths.');
  }

  final bounds = ui.Rect.fromLTWH(
    0,
    0,
    source.width.toDouble(),
    source.height.toDouble(),
  );
  final selectedSource = (sourceRect ?? bounds).intersect(bounds);
  if (selectedSource.isEmpty) {
    throw ArgumentError.value(
      sourceRect,
      'sourceRect',
      'Must overlap the image.',
    );
  }

  final output = ui.Rect.fromLTWH(0, 0, size.width, size.height);
  final fitted = _fitRects(selectedSource, output, style.fit);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final mask = ui.RRect.fromRectAndRadius(
    output,
    ui.Radius.circular(
      style.cornerRadius.clamp(0, size.shortestSide / 2).toDouble(),
    ),
  );
  canvas.clipRRect(mask, doAntiAlias: true);

  void drawContents() {
    canvas.drawRect(output, ui.Paint()..color = style.backgroundColor);
    canvas.drawImageRect(
      source,
      fitted.source,
      fitted.target,
      ui.Paint()
        ..filterQuality = ui.FilterQuality.high
        ..colorFilter = colorFilter,
    );
  }

  drawContents();
  if (style.bottomOverlayFraction > 0) {
    final glassTop =
        output.bottom - output.height * style.bottomOverlayFraction;
    final glass = ui.Rect.fromLTRB(
      output.left,
      glassTop,
      output.right,
      output.bottom,
    );
    if (style.bottomBlurSigma > 0) {
      canvas.save();
      canvas.clipRect(glass);
      canvas.saveLayer(
        null,
        ui.Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: style.bottomBlurSigma,
            sigmaY: style.bottomBlurSigma,
          ),
      );
      drawContents();
      canvas.restore();
      canvas.restore();
    }
    canvas.drawRect(
      glass,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          glass.topCenter,
          glass.bottomCenter,
          style.bottomOverlayColors,
          style.bottomOverlayStops,
        ),
    );
  }

  final picture = recorder.endRecording();
  try {
    return await picture.toImage(size.width.ceil(), size.height.ceil());
  } finally {
    picture.dispose();
  }
}

({ui.Rect source, ui.Rect target}) _fitRects(
  ui.Rect source,
  ui.Rect output,
  CardImageFit fit,
) {
  if (fit == CardImageFit.contain) {
    final scale = (output.width / source.width)
        .clamp(0, output.height / source.height)
        .toDouble();
    final target = ui.Rect.fromCenter(
      center: output.center,
      width: source.width * scale,
      height: source.height * scale,
    );
    return (source: source, target: target);
  }

  final sourceRatio = source.width / source.height;
  final outputRatio = output.width / output.height;
  if (sourceRatio > outputRatio) {
    final width = source.height * outputRatio;
    final cropped = ui.Rect.fromLTWH(
      source.center.dx - width / 2,
      source.top,
      width,
      source.height,
    );
    return (source: cropped, target: output);
  }
  final height = source.width / outputRatio;
  final cropped = ui.Rect.fromLTWH(
    source.left,
    source.center.dy - height / 2,
    source.width,
    height,
  );
  return (source: cropped, target: output);
}
