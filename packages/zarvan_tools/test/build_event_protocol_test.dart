import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';

class _Handler implements PipelineStepHandler {
  @override
  String get type => 'test';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    context.log('working');
    return const StepResult();
  }
}

void main() {
  test('versioned event round trip retains correlation and artifact metadata', () {
    final event = PipelineEvent(
      kind: PipelineEventKind.artifactPublished,
      timestamp: DateTime.utc(2026, 12, 1),
      stepId: 'package',
      artifactPath: 'build/game.zip',
      artifactSize: 10,
      artifactSha256: 'a' * 64,
      artifactKind: PipelineArtifactKind.file,
    ).withRunId('run-1').withSequence(3).withOverallProgress(0.5);
    final json = event.toJson();
    expect(json['version'], 1);
    expect(json['sequence'], 3);
    final decoded = PipelineEvent.fromJson(
      jsonDecode(jsonEncode(json)) as Map<String, Object?>,
    );
    expect(decoded.toJson(), json);
    expect(decoded.artifactReference!.toJson(), {
      'runId': 'run-1',
      'stepId': 'package',
      'path': 'build/game.zip',
      'size': 10,
      'sha256': 'a' * 64,
      'kind': 'file',
    });
  });

  test('legacy events are readable and unknown fields are ignored', () {
    final legacy = PipelineEvent.fromJson({
      'kind': 'stepLog',
      'timestamp': '2026-12-01T00:00:00.000Z',
      'runId': 'old',
      'stepId': 'build',
      'message': 'output',
      'stream': 'stdout',
      'futureField': 'ignored',
    });
    expect(legacy.sequence, isNull);
    expect(legacy.artifactReference, isNull);
    expect(legacy.stream, PipelineLogStream.stdout);
    expect(legacy.toJson()['version'], 1);
    expect(legacy.toJson().containsKey('futureField'), isFalse);
  });

  test('invalid versions and malformed known fields are rejected', () {
    final base = <String, Object?>{
      'kind': 'stepStarted',
      'timestamp': '2026-12-01T00:00:00Z',
    };
    for (final invalid in <Map<String, Object?>>[
      {'version': 2},
      {'version': '1'},
      {'kind': 'unknown'},
      {'timestamp': 'invalid'},
      {'sequence': 0},
      {'sequence': '1'},
      {'progress': 1.5},
      {'overallProgress': double.nan},
      {'artifactSize': -1},
      {'artifactKind': 'unknown'},
      {'stream': 'unknown'},
      {'runId': 7},
    ]) {
      expect(() => PipelineEvent.fromJson({...base, ...invalid}),
          throwsFormatException);
    }
  });

  test('runner persists ordered events and typed artifact references', () async {
    final directory = Directory.systemTemp.createTempSync('zarvan_events_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/game.bin')..writeAsStringSync('game');
    Directory('${directory.path}/tree').createSync();
    File('${directory.path}/tree/data.txt').writeAsStringSync('tree');
    final events = <PipelineEvent>[];
    final result = await PipelineRunner(
      projectDirectory: directory.path,
      handlers: [_Handler()],
      eventLogFile: 'events.jsonl',
    ).run(
      PipelineConfig(steps: [
        PipelineStepConfig(id: 'a', uses: 'test', outputs: ['game.bin', 'tree']),
        PipelineStepConfig(id: 'b', uses: 'test'),
      ]),
      runId: 'ordered',
      onEvent: events.add,
    );
    expect(result.succeeded, isTrue);
    expect(events.map((event) => event.sequence),
        List.generate(events.length, (index) => index + 1));
    expect(events.every((event) => event.runId == 'ordered'), isTrue);
    final persisted = File('${directory.path}/events.jsonl').readAsLinesSync()
        .map((line) => PipelineEvent.fromJson(
            jsonDecode(line) as Map<String, Object?>)).toList();
    expect(persisted.map((event) => event.toJson()),
        events.map((event) => event.toJson()));
    final artifacts = events.map((event) => event.artifactReference)
        .whereType<PipelineArtifactReference>().toList();
    expect(artifacts.map((artifact) => artifact.kind),
        [PipelineArtifactKind.file, PipelineArtifactKind.directory]);
    expect(artifacts.first.sha256, sha256.convert(file.readAsBytesSync()).toString());
    expect(artifacts.map((artifact) => artifact.size), [4, 4]);
  });
}
