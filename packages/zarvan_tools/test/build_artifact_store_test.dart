import 'dart:io';

import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';

class _Handler implements PipelineStepHandler {
  @override
  String get type => 'test';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    File('${context.projectDirectory}/game.bin').writeAsStringSync('original');
    final tree = Directory('${context.projectDirectory}/tree');
    tree.createSync();
    File('${tree.path}/data').writeAsStringSync('data');
    Directory('${tree.path}/empty').createSync();
    return const StepResult();
  }
}

void main() {
  test('runner retains file and directory bytes before publication', () async {
    final temporary = Directory.systemTemp.createTempSync('zarvan_artifacts_');
    addTearDown(() => temporary.deleteSync(recursive: true));
    final dir = Directory(temporary.resolveSymbolicLinksSync());
    final store = FilePipelineArtifactStore(projectDirectory: dir.path);
    final events = <PipelineEvent>[];
    final runner = PipelineRunner(
      projectDirectory: dir.path,
      handlers: [_Handler()],
      artifactStore: store,
    );
    expect(runner.capabilities.artifactRetentionEnabled, isTrue);
    final result = await runner.run(PipelineConfig(steps: [
      PipelineStepConfig(id: 'build', uses: 'test', outputs: ['game.bin', 'tree']),
    ]), runId: 'run/one', onEvent: events.add);
    expect(result.succeeded, isTrue);
    final refs = events.map((e) => e.artifactReference)
        .whereType<PipelineArtifactReference>().toList();
    expect(refs, hasLength(2));
    File('${dir.path}/game.bin').writeAsStringSync('modified');
    Directory('${dir.path}/tree').deleteSync(recursive: true);
    await store.export(refs.first, '${dir.path}/copy.bin');
    await store.export(refs.last, '${dir.path}/copy-tree');
    expect(File('${dir.path}/copy.bin').readAsStringSync(), 'original');
    expect(File('${dir.path}/copy-tree/data').readAsStringSync(), 'data');
    expect(Directory('${dir.path}/copy-tree/empty').existsSync(), isTrue);
    await expectLater(store.export(refs.first, '${dir.path}/copy.bin'),
        throwsA(isA<FileSystemException>()));
  });

  test('corruption is rejected before exporting bytes', () async {
    final temporary = Directory.systemTemp.createTempSync('zarvan_artifacts_');
    addTearDown(() => temporary.deleteSync(recursive: true));
    final dir = Directory(temporary.resolveSymbolicLinksSync());
    File('${dir.path}/file').writeAsStringSync('abc');
    final store = FilePipelineArtifactStore(projectDirectory: dir.path);
    final ref = await store.retain(runId: 'r', stepId: 's', output: 'file');
    final root = Directory('${dir.path}/.zarvan/build/artifacts');
    final retained = root.listSync(recursive: true).whereType<File>().single;
    retained.writeAsStringSync('bad');
    await expectLater(store.export(ref, '${dir.path}/copy'), throwsFormatException);
    expect(File('${dir.path}/copy').existsSync(), isFalse);
  });

  test('rejects escaping paths and store overlap', () async {
    final temporary = Directory.systemTemp.createTempSync('zarvan_artifacts_');
    addTearDown(() => temporary.deleteSync(recursive: true));
    final dir = Directory(temporary.resolveSymbolicLinksSync());
    final store = FilePipelineArtifactStore(projectDirectory: dir.path);
    for (final output in ['../outside', '.', '.zarvan', '.zarvan/build/artifacts']) {
      await expectLater(store.retain(runId: 'r', stepId: 's', output: output),
          throwsFormatException);
    }
    expect(dir.listSync(), isEmpty);
  });

  test('rejects output symlinks and linked parent directories', () async {
    if (Platform.isWindows) return;
    final temporary = Directory.systemTemp.createTempSync('zarvan_artifacts_');
    addTearDown(() => temporary.deleteSync(recursive: true));
    final dir = Directory(temporary.resolveSymbolicLinksSync());
    final outside = Directory('${dir.path}/real')..createSync();
    File('${outside.path}/file').writeAsStringSync('data');
    Link('${dir.path}/linked').createSync(outside.path);
    final store = FilePipelineArtifactStore(projectDirectory: dir.path);
    await expectLater(store.retain(runId: 'r', stepId: 's', output: 'linked/file'),
        throwsFormatException);
    await expectLater(store.retain(runId: 'r', stepId: 's', output: 'linked'),
        throwsFormatException);
  });
}
