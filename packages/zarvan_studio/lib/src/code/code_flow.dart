import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;

/// A function (or Dart file) summarized in Studio's code-flow graph.
class CodeFlowFunction {
  const CodeFlowFunction({
    required this.id,
    required this.name,
    required this.signature,
    required this.filePath,
    required this.scope,
    required this.line,
    required this.endLine,
    required this.status,
    required this.nodes,
    this.isFile = false,
  });

  final String id;
  final String name;
  final String signature;
  final String filePath;
  final String scope;
  final int line;
  final int endLine;
  final String status;
  final List<CodeFlowNode> nodes;

  /// Whether this node represents a Dart file in the dependency view.
  final bool isFile;
}

/// A single control-flow or statement node within a [CodeFlowFunction].
class CodeFlowNode {
  const CodeFlowNode({
    required this.label,
    required this.kind,
    required this.line,
    this.calls = const [],
  });
  final String label;
  final String kind;
  final int line;
  final List<CodeFlowCall> calls;
}

/// A call site referenced by a [CodeFlowNode].
class CodeFlowCall {
  const CodeFlowCall(this.name, this.line);
  final String name;
  final int line;
}

/// A named root directory grouping functions in the code-flow browser.
class CodeFlowGroup {
  const CodeFlowGroup({
    required this.name,
    required this.scope,
    required this.rootPath,
  });
  final String name;
  final String scope;
  final String rootPath;
}

/// Reads only package metadata and directory names; used for the instant overview.
Future<List<CodeFlowGroup>> loadCodeFlowOverview(String root) async {
  final normalizedRoot = p.normalize(p.absolute(root));
  final groups = <CodeFlowGroup>[
    CodeFlowGroup(
      name: p.basename(normalizedRoot),
      scope: 'Project',
      rootPath: normalizedRoot,
    ),
  ];
  final packageConfig = File(
    p.join(normalizedRoot, '.dart_tool', 'package_config.json'),
  );
  if (!await packageConfig.exists()) return groups;
  try {
    final config = jsonDecode(await packageConfig.readAsString()) as Map;
    final packages = (config['packages'] as List? ?? const []).whereType<Map>();
    for (final entry in packages) {
      final name = entry['name'];
      final rootUri = entry['rootUri'];
      if (name is! String ||
          !name.startsWith('zarvan_') ||
          rootUri is! String) {
        continue;
      }
      final packageRoot = packageConfig.uri.resolve(rootUri).toFilePath();
      final libPath = p.join(packageRoot, 'lib');
      if (await Directory(libPath).exists()) {
        groups.add(
          CodeFlowGroup(name: name, scope: 'Engine · $name', rootPath: libPath),
        );
      }
    }
  } on Object {
    // Keep the project overview usable when package metadata is unavailable.
  }
  return groups;
}

Future<List<CodeFlowFunction>> loadCodeFlowScope({
  required String rootPath,
  required String scope,
  required String currentFile,
  required String currentSource,
  Map<int, String> currentLineStatuses = const {},
}) async {
  final sources = <String, String>{};
  final scopes = <String, String>{};
  await CodeFlowProjectIndex._readDartFiles(
    Directory(rootPath),
    scope,
    sources,
    scopes,
  );
  final active = p.normalize(p.absolute(currentFile));
  if (p.isWithin(p.normalize(p.absolute(rootPath)), active)) {
    sources[active] = currentSource;
    scopes[active] = scope;
  }
  final functions = <CodeFlowFunction>[];
  var count = 0;
  for (final entry in sources.entries) {
    functions.addAll(
      parseCodeFlow(
        entry.value,
        filePath: entry.key,
        scope: scopes[entry.key] ?? scope,
        lineStatuses: entry.key == active ? currentLineStatuses : const {},
      ),
    );
    if (++count % 12 == 0) await Future<void>.delayed(Duration.zero);
  }
  functions.addAll(await _scriptDependencies(sources, scope, rootPath));
  functions.sort(_compareFunctions);
  return functions;
}

/// Builds file links from Dart import, export and part directives.
Future<List<CodeFlowFunction>> _scriptDependencies(
  Map<String, String> sources,
  String scope,
  String root,
) async {
  final packageRoots = <String, Uri>{};
  final config = File(p.join(root, '.dart_tool', 'package_config.json'));
  try {
    if (await config.exists()) {
      final json = jsonDecode(await config.readAsString()) as Map;
      for (final entry
          in (json['packages'] as List? ?? const []).whereType<Map>()) {
        final name = entry['name'];
        final rootUri = entry['rootUri'];
        final packageUri = entry['packageUri'];
        if (name is String && rootUri is String) {
          packageRoots[name] = config.uri
              .resolve(rootUri)
              .resolve(packageUri is String ? packageUri : 'lib/');
        }
      }
    }
  } on Object {
    // Relative imports remain available without package metadata.
  }
  String? resolve(String file, String reference) {
    try {
      final uri = Uri.parse(reference);
      Uri resolved;
      if (uri.scheme == 'package') {
        final parts = uri.path.split('/');
        if (parts.length < 2) return null;
        final base = packageRoots[parts.first];
        if (base == null) return null;
        resolved = base.resolve(parts.skip(1).join('/'));
      } else {
        if (uri.hasScheme) return null;
        resolved = File(file).uri.resolveUri(uri);
      }
      final path = p.normalize(p.absolute(resolved.toFilePath()));
      return sources.containsKey(path) ? path : null;
    } on Object {
      return null;
    }
  }

  final files = <CodeFlowFunction>[];
  var count = 0;
  for (final entry in sources.entries) {
    final unit = parseString(
      content: entry.value,
      throwIfDiagnostics: false,
    ).unit;
    final targets = <String>{};
    final calls = <CodeFlowCall>[];
    for (final directive in unit.directives) {
      final String? reference = switch (directive) {
        ImportDirective() => directive.uri.stringValue,
        ExportDirective() => directive.uri.stringValue,
        PartDirective() => directive.uri.stringValue,
        _ => null,
      };
      if (reference == null) continue;
      final target = resolve(entry.key, reference);
      if (target != null && target != entry.key && targets.add(target)) {
        calls.add(CodeFlowCall(target, _lineAt(entry.value, directive.offset)));
      }
    }
    files.add(
      CodeFlowFunction(
        id: entry.key,
        name: p.basename(entry.key),
        signature: p.relative(entry.key, from: root),
        filePath: entry.key,
        scope: scope,
        line: 0,
        endLine: 0,
        status: 'unchecked',
        isFile: true,
        nodes: [
          CodeFlowNode(
            label: 'Imports and exports',
            kind: 'dependencies',
            line: 0,
            calls: calls,
          ),
        ],
      ),
    );
    if (++count % 12 == 0) await Future<void>.delayed(Duration.zero);
  }
  return files;
}

/// Holds the source graph for a project and its resolved ZARVAN engine packages.
/// The index scans disk once; edits to the active buffer only reparse that file.
class CodeFlowProjectIndex {
  CodeFlowProjectIndex._(
    this.root,
    this.currentFile,
    this._sources,
    this._scopes,
    this.functions,
  );

  final String root;
  final String currentFile;
  final Map<String, String> _sources;
  final Map<String, String> _scopes;
  List<CodeFlowFunction> functions;

  static Future<CodeFlowProjectIndex> load({
    required String root,
    required String currentFile,
    required String currentSource,
    Map<int, String> currentLineStatuses = const {},
  }) async {
    final normalizedRoot = p.normalize(p.absolute(root));
    final sources = <String, String>{};
    final scopes = <String, String>{};
    await _readDartFiles(Directory(normalizedRoot), 'Project', sources, scopes);
    final packageConfig = File(
      p.join(normalizedRoot, '.dart_tool', 'package_config.json'),
    );
    if (await packageConfig.exists()) {
      try {
        final config = jsonDecode(await packageConfig.readAsString()) as Map;
        final entries = (config['packages'] as List? ?? const [])
            .whereType<Map>();
        for (final entry in entries) {
          final name = entry['name'];
          if (name is! String || !name.startsWith('zarvan_')) continue;
          final rootUri = entry['rootUri'];
          if (rootUri is! String) continue;
          final packageRoot = packageConfig.uri.resolve(rootUri).toFilePath();
          await _readDartFiles(
            Directory(p.join(packageRoot, 'lib')),
            'Engine · $name',
            sources,
            scopes,
          );
        }
      } on Object {
        // A missing or malformed package config leaves project source available.
      }
    }
    final active = p.normalize(p.absolute(currentFile));
    sources[active] = currentSource;
    scopes.putIfAbsent(active, () => 'Project');
    final allFunctions = <CodeFlowFunction>[];
    var parsedFiles = 0;
    for (final entry in sources.entries) {
      allFunctions.addAll(
        parseCodeFlow(
          entry.value,
          filePath: entry.key,
          scope: scopes[entry.key] ?? 'Project',
          lineStatuses: entry.key == active ? currentLineStatuses : const {},
        ),
      );
      if (++parsedFiles % 12 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    allFunctions.sort(_compareFunctions);
    return CodeFlowProjectIndex._(
      normalizedRoot,
      active,
      sources,
      scopes,
      allFunctions,
    );
  }

  void updateCurrent(String source, Map<int, String> lineStatuses) {
    _sources[currentFile] = source;
    functions = [
      ...functions.where((function) => function.filePath != currentFile),
      ...parseCodeFlow(
        source,
        filePath: currentFile,
        scope: _scopes[currentFile] ?? 'Project',
        lineStatuses: lineStatuses,
      ),
    ]..sort(_compareFunctions);
  }

  static Future<void> _readDartFiles(
    Directory directory,
    String scope,
    Map<String, String> sources,
    Map<String, String> scopes,
  ) async {
    if (!await directory.exists()) return;
    final pending = <Directory>[directory];
    const ignored = {
      '.git',
      '.dart_tool',
      '.idea',
      'build',
      'Pods',
      '.symlinks',
      '.flutter-plugins',
      '.flutter-plugins-dependencies',
    };
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      await for (final entity in current.list(followLinks: false)) {
        if (entity is Directory) {
          if (!ignored.contains(p.basename(entity.path))) pending.add(entity);
          continue;
        }
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final filename = p.basename(entity.path);
        if (filename.endsWith('.g.dart') ||
            filename.endsWith('.freezed.dart')) {
          continue;
        }
        try {
          final normalized = p.normalize(p.absolute(entity.path));
          sources[normalized] = await entity.readAsString();
          scopes[normalized] = scope;
        } on Object {
          // Unreadable generated/cache files do not prevent the rest of the graph.
        }
      }
    }
  }
}

List<CodeFlowFunction> parseCodeFlow(
  String source, {
  required String filePath,
  required String scope,
  Map<int, String> lineStatuses = const {},
}) {
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  final declarations = <_FunctionDeclaration>[];
  parsed.unit.visitChildren(_DeclarationCollector(declarations));
  return [
    for (final declaration in declarations)
      CodeFlowFunction(
        id: '$filePath#${declaration.name}:${declaration.offset}',
        name: declaration.name,
        signature: declaration.signature,
        filePath: filePath,
        scope: scope,
        line: _lineAt(source, declaration.offset),
        endLine: _lineAt(source, declaration.endOffset),
        status: _functionStatus(
          declaration,
          lineStatuses,
          parsed.errors.isNotEmpty,
          source,
        ),
        nodes: _flowNodes(declaration.body, source),
      ),
  ];
}

String _functionStatus(
  _FunctionDeclaration declaration,
  Map<int, String> statuses,
  bool hasSyntaxErrors,
  String source,
) {
  final first = _lineAt(source, declaration.offset);
  final last = _lineAt(source, declaration.endOffset);
  final known = statuses.entries
      .where((entry) => entry.key >= first && entry.key <= last)
      .map((entry) => entry.value);
  if (known.contains('error') || (hasSyntaxErrors && known.isEmpty)) {
    return 'error';
  }
  if (known.contains('warning')) return 'warning';
  if (known.isNotEmpty) return 'ok';
  return 'unchecked';
}

class _FunctionDeclaration {
  const _FunctionDeclaration(
    this.name,
    this.signature,
    this.offset,
    this.endOffset,
    this.body,
  );
  final String name;
  final String signature;
  final int offset;
  final int endOffset;
  final FunctionBody body;
}

class _DeclarationCollector extends RecursiveAstVisitor<void> {
  _DeclarationCollector(this.declarations);
  final List<_FunctionDeclaration> declarations;

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    declarations.add(
      _FunctionDeclaration(
        node.name.lexeme,
        node.toSource().split('{').first.trim(),
        node.offset,
        node.end,
        node.functionExpression.body,
      ),
    );
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    declarations.add(
      _FunctionDeclaration(
        node.name.lexeme,
        node.toSource().split('{').first.trim(),
        node.offset,
        node.end,
        node.body,
      ),
    );
    super.visitMethodDeclaration(node);
  }
}

List<CodeFlowNode> _flowNodes(FunctionBody body, String source) {
  final result = <CodeFlowNode>[];
  late void Function(Statement, {String branch}) add;
  late void Function(Statement, String) addNested;
  add = (Statement statement, {String branch = ''}) {
    final label = switch (statement) {
      IfStatement() => 'if (${statement.expression.toSource()})',
      ForStatement() => 'for (${statement.forLoopParts.toSource()})',
      WhileStatement() => 'while (${statement.condition.toSource()})',
      DoStatement() => 'do while (${statement.condition.toSource()})',
      SwitchStatement() => 'switch (${statement.expression.toSource()})',
      TryStatement() => 'try',
      ReturnStatement() =>
        statement.expression == null
            ? 'return'
            : 'return ${statement.expression!.toSource()}',
      ExpressionStatement(expression: ThrowExpression(:final expression)) =>
        'throw ${expression.toSource()}',
      _ => statement.toSource().replaceAll(RegExp(r'\s+'), ' ').trim(),
    };
    result.add(
      _node(statement, _kind(statement), source, prefix: branch, label: label),
    );
    if (statement is IfStatement) {
      addNested(statement.thenStatement, 'true');
      final otherwise = statement.elseStatement;
      if (otherwise != null) {
        addNested(otherwise, 'false');
      }
    } else if (statement is ForStatement ||
        statement is WhileStatement ||
        statement is DoStatement) {
      addNested(
        statement is ForStatement
            ? statement.body
            : statement is WhileStatement
            ? statement.body
            : (statement as DoStatement).body,
        'loop body',
      );
    } else if (statement is SwitchStatement) {
      for (final member in statement.members) {
        final caseLabel = member is SwitchCase
            ? 'case ${member.expression.toSource()}'
            : 'default';
        for (final child in member.statements) {
          add(child, branch: caseLabel);
        }
      }
    } else if (statement is TryStatement) {
      addNested(statement.body, 'try body');
      for (final clause in statement.catchClauses) {
        addNested(clause.body, 'catch');
      }
      final finalBlock = statement.finallyBlock;
      if (finalBlock != null) {
        addNested(finalBlock, 'finally');
      }
    }
  };

  addNested = (Statement statement, String branch) {
    if (statement is Block) {
      for (final child in statement.statements) {
        add(child, branch: branch);
      }
    } else {
      add(statement, branch: branch);
    }
  };

  if (body is ExpressionFunctionBody) {
    result.add(_node(body.expression, 'return', source));
  } else if (body is BlockFunctionBody) {
    for (final statement in body.block.statements) {
      add(statement);
    }
  }
  return result;
}

String _kind(Statement statement) {
  if (statement is IfStatement || statement is SwitchStatement) return 'branch';
  if (statement is ForStatement ||
      statement is WhileStatement ||
      statement is DoStatement) {
    return 'loop';
  }
  if (statement is ReturnStatement ||
      (statement is ExpressionStatement &&
          statement.expression is ThrowExpression)) {
    return 'exit';
  }
  if (statement is TryStatement) return 'try';
  return 'step';
}

CodeFlowNode _node(
  AstNode node,
  String kind,
  String source, {
  String prefix = '',
  String? label,
}) {
  final calls = <CodeFlowCall>[];
  node.accept(_CallCollector(calls, source));
  final text = label ?? node.toSource().replaceAll(RegExp(r'\s+'), ' ').trim();
  return CodeFlowNode(
    label: prefix.isEmpty ? text : '$prefix · $text',
    kind: kind,
    line: _lineAt(source, node.offset),
    calls: calls,
  );
}

class _CallCollector extends RecursiveAstVisitor<void> {
  _CallCollector(this.calls, this.source);
  final List<CodeFlowCall> calls;
  final String source;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    calls.add(CodeFlowCall(node.methodName.name, _lineAt(source, node.offset)));
    super.visitMethodInvocation(node);
  }

  @override
  void visitFunctionExpressionInvocation(FunctionExpressionInvocation node) {
    final name = node.function.toSource();
    calls.add(CodeFlowCall(name, _lineAt(source, node.offset)));
    super.visitFunctionExpressionInvocation(node);
  }
}

int _lineAt(String source, int offset) =>
    '\n'.allMatches(source.substring(0, offset.clamp(0, source.length))).length;

int _compareFunctions(CodeFlowFunction a, CodeFlowFunction b) {
  final scope = a.scope.compareTo(b.scope);
  if (scope != 0) return scope;
  final file = a.filePath.compareTo(b.filePath);
  return file != 0 ? file : a.line.compareTo(b.line);
}
