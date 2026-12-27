import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  test('SubViewport renders offscreen image and disposes cleanly', () async {
    final vp = SubViewport(width: 32, height: 16);
    final img = await vp.render((canvas, size) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFFF0000),
      );
    });
    expect(img.width, 32);
    expect(img.height, 16);
    expect(vp.image, same(img));
    vp.dispose();
    expect(vp.image, isNull);
  });

  test('CanvasGroup composites children in a single layer', () async {
    final vp = SubViewport(width: 16, height: 16);
    final img = await vp.render((canvas, size) {
      const CanvasGroup(opacity: 0.5).paint(canvas, Offset.zero & size, (c) {
        c.drawRect(
          Offset.zero & size,
          Paint()..color = const Color(0xFF00FF00),
        );
      });
    });
    expect(img.width, 16);
    vp.dispose();
  });

  test('ClipShape round-trips polygon, targetEntityId, and maskTextureAssetId', () {
    final clip = ClipShape(
      mode: ClipShapeMode.cutout,
      polygon: const [(-10, -10), (10, -10), (0, 10)],
      targetEntityId: 42,
      maskTextureAssetId: 'mask_star',
    );
    final restored = ClipShape.fromJson(clip.toJson());
    expect(restored.mode, ClipShapeMode.cutout);
    expect(restored.polygon, hasLength(3));
    expect(restored.targetEntityId, 42);
    expect(restored.maskTextureAssetId, 'mask_star');
  });

  test('Camera.visibleWorldBounds and clampTo account for rotation', () {
    final cam = Camera(x: 500, y: 500, zoom: 1.0, rotation: math.pi / 4);
    const viewport = Size(200, 100);
    final bounds = cam.visibleWorldBounds(viewport);
    expect(bounds.width, greaterThan(200));
    expect(bounds.height, greaterThan(100));

    cam.x = 0;
    cam.y = 0;
    cam.clampTo(const Rect.fromLTWH(0, 0, 1000, 1000), viewport);
    expect(cam.x, greaterThan(100));
    expect(cam.y, greaterThan(50));
  });
}
