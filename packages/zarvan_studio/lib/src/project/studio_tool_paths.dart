// ignore_for_file: prefer_initializing_formals

import 'dart:io';

import 'package:path/path.dart' as p;

import '../prefs/studio_preferences.dart';

/// Executable locations configured for commands that Studio starts on behalf of
/// the user. These paths are stored in user preferences, outside game projects.
class StudioToolPaths {
  StudioToolPaths({
    this.zarvanCli,
    this.flutterSdk,
    Map<String, String>? environment,
  }) : _environment = environment;

  factory StudioToolPaths.fromPreferences(
    File prefsFile, {
    Map<String, String>? environment,
    String? projectRoot,
  }) {
    final preferences = StudioPreferences.read(prefsFile);
    String? directoryValue(String key) {
      final raw = preferences[key];
      if (raw is! String || raw.trim().isEmpty) return null;
      return p.normalize(p.absolute(raw.trim()));
    }

    final rawCli = preferences['zarvanCliPath'];
    final configuredCli = rawCli is! String || rawCli.trim().isEmpty
        ? null
        : rawCli.trim();
    final cli = configuredCli ?? findBundledZarvanCli();
    final configuredFlutterSdk = directoryValue('flutterSdkPath');
    return StudioToolPaths(
      zarvanCli:
          cli == null || (!p.isAbsolute(cli) && !cli.contains(p.separator))
          ? cli
          : p.normalize(p.absolute(cli)),
      flutterSdk:
          configuredFlutterSdk ??
          findFlutterSdk(environment: environment, projectRoot: projectRoot),
      environment: environment,
    );
  }

  final String? zarvanCli;
  final String? flutterSdk;
  final Map<String, String>? _environment;

  String get flutterExecutable {
    final sdk = flutterSdk;
    if (sdk == null) return 'flutter';
    return p.join(sdk, 'bin', Platform.isWindows ? 'flutter.bat' : 'flutter');
  }

  Map<String, String> get processEnvironment {
    final environment = Map<String, String>.from(
      _environment ?? Platform.environment,
    );
    final extraPath = <String>[
      if (flutterSdk != null) p.join(flutterSdk!, 'bin'),
      if (zarvanCli != null &&
          (p.isAbsolute(zarvanCli!) || zarvanCli!.contains(p.separator)))
        p.dirname(zarvanCli!),
    ];
    final pathKey = _existingKey(environment, 'PATH');
    final path = pathKey == null ? '' : environment[pathKey] ?? '';
    final separator = Platform.isWindows ? ';' : ':';
    final entries = [...extraPath, if (path.isNotEmpty) path];
    if (entries.isNotEmpty) {
      environment[pathKey ?? 'PATH'] = entries.join(separator);
    }
    if (flutterSdk != null) {
      environment[_existingKey(environment, 'FLUTTER_ROOT') ?? 'FLUTTER_ROOT'] =
          flutterSdk!;
    }
    if (zarvanCli != null) {
      environment[_existingKey(environment, 'ZARVAN_CLI_PATH') ??
              'ZARVAN_CLI_PATH'] =
          zarvanCli!;
    }
    return environment;
  }

  String? _existingKey(Map<String, String> environment, String key) {
    for (final candidate in environment.keys) {
      if (candidate.toLowerCase() == key.toLowerCase()) return candidate;
    }
    return null;
  }
}

/// Finds the ZARVAN CLI bundled with a standalone desktop Studio release.
/// Source builds and embedded Studio hosts return null and use the user's PATH.
String? findBundledZarvanCli({String? executablePath}) {
  final executableDirectory = p.dirname(
    executablePath ?? Platform.resolvedExecutable,
  );
  final names = Platform.isWindows ? const ['zarvan.exe'] : const ['zarvan'];
  final candidates = [
    for (final name in names)
      p.join(executableDirectory, 'zarvan', 'bin', name),
    if (Platform.isMacOS)
      for (final name in names)
        p.join(executableDirectory, '..', 'Resources', 'zarvan', 'bin', name),
  ];
  for (final candidate in candidates) {
    if (File(candidate).existsSync()) return p.normalize(p.absolute(candidate));
  }
  return null;
}

/// Locates an installed Flutter SDK without depending on the shell PATH used to
/// start Studio. A project-local FVM SDK takes precedence over common user installs.
String? findFlutterSdk({
  Map<String, String>? environment,
  String? projectRoot,
  String? home,
  bool Function(String path)? exists,
}) {
  final env = environment ?? Platform.environment;
  final userHome = home ?? _environmentValue(env, 'HOME') ?? '';
  final localAppData = _environmentValue(env, 'LOCALAPPDATA') ?? '';
  final userProfile = _environmentValue(env, 'USERPROFILE') ?? userHome;
  final present = exists ?? (path) => File(path).existsSync();
  final executable = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final roots = <String>[
    if (projectRoot != null) p.join(projectRoot, '.fvm', 'flutter_sdk'),
    ?_environmentValue(env, 'FLUTTER_ROOT'),
    if (userHome.isNotEmpty) ...[
      p.join(userHome, 'develop', 'flutter'),
      p.join(userHome, 'flutter'),
      p.join(userHome, 'development', 'flutter'),
      p.join(userHome, '.fvm', 'default'),
      p.join(userHome, '.fvm', 'versions', 'stable'),
      p.join(userHome, '.local', 'share', 'flutter'),
    ],
    if (userProfile.isNotEmpty) ...[
      p.join(userProfile, 'develop', 'flutter'),
      p.join(userProfile, 'flutter'),
      p.join(userProfile, 'fvm', 'default'),
    ],
    if (localAppData.isNotEmpty) ...[
      p.join(localAppData, 'Programs', 'flutter'),
      p.join(localAppData, 'flutter'),
    ],
    if (Platform.isWindows) ...[
      r'C:\src\flutter',
      r'C:\flutter',
    ] else ...[
      '/opt/flutter',
      '/usr/local/flutter',
      '/snap/flutter/current',
    ],
    for (final directory in (_environmentValue(env, 'PATH') ?? '').split(
      Platform.isWindows ? ';' : ':',
    ))
      if (directory.isNotEmpty && p.basename(directory).toLowerCase() == 'bin')
        p.dirname(directory),
  ];
  final checked = <String>{};
  for (final root in roots) {
    final normalized = p.normalize(p.absolute(root));
    if (!checked.add(normalized)) continue;
    if (present(p.join(normalized, 'bin', executable))) return normalized;
  }
  return null;
}

String? _environmentValue(Map<String, String> environment, String key) {
  for (final entry in environment.entries) {
    if (entry.key.toLowerCase() == key.toLowerCase()) return entry.value;
  }
  return null;
}
