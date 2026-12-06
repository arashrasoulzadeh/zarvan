import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import 'pack_assets_command.dart';

/// Packs the project's sprite atlas when `assets/game_config.json` asks for it
/// (`packedAtlasSource` + `packedAtlasImage`), so builds produce the atlas and
/// nobody has to remember to run `zarvan pack-assets` first.
///
/// Returns null when the project has no packing configured, `0` after a
/// successful pack, or the failing exit code. With [dryRun] nothing is written
/// and the step is only reported.
Future<int?> packConfiguredAtlas(
  String projectDir, {
  bool dryRun = false,
  void Function(String) log = print,
}) async {
  final file = File(p.join(projectDir, 'assets', 'game_config.json'));
  if (!file.existsSync()) return null;
  final Object? json;
  try {
    json = jsonDecode(file.readAsStringSync());
  } on FormatException {
    return null;
  }
  if (json is! Map) return null;
  if (json['autoPackAssets'] == false) return null;
  final groupedSources = json['packedAtlasGroupsSource'];
  final groupedOutput = json['packedAtlasGroupsDirectory'];
  final groupedCatalog = json['packedAtlasGroupsCatalog'];
  final groupedCache = json['packedAtlasGroupsCacheDirectory'];
  final groupedScales = json['packedAtlasGroupsScales'];
  final groupedFormat = json['packedAtlasGroupsFormat'];
  final groupedQuality = json['packedAtlasGroupsQuality'];
  final groupedMaxSize = json['packedAtlasGroupsMaxSize'];
  final groupedExclude = json['packedAtlasGroupsExclude'];
  final groupedJobs = json['packedAtlasGroups'];
  if (groupedJobs is List && groupedOutput is String) {
    final catalogPath = groupedCatalog is String
        ? groupedCatalog
        : p.join(groupedOutput, 'catalog.json');
    if (dryRun) {
      log(
        'Would pack ${groupedJobs.length} grouped atlas sources -> $groupedOutput',
      );
    } else {
      log(
        'Packing ${groupedJobs.length} grouped atlas sources -> $groupedOutput',
      );
      final outputDirectory = Directory(p.join(projectDir, groupedOutput));
      if (outputDirectory.existsSync()) {
        for (final entity in outputDirectory.listSync()) {
          if (p.basename(entity.path) == '.gitkeep') continue;
          entity.deleteSync(recursive: true);
        }
      }
      final outputCatalog = File(p.join(projectDir, catalogPath));
      if (outputCatalog.existsSync()) outputCatalog.deleteSync();
      for (var index = 0; index < groupedJobs.length; index++) {
        final job = groupedJobs[index];
        if (job is! Map || job['source'] is! String) {
          throw FormatException(
            'packedAtlasGroups[$index] needs a source string.',
          );
        }
        final source = job['source'] as String;
        final runner = CommandRunner<int>('zarvan', 'build step')
          ..addCommand(PackAssetsCommand());
        final result = await runner.run([
          'pack-assets',
          '--input',
          p.join(projectDir, source),
          '--group-by-directory',
          '--group-depth',
          '${job['depth'] ?? 0}',
          if (job['idPrefix'] is String) ...[
            '--group-id-prefix',
            job['idPrefix'] as String,
          ],
          '--output-directory',
          p.join(projectDir, groupedOutput),
          '--catalog',
          p.join(projectDir, catalogPath),
          '--source-prefix',
          source,
          '--output-prefix',
          groupedOutput,
          '--cache-directory',
          groupedCache is String
              ? p.join(projectDir, groupedCache)
              : p.join(projectDir, '.zarvan/cache/atlas-packs'),
          '--format',
          groupedFormat is String ? groupedFormat : 'png',
          '--quality',
          '${groupedQuality is int ? groupedQuality : 85}',
          '--max-atlas-size',
          '${groupedMaxSize is int ? groupedMaxSize : 2048}',
          '--scales',
          groupedScales is String ? groupedScales : '1.0',
          if (index > 0) '--append-catalog',
          if (job['exclude'] is List)
            for (final item
                in (job['exclude'] as List).whereType<String>()) ...[
              '--exclude',
              item,
            ],
          if (groupedExclude is List)
            for (final item in groupedExclude.whereType<String>()) ...[
              '--exclude',
              item,
            ],
        ]);
        if (result != 0) return result ?? 1;
      }
      // Grouped-only projects do not configure the legacy single atlas below.
      if (json['packedAtlasSource'] is! String ||
          json['packedAtlasImage'] is! String) {
        return 0;
      }
    }
  } else if (groupedSources is String && groupedOutput is String) {
    final catalogPath = groupedCatalog is String
        ? groupedCatalog
        : p.join(groupedOutput, 'catalog.json');
    final args = [
      'pack-assets',
      '--input',
      p.join(projectDir, groupedSources),
      '--group-by-directory',
      '--output-directory',
      p.join(projectDir, groupedOutput),
      '--catalog',
      p.join(projectDir, catalogPath),
      '--source-prefix',
      groupedSources,
      '--output-prefix',
      groupedOutput,
      '--cache-directory',
      groupedCache is String
          ? p.join(projectDir, groupedCache)
          : p.join(projectDir, '.zarvan/cache/atlas-packs'),
      '--format',
      groupedFormat is String ? groupedFormat : 'png',
      '--quality',
      '${groupedQuality is int ? groupedQuality : 85}',
      '--scales',
      groupedScales is String ? groupedScales : '1.0',
      if (groupedExclude is List)
        for (final item in groupedExclude.whereType<String>()) ...[
          '--exclude',
          item,
        ],
    ];
    if (dryRun) {
      log('Would pack category atlases $groupedSources -> $groupedOutput');
    } else {
      log('Packing category atlases $groupedSources -> $groupedOutput');
      final runner = CommandRunner<int>('zarvan', 'build step')
        ..addCommand(PackAssetsCommand());
      final result = await runner.run(args);
      if (result != null && result != 0) return result;
    }
    // A project may use only grouped atlases and omit the legacy single
    // atlas settings. Report success instead of falling through to null.
    if (json['packedAtlasSource'] is! String ||
        json['packedAtlasImage'] is! String) {
      return 0;
    }
  }
  final source = json['packedAtlasSource'];
  final image = json['packedAtlasImage'];
  final manifest = json['packedAtlasManifest'];
  if (source is! String || image is! String) return null;

  final args = [
    'pack-assets',
    '--input',
    p.join(projectDir, source),
    '--output-image',
    p.join(projectDir, image),
    if (manifest is String) ...[
      '--output-manifest',
      p.join(projectDir, manifest),
    ],
  ];
  if (dryRun) {
    log('Would pack $source -> $image');
    return 0;
  }
  log('Packing $source -> $image');
  final runner = CommandRunner<int>('zarvan', 'build step')
    ..addCommand(PackAssetsCommand());
  return await runner.run(args) ?? 0;
}
