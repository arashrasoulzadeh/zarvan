import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/src/cli/build_release_command.dart';

void main() {
  test(
    'build-release reports its ordered steps and keeps dry-run side-effect free',
    () async {
      final project = Directory.systemTemp.createTempSync('release_pipeline_');
      addTearDown(() => project.deleteSync(recursive: true));
      File(
        '${project.path}/pubspec.yaml',
      ).writeAsStringSync('name: game\nversion: 1.2.3+4\n');
      Directory('${project.path}/android/app').createSync(recursive: true);
      File(
        '${project.path}/android/app/build.gradle.kts',
      ).writeAsStringSync('android {}');
      final output = _CaptureStdout();
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildReleaseCommand());

      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build-release',
          '--project-dir',
          project.path,
          '--android',
          '--dry-run',
        ]),
        stdout: () => output,
      );

      expect(code, 0);
      final text = output.buffer.toString();
      final preflight = text.indexOf('[preflight] started');
      final assets = text.indexOf('[assets] started');
      final android = text.indexOf('[android] started');
      expect(preflight, greaterThanOrEqualTo(0));
      expect(assets, greaterThan(preflight));
      expect(android, greaterThan(assets));
      expect(text, contains('[android] succeeded'));
      expect(
        File('${project.path}/android/key.properties').existsSync(),
        isFalse,
      );
    },
  );
}

class _CaptureStdout implements Stdout {
  final buffer = StringBuffer();

  @override
  bool get hasTerminal => false;

  @override
  void write(Object? object) => buffer.write(object);

  @override
  void writeln([Object? object = '']) => buffer.writeln(object);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
