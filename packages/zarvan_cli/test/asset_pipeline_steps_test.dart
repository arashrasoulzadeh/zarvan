import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:zarvan_assets/zarvan_assets.dart';
import 'package:zarvan_build/zarvan_build.dart';
import 'package:zarvan_cli/src/asset_pipeline_steps.dart';

void main() {
  test(
    'pipeline validates and creates the shared and per-scene packs',
    () async {
      final project = await Directory.systemTemp.createTemp('zarvan-pipeline-');
      addTearDown(() => project.delete(recursive: true));
      await Directory(p.join(project.path, 'assets')).create(recursive: true);
      await File(
        p.join(project.path, 'assets/shared.json'),
      ).writeAsString('shared');
      await File(
        p.join(project.path, 'assets/room.json'),
      ).writeAsString('room');
      await File(p.join(project.path, 'zarvan.assets.yaml')).writeAsString('''
version: 1
shared: [assets/shared.json]
scenes:
  room: [assets/room.json]
''');

      final pipeline = PipelineConfig.fromYaml('''
version: 1
pipeline:
  steps:
    validate:
      uses: zarvan.assets.validate
    pack:
      uses: zarvan.assets.pack
      needs: [validate]
      with:
        outputDirectory: build/packs
      outputs: [build/packs]
    remote-manifest:
      uses: zarvan.assets.remote-manifest
      needs: [pack]
      with:
        baseUrl: https://cdn.example/game/build/packs/
        chunkSize: 128
        catalog: build/packs/catalog.json
        output: build/packs/remote_manifest.json
      outputs: [build/packs/remote_manifest.json]
''');
      final result = await PipelineRunner(
        projectDirectory: project.path,
        handlers: const [
          ZarvanAssetValidateStepHandler(),
          ZarvanAssetPackStepHandler(),
          ZarvanRemoteAssetManifestStepHandler(),
        ],
      ).run(pipeline);

      expect(result.succeeded, isTrue);
      final shared = await ZarvanAssetArchiveFile.open(
        p.join(project.path, 'build/packs/shared.zarvanasset'),
      );
      final room = await ZarvanAssetArchiveFile.open(
        p.join(project.path, 'build/packs/scenes/room.zarvanasset'),
      );
      expect(String.fromCharCodes(shared.read('assets/shared.json')), 'shared');
      expect(String.fromCharCodes(room.read('assets/room.json')), 'room');
      final remoteManifest = ZarvanRemoteAssetManifest.fromJson(
        await File(
          p.join(project.path, 'build/packs/remote_manifest.json'),
        ).readAsString(),
      );
      expect(remoteManifest.packs.keys, containsAll(['shared', 'scene:room']));
    },
  );

  test(
    'invalid declarations fail validation and stop the dependent pack step',
    () async {
      final project = await Directory.systemTemp.createTemp('zarvan-pipeline-');
      addTearDown(() => project.delete(recursive: true));
      await File(p.join(project.path, 'zarvan.assets.yaml')).writeAsString('''
version: 1
shared: [assets/missing.png]
scenes: {}
''');
      final pipeline = PipelineConfig.fromYaml('''
version: 1
pipeline:
  steps:
    validate:
      uses: zarvan.assets.validate
    pack:
      uses: zarvan.assets.pack
      needs: [validate]
''');
      final result = await PipelineRunner(
        projectDirectory: project.path,
        handlers: const [
          ZarvanAssetValidateStepHandler(),
          ZarvanAssetPackStepHandler(),
          ZarvanRemoteAssetManifestStepHandler(),
        ],
      ).run(pipeline);

      expect(result.succeeded, isFalse);
      expect(result.steps['validate']!.state, PipelineStepState.failed);
      expect(result.steps['pack']!.state, PipelineStepState.blocked);
      expect(
        Directory(p.join(project.path, 'assets/packs')).existsSync(),
        isFalse,
      );
    },
  );
}
