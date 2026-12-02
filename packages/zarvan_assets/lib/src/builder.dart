import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'archive.dart';
import 'manifest.dart';

/// Builds the shared and per-scene packs plus the runtime catalog.
class ZarvanAssetPackBuilder {
  const ZarvanAssetPackBuilder();

  Future<List<String>> build({
    required String projectRoot,
    String manifestPath = 'zarvan.assets.yaml',
    String outputDirectory = 'assets/packs',
  }) async {
    final root = p.absolute(projectRoot);
    if (p.isAbsolute(manifestPath) ||
        p.posix.normalize(manifestPath).startsWith('../')) {
      throw ArgumentError.value(
        manifestPath,
        'manifestPath',
        'must stay inside the project',
      );
    }
    if (p.isAbsolute(outputDirectory) ||
        p.posix.normalize(outputDirectory).startsWith('../')) {
      throw ArgumentError.value(
        outputDirectory,
        'outputDirectory',
        'must stay inside the project',
      );
    }
    final manifestFile = File(p.join(root, manifestPath));
    if (!manifestFile.existsSync())
      throw FileSystemException('Asset manifest not found', manifestFile.path);
    final manifest = ZarvanAssetManifest.fromYaml(
      await manifestFile.readAsString(),
    );
    final resolved = manifest.resolveFiles(root);
    final catalogPacks = <String, Object?>{};
    final packHashes = <String, String>{};
    final assetLocations = <String, String>{};
    final outputs = <String>[];

    Future<void> pack(
      String id,
      String relativeOutput,
      List<String> assets,
    ) async {
      final bytes = <String, List<int>>{};
      for (final asset in [...assets]..sort()) {
        bytes[asset] = await resolved[asset]!.readAsBytes();
        assetLocations[asset] = id;
      }
      final target = File(p.join(root, relativeOutput));
      await target.parent.create(recursive: true);
      final archiveBytes = ZarvanAssetArchive.encode(bytes);
      await _writeIfChanged(target, archiveBytes);
      catalogPacks[id] = relativeOutput.replaceAll('\\', '/');
      packHashes[id] = sha256.convert(archiveBytes).toString();
      outputs.add(relativeOutput.replaceAll('\\', '/'));
    }

    await pack(
      'shared',
      p.join(outputDirectory, 'shared.zarvanasset'),
      manifest.shared,
    );
    for (final scene in manifest.scenes.keys.toList()..sort()) {
      await pack(
        'scene:$scene',
        p.join(outputDirectory, 'scenes', '$scene.zarvanasset'),
        manifest.scenes[scene]!,
      );
    }
    final expectedScenePacks = manifest.scenes.keys
        .map((id) => '$id.zarvanasset')
        .toSet();
    final sceneOutputDirectory = Directory(
      p.join(root, outputDirectory, 'scenes'),
    );
    if (sceneOutputDirectory.existsSync()) {
      for (final entity in sceneOutputDirectory.listSync(followLinks: false)) {
        if (entity is File &&
            p.extension(entity.path) == '.zarvanasset' &&
            !expectedScenePacks.contains(p.basename(entity.path))) {
          await entity.delete();
        }
      }
    }
    final catalog = {
      'version': 1,
      'formatVersion': ZarvanAssetArchive.formatVersion,
      'packs': catalogPacks,
      'packSha256': packHashes,
      'assets': assetLocations,
    };
    final catalogPath = p
        .join(outputDirectory, 'catalog.json')
        .replaceAll('\\', '/');
    final catalogFile = File(p.join(root, catalogPath));
    await catalogFile.parent.create(recursive: true);
    final catalogText =
        '${const JsonEncoder.withIndent('  ').convert(catalog)}\n';
    await _writeIfChanged(catalogFile, utf8.encode(catalogText));
    outputs.add(catalogPath);
    return outputs;
  }
}

Future<void> _writeIfChanged(File target, List<int> bytes) async {
  if (target.existsSync() && _bytesEqual(await target.readAsBytes(), bytes)) {
    return;
  }
  final temporary = File('${target.path}.tmp');
  await temporary.writeAsBytes(bytes, flush: true);
  await temporary.rename(target.path);
}

bool _bytesEqual(List<int> left, List<int> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}
