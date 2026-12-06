import 'dart:io';

import 'package:zarvan_tools/api.dart';

Future<void> main(List<String> args) async {
  exitCode = await runServer(args);
}
