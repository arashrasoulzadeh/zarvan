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

/// Identifies which project asset category produced a [ProjectProblem].
enum ProblemSource { level, graph }

/// One project scan shared by the Engine summary and its content checks.
typedef ProjectAudit = ({
  List<ProjectProblem> problems,
  int levelCount,
  int graphCount,
});

/// Snapshots built-in and package-provided graph node definitions for a scan.
Map<GraphType, Map<String, NodeKind>> snapshotProjectGraphKinds() => {
  for (final type in GraphType.values)
    type: {...type.registry, ...StudioPlugins.nodeKindsFor(type)},
};

/// Counts and validates project content from the same file listing.
ProjectAudit collectProjectAudit(
  StudioProject project, {
  Map<String, ComponentSchema>? schemas,
  Map<GraphType, Map<String, NodeKind>>? graphKinds,
}) {
  final levels = project.levelPaths();
  final graphs = project.graphPaths();
  final componentSchemas = schemas ?? StudioPlugins.schemas;
  final nodeKinds = graphKinds ?? snapshotProjectGraphKinds();
  return (
    problems: _collectProjectProblems(
      project,
      levels,
      graphs,
      componentSchemas,
      nodeKinds,
    ),
    levelCount: levels.length,
    graphCount: graphs.length,
  );
}

/// Validates every level and graph in [project] and returns all problems, levels
/// first and each group in path order.
///
/// A file that can't be read or isn't valid JSON is itself reported as an error
/// rather than crashing the scan - the point of the list is to find broken files.
List<ProjectProblem> collectProjectProblems(StudioProject project) =>
    _collectProjectProblems(
      project,
      project.levelPaths(),
      project.graphPaths(),
      StudioPlugins.schemas,
      snapshotProjectGraphKinds(),
    );

List<ProjectProblem> _collectProjectProblems(
  StudioProject project,
  List<String> levels,
  List<String> graphs,
  Map<String, ComponentSchema> schemas,
  Map<GraphType, Map<String, NodeKind>> graphKinds,
) {
  final problems = <ProjectProblem>[];
  final validator = LevelValidator.forSchemas(schemas);
  final atlasRegions = AssetIndex.scan(project.root).declaredRegions;

  for (final relative in levels) {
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
            field: fieldNamedByLevelIssue(issue, schemas),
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

  for (final relative in graphs) {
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
      final document = GraphDocument.fromJson(decoded as Map<String, dynamic>);
      final editor = GraphEditor.fromDocument(
        document,
        registry: graphKinds[document.type],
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

/// Extracts the top-level component field name referenced by a [LevelIssue],
/// matching direct field prefixes, nested list/object paths (`tiles[3]`,
/// `clip.frameRegions`, `orders[0].col`), quoted names, and asset-reference
/// diagnostics (`atlasId: ...`, `region: ...`).
String? fieldNamedByLevelIssue(
  LevelIssue issue,
  Map<String, ComponentSchema> schemas,
) {
  final component = issue.component;
  if (component == null) return null;
  final fields = schemas[component]?.fields ?? const [];
  final message = issue.message;
  for (final field in fields) {
    final name = field.name;
    if (message.startsWith('$name ') ||
        message.startsWith('$name[') ||
        message.startsWith('$name.') ||
        message.startsWith('$name:') ||
        message.contains('"$name"')) {
      return name;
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
