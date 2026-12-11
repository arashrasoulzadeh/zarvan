import 'dart:convert';

import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';

class _Handler implements PipelineStepHandler {
  const _Handler(this.type);

  @override
  final String type;

  @override
  Future<StepResult> run(PipelineStepContext context) async =>
      throw StateError('Capability reporting must not execute a handler.');
}

void main() {
  test('executor capability report describes actual registered handlers', () {
    final runner = PipelineRunner(
      handlers: const [_Handler('z'), CommandStepHandler(), _Handler('a')],
    );
    final capabilities = runner.capabilities;
    expect(capabilities.stepTypes, ['a', 'command', 'z']);
    expect(capabilities.supportsStepType('command'), isTrue);
    expect(capabilities.supportsStepType('unknown'), isFalse);
    expect(() => capabilities.stepTypes.add('unknown'), throwsUnsupportedError);
    final report = jsonDecode(jsonEncode(capabilities.toJson()))
        as Map<String, dynamic>;
    expect(report['version'], 1);
    expect(report['executor'], 'local');
    expect(report['pipelineConfigVersions'], [1]);
    expect(report['stepTypes'], ['a', 'command', 'z']);
    final features = report['features'] as Map<String, dynamic>;
    expect(features['cancellation'], 'cooperative');
    expect(features['timeouts'], 'cooperative-per-attempt');
    expect(features['resourceLocks'], 'run');
    expect(features['retries'], isTrue);
    expect(features['cacheEnabled'], isFalse);
    expect(features['eventPersistenceEnabled'], isFalse);
  });

  test('capabilities distinguish configured cache and event persistence', () {
    final capabilities = PipelineRunner(
      handlers: const [CommandStepHandler()],
      cache: FilePipelineCache(projectDirectory: '.'),
      eventLogFile: 'runs.jsonl',
    ).capabilities;
    expect(capabilities.cacheEnabled, isTrue);
    expect(capabilities.eventPersistenceEnabled, isTrue);
    expect(capabilities.toJson()['features'], containsPair('cacheEnabled', true));
    expect(capabilities.toJson()['features'],
        containsPair('eventPersistenceEnabled', true));
  });
}
