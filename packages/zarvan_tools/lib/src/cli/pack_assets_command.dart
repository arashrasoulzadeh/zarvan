import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart' show ArgResults;
import 'package:args/command_runner.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:zarvan_core/zarvan_core_ops.dart';
import 'package:path/path.dart' as p;

import 'image_codec.dart';

/// Thin CLI adapter over `asset.pack`: keeps the historical `zarvan pack-assets`
/// invocation while the packing algorithm and proposal live in `zarvan_core`.
class PackAssetsCommand extends Command<int> {
  @override
  final name = 'pack-assets';
  @override
  final description =
      'Pack every image under a directory into one sprite sheet + manifest, '
      'for GameConfig.packedAtlasId (run before flutter run/build).';

  /// Bounds packing retries; injectable so exhaustion can be tested with
  /// small images instead of allocating an impractically large atlas.
  final int maxPackingAttempts;

  PackAssetsCommand({this.maxPackingAttempts = 20}) {
    argParser
      ..addOption(
        'input',
        abbr: 'i',
        help:
            'Directory to scan recursively for images (.png/.jpg/.jpeg/.bmp/.gif/.webp).',
      )
      ..addOption(
        'output-image',
        abbr: 'o',
        defaultsTo: 'assets/packed/atlas.png',
        help: 'Where to write the packed sprite sheet PNG.',
      )
      ..addOption(
        'output-manifest',
        abbr: 'm',
        help:
            'Where to write the region manifest JSON. Defaults to '
            '--output-image with a .json extension.',
      )
      ..addOption(
        'padding',
        defaultsTo: '2',
        help:
            'Transparent pixels left between packed regions, to avoid '
            'texture-filtering bleed between adjacent sprites at runtime.',
      )
      ..addOption(
        'max-width',
        defaultsTo: '2048',
        help:
            'Starting width hint for the packer (it grows the sheet as '
            'needed if this turns out too small for everything to fit) — '
            'not a hard cap on the final sheet width.',
      )
      ..addOption(
        'max-atlas-size',
        defaultsTo: '0',
        help:
            'Hard square atlas limit in pixels. Zero keeps one growing sheet; grouped build packing defaults to 2048.',
      )
      ..addOption(
        'scales',
        defaultsTo: '1.0',
        help:
            'Comma-separated resolution tiers to pack, e.g. "1.0,0.5,0.25" '
            '-- each source image is resized (before packing, so the packer '
            'still sees real post-resize dimensions) and written to its own '
            'sheet + manifest pair.',
      )
      ..addOption(
        'region-names',
        defaultsTo: 'basename',
        allowed: ['basename', 'relative'],
        help: 'Name regions by basename or path relative to --input.',
      )
      ..addOption(
        'format',
        defaultsTo: 'png',
        allowed: ['png', 'webp'],
        help: 'Packed atlas format: png or compact WebP.',
      )
      ..addOption(
        'quality',
        defaultsTo: '85',
        help: 'Lossy WebP quality from 1 to 100 (default 85).',
      )
      ..addFlag(
        'group-by-directory',
        defaultsTo: false,
        help:
            'Pack each directory containing images into its own atlas and write a catalog.',
      )
      ..addOption(
        'group-depth',
        help:
            'With --group-by-directory, select directories exactly this many levels below --input and recurse within each selected group.',
      )
      ..addOption(
        'group-id-prefix',
        help: 'Prefix generated group ids (useful when merging catalogs).',
      )
      ..addFlag(
        'append-catalog',
        defaultsTo: false,
        help: 'Merge generated groups into an existing version 1 catalog.',
      )
      ..addOption(
        'output-directory',
        defaultsTo: 'assets/packed/groups',
        help: 'Output root for grouped atlases and catalog.json.',
      )
      ..addOption(
        'catalog',
        help:
            'Catalog JSON path (defaults to <output-directory>/catalog.json).',
      )
      ..addOption(
        'source-prefix',
        help: 'Project-relative asset directory for source group matching.',
      )
      ..addOption(
        'output-prefix',
        help: 'Project-relative asset directory recorded in the catalog.',
      )
      ..addOption(
        'cache-directory',
        help: 'Folder for fingerprinted generated atlas files and metadata.',
      )
      ..addMultiOption(
        'exclude',
        help: 'Grouped-directory prefix to skip; repeat for more than one.',
      );
  }

  @override
  Future<int> run() async {
    final args = argResults!;
    final inputPath = args['input'] as String?;
    if (inputPath == null) {
      stderr.writeln(
        'Error: missing --input, e.g. `zarvan pack-assets --input assets/images`',
      );
      return 1;
    }

    final inputDir = Directory(inputPath);
    if (!inputDir.existsSync()) {
      stderr.writeln('Error: ${inputDir.path} does not exist.');
      return 1;
    }

    if (args['group-by-directory'] as bool) {
      return _runGrouped(Directory(p.absolute(inputDir.path)), args);
    }

    // Resolve paths relative to cwd into an ephemeral project root that is the
    // common ancestor of input and outputs, so the sandbox can touch them.
    final outputImagePath = p.normalize(
      p.absolute(args['output-image'] as String),
    );
    final outputManifestPath = p.normalize(
      p.absolute(
        (args['output-manifest'] as String?) ??
            defaultManifestPath(outputImagePath),
      ),
    );
    final inputAbs = p.normalize(p.absolute(inputPath));
    final root = _commonRoot([inputAbs, outputImagePath, outputManifestPath]);

    final padding = int.tryParse(args['padding'] as String);
    final maxWidth = int.tryParse(args['max-width'] as String);
    final maxAtlasSize = int.tryParse(args['max-atlas-size'] as String);
    if (padding == null || padding < 0) {
      stderr.writeln('Error: --padding must be a non-negative integer.');
      return 1;
    }
    if (maxWidth == null || maxWidth < 1) {
      stderr.writeln('Error: --max-width must be a positive integer.');
      return 1;
    }
    if (maxAtlasSize == null || maxAtlasSize < 0 || maxAtlasSize == 1) {
      stderr.writeln('Error: --max-atlas-size must be 0 or at least 2.');
      return 1;
    }
    final quality = int.tryParse(args['quality'] as String);
    if (quality == null || quality < 1 || quality > 100) {
      stderr.writeln('Error: --quality must be an integer from 1 to 100.');
      return 1;
    }

    final registry = buildRegistry();
    final ctx = OpContext(
      project: ProjectRoot(root),
      actor: 'cli',
      imageCodec: const PackageImageCodec(),
    );
    final result = await registry.call('asset.pack', {
      'input': p.relative(inputAbs, from: root),
      'outputImage': p.relative(outputImagePath, from: root),
      'outputManifest': p.relative(outputManifestPath, from: root),
      'padding': padding,
      'maxWidth': maxWidth,
      'maxAtlasSize': maxAtlasSize,
      'scales': args['scales'] as String,
      'regionNames': args['region-names'] as String,
      'recursive': true,
      'format': args['format'] as String,
      'quality': quality,
      'maxAttempts': maxPackingAttempts,
      'apply': true,
    }, ctx);
    if (!result.ok) {
      final err = result.error!;
      // Preserve the historical StateError for grow-exhaustion so existing tests
      // and scripts that catch it keep working.
      if (err.code == ErrorCode.internal &&
          err.message.contains('grow attempts')) {
        throw StateError(err.message);
      }
      stderr.writeln('Error: ${err.message}');
      if (err.hint != null) stderr.writeln(err.hint);
      // Historical pack-assets always exited 1 on failure (not sysexits codes).
      return 1;
    }
    final data = result.data as Map;
    for (final tier in (data['tiers'] as List).cast<Map>()) {
      for (final page in (tier['pages'] as List).cast<Map>()) {
        stdout.writeln(
          '${page['image']}: ${page['regions']?.length ?? data['images']} images '
          'in ${page['width']}x${page['height']} '
          '(manifest: ${page['manifest']})',
        );
      }
    }
    return 0;
  }

  Future<int> _runGrouped(Directory inputDir, ArgResults args) async {
    final outputDir = p.normalize(
      p.absolute(args['output-directory'] as String),
    );
    final catalogPath = p.normalize(
      p.absolute(
        (args['catalog'] as String?) ?? p.join(outputDir, 'catalog.json'),
      ),
    );
    final inputAbs = p.normalize(p.absolute(inputDir.path));
    final root = _commonRoot([inputAbs, outputDir, catalogPath]);
    final sourcePrefix = _assetPrefix(
      args['source-prefix'] as String?,
      args['input'] as String,
      inputAbs,
      root,
    );
    final outputPrefix = _assetPrefix(
      args['output-prefix'] as String?,
      args['output-directory'] as String,
      outputDir,
      root,
    );
    final directories = <Directory>[
      inputDir,
      ...inputDir
          .listSync(recursive: true, followLinks: false)
          .whereType<Directory>(),
    ];
    final excluded = (args['exclude'] as List<String>)
        .map(
          (value) =>
              value.replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+$'), ''),
        )
        .where((value) => value.isNotEmpty)
        .toList();
    final groupDepth = int.tryParse(args['group-depth'] as String? ?? '');
    if (args['group-depth'] != null && (groupDepth == null || groupDepth < 0)) {
      stderr.writeln('Error: --group-depth must be a non-negative integer.');
      return 1;
    }
    final groupIdPrefix = (args['group-id-prefix'] as String?)
        ?.replaceAll('\\', '/')
        .replaceAll(RegExp(r'^/+|/+$'), '');
    final quality = int.tryParse(args['quality'] as String);
    final maxAtlasSize = int.tryParse(args['max-atlas-size'] as String);
    if (quality == null || quality < 1 || quality > 100) {
      stderr.writeln('Error: --quality must be an integer from 1 to 100.');
      return 1;
    }
    if (maxAtlasSize == null || maxAtlasSize < 0 || maxAtlasSize == 1) {
      stderr.writeln('Error: --max-atlas-size must be 0 or at least 2.');
      return 1;
    }
    final groups = <({Directory directory, String id})>[];
    for (final directory in directories) {
      final relative = p
          .relative(directory.path, from: inputAbs)
          .replaceAll('\\', '/');
      final depth = relative == '.' ? 0 : p.split(relative).length;
      if (groupDepth != null && depth != groupDepth) continue;
      final localId = relative == '.' ? '' : relative;
      final id = [
        if (groupIdPrefix?.isNotEmpty ?? false) groupIdPrefix,
        if (localId.isNotEmpty) localId,
        if (localId.isEmpty && (groupIdPrefix?.isEmpty ?? true)) 'root',
      ].join('/');
      if (excluded.any((prefix) => id == prefix || id.startsWith('$prefix/'))) {
        continue;
      }
      final hasImages = directory
          .listSync(followLinks: false)
          .whereType<File>()
          .any(
            (file) => const {
              '.png',
              '.jpg',
              '.jpeg',
              '.bmp',
              '.gif',
              '.webp',
            }.contains(p.extension(file.path).toLowerCase()),
          );
      final hasDescendantImages =
          groupDepth != null &&
          directory
              .listSync(recursive: true, followLinks: false)
              .whereType<File>()
              .any(
                (file) => const {
                  '.png',
                  '.jpg',
                  '.jpeg',
                  '.bmp',
                  '.gif',
                  '.webp',
                }.contains(p.extension(file.path).toLowerCase()),
              );
      if (hasImages || hasDescendantImages) {
        groups.add((directory: directory, id: id));
      }
    }
    groups.sort((a, b) => a.id.compareTo(b.id));
    if (groups.isEmpty) {
      stderr.writeln('Error: no image groups found under ${inputDir.path}.');
      return 1;
    }

    final registry = buildRegistry();
    final ctx = OpContext(
      project: ProjectRoot(root),
      actor: 'cli',
      imageCodec: const PackageImageCodec(),
    );
    final packedGroups = <String, Object?>{};
    var packedCount = 0;
    final format = args['format'] as String;
    final atlasFilename = format == 'webp' ? 'atlas.webp' : 'atlas.png';
    final cacheDirectory = args['cache-directory'] as String?;
    for (final entry in groups) {
      final groupDir = entry.directory;
      final groupId = entry.id;
      final outputGroupPrefix = outputPrefix;
      final sourceGroupPrefix = p
          .join(
            sourcePrefix,
            p.relative(groupDir.path, from: inputAbs) == '.'
                ? ''
                : p.relative(groupDir.path, from: inputAbs),
          )
          .replaceAll('\\', '/');
      final cacheFingerprint = cacheDirectory == null
          ? null
          : _groupFingerprint(
              groupDir,
              id: groupId,
              source: sourceGroupPrefix,
              output: outputGroupPrefix,
              scales: args['scales'] as String,
              format: format,
              padding: int.parse(args['padding'] as String),
              maxWidth: int.parse(args['max-width'] as String),
              maxAtlasSize: maxAtlasSize,
              quality: quality,
            );
      final cacheKey = cacheFingerprint == null
          ? null
          : crypto.sha256.convert(utf8.encode(groupId)).toString();
      final groupCacheDirectory = cacheKey == null
          ? null
          : Directory(p.join(p.absolute(cacheDirectory!), cacheKey));
      final cacheMetadata = groupCacheDirectory == null
          ? null
          : File(p.join(groupCacheDirectory.path, 'group.json'));
      if (cacheFingerprint != null &&
          cacheMetadata!.existsSync() &&
          _restoreCachedGroup(
            cacheMetadata,
            groupCacheDirectory!,
            cacheFingerprint,
            outputDir,
          )) {
        final data = jsonDecode(cacheMetadata.readAsStringSync()) as Map;
        final group = data['group'] as Map<String, dynamic>;
        packedGroups.addAll(group.cast<String, Object?>());
        final count = data['images'] as int;
        packedCount += count;
        stdout.writeln('$groupId: cache hit ($count images)');
        continue;
      }
      final outputImage = p.join(
        p.relative(outputDir, from: root),
        '${_groupOutputStem(groupId)}.${p.extension(atlasFilename).substring(1)}',
      );
      final result = await registry.call('asset.pack', {
        'input': p.relative(groupDir.path, from: root),
        'outputImage': outputImage,
        'outputManifest': defaultManifestPath(outputImage),
        'padding': int.parse(args['padding'] as String),
        'maxWidth': int.parse(args['max-width'] as String),
        'maxAtlasSize': maxAtlasSize,
        'scales': args['scales'] as String,
        'regionNames': 'relative',
        'recursive': groupDepth != null,
        'format': format,
        'quality': quality,
        'maxAttempts': maxPackingAttempts,
        'apply': true,
      }, ctx);
      if (!result.ok) {
        final error = result.error!;
        stderr.writeln('Error packing "$groupId": ${error.message}');
        if (error.hint != null) stderr.writeln(error.hint);
        return 1;
      }
      final data = result.data as Map;
      final tiers = (data['tiers'] as List).cast<Map>();
      final imageCount = data['images'] as int;
      packedCount += imageCount;
      final pageCount = (tiers.first['pages'] as List).length;
      final catalogGroup = <String, Object?>{};
      for (var pageIndex = 0; pageIndex < pageCount; pageIndex++) {
        final pageTiers = <String, Object?>{};
        for (final tier in tiers) {
          final pages = (tier['pages'] as List).cast<Map>();
          final page = pages[pageIndex];
          pageTiers['${tier['scale']}'] = {
            'image': p
                .join(outputGroupPrefix, p.basename(page['image'] as String))
                .replaceAll('\\', '/'),
            'manifest': p
                .join(outputGroupPrefix, p.basename(page['manifest'] as String))
                .replaceAll('\\', '/'),
            'width': page['width'],
            'height': page['height'],
          };
        }
        final firstTierPages = (tiers.first['pages'] as List).cast<Map>();
        final members = (firstTierPages[pageIndex]['regions'] as List)
            .cast<String>();
        final pageGroupId =
            '$groupId/page-${pageIndex.toString().padLeft(3, '0')}';
        catalogGroup[pageGroupId] = {
          'source': sourceGroupPrefix,
          'members': members,
          'tiers': pageTiers,
        };
      }
      packedGroups.addAll(catalogGroup);
      if (cacheFingerprint != null) {
        final cacheDir = groupCacheDirectory!..createSync(recursive: true);
        for (final entity in cacheDir.listSync()) {
          entity.deleteSync(recursive: true);
        }
        final cachedFiles = <String, String>{};
        for (final tier in tiers) {
          for (final page in (tier['pages'] as List).cast<Map>()) {
            for (final outputPath in [
              page['image'] as String,
              page['manifest'] as String,
            ]) {
              final fileName = p.basename(outputPath);
              final cachePath = p.join(cacheDir.path, fileName);
              File(p.join(root, outputPath)).copySync(cachePath);
              cachedFiles[fileName] = cachePath;
            }
          }
        }
        File(p.join(cacheDir.path, 'group.json')).writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert({
            'fingerprint': cacheFingerprint,
            'images': imageCount,
            'group': catalogGroup,
            'files': cachedFiles.map(
              (name, path) => MapEntry(name, p.basename(path)),
            ),
          }),
        );
      }
      stdout.writeln(
        '$groupId: packed $imageCount images into $pageCount page(s)',
      );
    }
    if (packedGroups.isEmpty) {
      stderr.writeln(
        'Error: no supported images found under ${inputDir.path}.',
      );
      return 1;
    }
    final catalogFile = File(catalogPath);
    final catalogExisted = catalogFile.existsSync();
    if (!catalogExisted) catalogFile.createSync(recursive: true);
    var catalogGroups = packedGroups;
    if (args['append-catalog'] as bool && catalogExisted) {
      final previous = jsonDecode(catalogFile.readAsStringSync());
      if (previous is! Map ||
          previous['version'] != 1 && previous['version'] != 2 ||
          previous['groups'] is! Map) {
        stderr.writeln('Error: cannot append to an unsupported atlas catalog.');
        return 1;
      }
      catalogGroups = {
        ...((previous['groups'] as Map).cast<String, Object?>()),
        ...packedGroups,
      };
    }
    catalogFile.writeAsStringSync(
      const JsonEncoder.withIndent(
        '  ',
      ).convert({'version': 2, 'groups': catalogGroups}),
    );
    stdout.writeln(
      'Catalog: ${p.relative(catalogPath, from: root)} '
      '(${catalogGroups.length} groups, $packedCount images)',
    );
    return 0;
  }
}

String _assetPrefix(
  String? configured,
  String argument,
  String absolute,
  String root,
) {
  if (configured != null) return configured.replaceAll('\\', '/');
  if (p.isAbsolute(argument)) return p.relative(absolute, from: root);
  return p.normalize(argument).replaceAll('\\', '/');
}

String _commonRoot(List<String> paths) {
  final parts = [for (final path in paths) p.split(p.normalize(path))];
  final first = parts.first;
  var i = 0;
  while (i < first.length) {
    if (parts.any((x) => i >= x.length || x[i] != first[i])) break;
    i++;
  }
  if (i == 0) return p.separator;
  return p.joinAll(first.sublist(0, i));
}

String _groupFingerprint(
  Directory directory, {
  required String id,
  required String source,
  required String output,
  required String scales,
  required String format,
  required int padding,
  required int maxWidth,
  required int maxAtlasSize,
  required int quality,
}) {
  final files =
      directory
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where(
            (file) => const {
              '.png',
              '.jpg',
              '.jpeg',
              '.bmp',
              '.gif',
              '.webp',
            }.contains(p.extension(file.path).toLowerCase()),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final sourceRows = [
    for (final file in files)
      '${p.relative(file.path, from: directory.path)}:${crypto.md5.convert(file.readAsBytesSync())}',
  ];
  final options = jsonEncode({
    'cacheVersion': 3,
    'id': id,
    'source': source,
    'output': output,
    'scales': scales,
    'format': format,
    'padding': padding,
    'maxWidth': maxWidth,
    'maxAtlasSize': maxAtlasSize,
    'quality': quality,
    'sources': sourceRows,
  });
  return crypto.sha256.convert(utf8.encode(options)).toString();
}

String _groupOutputStem(String groupId) =>
    'atlas-${crypto.sha256.convert(utf8.encode(groupId)).toString().substring(0, 20)}';

bool _restoreCachedGroup(
  File metadataFile,
  Directory cacheDirectory,
  String fingerprint,
  String outputGroupDirectory,
) {
  try {
    final metadata = jsonDecode(metadataFile.readAsStringSync()) as Map;
    if (metadata['fingerprint'] != fingerprint ||
        metadata['group'] is! Map ||
        metadata['files'] is! Map) {
      return false;
    }
    final files = (metadata['files'] as Map).cast<String, String>();
    for (final fileName in files.keys) {
      final cachedFile = File(p.join(cacheDirectory.path, fileName));
      if (!cachedFile.existsSync()) return false;
    }
    final outputDirectory = Directory(outputGroupDirectory)
      ..createSync(recursive: true);
    for (final fileName in files.keys) {
      File(
        p.join(cacheDirectory.path, files[fileName]!),
      ).copySync(p.join(outputDirectory.path, fileName));
    }
    return true;
  } on Object {
    return false;
  }
}
