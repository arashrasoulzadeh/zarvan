import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  test('Light2D directional/specular/penumbra and LightOccluder2D serialize', () {
    final light = Light2D(
      kind: LightKind.directional,
      directionX: -0.6,
      directionY: 0.8,
      specularIntensity: 0.75,
      specularAtlasId: 'spec_hero',
      penumbraWidth: 12.0,
    );
    final restored = Light2D.fromJson(light.toJson());
    expect(restored.kind, LightKind.directional);
    expect(restored.directionX, closeTo(-0.6, 1e-6));
    expect(restored.directionY, closeTo(0.8, 1e-6));
    expect(restored.specularIntensity, closeTo(0.75, 1e-6));
    expect(restored.specularAtlasId, 'spec_hero');
    expect(restored.penumbraWidth, closeTo(12.0, 1e-6));

    final occluder = LightOccluder2D(
      vertices: const [(0, 0), (10, 0), (10, 20)],
    );
    final segments = occluder.toWorldSegments(100, 50);
    expect(segments, hasLength(3));
    expect(segments[0], (100.0, 50.0, 110.0, 50.0));
    expect(segments[2], (110.0, 70.0, 100.0, 50.0));

    final occluderCopy = LightOccluder2D.fromJson(occluder.toJson());
    expect(occluderCopy.vertices, hasLength(3));
    expect(occluderCopy.enabled, isTrue);

    final cached1 = occluder.toWorldSegments(100, 50);
    final cached2 = occluder.toWorldSegments(100, 50);
    expect(identical(cached1, cached2), isTrue);
    final moved = occluder.toWorldSegments(120, 50);
    expect(moved[0], (120.0, 50.0, 130.0, 50.0));
  });

  test('SpriteMaterial serializes and resolves blendMode', () {
    final mat = SpriteMaterial(
      shaderAssetId: 'shaders/outline.frag',
      uniforms: [1.0, 0.5, 0.25],
      specularAtlasId: 'spec_metal',
      blendModeName: 'plus',
    );
    final copy = SpriteMaterial.fromJson(mat.toJson());
    expect(copy.shaderAssetId, 'shaders/outline.frag');
    expect(copy.uniforms, [1.0, 0.5, 0.25]);
    expect(copy.specularAtlasId, 'spec_metal');
    expect(copy.blendMode, ui.BlendMode.plus);
    expect(copy.enabled, isTrue);
  });
}
