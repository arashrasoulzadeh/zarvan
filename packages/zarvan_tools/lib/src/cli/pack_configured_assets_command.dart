import 'dart:io';

import 'package:args/command_runner.dart';

import 'build_pack.dart';

/// Runs the project's configured image packing jobs before a Flutter build.
class PackConfiguredAssetsCommand extends Command<int> {
  @override
  final String name = 'pack-configured-assets';

  @override
  final String description =
      'Pack configured sprite atlas groups from assets/game_config.json.';

  PackConfiguredAssetsCommand() {
    argParser.addOption(
      'project-dir',
      abbr: 'd',
      defaultsTo: '.',
      help: 'Game project root.',
    );
  }

  @override
  Future<int> run() async {
    final projectDir = Directory(argResults!['project-dir'] as String);
    if (!projectDir.existsSync()) {
      stderr.writeln('Error: ${projectDir.path} does not exist.');
      return 1;
    }
    return await packConfiguredAtlas(projectDir.path) ?? 0;
  }
}
