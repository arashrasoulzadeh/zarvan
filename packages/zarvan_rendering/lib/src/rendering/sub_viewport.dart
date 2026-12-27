import 'dart:ui' as ui;

/// Offscreen render-to-texture target backed by a [ui.PictureRecorder].
///
/// Use [render] to execute arbitrary 2D drawing commands into an offscreen
/// surface and obtain a [ui.Image] (caller is responsible for disposing it).
class SubViewport {
  SubViewport({required this.width, required this.height})
    : assert(width > 0 && height > 0);

  /// Output texture width in pixels.
  final int width;

  /// Output texture height in pixels.
  final int height;

  ui.Image? _lastImage;

  /// Most recently rendered offscreen image, or `null` before first render.
  ui.Image? get image => _lastImage;

  /// Executes [painter] into an offscreen canvas of size `[width] x [height]`,
  /// rasterizes the result into a [ui.Image], disposes any previous image, and
  /// returns the new texture.
  Future<ui.Image> render(
    void Function(ui.Canvas canvas, ui.Size size) painter,
  ) async {
    final recorder = ui.PictureRecorder();
    final size = ui.Size(width.toDouble(), height.toDouble());
    final canvas = ui.Canvas(recorder, ui.Offset.zero & size);
    painter(canvas, size);
    final picture = recorder.endRecording();
    try {
      final img = await picture.toImage(width, height);
      _lastImage?.dispose();
      _lastImage = img;
      return img;
    } finally {
      picture.dispose();
    }
  }

  /// Disposes the cached offscreen image.
  void dispose() {
    _lastImage?.dispose();
    _lastImage = null;
  }
}

/// Grouped compositing layer that applies [opacity], optional [colorFilter],
/// and optional [imageFilter] once across all draw calls in [painter] using
/// `Canvas.saveLayer`.
class CanvasGroup {
  const CanvasGroup({
    this.opacity = 1.0,
    this.colorFilter,
    this.imageFilter,
  });

  /// Group alpha multiplier in `[0.0, 1.0]`.
  final double opacity;

  /// Optional color filter applied once over the composited group.
  final ui.ColorFilter? colorFilter;

  /// Optional image filter (blur/shader) applied once over the composited group.
  final ui.ImageFilter? imageFilter;

  /// Draws [painter] inside a single composited layer within [bounds].
  void paint(
    ui.Canvas canvas,
    ui.Rect bounds,
    void Function(ui.Canvas canvas) painter,
  ) {
    final alpha = (opacity.clamp(0.0, 1.0) * 255).round();
    if (alpha <= 0) return;
    final paint = ui.Paint()
      ..color = ui.Color.fromARGB(alpha, 255, 255, 255)
      ..colorFilter = colorFilter
      ..imageFilter = imageFilter;
    canvas.saveLayer(bounds, paint);
    try {
      painter(canvas);
    } finally {
      canvas.restore();
    }
  }
}
