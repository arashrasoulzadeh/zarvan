import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';
import 'package:zarvan_tools/src/build/build_extensions.dart';
import 'package:zarvan_tools/src/build/pipeline_modules.dart';
import 'package:zarvan_tools/src/cli/build_console.dart';

PipelineStepContext _ctx(
  String dir,
  String id,
  String uses, [
  Map<String, Object?> options = const {},
]) => PipelineStepContext(
  projectDirectory: dir,
  step: PipelineStepConfig(id: id, uses: uses, options: options),
  dependencyOutputs: const {},
  emit: (_) {},
  cancellation: PipelineCancellation(),
);

void main() {
  test('build_extensions handlers validate inputs and write sbom/provenance', () async {
    final tmp = await Directory.systemTemp.createTemp('zarvan-ext-cov-');
    addTearDown(() => tmp.delete(recursive: true));

    const dev = DeviceTestStepHandler();
    expect(dev.type, 'zarvan.device-test');
    await expectLater(
      () => dev.run(_ctx(tmp.path, 'd1', 'zarvan.device-test', {})),
      throwsFormatException,
    );
    await expectLater(
      () => dev.run(
        _ctx(tmp.path, 'd2', 'zarvan.device-test', {
          'device': 'emu',
          'test': '../bad.dart',
        }),
      ),
      throwsFormatException,
    );

    const sign = SigningStepHandler();
    expect(sign.type, 'zarvan.sign');
    await expectLater(
      () => sign.run(_ctx(tmp.path, 's1', 'zarvan.sign', {})),
      throwsFormatException,
    );

    const delivery = ReleaseDeliveryStepHandler('zarvan.release.promote');
    expect(delivery.type, 'zarvan.release.promote');
    await expectLater(
      () => delivery.run(_ctx(tmp.path, 'r1', 'zarvan.release.promote', {})),
      throwsFormatException,
    );

    // EvidenceStepHandler: sbom + provenance + validation errors
    const sbom = EvidenceStepHandler('zarvan.sbom');
    await expectLater(
      () => sbom.run(_ctx(tmp.path, 'e1', 'zarvan.sbom', {})),
      throwsFormatException,
    );
    await expectLater(
      () => sbom.run(_ctx(tmp.path, 'e2', 'zarvan.sbom', {'output': 'o.json', 'lock': 123})),
      throwsFormatException,
    );
    await File(p.join(tmp.path, 'pubspec.lock')).writeAsString('''
packages:
  path:
    dependency: "direct main"
    description:
      name: path
      sha256: "abc"
      url: "https://pub.dev"
    source: hosted
    version: "1.9.0"
''');
    final sbomRes = await sbom.run(
      _ctx(tmp.path, 'e3', 'zarvan.sbom', {'output': 'out/sbom.json'}),
    );
    expect(sbomRes.outputs['output'], 'out/sbom.json');

    const prov = EvidenceStepHandler('zarvan.provenance');
    await expectLater(
      () => prov.run(_ctx(tmp.path, 'p1', 'zarvan.provenance', {'output': 'p.json'})),
      throwsFormatException,
    );
    await expectLater(
      () => prov.run(
        _ctx(tmp.path, 'p2', 'zarvan.provenance', {
          'output': 'p.json',
          'artifacts': const ['a.bin'],
          'toolchain': 'bad',
        }),
      ),
      throwsFormatException,
    );
    await File(p.join(tmp.path, 'a.bin')).writeAsBytes([1, 2, 3]);
    final provRes = await prov.run(
      _ctx(tmp.path, 'p3', 'zarvan.provenance', {
        'output': 'out/prov.json',
        'artifacts': const ['a.bin'],
        'toolchain': {'dart': Platform.resolvedExecutable},
      }),
    );
    expect(provRes.outputs['sha256'], isNotEmpty);
  });

  test('pipeline_modules notify, http deploy and command deploy validation', () async {
    final tmp = await Directory.systemTemp.createTemp('zarvan-mod-cov-');
    addTearDown(() => tmp.delete(recursive: true));

    const notify = NotifyStepHandler();
    expect(notify.type, 'zarvan.notify');
    await notify.run(_ctx(tmp.path, 'n1', 'zarvan.notify', {'message': 'hi'}));
    await expectLater(
      () => notify.run(
        _ctx(tmp.path, 'n2', 'zarvan.notify', {
          'message': 'hi',
          'url': 'http://insecure.example.com',
          'allowedHosts': const ['insecure.example.com'],
        }),
      ),
      throwsFormatException,
    );

    await File(p.join(tmp.path, 'app.bin')).writeAsBytes([1, 2, 3]);
    const deploy = HttpDeployStepHandler();
    expect(deploy.type, 'zarvan.deploy.http');
    await expectLater(
      () => deploy.run(
        _ctx(tmp.path, 'h1', 'zarvan.deploy.http', {
          'file': 'app.bin',
          'url': 'https://example.com/upload?x=1',
          'allowedHosts': const ['example.com'],
        }),
      ),
      throwsFormatException,
    );

    const cmdDeploy = CommandDeployStepHandler();
    expect(cmdDeploy.type, 'zarvan.deploy.command');
    await expectLater(
      () => cmdDeploy.run(_ctx(tmp.path, 'c1', 'zarvan.deploy.command', {})),
      throwsFormatException,
    );
  });

  test('BuildConsole interactive and non-interactive modes cover all events', () {
    final ts = DateTime.utc(2026, 1, 1);
    final console = BuildConsole(
      mode: 'plain',
      noColor: true,
      ascii: true,
    );

    final events = [
      PipelineEvent(
        kind: PipelineEventKind.pipelineStarted,
        runId: 'r1',
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.stepStarted,
        runId: 'r1',
        stepId: 's1',
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.stepLog,
        runId: 'r1',
        stepId: 's1',
        stream: PipelineLogStream.stdout,
        message: 'ok',
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.stepLog,
        runId: 'r1',
        stepId: 's1',
        stream: PipelineLogStream.stderr,
        message: 'warn',
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.stepProgress,
        runId: 'r1',
        stepId: 's1',
        progress: 0.5,
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.stepCacheHit,
        runId: 'r1',
        stepId: 's1',
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.artifactPublished,
        runId: 'r1',
        stepId: 's1',
        artifactPath: 'out/app.apk',
        artifactSize: 2048,
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.stepSucceeded,
        runId: 'r1',
        stepId: 's1',
        durationMs: 1200,
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.stepFailed,
        runId: 'r1',
        stepId: 's2',
        message: 'boom',
        diagnostic: const PipelineDiagnostic(
          code: 'E_FAIL',
          message: 'failed step',
          suggestedActions: ['retry'],
        ),
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.stepBlocked,
        runId: 'r1',
        stepId: 's3',
        message: 'dep failed',
        timestamp: ts,
      ),
      PipelineEvent(
        kind: PipelineEventKind.pipelineFailed,
        runId: 'r1',
        durationMs: 65000,
        timestamp: ts,
      ),
    ];
    for (final e in events) {
      console.write(e);
    }

    console.finish(
      const PipelineResult(
        runId: 'r1',
        steps: {
          's1': PipelineStepResult(stepId: 's1', state: PipelineStepState.succeeded),
          's2': PipelineStepResult(stepId: 's2', state: PipelineStepState.failed),
          's3': PipelineStepResult(stepId: 's3', state: PipelineStepState.blocked),
        },
      ),
    );
    console.error('bad config', hint: 'check yaml');
    console.close();

    expect(BuildConsole.formatDuration(500), '500ms');
    expect(BuildConsole.formatDuration(2500), '2.5s');
    expect(BuildConsole.formatDuration(65000), '1m5s');
    expect(BuildConsole.formatBytes(100), '100 B');
    expect(BuildConsole.formatBytes(2048), '2.0 KB');
    expect(BuildConsole.formatBytes(3 * 1024 * 1024), '3.0 MB');

    final plain = BuildConsole(mode: 'auto');
    plain.error('plain fail', code: 'E_PLAIN');
    plain.finish(const PipelineResult(runId: 'r2', steps: {}));
  });

  test('FilePipelineCache hashes directory inputs, stat cache and rejects root output', () async {
    final tmp = await Directory.systemTemp.createTemp('zarvan-cache-cov-');
    addTearDown(() => tmp.delete(recursive: true));

    final srcDir = Directory(p.join(tmp.path, 'src'))..createSync();
    await File(p.join(srcDir.path, 'a.txt')).writeAsString('hello');
    await File(p.join(srcDir.path, 'b.txt')).writeAsString('world');
    final outDir = Directory(p.join(tmp.path, 'out'))..createSync();
    await File(p.join(outDir.path, 'res.txt')).writeAsString('done');

    final cache = FilePipelineCache(projectDirectory: tmp.path);
    final step = PipelineStepConfig(
      id: 'build',
      uses: 'command',
      inputs: const ['src'],
      outputs: const ['out'],
    );
    final k1 = await cache.keyFor(step, const {});
    final k2 = await cache.keyFor(step, const {});
    expect(k1, isNotNull);
    expect(k1, k2);

    await cache.store(step, k1!, const {'ok': true});
    final restored = await cache.restore(step, k1);
    expect(restored?.outputs['ok'], isTrue);
    cache.resetMemoizedState();

    // Output cannot replace project root
    final badStep = PipelineStepConfig(
      id: 'bad',
      uses: 'command',
      inputs: const ['src'],
      outputs: const ['.'],
    );
    await expectLater(
      () => cache.store(badStep, k1, const {}),
      throwsFormatException,
    );
  });
}
