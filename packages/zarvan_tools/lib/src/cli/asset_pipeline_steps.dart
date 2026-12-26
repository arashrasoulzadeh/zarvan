import 'dart:convert';
import 'dart:io';
import 'package:args/command_runner.dart';

import 'package:path/path.dart' as p;
import 'package:zarvan_core/assets.dart';
import 'package:zarvan_tools/build.dart';

/// Validates the project asset declarations before dependent build work.
class ZarvanAssetValidateStepHandler implements PipelineStepHandler {
  const ZarvanAssetValidateStepHandler();

  @override
  String get type => 'zarvan.assets.validate';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final manifestPath =
        context.step.options['manifest'] as String? ?? 'zarvan.assets.yaml';
    final manifestFile = File(p.join(context.projectDirectory, manifestPath));
    if (!manifestFile.existsSync())
      throw FileSystemException('Asset manifest not found', manifestFile.path);
    final manifest = ZarvanAssetManifest.fromYaml(
      await manifestFile.readAsString(),
    );
    final resolved = manifest.resolveFiles(context.projectDirectory);
    context.log(
      'Validated ${resolved.length} assets across ${manifest.scenes.length} scenes.',
    );
    return StepResult(
      outputs: {
        'assetCount': resolved.length,
        'sceneIds': manifest.scenes.keys.toList()..sort(),
      },
    );
  }
}

/// Produces `assets/packs/shared.zarvanasset`, one pack per scene, and catalog.
class ZarvanAssetPackStepHandler implements PipelineStepHandler {
  const ZarvanAssetPackStepHandler();

  @override
  String get type => 'zarvan.assets.pack';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final manifestPath =
        context.step.options['manifest'] as String? ?? 'zarvan.assets.yaml';
    final outputDirectory =
        context.step.options['outputDirectory'] as String? ?? 'assets/packs';
    context.reportProgress(0.05, 'Reading asset manifest');
    final outputs = await const ZarvanAssetPackBuilder().build(
      projectRoot: context.projectDirectory,
      manifestPath: manifestPath,
      outputDirectory: outputDirectory,
      incremental: context.step.options['incremental'] as bool? ?? true,
      onPack: (path, reused) => context.log('${reused ? 'Reused' : 'Built'} $path'),
    );
    for (var index = 0; index < outputs.length; index++) {
      context.cancellation.throwIfCancelled();
      context.reportProgress(
        (index + 1) / outputs.length,
        'Writing ${p.basename(outputs[index])}',
      );
    }
    return StepResult(
      outputs: {
        'packs': outputs,
        'catalog': p.posix.join(outputDirectory, 'catalog.json'),
      },
    );
  }
}

/// Generates an integrity/chunk manifest for uploading built packs to a CDN.
class ZarvanRemoteAssetManifestStepHandler implements PipelineStepHandler {
  const ZarvanRemoteAssetManifestStepHandler();

  @override
  String get type => 'zarvan.assets.remote-manifest';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final baseUrl = context.step.options['baseUrl'];
    if (baseUrl is! String || baseUrl.trim().isEmpty) {
      throw const FormatException(
        'zarvan.assets.remote-manifest needs a baseUrl.',
      );
    }
    final catalogPath =
        context.step.options['catalog'] as String? ??
        'assets/packs/catalog.json';
    final outputPath =
        context.step.options['output'] as String? ??
        'assets/packs/remote_manifest.json';
    final chunkSize = context.step.options['chunkSize'] as int? ?? 1024 * 1024;
    context.reportProgress(0.05, 'Reading local pack catalog');
    final path = await const ZarvanRemoteAssetManifestBuilder().build(
      projectRoot: context.projectDirectory,
      baseUri: Uri.parse(baseUrl),
      catalogPath: catalogPath,
      outputPath: outputPath,
      chunkSize: chunkSize,
    );
    context.reportProgress(1, 'Wrote remote manifest');
    return StepResult(outputs: {'manifest': path});
  }
}

/// Small read-only inventory used by migration tooling and CI diagnostics.
Map<String, Object?> inventoryLooseAssets(String projectDirectory) {
  final root = Directory(projectDirectory);
  if (!root.existsSync())
    throw FileSystemException('Project directory not found', projectDirectory);
  final assets = Directory(p.join(projectDirectory, 'assets'));
  final files = assets.existsSync()
      ? assets
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .where((file) {
              final rel = p
                  .relative(file.path, from: projectDirectory)
                  .replaceAll('\\', '/');
              return !rel.startsWith('assets/packs/');
            })
            .map(
              (file) => p
                  .relative(file.path, from: projectDirectory)
                  .replaceAll('\\', '/'),
            )
            .toList()
      : <String>[];
  files.sort();
  return {
    'version': 1,
    'shared': files,
    'scenes': <String, List<String>>{},
    'note': 'Assign scene-specific assets by stable scene ID before migration.',
  };
}

String inventoryJson(String projectDirectory) => const JsonEncoder.withIndent(
  '  ',
).convert(inventoryLooseAssets(projectDirectory));

/// Proposes a manifest without editing the project unless `--write` is used.
class AssetMigrationCommand extends Command<int> {
  AssetMigrationCommand() {
    argParser
      ..addOption('project-dir', defaultsTo: '.', help: 'Game project root.')
      ..addOption(
        'output',
        defaultsTo: 'zarvan.assets.yaml',
        help: 'Manifest path, relative to the project.',
      )
      ..addFlag(
        'write',
        help: 'Write the proposal to the project. Originals are retained.',
        defaultsTo: false,
      );
  }

  @override
  String get name => 'migrate';

  @override
  String get description =>
      'Inventory loose assets and propose a ZARVAN asset manifest.';

  @override
  Future<int> run() async {
    final project = p.absolute(argResults!['project-dir'] as String);
    final inventory = inventoryLooseAssets(project);
    final shared = (inventory['shared']! as List<String>)
        .map((path) => '  - ${jsonEncode(path)}')
        .join('\n');
    final proposal =
        'version: 1\nshared:\n${shared.isEmpty ? '  []\n' : '$shared\n'}scenes: {}\n';
    if (argResults!['write'] as bool) {
      final output = argResults!['output'] as String;
      final file = File(
        p.isAbsolute(output) ? output : p.join(project, output),
      );
      if (file.existsSync()) {
        throw FileSystemException(
          'Refusing to overwrite existing manifest',
          file.path,
        );
      }
      await file.parent.create(recursive: true);
      await file.writeAsString(proposal);
      stdout.writeln(
        'Wrote ${file.path}; all files are proposed as shared assets. Review scene ownership before packing.',
      );
    } else {
      stdout.writeln(
        '# Dry run: proposal only. Assign scene-specific assets before writing.',
      );
      stdout.write(proposal);
    }
    return 0;
  }
}

/// `zarvan assets ...` namespace.
class AssetsCommand extends Command<int> {
  AssetsCommand() {
    addSubcommand(AssetMigrationCommand());
  }

  @override
  String get name => 'assets';

  @override
  String get description => 'Inspect, migrate, and pack project assets.';
}
