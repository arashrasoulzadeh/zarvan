import 'dart:io';

import 'package:zarvan_tools/src/cli/webp_transform.dart';

/// Flutter asset transformer for `flutter: assets: transformers:`.
int main(List<String> args) {
  String? input, output;
  for (final arg in args) {
    if (arg.startsWith('--input=')) input = arg.substring(8);
    if (arg.startsWith('--output=')) output = arg.substring(9);
  }
  if (input == null || output == null) {
    stderr.writeln('usage: dart run zarvan_tools --input=<file> --output=<file>');
    return 64;
  }
  transformImage(input, output);
  return 0;
}
