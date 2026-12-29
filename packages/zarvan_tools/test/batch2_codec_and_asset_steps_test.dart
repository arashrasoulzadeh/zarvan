import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core_ops.dart';
import 'package:zarvan_tools/build.dart';
import 'package:zarvan_tools/src/api/image_codec.dart';
import 'package:zarvan_tools/src/cli/asset_pipeline_steps.dart';
import 'package:zarvan_tools/src/cli/build_ops_command.dart';

void main() {
  test('PackageImageCodec covers all drawing, resize and encoding methods', () {
    const codec = PackageImageCodec();
    final dst = codec.create(32, 32);
    expect(dst.width, 32);
    expect(dst.height, 32);

    codec.fill(dst, const EngineColor(10, 20, 30, 255));
    codec.fillRect(
      dst,
      x1: 2,
      y1: 2,
      x2: 14,
      y2: 14,
      color: const EngineColor(255, 0, 0, 255),
    );
    codec.fillCircle(
      dst,
      x: 20,
      y: 20,
      radius: 5,
      color: const EngineColor(0, 255, 0, 255),
    );
    codec.drawString(
      dst,
      'Z',
      x: 4,
      y: 4,
      color: const EngineColor(255, 255, 255, 255),
    );

    final src = codec.create(8, 8);
    codec.fill(src, const EngineColor(0, 0, 255, 255));
    codec.composite(dst, src, dstX: 16, dstY: 4);

    final resized = codec.resize(dst, 0.5);
    expect(resized.width, 16);
    expect(resized.height, 16);

    final png = codec.encodePng(resized);
    expect(png, isNotEmpty);
    final decoded = codec.decode(png);
    expect(decoded, isNotNull);
    expect(decoded!.width, 16);

    final webp = codec.encodeWebP(resized, quality: 75);
    expect(webp, isNotEmpty);

    expect(codec.decode(Uint8List.fromList([1, 2, 3])), isNull);
  });

  test('asset_pipeline_steps inventory, migrate, validate, pack, remote-manifest', () async {
    final tmp = await Directory.systemTemp.createTemp('zarvan-assets-cov-');
    addTearDown(() => tmp.delete(recursive: true));

    // Non-existent project throws
    expect(
      () => inventoryLooseAssets(p.join(tmp.path, 'missing')),
      throwsA(isA<FileSystemException>()),
    );

    final assetsDir = Directory(p.join(tmp.path, 'assets'))..createSync(recursive: true);
    final packsDir = Directory(p.join(assetsDir.path, 'packs'))..createSync();
    await File(p.join(assetsDir.path, 'hero.png')).writeAsBytes([1, 2, 3, 4]);
    await File(p.join(packsDir.path, 'ignored.zarvanasset')).writeAsBytes([9]);

    final inv = inventoryLooseAssets(tmp.path);
    expect(inv['shared'], ['assets/hero.png']);
    expect(inventoryJson(tmp.path), contains('assets/hero.png'));

    // Dry-run migrate and --write migrate
    final runner = CommandRunner<int>('zarvan', 'test')..addCommand(AssetsCommand());
    expect(await runner.run(['assets', 'migrate', '--project-dir', tmp.path]), 0);
    expect(
      await runner.run(['assets', 'migrate', '--project-dir', tmp.path, '--write']),
      0,
    );
    final manifestFile = File(p.join(tmp.path, 'zarvan.assets.yaml'));
    expect(manifestFile.existsSync(), isTrue);
    await expectLater(
      () => runner.run(['assets', 'migrate', '--project-dir', tmp.path, '--write']),
      throwsA(isA<FileSystemException>()),
    );

    // Validate step (missing + valid)
    const validate = ZarvanAssetValidateStepHandler();
    expect(validate.type, 'zarvan.assets.validate');
    await expectLater(
      () => validate.run(
        PipelineStepContext(
          projectDirectory: tmp.path,
          step: PipelineStepConfig(
            id: 'v1',
            uses: 'zarvan.assets.validate',
            options: {'manifest': 'nope.yaml'},
          ),
          dependencyOutputs: const {},
          emit: (_) {},
          cancellation: PipelineCancellation(),
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );
    final vRes = await validate.run(
      PipelineStepContext(
        projectDirectory: tmp.path,
        step: PipelineStepConfig(
          id: 'v2',
          uses: 'zarvan.assets.validate',
        ),
        dependencyOutputs: const {},
        emit: (_) {},
        cancellation: PipelineCancellation(),
      ),
    );
    expect(vRes.outputs['assetCount'], 1);

    // Pack step
    const pack = ZarvanAssetPackStepHandler();
    expect(pack.type, 'zarvan.assets.pack');
    final pRes = await pack.run(
      PipelineStepContext(
        projectDirectory: tmp.path,
        step: PipelineStepConfig(
          id: 'p1',
          uses: 'zarvan.assets.pack',
        ),
        dependencyOutputs: const {},
        emit: (_) {},
        cancellation: PipelineCancellation(),
      ),
    );
    expect(pRes.outputs['catalog'], 'assets/packs/catalog.json');

    // Remote manifest step (missing baseUrl + valid)
    const remote = ZarvanRemoteAssetManifestStepHandler();
    expect(remote.type, 'zarvan.assets.remote-manifest');
    await expectLater(
      () => remote.run(
        PipelineStepContext(
          projectDirectory: tmp.path,
          step: PipelineStepConfig(
            id: 'r1',
            uses: 'zarvan.assets.remote-manifest',
          ),
          dependencyOutputs: const {},
          emit: (_) {},
          cancellation: PipelineCancellation(),
        ),
      ),
      throwsFormatException,
    );
    final rRes = await remote.run(
      PipelineStepContext(
        projectDirectory: tmp.path,
        step: PipelineStepConfig(
          id: 'r2',
          uses: 'zarvan.assets.remote-manifest',
          options: {'baseUrl': 'https://cdn.example.com/packs'},
        ),
        dependencyOutputs: const {},
        emit: (_) {},
        cancellation: PipelineCancellation(),
      ),
    );
    expect(rRes.outputs['manifest'], isNotNull);
  });

  test('BuildOpsCommand subcommands: verify, sbom, provenance, plugin, release, profile, lock/doctor', () async {
    final tmp = await Directory.systemTemp.createTemp('zarvan-buildops-cov-');
    addTearDown(() => tmp.delete(recursive: true));

    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildOpsCommand());

    // verify identical & different
    final f1 = File(p.join(tmp.path, 'a.bin'))..writeAsBytesSync([1, 2, 3]);
    final f2 = File(p.join(tmp.path, 'b.bin'))..writeAsBytesSync([1, 2, 3]);
    final f3 = File(p.join(tmp.path, 'c.bin'))..writeAsBytesSync([1, 2, 4]);
    expect(
      await runner.run([
        'build-ops',
        'verify',
        '--first',
        f1.path,
        '--second',
        f2.path,
      ]),
      0,
    );
    expect(
      await runner.run([
        'build-ops',
        'verify',
        '--first',
        f1.path,
        '--second',
        f3.path,
      ]),
      1,
    );

    // sbom (stdout + output file)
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
    expect(
      await runner.run(['build-ops', 'sbom', '--project-dir', tmp.path]),
      0,
    );
    expect(
      await runner.run([
        'build-ops',
        'sbom',
        '--project-dir',
        tmp.path,
        '--output',
        'out/sbom.json',
      ]),
      0,
    );
    expect(File(p.join(tmp.path, 'out', 'sbom.json')).existsSync(), isTrue);

    // provenance
    expect(
      await runner.run([
        'build-ops',
        'provenance',
        '--project-dir',
        tmp.path,
        '--artifact',
        'a.bin',
        '--output',
        'out/prov.json',
      ]),
      0,
    );

    // plugin-install, list, inspect, missing inspect
    final regPath = p.join(tmp.path, 'plugins.json');
    expect(
      await runner.run([
        'build-ops',
        'plugin-install',
        '--registry',
        regPath,
        '--name',
        'my_plug@1',
        '--executable',
        '/bin/echo',
      ]),
      0,
    );
    expect(
      await runner.run(['build-ops', 'plugin-list', '--registry', regPath]),
      0,
    );
    expect(
      await runner.run([
        'build-ops',
        'plugin-inspect',
        '--registry',
        regPath,
        '--name',
        'my_plug@1',
      ]),
      0,
    );
    expect(
      await runner.run([
        'build-ops',
        'plugin-inspect',
        '--registry',
        regPath,
        '--name',
        'missing',
      ]),
      1,
    );

    // release-record, promote, rollback
    final relFile = File(p.join(tmp.path, 'app.apk'))..writeAsBytesSync([7, 8, 9]);
    expect(
      await runner.run([
        'build-ops',
        'release-record',
        '--project-dir',
        tmp.path,
        '--file',
        relFile.path,
      ]),
      0,
    );
    final relId = await ReleaseStore(tmp.path).record(relFile.path);
    expect(
      await runner.run([
        'build-ops',
        'release-promote',
        '--project-dir',
        tmp.path,
        '--environment',
        'staging',
        '--id',
        relId,
      ]),
      0,
    );
    // Promote a second release so rollback has a previous target
    final relFile2 = File(p.join(tmp.path, 'app2.apk'))..writeAsBytesSync([1, 2, 9]);
    final relId2 = await ReleaseStore(tmp.path).record(relFile2.path);
    expect(
      await runner.run([
        'build-ops',
        'release-promote',
        '--project-dir',
        tmp.path,
        '--environment',
        'staging',
        '--id',
        relId2,
      ]),
      0,
    );
    expect(
      await runner.run([
        'build-ops',
        'release-rollback',
        '--project-dir',
        tmp.path,
        '--env',
        'staging',
      ]),
      0,
    );

    // lock + doctor with --tool dart
    expect(
      await runner.run([
        'build-ops',
        'lock',
        '--project-dir',
        tmp.path,
        '--tool',
        'dart=${Platform.resolvedExecutable}',
      ]),
      0,
    );
    expect(
      await runner.run([
        'build-ops',
        'doctor',
        '--project-dir',
        tmp.path,
        '--tool',
        'dart=${Platform.resolvedExecutable}',
      ]),
      0,
    );
    // invalid --tool format
    expect(
      await runner.run([
        'build-ops',
        'doctor',
        '--project-dir',
        tmp.path,
        '--tool',
        'badtool',
      ]),
      1,
    );
    // invalid port
    expect(
      await runner.run([
        'build-ops',
        'cache-serve',
        '--directory',
        tmp.path,
        '--port',
        '99999',
      ]),
      1,
    );
    // reproduce with empty artifacts
    expect(
      await runner.run(['build-ops', 'reproduce', '--project-dir', tmp.path]),
      1,
    );
  });
}
