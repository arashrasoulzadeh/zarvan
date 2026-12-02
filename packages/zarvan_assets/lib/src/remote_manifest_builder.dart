import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'remote_manifest.dart';

/// Builds a deployable remote manifest from a local pack catalog.
class ZarvanRemoteAssetManifestBuilder {
  const ZarvanRemoteAssetManifestBuilder();

  Future<String> build({
    required String projectRoot,
    required Uri baseUri,
    String catalogPath = 'assets/packs/catalog.json',
    String outputPath = 'assets/packs/remote_manifest.json',
    int chunkSize = 1024 * 1024,
  }) async {
    if (chunkSize < 1) throw ArgumentError.value(chunkSize, 'chunkSize');
    if (!baseUri.isAbsolute ||
        !const ['http', 'https'].contains(baseUri.scheme)) {
      throw ArgumentError.value(
        baseUri,
        'baseUri',
        'must be an absolute HTTP(S) URL',
      );
    }
    final root = p.absolute(projectRoot);
    _validateRelative(catalogPath, 'catalogPath');
    _validateRelative(outputPath, 'outputPath');
    final catalogFile = File(p.join(root, catalogPath));
    if (!catalogFile.existsSync())
      throw FileSystemException(
        'Local pack catalog not found',
        catalogFile.path,
      );
    final decoded = jsonDecode(await catalogFile.readAsString());
    if (decoded is! Map ||
        decoded['version'] != 1 ||
        decoded['packs'] is! Map ||
        decoded['assets'] is! Map ||
        decoded['packSha256'] is! Map) {
      throw const FormatException('Invalid local ZARVAN pack catalog.');
    }
    final outputDirectory = p.posix.dirname(catalogPath.replaceAll('\\', '/'));
    final normalizedBaseUri = baseUri.path.endsWith('/')
        ? baseUri
        : baseUri.replace(path: '${baseUri.path}/');
    final packs = <String, ZarvanRemotePackDescriptor>{};
    for (final entry in (decoded['packs'] as Map).entries) {
      if (entry.key is! String || entry.value is! String)
        throw const FormatException('Invalid local pack path.');
      final packId = entry.key as String;
      final packPath = (entry.value as String).replaceAll('\\', '/');
      _validateRelative(packPath, 'packPath');
      final file = File(p.join(root, packPath));
      if (!file.existsSync())
        throw FileSystemException('Local pack not found', file.path);
      final bytes = await file.readAsBytes();
      final actualHash = sha256.convert(bytes).toString();
      if ((decoded['packSha256'] as Map)[packId] != actualHash) {
        throw FormatException(
          'Pack hash mismatch for "$packId". Rebuild asset packs first.',
        );
      }
      final relativeUrl = p.posix.relative(packPath, from: outputDirectory);
      if (relativeUrl == '..' || relativeUrl.startsWith('../')) {
        throw FormatException(
          'Pack "$packPath" is outside the pack output directory.',
        );
      }
      final chunks = <ZarvanRemotePackChunk>[];
      for (var offset = 0; offset < bytes.length; offset += chunkSize) {
        final end = (offset + chunkSize).clamp(0, bytes.length);
        final chunkBytes = bytes.sublist(offset, end);
        chunks.add(
          ZarvanRemotePackChunk(
            offset: offset,
            length: chunkBytes.length,
            sha256: sha256.convert(chunkBytes).toString(),
          ),
        );
      }
      packs[packId] = ZarvanRemotePackDescriptor(
        url: normalizedBaseUri.resolve(relativeUrl).toString(),
        size: bytes.length,
        sha256: actualHash,
        chunks: chunks,
      );
    }
    final assets = <String, String>{};
    for (final entry in (decoded['assets'] as Map).entries) {
      if (entry.key is! String || entry.value is! String)
        throw const FormatException('Invalid local asset catalog entry.');
      assets[entry.key as String] = entry.value as String;
    }
    final manifest = ZarvanRemoteAssetManifest(packs: packs, assets: assets);
    final target = File(p.join(root, outputPath));
    await target.parent.create(recursive: true);
    final text = '${manifest.toJson()}\n';
    if (!target.existsSync() || await target.readAsString() != text) {
      final temporary = File('${target.path}.tmp');
      await temporary.writeAsString(text, flush: true);
      await temporary.rename(target.path);
    }
    return outputPath.replaceAll('\\', '/');
  }
}

void _validateRelative(String value, String name) {
  final normalized = p.posix.normalize(value.replaceAll('\\', '/'));
  if (value.isEmpty ||
      p.posix.isAbsolute(value) ||
      normalized == '.' ||
      normalized == '..' ||
      normalized.startsWith('../')) {
    throw ArgumentError.value(value, name, 'must stay inside the project');
  }
}
