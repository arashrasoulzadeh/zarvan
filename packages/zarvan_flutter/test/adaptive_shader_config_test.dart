import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  group('GameConfig adaptive shader resolution', () {
    test('defaults preserve full fixed shader resolution', () {
      const config = GameConfig(worldWidth: 800, worldHeight: 600);
      expect(config.adaptiveShaderResolution, isFalse);
      expect(config.adaptiveShaderMinScale, 0.65);
    });

    test('round-trips through JSON', () {
      const config = GameConfig(
        worldWidth: 1280,
        worldHeight: 720,
        adaptiveShaderResolution: true,
        adaptiveShaderMinScale: 0.72,
      );
      final restored = GameConfig.fromJson(config.toJson());
      expect(restored.adaptiveShaderResolution, isTrue);
      expect(restored.adaptiveShaderMinScale, closeTo(0.72, 1e-9));
    });

    test('fromJson handles missing legacy fields safely', () {
      final restored = GameConfig.fromJson({
        'worldWidth': 800,
        'worldHeight': 600,
      });
      expect(restored.adaptiveShaderResolution, isFalse);
      expect(restored.adaptiveShaderMinScale, 0.65);
    });
  });
}
