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
    bool incremental = true,
    void Function(String output, bool reused)? onPack,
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
      final files = <String, File>{};

      Future<void> addAsset(String asset, File file) async {
        final previousPack = assetLocations[asset];
        if (previousPack != null && previousPack != id) {
          throw FormatException(
            'Asset "$asset" is included in both "$previousPack" and "$id".',
          );
        }
        if (!files.containsKey(asset)) {
          files[asset] = file;
          assetLocations[asset] = id;
        }
      }

      for (final asset in [...assets]..sort()) {
        await addAsset(asset, resolved[asset]!);
        if (!_isAtlasImage(asset)) continue;
        final manifestPath = p.posix.setExtension(asset, '.json');
        final manifestFile = File(p.join(root, manifestPath));
        if (manifestFile.existsSync() &&
            await _isAtlasRegionManifest(manifestFile)) {
          // Atlas packing emits a same-stem JSON file containing the crop
          // rectangles. Keep it beside its image in the same archive so tools
          // such as the desktop viewer can preview the individual regions.
          await addAsset(manifestPath, manifestFile);
        }
      }
      final target = File(p.join(root, relativeOutput));
      await target.parent.create(recursive: true);
      String? fingerprint;
      File? stamp;
      String? archiveHash;
      if (incremental) {
        final hashes = <String, String>{};
        for (final entry in files.entries) {
          hashes[entry.key] = (await sha256.bind(entry.value.openRead()).first)
              .toString();
        }
        fingerprint = sha256
            .convert(
              utf8.encode(
                jsonEncode({
                  'format': ZarvanAssetArchive.formatVersion,
                  'files': hashes,
                }),
              ),
            )
            .toString();
        final stampId = sha256.convert(utf8.encode(relativeOutput)).toString();
        stamp = File(
          p.join(root, '.zarvan', 'cache', 'asset-packs', '$stampId.json'),
        );
        if (stamp.existsSync() && target.existsSync()) {
          try {
            final previous = jsonDecode(await stamp.readAsString());
            if (previous is Map &&
                previous['fingerprint'] == fingerprint &&
                previous['sha256'] is String) {
              final actual = (await sha256.bind(target.openRead()).first)
                  .toString();
              if (actual == previous['sha256']) archiveHash = actual;
            }
          } on FormatException {
            // A damaged stamp is treated as a cache miss.
          } on FileSystemException {
            // An inaccessible stamp is treated as a cache miss.
          }
        }
      }
      final reused = archiveHash != null;
      if (!reused) {
        final bytes = <String, List<int>>{};
        for (final entry in files.entries) {
          bytes[entry.key] = await entry.value.readAsBytes();
        }
        final archiveBytes = ZarvanAssetArchive.encode(bytes);
        await _writeIfChanged(target, archiveBytes);
        archiveHash = sha256.convert(archiveBytes).toString();
        if (stamp != null) {
          try {
            await stamp.parent.create(recursive: true);
            await _writeIfChanged(
              stamp,
              utf8.encode(
                jsonEncode({'fingerprint': fingerprint, 'sha256': archiveHash}),
              ),
            );
          } on FileSystemException {
            // Packing still succeeds when the optional local cache is unavailable.
          }
        }
      }
      onPack?.call(relativeOutput, reused);
      catalogPacks[id] = relativeOutput.replaceAll('\\', '/');
      packHashes[id] = archiveHash;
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
    for (final group in manifest.groups.keys.toList()..sort()) {
      await pack(
        'group:$group',
        p.join(outputDirectory, 'groups', '$group.zarvanasset'),
        manifest.groups[group]!,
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
    final expectedGroupPacks = manifest.groups.keys
        .map((id) => '$id.zarvanasset')
        .toSet();
    final groupOutputDirectory = Directory(
      p.join(root, outputDirectory, 'groups'),
    );
    if (groupOutputDirectory.existsSync()) {
      for (final entity in groupOutputDirectory.listSync(followLinks: false)) {
        if (entity is File &&
            p.extension(entity.path) == '.zarvanasset' &&
            !expectedGroupPacks.contains(p.basename(entity.path))) {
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

bool _isAtlasImage(String path) => const {
  '.png',
  '.jpg',
  '.jpeg',
  '.bmp',
  '.gif',
  '.webp',
}.contains(p.extension(path).toLowerCase());

Future<bool> _isAtlasRegionManifest(File file) async {
  try {
    final decoded = jsonDecode(await file.readAsString());
    return decoded is Map && decoded['regions'] is Map;
  } on FormatException {
    return false;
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
