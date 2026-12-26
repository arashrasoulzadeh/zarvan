import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:zarvan_tools/src/cli/create_command.dart';
import 'package:zarvan_tools/src/cli/database_command.dart';
import 'package:zarvan_tools/src/cli/idle_command.dart';
import 'package:zarvan_tools/src/cli/lint_command.dart';
import 'package:zarvan_tools/src/cli/ops_cli.dart';
import 'package:zarvan_tools/src/cli/asset_pipeline_steps.dart';
import 'package:zarvan_core/zarvan_core_ops.dart';
import 'package:zarvan_tools/src/cli/pack_assets_command.dart';
import 'package:zarvan_tools/src/cli/pack_configured_assets_command.dart';
import 'package:zarvan_tools/src/cli/upgrade_command.dart';
import 'package:zarvan_tools/src/cli/build_release_command.dart';
import 'package:zarvan_tools/src/cli/build_command.dart';
import 'package:zarvan_tools/src/cli/build_ops_command.dart';
import 'package:zarvan_tools/src/cli/build_server.dart';
import 'package:zarvan_tools/src/cli/flutter_build_command.dart';
import 'package:zarvan_tools/src/cli/studio_command.dart';
import 'package:zarvan_tools/src/cli/release_command.dart';

Future<void> main(List<String> arguments) async {
  final runner =
      CommandRunner<int>(
          'zarvan',
          'CLI for ZARVAN: scaffold, build, and manage Flutter games.',
        )
        ..addCommand(CreateCommand())
        ..addCommand(UpgradeCommand())
        ..addCommand(LintCommand())
        ..addCommand(PackAssetsCommand())
        ..addCommand(PackConfiguredAssetsCommand())
        ..addCommand(BuildReleaseCommand())
        ..addCommand(BuildCommand())
        ..addCommand(BuildOpsCommand())
        ..addCommand(BuildPluginsCommand())
        ..addCommand(BuildServerCommand())
        ..addCommand(FlutterBuildCommand())
        ..addCommand(FlutterBuildCommand(installAfterBuild: true))
        ..addCommand(AssetsCommand())
        ..addCommand(IdleCommand())
        ..addCommand(StudioCommand())
        ..addCommand(ReleaseCommand());
  runner.addCommand(DatabaseCommand());

  addOperationCommands(runner, buildRegistry());

  // CommandRunner.run resolves the exit code but never applies it to the
  // process on its own — without this, every command "succeeds" from a
  // shell/CI script's point of view regardless of what it returned. This
  // was invisible for create/upgrade (their failures already throw and
  // crash the process) but would have silently broken `lint`, whose
  // entire purpose is a scriptable pass/fail exit code.
  // Keep the existing positional platform syntax while offering grouped
  // aliases for build operations without making build require a subcommand.
  final normalized = [
    if (arguments.length >= 2 &&
        arguments[0] == 'build' &&
        arguments[1] == 'plugins') ...[
      'build-plugins',
      ...arguments.skip(2),
    ] else if (arguments.length >= 2 &&
        arguments[0] == 'build' &&
        arguments[1] == 'ops') ...[
      'build-ops',
      ...arguments.skip(2),
    ] else
      ...arguments,
  ];
  final code = await runner.run(normalized);
  exitCode = code ?? 0;
}
