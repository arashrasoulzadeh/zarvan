import '../operation.dart';
import '../param.dart';
import '../release_plan.dart';
import '../result.dart';

/// Game builds and store release planning and execution operations.
List<Operation> releaseOperations() => [
  Operation(
    name: 'game.build',
    summary: 'Build or inspect a game using the ZARVAN build pipeline.',
    description:
        'Delegates to zarvan build. Platform compilation, dependency resolution '
        'and project preparation share a pipeline run with structured events and history. '
        'Use inspect=plan or preflight to inspect without building. '
        'Preview first and use apply:true to invoke the CLI.',
    kind: OperationKind.write,
    scope: OperationScope.project,
    requiresFlutter: true,
    params: const [
      Param(
        'platform',
        ParamType.enumeration,
        required: true,
        positional: true,
        options: [
          'web',
          'android',
          'apk',
          'appbundle',
          'ios',
          'ipa',
          'macos',
          'windows',
          'linux',
        ],
        description: 'Game platform to build.',
      ),
      Param(
        'mode',
        ParamType.enumeration,
        defaultValue: 'release',
        options: ['release', 'profile', 'debug'],
        description: 'Flutter build mode.',
      ),
      Param(
        'inspect',
        ParamType.enumeration,
        defaultValue: 'build',
        options: ['build', 'plan', 'preflight'],
        description: 'Run or inspect the build.',
      ),
      Param('entrypoint', ParamType.string, description: 'Dart entrypoint.'),
    ],
    handler: (ctx, args) => throw OpError(
      ErrorCode.unsupported,
      'game.build requires the ZARVAN CLI build pipeline.',
    ),
  ),
  Operation(
    name: 'release.plan',
    summary:
        'Plan an Android or iOS release build (command, files, problems) without running it.',
    description:
        'The same planning `zarvan build-release` does: the exact `flutter build` command line, the files it would '
        'create (their paths only; contents can hold secrets and are never returned), errors such as a missing '
        'signing setup and warnings. Pass the android or ios fields that apply.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    idempotent: true,
    params: const [
      Param(
        'platform',
        ParamType.enumeration,
        options: ['android', 'ios'],
        required: true,
        positional: true,
        description: 'Target store platform for the release plan.',
      ),
      Param(
        'target',
        ParamType.string,
        defaultValue: 'lib/main.dart',
        description: 'Flutter application entry point.',
      ),
      Param(
        'buildName',
        ParamType.string,
        defaultValue: '1.0.0',
        description: 'User-visible application version.',
      ),
      Param(
        'buildNumber',
        ParamType.string,
        defaultValue: '1',
        description: 'Store build number.',
      ),
      Param(
        'flavor',
        ParamType.string,
        description: 'Optional Flutter build flavor.',
      ),
      Param(
        'keystorePath',
        ParamType.string,
        description: 'Path to the Android signing keystore.',
      ),
      Param(
        'keystorePassword',
        ParamType.string,
        secret: true,
        description: 'Password for the Android keystore; supply securely.',
      ),
      Param(
        'keyAlias',
        ParamType.string,
        description: 'Alias of the Android signing key.',
      ),
      Param(
        'keyPassword',
        ParamType.string,
        secret: true,
        description: 'Password for the Android signing key; supply securely.',
      ),
      Param(
        'gradleText',
        ParamType.string,
        description:
            'Contents of android/app/build.gradle(.kts); checked for key.properties.',
      ),
      Param(
        'teamId',
        ParamType.string,
        description: 'Apple developer team identifier.',
      ),
      Param(
        'exportOptionsPlist',
        ParamType.string,
        description: 'Path to the iOS export options property list.',
      ),
      Param(
        'noCodesign',
        ParamType.boolean,
        defaultValue: false,
        description: 'Plan an unsigned iOS build.',
      ),
    ],
    handler: (ctx, a) {
      final android = a['platform'] == 'android';
      final plan = android
          ? planAndroid(
              target: a['target']! as String,
              buildName: a['buildName']! as String,
              buildNumber: a['buildNumber']! as String,
              flavor: a['flavor'] as String?,
              keystorePath: a['keystorePath'] as String?,
              keystorePassword: a['keystorePassword'] as String?,
              keyAlias: a['keyAlias'] as String?,
              keyPassword: a['keyPassword'] as String?,
              gradleText: a['gradleText'] as String?,
            )
          : planIos(
              target: a['target']! as String,
              buildName: a['buildName']! as String,
              buildNumber: a['buildNumber']! as String,
              flavor: a['flavor'] as String?,
              teamId: a['teamId'] as String?,
              exportOptionsPlist: a['exportOptionsPlist'] as String?,
              noCodesign: a['noCodesign'] == true,
            );
      return OpOutcome.data({
        'ok': plan.ok,
        'command': plan.command,
        'executeVia': 'release.build',
        'writes': [
          for (final path in plan.writes.keys)
            {'path': path, 'contents': 'withheld (may hold secrets)'},
        ],
        'errors': plan.errors,
        'warnings': plan.warnings,
      });
    },
    examples: const [
      Example(
        'Android without signing',
        {'platform': 'android'},
        expect: {'ok': true},
      ),
    ],
  ),
  Operation(
    name: 'release.build',
    summary:
        'Build a signed Android AAB and/or iOS IPA (needs the Flutter SDK).',
    description:
        'Runs `zarvan build-release` because it needs the Flutter SDK and runs for minutes. The API server delegates '
        'to the installed `zarvan` CLI; call with `apply:true` to execute, otherwise it returns a command preview. '
        'Execution returns bounded pipeline events and the run ID; full logs are stored in the project build history. '
        'Release outputs and temporary signing files are outside the API undo journal. Signing passwords are sent via environment variables.',
    kind: OperationKind.write,
    scope: OperationScope.project,
    requiresFlutter: true,
    params: const [
      Param(
        'android',
        ParamType.boolean,
        defaultValue: true,
        description: 'Build Android App Bundle.',
      ),
      Param(
        'ios',
        ParamType.boolean,
        defaultValue: false,
        description: 'Build iOS IPA (requires macOS).',
      ),
      Param(
        'flavor',
        ParamType.string,
        description: 'Optional Flutter build flavor.',
      ),
      Param(
        'target',
        ParamType.string,
        defaultValue: 'lib/main.dart',
        description: 'Flutter entry point.',
      ),
      Param(
        'buildName',
        ParamType.string,
        description: 'Application version name; defaults to pubspec.yaml.',
      ),
      Param(
        'buildNumber',
        ParamType.string,
        description: 'Store build number; defaults to pubspec.yaml.',
      ),
      Param(
        'keystorePath',
        ParamType.string,
        description: 'Android signing keystore path.',
      ),
      Param(
        'keystorePassword',
        ParamType.string,
        secret: true,
        description: 'Android keystore password.',
      ),
      Param(
        'keyAlias',
        ParamType.string,
        description: 'Android signing key alias.',
      ),
      Param(
        'keyPassword',
        ParamType.string,
        secret: true,
        description: 'Android signing key password.',
      ),
      Param(
        'teamId',
        ParamType.string,
        description: 'Apple developer team ID.',
      ),
      Param(
        'provisioningProfile',
        ParamType.string,
        description: 'iOS provisioning profile path.',
      ),
      Param(
        'codesignIdentity',
        ParamType.string,
        description: 'iOS code signing identity.',
      ),
      Param(
        'exportOptionsPlist',
        ParamType.string,
        description: 'iOS ExportOptions.plist path.',
      ),
      Param(
        'noCodesign',
        ParamType.boolean,
        defaultValue: false,
        description: 'Build an unsigned iOS package.',
      ),
      Param(
        'splitPerAbi',
        ParamType.boolean,
        defaultValue: false,
        description: 'Split Android output by ABI.',
      ),
      Param(
        'verbose',
        ParamType.boolean,
        defaultValue: false,
        description: 'Show verbose Flutter build output.',
      ),
    ],
    handler: (ctx, a) => throw OpError(
      ErrorCode.unsupported,
      'release.build needs the Flutter SDK; run zarvan build-release.',
    ),
  ),
];
