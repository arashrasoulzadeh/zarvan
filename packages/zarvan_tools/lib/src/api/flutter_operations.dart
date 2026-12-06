import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:zarvan_core/zarvan_core_ops.dart';

const flutterOperationNames = <String>{
  'project.create',
  'project.upgrade',
  'release.build',
};

/// Adds the CLI-backed operations to the API registry. The API process does not
/// import Flutter; it delegates these operations to the installed `zarvan` CLI.
Map<String, OpHandler> flutterOperationHandlers({
  String executable = 'zarvan',
}) => {
  'project.create': (ctx, args) async {
    final name = args['name']! as String;
    final template = args['template']! as String;
    final org = args['org']! as String;
    final outputDir = args['outputDir']! as String;
    final ref = args['ref']! as String;
    final argv = [
      'create',
      name,
      '--template',
      template,
      '--org',
      org,
      '--output-dir',
      outputDir,
      '--ref',
      ref,
    ];
    return _runOrPreview(
      executable,
      argv,
      apply: args['apply'] == true,
      workingDirectory: Directory.current.path,
    );
  },
  'project.upgrade': (ctx, args) async {
    final argv = ['upgrade', '--ref', args['ref']! as String];
    return _runOrPreview(
      executable,
      argv,
      apply: args['apply'] == true,
      workingDirectory: ctx.project!.root,
    );
  },
  'release.build': (ctx, args) async {
    final argv = <String>['build-release', '--project-dir', '.'];
    void option(String key, String flag) {
      final value = args[key];
      if (value != null) argv.addAll(['--$flag', '$value']);
    }

    void flag(String key, String flag) {
      if (args[key] == true) argv.add('--$flag');
    }

    if (args['android'] == false) argv.add('--no-android');
    flag('ios', 'ios');
    option('flavor', 'flavor');
    option('target', 'target');
    option('buildName', 'build-name');
    option('buildNumber', 'build-number');
    option('keystorePath', 'keystore-path');
    option('keyAlias', 'key-alias');
    option('teamId', 'team-id');
    option('provisioningProfile', 'provisioning-profile');
    option('codesignIdentity', 'codesign-identity');
    option('exportOptionsPlist', 'export-options-plist');
    flag('noCodesign', 'no-codesign');
    flag('splitPerAbi', 'split-per-abi');
    flag('verbose', 'verbose');
    final env = <String, String>{
      if (args['keystorePassword'] is String)
        'ZARVAN_KEYSTORE_PASSWORD': args['keystorePassword']! as String,
      if (args['keyPassword'] is String)
        'ZARVAN_KEY_PASSWORD': args['keyPassword']! as String,
    };
    return _runOrPreview(
      executable,
      argv,
      apply: args['apply'] == true,
      workingDirectory: ctx.project!.root,
      environment: env,
    );
  },
};

Future<OpOutcome> _runOrPreview(
  String executable,
  List<String> args, {
  required bool apply,
  required String workingDirectory,
  Map<String, String> environment = const {},
}) async {
  final command = [executable, ...args];
  if (!apply) {
    return OpOutcome.data({
      'applied': false,
      'command': command,
      'workingDirectory': p.normalize(workingDirectory),
      'hint': 'Review the command, then repeat with apply:true to run it.',
    });
  }
  try {
    final result = await Process.run(
      executable,
      args,
      workingDirectory: workingDirectory,
      environment: environment.isEmpty ? null : environment,
      includeParentEnvironment: true,
      runInShell: false,
    );
    return OpOutcome.data(
      {
        'applied': true,
        'exitCode': result.exitCode,
        'stdout': '${result.stdout}',
        'stderr': '${result.stderr}',
        'command': command,
        'workingDirectory': p.normalize(workingDirectory),
      },
      warnings: result.exitCode == 0
          ? const []
          : ['The child CLI exited with code ${result.exitCode}.'],
    );
  } on ProcessException catch (e) {
    throw OpError(
      ErrorCode.unsupported,
      'Cannot run the ZARVAN CLI executable "$executable": ${e.message}',
      hint: 'Install zarvan_tools or set --cli-executable to its path.',
    );
  }
}
