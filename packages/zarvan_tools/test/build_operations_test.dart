import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';
import 'package:zarvan_tools/src/cli/build_command.dart';
import 'package:zarvan_tools/src/cli/build_ops_command.dart';
import 'package:zarvan_tools/src/cli/build_server.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('zarvan_ops_test_'));
  tearDown(() => root.deleteSync(recursive: true));

  test('SBOM and artifact comparison use resolved inputs', () async {
    final sbom = buildSbom('''
packages:
  example:
    dependency: "direct main"
    description: {name: example, sha256: "${'a' * 64}", url: "https://pub.dev"}
    source: hosted
    version: "1.2.3"
''');
    expect(sbom['bomFormat'], 'CycloneDX');
    expect((sbom['components'] as List).single['version'], '1.2.3');
    final a = File('${root.path}/a')..writeAsStringSync('same');
    final b = File('${root.path}/b')..writeAsStringSync('same');
    expect((await compareBuildArtifacts(a.path, b.path))['identical'], isTrue);
    b.writeAsStringSync('different');
    expect((await compareBuildArtifacts(a.path, b.path))['identical'], isFalse);
    expect(
      () => buildProjectPath(root.path, '../escape'),
      throwsFormatException,
    );
  });

  test('toolchain lock and CLI doctor detect drift', () async {
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildCommand())
      ..addCommand(BuildOpsCommand());
    final base = ['build-ops'];
    expect(
      await runner.run([
        ...base,
        'lock',
        '--project-dir=${root.path}',
        '--tool=dart=${Platform.resolvedExecutable}',
      ]),
      0,
    );
    expect(
      await runner.run([
        ...base,
        'doctor',
        '--project-dir=${root.path}',
        '--tool=dart=${Platform.resolvedExecutable}',
      ]),
      0,
    );
    final lock = File('${root.path}/zarvan.toolchain.lock.json');
    lock.writeAsStringSync('{"version":1,"tools":{"dart":"wrong version"}}');
    expect(
      await runner.run([
        ...base,
        'doctor',
        '--project-dir=${root.path}',
        '--tool=dart=${Platform.resolvedExecutable}',
      ]),
      1,
    );
    expect(
      () => readToolchainLock('{"version":1,"tools":{}}'),
      throwsFormatException,
    );
  });

  test('profiler calculates the dependency critical path', () async {
    final log = File('${root.path}/events.jsonl');
    final events = [
      for (final entry in {'a': 10, 'b': 20, 'c': 5}.entries)
        {
          'version': 1,
          'runId': 'run',
          'kind': 'stepSucceeded',
          'stepId': entry.key,
          'timestamp': '2026-01-01T00:00:00Z',
          'durationMs': entry.value,
        },
    ];
    await log.writeAsString(events.map(jsonEncode).join('\n'));
    final run = (await PipelineHistory.read(log)).find('run')!;
    final config = PipelineConfig.fromYaml('''
pipeline:
  steps:
    a: {uses: command}
    b: {uses: command}
    c: {uses: command, needs: [a, b]}
''');
    final report = profileBuild(config, run);
    expect(report['criticalPathMs'], 25);
    expect(report['criticalPath'], ['b', 'c']);
  });

  test('build rejects toolchain drift before running steps', () async {
    File(
      '${root.path}/zarvan.toolchain.lock.json',
    ).writeAsStringSync('{"version":1,"tools":{"dart":"wrong version"}}');
    File('${root.path}/zarvan.build.yaml').writeAsStringSync(
      'pipeline: {steps: {run: {uses: command, with: {command: dart, args: [--version]}}}}',
    );
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildCommand());
    expect(await runner.run(['build', '--project-dir=${root.path}']), 1);
    expect(File('${root.path}/.zarvan/build/runs.jsonl').existsSync(), isFalse);
    expect(readToolchainLock('{"version":1,"tools":{"dart":"v1"}}'), {
      'dart': 'v1',
    });
  });

  test('verify reproducible alias compares artifacts', () async {
    final a = File('${root.path}/a')..writeAsStringSync('same');
    final b = File('${root.path}/b')..writeAsStringSync('same');
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildCommand());
    expect(
      await runner.run([
        'build',
        '--verify-reproducible',
        '--first=${a.path}',
        '--second=${b.path}',
      ]),
      0,
    );
  });

  test('release promotion and rollback verify immutable artifacts', () async {
    final file = File('${root.path}/game.zip')..writeAsStringSync('v1');
    final store = ReleaseStore(root.path);
    final first = await store.record(file.path);
    await store.point('staging', first);
    file.writeAsStringSync('v2');
    final second = await store.record(file.path);
    await store.point('staging', second);
    await store.rollback('staging');
    final ref = jsonDecode(
      File('${store.root.path}/environments/staging.json').readAsStringSync(),
    );
    expect(ref['artifact'], first);
    await expectLater(store.point('../escape', first), throwsFormatException);
    File('${store.root.path}/artifacts/$first').writeAsStringSync('corrupt');
    await expectLater(store.point('production', first), throwsStateError);
  });

  test('trusted plugins pin executable hashes and return outputs', () async {
    if (Platform.isWindows) return;
    final executable = File('${root.path}/plugin')
      ..writeAsStringSync(
        '#!/bin/sh\ncat >/dev/null\nprintf \'{"outputs":{"answer":42}}\\n\'\n',
      );
    await Process.run('chmod', ['+x', executable.path]);
    final registry = BuildPluginRegistry(File('${root.path}/plugins.json'));
    await registry.install('example@1', executable.path);
    final handler = registry.handlers().single;
    final context = PipelineStepContext(
      projectDirectory: root.path,
      step: PipelineStepConfig(id: 'plugin', uses: 'example@1'),
      dependencyOutputs: const {},
      emit: (_) {},
    );
    expect((await handler.run(context)).outputs['answer'], 42);
    executable.writeAsStringSync('modified');
    await expectLater(handler.run(context), throwsFormatException);
    await expectLater(
      registry.install('bad', executable.path),
      throwsFormatException,
    );
  });

  test(
    'remote cache transfers verified entries and rejects unauthorized requests',
    () async {
      final token = 'a' * 32;
      final server = await BuildCacheServer.start(
        directory: '${root.path}/server',
        token: token,
        port: 0,
      );
      addTearDown(server.close);
      final project = Directory('${root.path}/project')..createSync();
      File('${project.path}/input').writeAsStringSync('input');
      final output = File('${project.path}/output')
        ..writeAsStringSync('result');
      final local = FilePipelineCache(projectDirectory: project.path);
      final cache = RemotePipelineCache(
        local,
        Uri.parse('http://127.0.0.1:${server.port}'),
        token,
      );
      final step = PipelineStepConfig(
        id: 's',
        uses: 'command',
        inputs: ['input'],
        outputs: ['output'],
      );
      final key = (await cache.keyFor(step, {}))!;
      await cache.store(step, key, {'ok': true});
      output.deleteSync();
      Directory('${local.directory}/$key').deleteSync(recursive: true);
      expect((await cache.restore(step, key))!.outputs['ok'], isTrue);
      expect(output.readAsStringSync(), 'result');
      final unauthorized = RemotePipelineCache(
        local,
        Uri.parse('http://127.0.0.1:${server.port}'),
        'b' * 32,
      );
      Directory('${local.directory}/$key').deleteSync(recursive: true);
      expect(await unauthorized.restore(step, key), isNull);
      expect(
        () =>
            RemotePipelineCache(local, Uri.parse('http://example.com'), token),
        throwsArgumentError,
      );
    },
  );

  test('local Dart packages compile into pinned plugins', () async {
    final package = Directory('${root.path}/package')..createSync();
    Directory('${package.path}/bin').createSync();
    File('${package.path}/pubspec.yaml').writeAsStringSync('''
name: test_plugin
version: 1.2.0
zarvan_plugin:
  protocol: 1
  executable: bin/plugin.dart
''');
    File('${package.path}/bin/plugin.dart').writeAsStringSync(
      "import 'dart:io'; void main() { stdin.readLineSync(); print('{\"outputs\":{\"ok\":true}}'); }",
    );
    final registry = BuildPluginRegistry(File('${root.path}/registry.json'));
    await expectLater(
      registry.installPackage(
        'check@2',
        package.path,
        dartExecutable: Platform.resolvedExecutable,
      ),
      throwsFormatException,
    );
    await registry.installPackage(
      'check@1',
      package.path,
      dartExecutable: Platform.resolvedExecutable,
    );
    expect(registry.read()['check@1']!['version'], '1.2.0');
    final result = await registry.handlers().single.run(
      PipelineStepContext(
        projectDirectory: root.path,
        step: PipelineStepConfig(id: 'check', uses: 'check@1'),
        dependencyOutputs: const {},
        emit: (_) {},
      ),
    );
    expect(result.outputs['ok'], isTrue);
  });

  test('reproduction runs two isolated builds and compares outputs', () async {
    File('${root.path}/write.dart').writeAsStringSync(
      "import 'dart:io'; void main() => File('out.txt').writeAsStringSync('stable');",
    );
    File('${root.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'pipeline': {
          'steps': {
            'write': {
              'uses': 'command',
              'outputs': ['out.txt'],
              'with': {
                'command': Platform.resolvedExecutable,
                'args': ['write.dart'],
              },
            },
          },
        },
      }),
    );
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildOpsCommand());
    expect(
      await runner.run([
        'build-ops',
        'reproduce',
        '--project-dir=${root.path}',
        '--artifact=out.txt',
      ]),
      0,
    );
    expect(File('${root.path}/out.txt').existsSync(), isFalse);
  });

  test('reproduction rejects delivery steps before executing them', () async {
    File('${root.path}/zarvan.build.yaml').writeAsStringSync(
      'pipeline: {steps: {publish: {uses: zarvan.deploy.command}}}',
    );
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildOpsCommand());
    expect(
      await runner.run([
        'build-ops',
        'reproduce',
        '--project-dir=${root.path}',
        '--artifact=out.txt',
      ]),
      1,
    );
    expect(File('${root.path}/.zarvan/build/runs.jsonl').existsSync(), isFalse);
  });

  test('device and signing handlers reject invalid requests', () async {
    final context = PipelineStepContext(
      projectDirectory: root.path,
      step: PipelineStepConfig(id: 'x', uses: 'x'),
      dependencyOutputs: const {},
      emit: (_) {},
    );
    await expectLater(
      const DeviceTestStepHandler().run(context),
      throwsFormatException,
    );
    await expectLater(
      const SigningStepHandler().run(context),
      throwsFormatException,
    );
  });

  test('worker checks revision and downloads verified artifacts', () async {
    final project = Directory('${root.path}/project')..createSync();
    final state = Directory('${root.path}/state')..createSync();
    Future<String> git(List<String> args) async {
      final result = await Process.run(
        'git',
        args,
        workingDirectory: project.path,
      );
      if (result.exitCode != 0) throw StateError(result.stderr.toString());
      return (result.stdout as String).trim();
    }

    await git(['init']);
    File('${project.path}/write.dart').writeAsStringSync(
      "import 'dart:io'; void main() => File('out.txt').writeAsStringSync('worker');",
    );
    File('${project.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'pipeline': {
          'steps': {
            'compile': {
              'uses': 'command',
              'outputs': ['out.txt'],
              'with': {
                'command': Platform.resolvedExecutable,
                'args': ['write.dart'],
              },
            },
          },
        },
      }),
    );
    await git(['add', '.']);
    await git([
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.com',
      'commit',
      '-m',
      'fixture',
    ]);
    final revision = await git(['rev-parse', 'HEAD']);
    final token = 't' * 32;
    final server = await BuildServer.start(
      project: project.path,
      state: state.path,
      token: token,
      port: 0,
    );
    addTearDown(server.close);
    final context = PipelineStepContext(
      projectDirectory: root.path,
      step: PipelineStepConfig(
        id: 'remote',
        uses: 'zarvan.worker',
        options: {
          'url': 'http://127.0.0.1:${server.port}',
          'revision': revision,
          'tokenSecret': 'worker',
          'artifacts': {'out.txt': 'download/out.txt'},
        },
      ),
      dependencyOutputs: const {},
      emit: (_) {},
      secrets: {'worker': token},
    );
    final result = await const RemoteBuildStepHandler().run(context);
    expect(result.outputs['runId'], isA<String>());
    expect(File('${root.path}/download/out.txt').readAsStringSync(), 'worker');
  });
}
