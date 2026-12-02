import 'package:test/test.dart';
import 'package:zarvan_build/zarvan_build.dart';

void main() {
  group('PipelineConfig.fromYaml', () {
    test('parses version, concurrency, failure policy and step settings', () {
      final config = PipelineConfig.fromYaml('''
version: 1
pipeline:
  maxParallel: 3
  onFailure: continue
  steps:
    compile:
      uses: command
      needs: [prepare]
      inputs: [assets]
      outputs: [build/game.bin]
      with:
        command: dart
        args: [--version]
      onFailure: stop
    prepare:
      uses: command
      with:
        command: dart
        args: [--version]
''');

      expect(config.version, 1);
      expect(config.maxParallel, 3);
      expect(config.onFailure, FailurePolicy.continueOnError);
      final compile = config.steps.first;
      expect(compile.id, 'compile');
      expect(compile.needs, ['prepare']);
      expect(compile.inputs, ['assets']);
      expect(compile.outputs, ['build/game.bin']);
      expect(compile.options['command'], 'dart');
      expect(compile.onFailure, FailurePolicy.stop);
    });

    test('rejects unsupported versions and malformed failure policies', () {
      expect(
        () => PipelineConfig.fromYaml('''
version: 2
pipeline: {steps: {}}
'''),
        throwsFormatException,
      );
      expect(
        () => PipelineConfig.fromYaml('''
pipeline:
  onFailure: retry
  steps: {}
'''),
        throwsFormatException,
      );
    });
  });
}
