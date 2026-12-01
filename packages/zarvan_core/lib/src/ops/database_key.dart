import 'dart:convert';
import 'dart:io';

import 'paths.dart';

/// Reads the project-local key first, then optionally falls back to the
/// process environment. The value is accepted only as a 32-byte base64url
/// key; callers must never return it in operation results or logs.
String? readDatabaseKey(
  ProjectRoot? project, {
  bool allowEnvironmentFallback = true,
}) {
  final fromProject = _fromEnvFile(project);
  final fromEnvironment = allowEnvironmentFallback
      ? Platform.environment['ZARVAN_DB_KEY']?.trim()
      : null;
  final candidate =
      fromProject ??
      (fromEnvironment?.isNotEmpty == true ? fromEnvironment : null);
  if (candidate == null || candidate.isEmpty) return null;
  try {
    final keyBytes = base64Url.decode(base64Url.normalize(candidate));
    if (keyBytes.length == 32) {
      return base64Url.encode(keyBytes).replaceAll('=', '');
    }
  } on Object {
    return null;
  }
  return null;
}

String? _fromEnvFile(ProjectRoot? project) {
  if (project == null) return null;
  final file = File(project.resolve('.env'));
  if (!file.existsSync()) return null;
  for (final sourceLine in file.readAsLinesSync().reversed) {
    var line = sourceLine.trim();
    if (line.startsWith('export ')) line = line.substring(7).trimLeft();
    final separator = line.indexOf('=');
    if (separator < 0 ||
        line.substring(0, separator).trim() != 'ZARVAN_DB_KEY') {
      continue;
    }
    var value = line.substring(separator + 1).trim();
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1);
    }
    return value;
  }
  return null;
}
