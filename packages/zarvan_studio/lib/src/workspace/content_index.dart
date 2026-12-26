import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_core/zarvan_core_ops.dart';

/// Project content categories, independent of a level directory.
enum ContentKind { dart, json, image, audio, configuration, other }

/// A file in the project workspace.
class ContentFile {
  const ContentFile(this.path, this.kind);
  final String path;
  final ContentKind kind;
}

/// A resolved file reference and its source location.
class ContentLink {
  const ContentLink(this.source, this.target, this.line);
  final String source;
  final String target;
  final int line;
}

/// A snapshot of project files and references. Paths are project relative.
class ContentIndex {
  ContentIndex(this.files, this.links, this.problems);

  final List<ContentFile> files;
  final List<ContentLink> links;
  final List<String> problems;

  Iterable<ContentLink> outgoing(String path) =>
      links.where((link) => link.source == path);
  Iterable<ContentLink> incoming(String path) =>
      links.where((link) => link.target == path);

  /// Indexes Dart directives and JSON string values that resolve to real files.
  /// Unresolved strings are not assumed to be references.
  static Future<ContentIndex> read(String root) async {
    final absolute = p.normalize(p.absolute(root));
    final files = [
      for (final entry in listProjectTree(absolute))
        if (!entry.isDirectory)
          ContentFile(entry.relativePath, contentKind(entry.relativePath)),
    ];
    final known = {for (final file in files) p.normalize(file.path)};
    final links = <ContentLink>[];
    final problems = <String>[];
    final packages = <String, String>{};
    final config = File(p.join(absolute, '.dart_tool', 'package_config.json'));
    try {
      if (await config.exists()) {
        final data = jsonDecode(await config.readAsString()) as Map;
        for (final item in (data['packages'] as List).whereType<Map>()) {
          if (item['name'] is String && item['rootUri'] is String) {
            final uri = config.uri.resolve(item['rootUri'] as String)
                .resolve(item['packageUri'] as String? ?? 'lib/');
            if (uri.scheme == 'file') packages[item['name'] as String] = uri.toFilePath();
          }
        }
      }
    } on Object catch (error) {
      problems.add('Package configuration: $error');
    }
    String? resolve(String source, String value) {
      if (value.isEmpty || value.contains('\\')) return null;
      try {
        final uri = Uri.parse(value);
        String? candidate;
        if (uri.scheme == 'package') {
          final parts = uri.path.split('/');
          final base = packages[parts.first];
          if (base != null && parts.length > 1) candidate = p.joinAll([base, ...parts.skip(1)]);
        } else if (uri.hasScheme || uri.hasQuery || uri.hasFragment || p.isAbsolute(value)) {
          return null;
        } else {
          candidate = p.join(absolute, value);
          final relative = p.join(absolute, p.dirname(source), value);
          if (!known.contains(p.relative(p.normalize(candidate), from: absolute))) candidate = relative;
        }
        if (candidate == null) return null;
        final path = p.normalize(p.relative(p.normalize(candidate), from: absolute));
        return known.contains(path) ? path : null;
      } on Object {
        return null;
      }
    }
    for (final file in files) {
      if (file.kind != ContentKind.dart && file.kind != ContentKind.json) continue;
      try {
        final text = await File(p.join(absolute, file.path)).readAsString();
        final seen = <String>{};
        void add(String value, int line) {
          final target = resolve(file.path, value);
          if (target != null && target != file.path && seen.add(target)) {
            links.add(ContentLink(file.path, target, line));
          }
        }
        if (file.kind == ContentKind.dart) {
          final result = parseString(content: text, throwIfDiagnostics: false);
          for (final directive in result.unit.directives) {
            final value = switch (directive) {
              ImportDirective() => directive.uri.stringValue,
              ExportDirective() => directive.uri.stringValue,
              PartDirective() => directive.uri.stringValue,
              _ => null,
            };
            if (value != null) add(value, result.lineInfo.getLocation(directive.offset).lineNumber);
          }
        } else {
          // Decode first so malformed documents never produce speculative links.
          jsonDecode(text);
          final strings = RegExp(r'"(?:\\.|[^"\\])*"').allMatches(text);
          for (final match in strings) {
            final after = text.substring(match.end).trimLeft();
            if (after.startsWith(':')) continue;
            final value = jsonDecode(match.group(0)!);
            if (value is String) {
              final line = '\n'.allMatches(text.substring(0, match.start)).length + 1;
              add(value, line);
            }
          }
        }
      } on Object catch (error) {
        problems.add('${file.path}: $error');
      }
    }
    return ContentIndex(files, links, problems);
  }
}

/// Classifies files without requiring any particular project layout.
ContentKind contentKind(String path) {
  final ext = p.extension(path).toLowerCase();
  if (ext == '.dart') return ContentKind.dart;
  if (ext == '.json') return ContentKind.json;
  if (['.png', '.jpg', '.jpeg', '.gif', '.webp', '.svg'].contains(ext)) return ContentKind.image;
  if (['.wav', '.mp3', '.ogg', '.flac', '.m4a'].contains(ext)) return ContentKind.audio;
  if (['.yaml', '.yml', '.toml'].contains(ext)) return ContentKind.configuration;
  return ContentKind.other;
}
