import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:path/path.dart' as p;

import '../assets/asset_index.dart';
import '../assets/asset_references.dart';
import '../graph/graph_editor.dart';
import '../plugins/studio_plugins.dart';
import 'studio_project.dart';

/// One problem found in a project file, from either a level or a graph, so the two
/// can be listed together and a click can open the right file.
class ProjectProblem {
  /// Path relative to the project root.
  final String file;
  final String message;
  final bool isError;

  /// Which kind of file it came from.
  final ProblemSource source;

  /// For level problems, the entity index; for graph problems, -1.
  final int entityIndex;

  /// For graph problems, the offending node id.
  final String? nodeId;

  /// For level problems, the component containing the invalid value.
  final String? component;

  /// For schema validation problems, the field named by the issue.
  final String? field;

  const ProjectProblem({
    required this.file,
    required this.message,
    required this.isError,
    required this.source,
    this.entityIndex = -1,
    this.nodeId,
    this.component,
    this.field,
  });

  @override
  String toString() => '$file: $message';
}

enum ProblemSource { level, graph }

/// Validates every level and graph in [project] and returns all problems, levels
/// first and each group in path order.
///
/// A file that can't be read or isn't valid JSON is itself reported as an error
/// rather than crashing the scan - the point of the list is to find broken files.
List<ProjectProblem> collectProjectProblems(StudioProject project) {
  final problems = <ProjectProblem>[];
  final validator = LevelValidator.forSchemas(StudioPlugins.schemas);
  final atlasRegions = AssetIndex.scan(project.root).declaredRegions;

  for (final relative in project.levelPaths()) {
    final decoded = _decode(project.root, relative);
    if (decoded is String) {
      problems.add(
        ProjectProblem(
          file: relative,
          message: decoded,
          isError: true,
          source: ProblemSource.level,
        ),
      );
      continue;
    }
    // Custom game JSON under assets/levels/ (no entities list) is not an
    // engine LevelDocument — skip rather than reporting a false "missing
    // entities" error for every Mobarez-style wave file.
    if (!Level.looksLikeDocument(decoded)) continue;
    try {
      final document = LevelDocument.fromJson(decoded as Map<String, dynamic>);
      for (final issue in [
        ...validator.validate(document),
        ...checkAssetReferences(document, atlasRegions),
      ]) {
        problems.add(
          ProjectProblem(
            file: relative,
            message: issue.toString(),
            isError: issue.severity == IssueSeverity.error,
            source: ProblemSource.level,
            entityIndex: issue.entityIndex,
            component: issue.component,
            field: _fieldNamedByIssue(issue),
          ),
        );
      }
    } on Object catch (e) {
      problems.add(
        ProjectProblem(
          file: relative,
          message: 'not a valid level: $e',
          isError: true,
          source: ProblemSource.level,
        ),
      );
    }
  }

  for (final relative in project.graphPaths()) {
    final decoded = _decode(project.root, relative);
    if (decoded is String) {
      problems.add(
        ProjectProblem(
          file: relative,
          message: decoded,
          isError: true,
          source: ProblemSource.graph,
        ),
      );
      continue;
    }
    try {
      final editor = GraphEditor.fromDocument(
        GraphDocument.fromJson(decoded as Map<String, dynamic>),
      );
      for (final issue in editor.validate()) {
        problems.add(
          ProjectProblem(
            file: relative,
            message: issue.toString(),
            isError: issue.kind != GraphIssueKind.unreachableNode,
            source: ProblemSource.graph,
            nodeId: issue.nodeId,
          ),
        );
      }
    } on Object catch (e) {
      problems.add(
        ProjectProblem(
          file: relative,
          message: 'not a valid graph: $e',
          isError: true,
          source: ProblemSource.graph,
        ),
      );
    }
  }
  return problems;
}

String? _fieldNamedByIssue(LevelIssue issue) {
  final component = issue.component;
  if (component == null) return null;
  final fields = StudioPlugins.schemas[component]?.fields ?? const [];
  for (final field in fields) {
    if (issue.message.startsWith('${field.name} ') ||
        issue.message.contains('"${field.name}"')) {
      return field.name;
    }
  }
  return null;
}

/// The decoded JSON of [relative], or an error message string when it can't be
/// read or parsed.
Object _decode(String root, String relative) {
  try {
    final text = File(p.join(root, relative)).readAsStringSync();
    final json = jsonDecode(text);
    return json is Map<String, dynamic>
        ? json
        : 'the file is not a JSON object';
  } on FormatException catch (e) {
    return 'is not valid JSON (${e.message})';
  } on FileSystemException catch (e) {
    return 'could not be read (${e.message})';
  }
}
