// Regenerates docs/reference/operations.md (default) or transports.md (--transports).
//
//   dart run tool/gen_api_docs.dart --write
//   dart run tool/gen_api_docs.dart --transports --write
import 'dart:io';

import 'package:zarvan_tools/api.dart';
import 'package:zarvan_core/zarvan_core_ops.dart';

void main(List<String> args) {
  if (args.any((arg) => arg != '--transports' && arg != '--write') ||
      args.toSet().length != args.length) {
    stderr.writeln('usage: dart run tool/gen_api_docs.dart [--transports] [--write]');
    exitCode = 64;
    return;
  }
  final registry = buildRegistry();
  final transports = args.contains('--transports');
  final content = transports
      ? renderTransportsQuickStart(registry)
      : renderOperationsReference(registry);
  if (args.contains('--write')) {
    final root = File.fromUri(Platform.script).parent.parent;
    final name = transports ? 'transports' : 'operations';
    final target = File('${root.path}/../../docs/reference/$name.md');
    final temp = File('${target.path}.tmp.$pid');
    try {
      temp.writeAsStringSync(content);
      temp.renameSync(target.path);
    } finally {
      if (temp.existsSync()) temp.deleteSync();
    }
  } else {
    stdout.write(content);
  }
}
