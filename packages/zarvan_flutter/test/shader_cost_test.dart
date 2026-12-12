import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/shader_cost.dart';

void main() {
  test('nested loops multiply the cost of the calls inside them', () {
    final c = analyzeShader('''
void main() {
  float a = sin(1.0);
  for (int i = 0; i < 4; i++) {
    for (int j = 0; j <= 2; j++) {
      a += cos(float(j)) + texture(uImg, p).r;
    }
  }
}
''');
    expect(c.loops, 2);
    expect(c.maxLoopDepth, 2);
    expect(c.worstCaseIterations, 12);
    expect(c.transcendentals, 2);
    expect(c.weightedTranscendentals, 1 + 12);
    expect(c.weightedTextureReads, 12);
    expect(c.score, 13 + 4 * 12);
  });

  test('comments do not count and straight-line code costs one pass', () {
    final c = analyzeShader(
      '// sin(x) pow(x, 2.0)\nvoid main() { x = sqrt(y); }',
    );
    expect(c.transcendentals, 1);
    expect(c.weightedTranscendentals, 1);
    expect(c.loops, 0);
  });

  test('multiple calls, split braces, block comments and non-unit loops', () {
    final c = analyzeShader('''
void main() {
  /* sin(x); texture(p); */
  for (int i = 0; i < 5; i += 2)
  {
    texture(a, b); texture2D(a, b);
    for (int j = 0; j < 1; j++) { sin(x); }
    for (int k = 0; k < 0; k++) { cos(x); }
  }
  sqrt(x);
}
''');
    expect(c.textureReads, 2);
    expect(c.weightedTextureReads, 6);
    expect(c.weightedTranscendentals, 4);
    expect(c.maxLoopDepth, 2);
    expect(c.unsupportedLoops, 0);
  });

  test('dynamic loops are flagged rather than silently treated as known', () {
    expect(analyzeShader('for (int i = 0; i < n; i++) { sin(x); }').unsupportedLoops, 1);
  });

  test('every shipped shader can be analysed', () {
    final files = Directory(
      '../zarvan_rendering/shaders',
    ).listSync().whereType<File>().where((f) => f.path.endsWith('.frag'));
    expect(files, isNotEmpty);
    for (final f in files) {
      expect(
        analyzeShader(f.readAsStringSync()).lines,
        greaterThan(1),
        reason: f.path,
      );
    }
  });
}
