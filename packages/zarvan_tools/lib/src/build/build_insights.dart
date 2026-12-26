import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'pipeline_config.dart';
import 'pipeline_history.dart';

/// Hashes regular files using a stable, sorted representation for directories.
Future<String> buildDigest(String path) async {
  final type = FileSystemEntity.typeSync(path, followLinks: false);
  if (type == FileSystemEntityType.file) {
    return (await sha256.bind(File(path).openRead()).first).toString();
  }
  if (type != FileSystemEntityType.directory) {
    throw FileSystemException('Expected a regular file or directory.', path);
  }
  final root = Directory(path);
  final entries = <String, String>{};
  await for (final entity in root.list(recursive: true, followLinks: false)) {
    if (entity is Link)
      throw FileSystemException('Links are unsupported.', entity.path);
    if (entity is File) {
      final name = p.split(p.relative(entity.path, from: path)).join('/');
      entries[name] = await buildDigest(entity.path);
    }
  }
  final sorted = {
    for (final key in entries.keys.toList()..sort()) key: entries[key],
  };
  return sha256.convert(utf8.encode(jsonEncode(sorted))).toString();
}

/// Resolves a project-relative path and rejects links and traversal.
String buildProjectPath(String root, String relative) {
  final base = p.normalize(p.absolute(root));
  final path = p.normalize(p.join(base, relative));
  if (relative.isEmpty ||
      p.isAbsolute(relative) ||
      p.split(relative).contains('..') ||
      path == base ||
      !p.isWithin(base, path)) {
    throw FormatException('Expected a project-relative path: $relative');
  }
  var current = base;
  for (final part in p.split(p.relative(path, from: base))) {
    current = p.join(current, part);
    if (FileSystemEntity.typeSync(current, followLinks: false) ==
        FileSystemEntityType.link) {
      throw FormatException('Links are unsupported: $relative');
    }
  }
  return path;
}

/// Captures installed tool versions without invoking a shell.
Future<Map<String, Object?>> inspectToolchain(
  Map<String, String> tools, {
  Map<String, String> expected = const {},
}) async {
  final results = <String, Object?>{};
  var healthy = true;
  for (final entry in tools.entries) {
    String? version;
    try {
      final process = await Process.start(entry.value, ['--version']);
      final out = process.stdout.transform(utf8.decoder).join();
      final err = process.stderr.transform(utf8.decoder).join();
      int exit;
      try {
        exit = await process.exitCode.timeout(const Duration(seconds: 30));
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
        await process.exitCode;
        await Future.wait([out, err]);
        rethrow;
      }
      final streams = await Future.wait([out, err]);
      final text = streams.join('\n').trim();
      if (exit == 0 && text.isNotEmpty) version = text.split('\n').first.trim();
    } on Exception {
      version = null;
    }
    final matches =
        version != null &&
        (!expected.containsKey(entry.key) || expected[entry.key] == version);
    healthy = healthy && matches;
    results[entry.key] = {'version': version, 'matches': matches};
  }
  if (expected.keys.any((key) => !tools.containsKey(key))) healthy = false;
  return {'version': 1, 'healthy': healthy, 'tools': results};
}

/// Creates an unsigned record of source, lockfiles, tools and artifact hashes.
Future<Map<String, Object?>> buildProvenance(
  String root, {
  required List<String> artifacts,
  Map<String, Object?> toolchain = const {},
}) async {
  String? commit;
  bool? dirty;
  try {
    final head = await Process.run('git', [
      'rev-parse',
      'HEAD',
    ], workingDirectory: root);
    if (head.exitCode == 0) commit = (head.stdout as String).trim();
    final status = await Process.run('git', [
      'status',
      '--porcelain',
    ], workingDirectory: root);
    if (status.exitCode == 0)
      dirty = (status.stdout as String).trim().isNotEmpty;
  } on ProcessException {
    // A source archive may not contain Git metadata.
  }
  final locks = <String, String>{};
  for (final name in [
    'pubspec.lock',
    'pubspec.yaml',
    'zarvan.build.yaml',
    'zarvan.toolchain.lock.json',
  ]) {
    final file = File(buildProjectPath(root, name));
    if (file.existsSync()) locks[name] = await buildDigest(file.path);
  }
  final hashes = <String, String>{};
  for (final name in artifacts.toSet().toList()..sort()) {
    hashes[name] = await buildDigest(buildProjectPath(root, name));
  }
  return {
    'version': 1,
    'commit': commit,
    'dirty': dirty,
    'toolchain': toolchain,
    'inputs': locks,
    'artifacts': hashes,
  };
}

/// Produces a CycloneDX JSON dependency inventory from the resolved pub lockfile.
Map<String, Object?> buildSbom(String lockContents) {
  final root = loadYaml(lockContents);
  if (root is! Map || root['packages'] is! Map) {
    throw const FormatException('Expected packages in pubspec.lock.');
  }
  final packages = root['packages'] as Map;
  final names = packages.keys.map((k) => k.toString()).toList()..sort();
  final components = <Map<String, Object?>>[];
  for (final name in names) {
    final item = packages[name];
    if (item is! Map || item['version'] is! String) {
      throw FormatException('Invalid locked package $name.');
    }
    final description = item['description'];
    final hash = description is Map ? description['sha256'] : null;
    components.add({
      'type': 'library',
      'name': name,
      'version': item['version'],
      'purl': 'pkg:pub/$name@${item['version']}',
      'properties': [
        {'name': 'dart:source', 'value': item['source'].toString()},
        {'name': 'dart:dependency', 'value': item['dependency'].toString()},
      ],
      if (hash is String && RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(hash))
        'hashes': [
          {'alg': 'SHA-256', 'content': hash},
        ],
    });
  }
  return {
    'bomFormat': 'CycloneDX',
    'specVersion': '1.5',
    'version': 1,
    'components': components,
  };
}

/// Compares independently produced artifacts without changing either one.
Future<Map<String, Object?>> compareBuildArtifacts(
  String first,
  String second,
) async {
  final a = await buildDigest(first);
  final b = await buildDigest(second);
  return {
    'version': 1,
    'identical': a == b,
    'firstSha256': a,
    'secondSha256': b,
  };
}

/// Derives observed critical-path time from recorded step durations and a DAG.
Map<String, Object?> profileBuild(
  PipelineConfig config,
  PipelineHistoryRun run,
) {
  final steps = {for (final s in config.expandHooks().steps) s.id: s};
  final durations = run.stepDurations;
  final memo = <String, ({int ms, List<String> path})>{};
  final visiting = <String>{};
  ({int ms, List<String> path}) visit(String id) {
    if (memo.containsKey(id)) return memo[id]!;
    if (!visiting.add(id)) throw FormatException('Cycle at $id.');
    var best = (ms: 0, path: <String>[]);
    for (final dep in steps[id]?.needs ?? const <String>[]) {
      final candidate = visit(dep);
      if (candidate.ms > best.ms) best = candidate;
    }
    visiting.remove(id);
    return memo[id] = (
      ms: best.ms + (durations[id] ?? 0),
      path: [...best.path, id],
    );
  }

  var critical = (ms: 0, path: <String>[]);
  for (final id in steps.keys) {
    final candidate = visit(id);
    if (candidate.ms > critical.ms) critical = candidate;
  }
  final cache = <String, String>{};
  for (final event in run.events) {
    if (event.stepId != null && event.cacheStatus != null) {
      cache[event.stepId!] = event.cacheStatus!.name;
    }
  }
  return {
    'version': 1,
    'runId': run.runId,
    'durationMs': run.durationMs,
    'criticalPathMs': critical.ms,
    'criticalPath': critical.path,
    'steps': {
      for (final id in durations.keys)
        id: {
          'durationMs': durations[id],
          if (cache.containsKey(id)) 'cache': cache[id],
        },
    },
    'note':
        'Critical path uses recorded durations and configured dependencies; resource waits are excluded.',
  };
}

/// Reads a version-1 toolchain lockfile, rejecting malformed entries.
Map<String, String> readToolchainLock(String contents) {
  final data = jsonDecode(contents);
  if (data is! Map || data['version'] != 1 || data['tools'] is! Map) {
    throw const FormatException('Invalid toolchain lockfile.');
  }
  final result = <String, String>{};
  for (final entry in (data['tools'] as Map).entries) {
    if (entry.key is! String ||
        entry.value is! String ||
        !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(entry.key as String) ||
        (entry.value as String).isEmpty) {
      throw const FormatException('Invalid tool version.');
    }
    result[entry.key as String] = entry.value as String;
  }
  if (result.isEmpty) throw const FormatException('Toolchain lock is empty.');
  return result;
}
