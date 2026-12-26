import 'dart:io';

import 'package:path/path.dart' as p;

import '../project/studio_tool_paths.dart' show findFlutterSdk;

/// Finds the Dart executable used by the language server.
///
/// An explicit DART_SDK takes precedence, followed by Studio's configured
/// Flutter SDK, the project's FVM SDK and other Flutter installations. PATH
/// is the final fallback. Returns null when no executable is found.
String? findDartBinary({
  Map<String, String>? environment,
  String? home,
  String? projectRoot,
  String? flutterSdk,
  bool Function(String path)? exists,
}) {
  final env = environment ?? Platform.environment;
  final present = exists ?? (path) => File(path).existsSync();
  String? value(String name) {
    for (final entry in env.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
    }
    return null;
  }

  final executable = Platform.isWindows ? 'dart.exe' : 'dart';
  final sdk = value('DART_SDK');
  final flutter =
      flutterSdk ??
      findFlutterSdk(
        environment: env,
        home: home,
        projectRoot: projectRoot,
        exists: present,
      );
  final candidates = <String>[
    if (sdk != null && sdk.isNotEmpty) p.join(sdk, 'bin', executable),
    if (flutter != null)
      p.join(flutter, 'bin', 'cache', 'dart-sdk', 'bin', executable),
    if (!Platform.isWindows) ...[
      '/opt/homebrew/bin/dart',
      '/usr/local/bin/dart',
      '/opt/homebrew/opt/dart/libexec/bin/dart',
    ],
    for (final dir in (value('PATH') ?? '').split(
      Platform.isWindows ? ';' : ':',
    ))
      if (dir.isNotEmpty) p.join(dir, executable),
  ];
  for (final candidate in candidates) {
    if (present(candidate)) return candidate;
  }
  return null;
}
