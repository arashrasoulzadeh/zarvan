import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_studio/studio_ui.dart';

import '../prefs/strings.dart';

typedef StudioDiagnosticLocationOpener =
    void Function(String file, int line, int column);

/// The severity parsed from compiler or pipeline output.
enum StudioDiagnosticSeverity { error, warning, info }

/// One actionable issue extracted from a project command's output.
class StudioDiagnostic {
  const StudioDiagnostic({
    required this.severity,
    required this.message,
    this.file,
    this.line,
    this.column,
    this.locationText,
    this.stepId,
  });

  final StudioDiagnosticSeverity severity;
  final String message;
  final String? file;
  final int? line;
  final int? column;
  final String? locationText;
  final String? stepId;
}

/// Presents diagnostics from terminal commands, build output, or play-test logs.
Future<void> showStudioDiagnostics(
  BuildContext context,
  List<StudioDiagnostic> diagnostics, {
  required String title,
  StudioDiagnosticLocationOpener? onOpenLocation,
}) => showDialog<void>(
  context: context,
  builder: (dialogContext) {
    final viewport = MediaQuery.sizeOf(dialogContext);
    final contentWidth = (viewport.width - 48).clamp(0.0, 580.0).toDouble();
    final contentHeight = (viewport.height - 200)
        .clamp(120.0, 360.0)
        .toDouble();
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      title: Text('${diagnostics.length} $title'),
      content: SizedBox(
        width: contentWidth,
        height: contentHeight,
        child: diagnostics.isEmpty
            ? Center(child: Text(StudioStrings.t('diagnostics.empty')))
            : ListView.builder(
                itemCount: diagnostics.length,
                itemBuilder: (context, index) {
                  final diagnostic = diagnostics[index];
                  final location = diagnostic.file == null
                      ? diagnostic.locationText == null
                            ? diagnostic.stepId ??
                                  StudioStrings.t('diagnostics.projectCommand')
                            : '${diagnostic.locationText}:${diagnostic.line ?? 1}:${diagnostic.column ?? 1}'
                      : '${diagnostic.file}:${diagnostic.line ?? 1}:${diagnostic.column ?? 1}';
                  final canOpen =
                      diagnostic.file != null && onOpenLocation != null;
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      switch (diagnostic.severity) {
                        StudioDiagnosticSeverity.error => Icons.error_outline,
                        StudioDiagnosticSeverity.warning =>
                          Icons.warning_amber_outlined,
                        StudioDiagnosticSeverity.info => Icons.info_outline,
                      },
                      color: switch (diagnostic.severity) {
                        StudioDiagnosticSeverity.error => Theme.of(
                          context,
                        ).colorScheme.error,
                        StudioDiagnosticSeverity.warning => Theme.of(
                          context,
                        ).colorScheme.tertiary,
                        StudioDiagnosticSeverity.info => Theme.of(
                          context,
                        ).colorScheme.primary,
                      },
                    ),
                    title: Text(
                      diagnostic.message,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(location),
                    trailing: canOpen
                        ? const Icon(Icons.open_in_new, size: 16)
                        : null,
                    onTap: canOpen
                        ? () {
                            Navigator.of(dialogContext).pop();
                            onOpenLocation(
                              diagnostic.file!,
                              (diagnostic.line ?? 1) - 1,
                              (diagnostic.column ?? 1) - 1,
                            );
                          }
                        : null,
                  );
                },
              ),
      ),
      actions: [
        dialogContext.zarvanUi.button(
          variant: ZarvanActionVariant.quiet,
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(StudioStrings.t('common.close')),
        ),
      ],
    );
  },
);

/// Extracts compiler locations and failed pipeline events from a terminal transcript.
/// Locations are project-relative; paths outside [projectRoot] remain visible as
/// text-only diagnostics and cannot be opened from the panel.
List<StudioDiagnostic> parseStudioDiagnostics(
  String transcript, {
  required String projectRoot,
}) {
  final diagnostics = <StudioDiagnostic>[];
  final seen = <String>{};

  void add(StudioDiagnostic diagnostic) {
    final key = [
      diagnostic.severity.name,
      diagnostic.file,
      diagnostic.line,
      diagnostic.column,
      diagnostic.locationText,
      diagnostic.stepId,
      diagnostic.message,
    ].join('|');
    if (seen.add(key)) diagnostics.add(diagnostic);
  }

  final packageRoots = _loadPackageRoots(projectRoot);
  var pipelineFailureSeen = false;
  final transcriptLines = transcript.split('\n');
  for (var index = 0; index < transcriptLines.length; index++) {
    final rawLine = transcriptLines[index];
    var line = _cleanDiagnosticLine(rawLine);
    if (line.isEmpty) continue;

    if (_cmakeHeaderWithoutDetail.hasMatch(line)) {
      final details = <String>[];
      var lastDetailLine = index;
      for (var next = index + 1; next < transcriptLines.length; next++) {
        final rawDetail = _cleanDiagnosticLine(
          transcriptLines[next],
          preserveIndentation: true,
        );
        if (rawDetail.trim().isEmpty) continue;
        if (!RegExp(r'^\s').hasMatch(rawDetail)) break;
        details.add(rawDetail.trim());
        lastDetailLine = next;
      }
      if (details.isNotEmpty) {
        final detail = details.join(' ').replaceAll(RegExp(r'\s+'), ' ');
        line =
            '$line ${detail.length > 500 ? '${detail.substring(0, 497)}…' : detail}';
        index = lastDetailLine;
      }
    }

    final event = _pipelineEvent(line);
    if (event != null) {
      final kind = event['kind'];
      final stepId = event['stepId'] as String?;
      final eventMessage = event['message'] as String?;
      if ((kind == 'stepLog' || kind == 'stepFailed') && eventMessage != null) {
        final cleanedEvent = _cleanDiagnosticLine(eventMessage);
        final location =
            _compilerLocation(cleanedEvent) ??
            _runtimeLocation(cleanedEvent, projectRoot, packageRoots);
        if (location != null) {
          add(
            StudioDiagnostic(
              severity: location.severity,
              message: location.message,
              file: _projectRelativeFile(location.path, projectRoot),
              line: location.line,
              column: location.column,
              locationText: location.path,
              stepId: stepId,
            ),
          );
          if (kind == 'stepFailed') pipelineFailureSeen = true;
          continue;
        }
        if (kind == 'stepLog') {
          final plainEvent = _plainDiagnostic(cleanedEvent);
          if (plainEvent != null) {
            add(
              StudioDiagnostic(
                severity: plainEvent.severity,
                message: plainEvent.message,
                stepId: stepId,
              ),
            );
          }
          continue;
        }
      }
      if (kind == 'stepFailed' || kind == 'stepBlocked') {
        final message =
            eventMessage ?? StudioStrings.t('diagnostics.buildStepFailed');
        final severity = kind == 'stepBlocked'
            ? StudioDiagnosticSeverity.warning
            : StudioDiagnosticSeverity.error;
        add(
          StudioDiagnostic(
            severity: severity,
            message: message,
            stepId: stepId,
          ),
        );
        if (kind == 'stepFailed') pipelineFailureSeen = true;
      } else if (kind == 'pipelineFailed' && !pipelineFailureSeen) {
        add(
          StudioDiagnostic(
            severity: StudioDiagnosticSeverity.error,
            message: StudioStrings.t('diagnostics.pipelineFailed'),
          ),
        );
        pipelineFailureSeen = true;
      }
      continue;
    }

    final location = _compilerLocation(line);
    final runtimeLocation = location == null
        ? _runtimeLocation(line, projectRoot, packageRoots)
        : null;
    final found = location ?? runtimeLocation;
    if (found != null) {
      final relativeFile = _projectRelativeFile(found.path, projectRoot);
      add(
        StudioDiagnostic(
          severity: found.severity,
          message: found.message,
          file: relativeFile,
          line: found.line,
          column: found.column,
          locationText: found.path,
        ),
      );
      continue;
    }

    final plain = _plainDiagnostic(line);
    if (plain != null) {
      add(StudioDiagnostic(severity: plain.severity, message: plain.message));
    }
  }
  final exit = RegExp(
    r'^\[(?:play-test )?exited with code (-?\d+)\]$|^\[exit (-?\d+)\]$',
    multiLine: true,
  ).firstMatch(transcript);
  final exitCode = int.tryParse(exit?.group(1) ?? exit?.group(2) ?? '0');
  final failedToStart = RegExp(
    r'^\[failed to start: (.+)\]$',
    multiLine: true,
  ).firstMatch(transcript);
  if (diagnostics.every((d) => d.severity != StudioDiagnosticSeverity.error)) {
    if (failedToStart != null) {
      add(
        StudioDiagnostic(
          severity: StudioDiagnosticSeverity.error,
          message: StudioStrings.t('diagnostics.couldNotStartCommand', {
            'error': failedToStart.group(1)!,
          }),
        ),
      );
    } else if (exitCode != null && exitCode != 0) {
      add(
        StudioDiagnostic(
          severity: StudioDiagnosticSeverity.error,
          message: StudioStrings.t('diagnostics.commandExitedCode', {
            'code': exitCode,
          }),
        ),
      );
    }
  }
  return diagnostics;
}

final _cmakeHeaderWithoutDetail = RegExp(
  r'^CMake\s+(?:error|warning|deprecation warning)\s+(?:at|in)\s+.+?:\d+(?:\s+\([^)]*\))?:\s*$',
  caseSensitive: false,
);

String _cleanDiagnosticLine(String line, {bool preserveIndentation = false}) {
  final cleaned = line
      .replaceAll(RegExp(r'\x1B\[[0-?]*[ -/]*[@-~]'), '')
      .replaceFirst(RegExp(r'^\[\s*[+-]?\d+(?:\.\d+)?\s*(?:ms|µs)\]\s*'), '')
      .replaceFirst(
        RegExp(r'^(?:[IWEF]/flutter\s*\(\s*\d+\):\s*|flutter:\s*)'),
        '',
      );
  return preserveIndentation ? cleaned : cleaned.trim();
}

Map<String, dynamic>? _pipelineEvent(String line) {
  if (!line.startsWith('{')) return null;
  try {
    final decoded = jsonDecode(line);
    if (decoded is Map<String, dynamic> && decoded['kind'] is String) {
      return decoded;
    }
  } on FormatException {
    return null;
  }
  return null;
}

({
  String path,
  int line,
  int? column,
  StudioDiagnosticSeverity severity,
  String message,
})?
_compilerLocation(String text) {
  // CMake identifies configuration errors with a source position and may name
  // the command whose arguments failed: `CMake Error at CMakeLists.txt:18
  // (add_executable): ...`.
  final cmake = RegExp(
    r'^CMake\s+(?<severity>error|warning|deprecation warning)\s+(?:at|in)\s+(?<path>.+?):(?<line>\d+)(?:\s+\((?<command>[^)]*)\))?:\s*(?<message>.*)$',
    caseSensitive: false,
  ).firstMatch(text);
  if (cmake != null) {
    final severityText = cmake.namedGroup('severity')!;
    final detail = cmake.namedGroup('message')!.trim();
    final command = cmake.namedGroup('command')?.trim();
    return (
      path: cmake.namedGroup('path')!,
      line: int.parse(cmake.namedGroup('line')!),
      column: null,
      severity:
          severityText.toLowerCase() == 'warning' ||
              severityText.toLowerCase() == 'deprecation warning'
          ? StudioDiagnosticSeverity.warning
          : StudioDiagnosticSeverity.error,
      message: detail.isNotEmpty
          ? detail
          : command == null || command.isEmpty
          ? 'CMake $severityText'
          : 'CMake $severityText in $command',
    );
  }

  // Gradle identifies the build script location separately from the cause:
  // `Build file '/project/android/app/build.gradle' line: 24`.
  final gradleScript = RegExp(
    r"^(?:Build file|Script|Settings file) '(?<path>.+)' line:\s*(?<line>\d+)(?:,\s*column:\s*(?<column>\d+))?$",
    caseSensitive: false,
  ).firstMatch(text);
  if (gradleScript != null) {
    return (
      path: gradleScript.namedGroup('path')!,
      line: int.parse(gradleScript.namedGroup('line')!),
      column: int.tryParse(gradleScript.namedGroup('column') ?? ''),
      severity: StudioDiagnosticSeverity.error,
      message: StudioStrings.t('diagnostics.gradleConfigurationError'),
    );
  }

  final dart = RegExp(
    r'^(?<path>.+?\.[A-Za-z0-9_+-]+):(?<line>\d+):(?:(?<column>\d+):)?\s*(?<severity>Error|Warning|Info):\s*(?<message>.*)$',
    caseSensitive: false,
  ).firstMatch(text);
  if (dart != null) {
    return (
      path: dart.namedGroup('path')!,
      line: int.parse(dart.namedGroup('line')!),
      column: int.tryParse(dart.namedGroup('column') ?? ''),
      severity: _severity(dart.namedGroup('severity')!),
      message: dart.namedGroup('message')!,
    );
  }

  // Kotlin's compiler reports Android plugin errors with a URI and a
  // parenthesized source position, for example:
  // `e: file:///project/android/.../MainActivity.kt: (8, 12): ...`.
  final kotlinPosition = RegExp(
    r'^(?<kind>[ew]):\s*(?<path>.+?\.kts?):\s*\((?<line>\d+),\s*(?<column>\d+)\):\s*(?:(?<severity>error|warning):\s*)?(?<message>.*)$',
    caseSensitive: false,
  ).firstMatch(text);
  final kotlinColonPosition = RegExp(
    r'^(?<kind>[ew]):\s*(?<path>.+?\.kts?):(?<line>\d+):(?:(?<column>\d+):)?\s*(?:(?<severity>error|warning):\s*)?(?<message>.*)$',
    caseSensitive: false,
  ).firstMatch(text);
  final kotlin = kotlinPosition ?? kotlinColonPosition;
  if (kotlin != null) {
    final warning =
        kotlin.namedGroup('kind')!.toLowerCase() == 'w' ||
        kotlin.namedGroup('severity')?.toLowerCase() == 'warning';
    return (
      path: kotlin.namedGroup('path')!,
      line: int.parse(kotlin.namedGroup('line')!),
      column: int.tryParse(kotlin.namedGroup('column') ?? ''),
      severity: warning
          ? StudioDiagnosticSeverity.warning
          : StudioDiagnosticSeverity.error,
      message: kotlin.namedGroup('message')!,
    );
  }

  // Java's javac diagnostics use `File.java:line: error: ...` and omit the
  // column in the headline.
  final java = RegExp(
    r'^(?<path>.+?\.java):(?<line>\d+):\s*(?<severity>fatal error|error|warning|note):\s*(?<message>.*)$',
    caseSensitive: false,
  ).firstMatch(text);
  if (java != null) {
    return (
      path: java.namedGroup('path')!,
      line: int.parse(java.namedGroup('line')!),
      column: null,
      severity: _severity(java.namedGroup('severity')!),
      message: java.namedGroup('message')!,
    );
  }

  // MSVC, clang-cl, and Roslyn use `File.cpp(line,column): error C1234: ...`.
  final msvc = RegExp(
    r'^(?<path>.+?\.(?:c|cc|cpp|cxx|h|hh|hpp|hxx|ixx|m|mm|cs|fs|vb))\((?<line>\d+)(?:,(?<column>\d+))?\):\s*(?<severity>fatal error|error|warning|note)(?:\s+(?<code>[A-Za-z]+\d+))?:\s*(?<message>.*)$',
    caseSensitive: false,
  ).firstMatch(text);
  if (msvc != null) {
    final code = msvc.namedGroup('code');
    final message = msvc.namedGroup('message')!;
    return (
      path: msvc.namedGroup('path')!,
      line: int.parse(msvc.namedGroup('line')!),
      column: int.tryParse(msvc.namedGroup('column') ?? ''),
      severity: _severity(msvc.namedGroup('severity')!),
      message: code == null ? message : '$code: $message',
    );
  }

  final analyzer = RegExp(
    r'^(?<severity>error|warning|info)\s+•\s+(?<message>.+?)\s+•\s+(?<path>.+?):(?<line>\d+):(?<column>\d+)(?:\s+•.*)?$',
    caseSensitive: false,
  ).firstMatch(text);
  if (analyzer != null) {
    return (
      path: analyzer.namedGroup('path')!,
      line: int.parse(analyzer.namedGroup('line')!),
      column: int.parse(analyzer.namedGroup('column')!),
      severity: _severity(analyzer.namedGroup('severity')!),
      message: analyzer.namedGroup('message')!,
    );
  }

  // Recent `dart analyze` output uses:
  // `error - lib/file.dart:5:3 - [diagnostic_code] message - diagnostic_code`.
  final modernAnalyzer = RegExp(
    r'^(?<severity>error|warning|info)\s+-\s+(?<path>.+?):(?<line>\d+):(?<column>\d+)\s+-\s+(?<message>.+?)\s+-\s+(?<code>[A-Za-z][A-Za-z0-9_./-]*)$',
    caseSensitive: false,
  ).firstMatch(text);
  if (modernAnalyzer != null) {
    var message = modernAnalyzer.namedGroup('message')!.trim();
    final code = modernAnalyzer.namedGroup('code')!;
    final prefixedCode = RegExp(r'^\[(?<code>[^\]]+)\]\s*').firstMatch(message);
    if (prefixedCode?.namedGroup('code') == code) {
      message = message.substring(prefixedCode!.end);
    }
    return (
      path: modernAnalyzer.namedGroup('path')!,
      line: int.parse(modernAnalyzer.namedGroup('line')!),
      column: int.parse(modernAnalyzer.namedGroup('column')!),
      severity: _severity(modernAnalyzer.namedGroup('severity')!),
      message: message,
    );
  }

  // Clang, GCC, and Swift emit `file.ext:line:column: severity: message`.
  // Keep notes as informational diagnostics so their source links are usable too.
  final nativeCompiler = RegExp(
    r'^(?<path>.+?\.[A-Za-z0-9_+-]+):(?<line>\d+):(?<column>\d+):\s*(?<severity>fatal error|error|warning|note):\s*(?<message>.*)$',
    caseSensitive: false,
  ).firstMatch(text);
  if (nativeCompiler != null) {
    return (
      path: nativeCompiler.namedGroup('path')!,
      line: int.parse(nativeCompiler.namedGroup('line')!),
      column: int.parse(nativeCompiler.namedGroup('column')!),
      severity: _severity(nativeCompiler.namedGroup('severity')!),
      message: nativeCompiler.namedGroup('message')!,
    );
  }
  return null;
}

({StudioDiagnosticSeverity severity, String message})? _plainDiagnostic(
  String text,
) {
  final gradleMessage = RegExp(
    r'^(?:>\s*)?(?:Execution failed for task|A problem occurred|Could not resolve\b|Could not find\b|Could not determine\b|Could not (?:GET|HEAD)\b|Could not create service\b|No matching variant\b|Caused by:)\s*.*$',
    caseSensitive: false,
  ).firstMatch(text);
  if (gradleMessage != null) {
    return (
      severity: StudioDiagnosticSeverity.error,
      message: text.trim().replaceFirst(RegExp(r'^>\s*'), ''),
    );
  }

  // Xcode, Apple/GNU linker, CocoaPods, and Pub solver failures without a
  // single source line still deserve an actionable build diagnostic.
  final platformFailure = RegExp(
    r'^(?:Error \(Xcode\):|xcodebuild:\s*error:|clang(?:\+\+)?:\s*(?:fatal\s+)?error:|ld:\s*|Undefined symbols for architecture|\*\*\s*BUILD FAILED\s*\*\*|\[!\]\s+|Because\s+.+version solving failed\.|version solving failed\.)',
    caseSensitive: false,
  ).firstMatch(text);
  if (platformFailure != null) {
    return (severity: StudioDiagnosticSeverity.error, message: text.trim());
  }

  final match = RegExp(
    r'^(?:\[ERROR:[^\]]+\]\s*)?(?<kind>Unhandled exception|(?:[A-Za-z]+)?(?:Exception|Error)|Assertion failed|Warning|Info|error|warning|info):\s*(?<message>.*)$',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  final kind = match.namedGroup('kind')!;
  final detail = match.namedGroup('message')!.trim();
  final lowerKind = kind.toLowerCase();
  final severity = lowerKind == 'warning'
      ? StudioDiagnosticSeverity.warning
      : lowerKind == 'info'
      ? StudioDiagnosticSeverity.info
      : StudioDiagnosticSeverity.error;
  final message = detail.isEmpty ? kind : '$kind: $detail';
  return (severity: severity, message: message);
}

({
  String path,
  int line,
  int? column,
  StudioDiagnosticSeverity severity,
  String message,
})?
_runtimeLocation(
  String text,
  String projectRoot,
  Map<String, Uri> packageRoots,
) {
  final match = RegExp(
    r'^#\d+\s+.+?\((?<uri>(?:package:[^\s)]+?|file://[^\s)]+?)):(?<line>\d+)(?::(?<column>\d+))?\)$',
  ).firstMatch(text);
  if (match == null) return null;
  final uri = match.namedGroup('uri')!;
  final path = _resolveRuntimeUri(uri, packageRoots) ?? uri;
  return (
    path: path,
    line: int.parse(match.namedGroup('line')!),
    column: int.tryParse(match.namedGroup('column') ?? ''),
    severity: StudioDiagnosticSeverity.error,
    message: text.trim(),
  );
}

Map<String, Uri> _loadPackageRoots(String projectRoot) {
  final roots = <String, Uri>{};
  try {
    final config = File(
      p.join(projectRoot, '.dart_tool', 'package_config.json'),
    );
    if (!config.existsSync()) return roots;
    final decoded = jsonDecode(config.readAsStringSync());
    if (decoded is! Map || decoded['packages'] is! List) return roots;
    final configUri = Uri.file(config.absolute.path);
    for (final entry in decoded['packages'] as List) {
      if (entry is! Map) continue;
      final name = entry['name'];
      final rootUriRaw = entry['rootUri'];
      final packageUriRaw = entry['packageUri'];
      if (name is! String || rootUriRaw is! String || packageUriRaw is! String) {
        continue;
      }
      final rootUri = configUri.resolve(rootUriRaw);
      roots[name] = rootUri.resolve(packageUriRaw);
    }
  } on Object {
    return roots;
  }
  return roots;
}

String? _resolveRuntimeUri(String uri, Map<String, Uri> packageRoots) {
  try {
    if (uri.startsWith('file://')) return Uri.tryParse(uri)?.toFilePath();
    if (!uri.startsWith('package:')) return null;
    final packageUri = Uri.parse(uri);
    final package = packageUri.pathSegments.first;
    final rest = packageUri.pathSegments.skip(1).join(p.separator);
    final packageRoot = packageRoots[package];
    if (packageRoot == null) return null;
    return p.normalize(p.fromUri(packageRoot.resolveUri(Uri(path: rest))));
  } on Object {
    return null;
  }
}

StudioDiagnosticSeverity _severity(String value) =>
    switch (value.toLowerCase()) {
      'warning' => StudioDiagnosticSeverity.warning,
      'info' || 'note' => StudioDiagnosticSeverity.info,
      _ => StudioDiagnosticSeverity.error,
    };

String? _projectRelativeFile(String path, String projectRoot) {
  try {
    var filePath = path.trim();
    if (filePath.startsWith('file://')) {
      filePath = Uri.tryParse(filePath)?.toFilePath() ?? filePath;
    }
    final root = p.normalize(p.absolute(projectRoot));
    final absolute = p.normalize(
      p.isAbsolute(filePath) ? filePath : p.join(root, filePath),
    );
    final relative = p.relative(absolute, from: root);
    if (p.isAbsolute(relative) ||
        relative == '..' ||
        relative.startsWith('..${p.separator}')) {
      return null;
    }
    return relative;
  } on Object {
    return null;
  }
}
