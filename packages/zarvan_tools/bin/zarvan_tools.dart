import 'dart:io';

import 'package:zarvan_tools/src/cli/webp_transform.dart';

/// Flutter asset transformer for the assets transformers configuration.
void main(List<String> args) {
  final values = <String, String>{};
  for (final arg in args) {
    final separator = arg.indexOf('=');
    final key = separator < 0 ? arg : arg.substring(0, separator);
    final value = separator < 0 ? '' : arg.substring(separator + 1);
    if (!const ['--input', '--output'].contains(key) ||
        value.isEmpty ||
        values.containsKey(key)) {
      _usage('Invalid or duplicate argument: $key');
      return;
    }
    values[key] = value;
  }
  final input = values['--input'], output = values['--output'];
  if (input == null || output == null) {
    _usage('Both input and output are required.');
    return;
  }
  try {
    transformImage(input, output);
  } on Exception catch (error) {
    stderr.writeln('Asset transformation failed: $error');
    exitCode = 1;
  }
}

void _usage(String message) {
  stderr.writeln(message);
  stderr.writeln('usage: dart run zarvan_tools --input=<file> --output=<file>');
  exitCode = 64;
}
