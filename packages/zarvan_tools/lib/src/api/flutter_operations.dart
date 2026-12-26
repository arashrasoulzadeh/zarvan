import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:zarvan_core/zarvan_core_ops.dart';

const flutterOperationNames = <String>{
  'project.create',
  'project.upgrade',
  'release.build',
  'game.build',
};

/// Adds the CLI-backed operations to the API registry. The API process does not
/// import Flutter; it delegates these operations to the installed `zarvan` CLI.
Map<String, OpHandler> flutterOperationHandlers({
  String executable = 'zarvan',
}) => {
  'game.build': (ctx, args) async {
    final argv = <String>[
      'build',
      args['platform']! as String,
      '--project-dir',
      '.',
      '--${args['mode'] ?? 'release'}',
      '--json',
      if (args['entrypoint'] is String) '--entrypoint=${args['entrypoint']}',
      if (args['inspect'] == 'plan') '--plan',
      if (args['inspect'] == 'preflight') '--preflight',
    ];
    return _runPipelineOrPreview(
      executable,
      argv,
      ctx,
      apply: args['apply'] == true,
    );
  },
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
    final argv = <String>['build-release', '--project-dir', '.', '--json'];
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
    return _runPipelineOrPreview(
      executable,
      argv,
      ctx,
      apply: args['apply'] == true,
      environment: env,
    );
  },
};

Future<OpOutcome> _runPipelineOrPreview(
  String executable,
  List<String> args,
  OpContext ctx, {
  required bool apply,
  Map<String, String> environment = const {},
}) async {
  final root = ctx.project!.root;
  if (!apply) {
    return _runOrPreview(
      executable,
      args,
      apply: false,
      workingDirectory: root,
    );
  }
  ctx.cancellation?.throwIfCancelled();
  try {
    final process = await Process.start(
      executable,
      args,
      workingDirectory: root,
      environment: environment.isEmpty ? null : environment,
    );
    final events = <Map<String, Object?>>[];
    final errors = <String>[];
    var eventCount = 0;
    var cancellationSent = false;
    String? runId;
    final timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!cancellationSent && (ctx.cancellation?.isCancelled ?? false)) {
        cancellationSent = true;
        process.kill(
          Platform.isWindows ? ProcessSignal.sigterm : ProcessSignal.sigint,
        );
      }
    });
    final stdoutDone = () async {
      await for (final line
          in process.stdout
              .transform(const Utf8Decoder(allowMalformed: true))
              .transform(const LineSplitter())) {
        try {
          final value = jsonDecode(line);
          if (value is! Map<String, dynamic>) continue;
          eventCount++;
          if (events.length == 500) events.removeAt(0);
          events.add(value);
          if (value['runId'] is String) runId = value['runId'] as String;
          final progress = value['overallProgress'];
          if (progress is num) {
            ctx.reportProgress(
              progress: progress,
              total: 1,
              message: [
                value['stepId'],
                value['kind'],
              ].whereType<String>().join(' '),
            );
          }
        } on FormatException {
          if (errors.length == 50) errors.removeAt(0);
          errors.add('Non-JSON CLI output: $line');
        }
      }
    }();
    final stderrDone = () async {
      await for (final line
          in process.stderr
              .transform(const Utf8Decoder(allowMalformed: true))
              .transform(const LineSplitter())) {
        if (errors.length == 50) errors.removeAt(0);
        errors.add(line);
      }
    }();
    try {
      final exitCode = await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);
      ctx.cancellation?.throwIfCancelled();
      return OpOutcome.data(
        {
          'applied': true,
          'exitCode': exitCode,
          if (runId != null) 'runId': runId,
          'events': events,
          'eventsTruncated': eventCount > events.length,
          'stderr': errors,
        },
        warnings: exitCode == 0
            ? const []
            : ['The build CLI exited with code $exitCode.'],
      );
    } finally {
      timer.cancel();
    }
  } on ProcessException catch (error) {
    throw OpError(
      ErrorCode.unsupported,
      'Cannot run the ZARVAN CLI executable "$executable": ${error.message}',
      hint: 'Install zarvan_tools or configure the CLI executable path.',
    );
  }
}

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
