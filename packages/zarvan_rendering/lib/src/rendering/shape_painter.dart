import 'dart:math' show max;
import 'dart:ui';

import 'shape.dart';

/// Paints [shape] centred on [center] at [scale] (the camera zoom for a
/// world-space shape, `1` for a screen-space one).
///
/// Kept apart from `EngineView` so the geometry is testable on a bare
/// `Canvas` and shared by anything else that needs to draw a `Shape`
/// (e.g. an image capture) without a widget tree.
final Path _scratchDiamondPath = Path();

void paintShape(
  Canvas canvas,
  Shape shape,
  Offset center,
  double scale, {
  Paint? paint,
}) {
  final alpha = shape.alpha.clamp(0.0, 1.0);
  if (alpha <= 0) return;
  final isSymmetric =
      shape.kind == ShapeKind.circle || shape.kind == ShapeKind.ring;
  final rotated = shape.rotation != 0 && !isSymmetric;
  if (rotated) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(shape.rotation);
    canvas.translate(-center.dx, -center.dy);
  }
  final base = Color(shape.colorArgb);
  final color = alpha >= 1.0 ? base : base.withValues(alpha: base.a * alpha);

  final w = shape.width * scale;
  final h = shape.height * scale;
  final stroke = shape.strokeWidth * scale;
  final isRing = shape.kind == ShapeKind.ring;
  final isRibbon = shape.kind == ShapeKind.ribbon;
  final outlined = isRing || isRibbon || stroke > 0;
  final lineWidth = (isRing || isRibbon) ? max(stroke, 1.0) : stroke;

  final p = (paint ?? Paint())
    ..color = color
    ..isAntiAlias = true
    ..style = outlined ? PaintingStyle.stroke : PaintingStyle.fill
    ..strokeWidth = lineWidth;

  if (isRibbon) {
    final pts = shape.points;
    if (pts == null || pts.length < 4) {
      if (rotated) canvas.restore();
      return;
    }
    p
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(center.dx + pts[0] * scale, center.dy + pts[1] * scale);
    final vertCount = pts.length ~/ 2;
    if (vertCount == 2) {
      path.lineTo(center.dx + pts[2] * scale, center.dy + pts[3] * scale);
    } else {
      for (var i = 1; i < vertCount - 1; i++) {
        final px = center.dx + pts[i * 2] * scale;
        final py = center.dy + pts[i * 2 + 1] * scale;
        final nx = center.dx + pts[(i + 1) * 2] * scale;
        final ny = center.dy + pts[(i + 1) * 2 + 1] * scale;
        path.quadraticBezierTo(px, py, (px + nx) * 0.5, (py + ny) * 0.5);
      }
      final last = (vertCount - 1) * 2;
      path.lineTo(
        center.dx + pts[last] * scale,
        center.dy + pts[last + 1] * scale,
      );
    }
    if (shape.isDashed) {
      final dash = shape.dashLength * scale;
      final gap = shape.gapLength * scale;
      for (final metric in path.computeMetrics()) {
        var d = 0.0;
        while (d < metric.length) {
          canvas.drawPath(metric.extractPath(d, d + dash), p);
          d += dash + gap;
        }
      }
    } else {
      canvas.drawPath(path, p);
    }
    if (rotated) canvas.restore();
    return;
  }

  // An outline is centred on the path edge; pull it inwards by half its
  // width so the shape's stated size is its outer bound.
  final inset = outlined ? lineWidth / 2 : 0.0;
  final isDashed = outlined && shape.isDashed;
  if (!isDashed) {
    switch (shape.kind) {
      case ShapeKind.circle:
      case ShapeKind.ring:
        canvas.drawCircle(center, w / 2 - inset, p);
        if (rotated) canvas.restore();
        return;
      case ShapeKind.roundedRect:
        final rect = Rect.fromCenter(
          center: center,
          width: w - 2 * inset,
          height: h - 2 * inset,
        );
        final r = max(0.0, shape.cornerRadius * scale - inset);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)), p);
        if (rotated) canvas.restore();
        return;
      case ShapeKind.diamond:
        final hw = w / 2 - inset;
        final hh = h / 2 - inset;
        _scratchDiamondPath
          ..reset()
          ..moveTo(center.dx, center.dy - hh)
          ..lineTo(center.dx + hw, center.dy)
          ..lineTo(center.dx, center.dy + hh)
          ..lineTo(center.dx - hw, center.dy)
          ..close();
        canvas.drawPath(_scratchDiamondPath, p);
        if (rotated) canvas.restore();
        return;
      case ShapeKind.ribbon:
        return;
      case ShapeKind.polygon:
        final pts = shape.points;
        if (pts == null || pts.length < 6) {
          if (rotated) canvas.restore();
          return;
        }
        final poly = Path()
          ..moveTo(center.dx + pts[0] * scale, center.dy + pts[1] * scale);
        for (var i = 2; i + 1 < pts.length; i += 2) {
          poly.lineTo(center.dx + pts[i] * scale, center.dy + pts[i + 1] * scale);
        }
        poly.close();
        canvas.drawPath(poly, p);
        if (rotated) canvas.restore();
        return;
    }
  }

  final Path path;
  switch (shape.kind) {
    case ShapeKind.circle:
    case ShapeKind.ring:
      path = Path()
        ..addOval(Rect.fromCircle(center: center, radius: w / 2 - inset));
    case ShapeKind.roundedRect:
      final rect = Rect.fromCenter(
        center: center,
        width: w - 2 * inset,
        height: h - 2 * inset,
      );
      final r = max(0.0, shape.cornerRadius * scale - inset);
      path = Path()
        ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
    case ShapeKind.diamond:
      path = Path()
        ..moveTo(center.dx, center.dy - h / 2 + inset)
        ..lineTo(center.dx + w / 2 - inset, center.dy)
        ..lineTo(center.dx, center.dy + h / 2 - inset)
        ..lineTo(center.dx - w / 2 + inset, center.dy)
        ..close();
    case ShapeKind.ribbon:
      return;
    case ShapeKind.polygon:
      final pts = shape.points;
      if (pts == null || pts.length < 6) {
        if (rotated) canvas.restore();
        return;
      }
      path = Path()
        ..moveTo(center.dx + pts[0] * scale, center.dy + pts[1] * scale);
      for (var i = 2; i + 1 < pts.length; i += 2) {
        path.lineTo(center.dx + pts[i] * scale, center.dy + pts[i + 1] * scale);
      }
      path.close();
  }

  final dash = shape.dashLength * scale;
  final gap = shape.gapLength * scale;
  for (final metric in path.computeMetrics()) {
    var d = 0.0;
    while (d < metric.length) {
      canvas.drawPath(metric.extractPath(d, d + dash), p);
      d += dash + gap;
    }
  }
  if (rotated) canvas.restore();
}
