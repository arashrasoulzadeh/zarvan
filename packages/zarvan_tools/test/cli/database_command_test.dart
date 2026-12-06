import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:zarvan_tools/src/cli/database_command.dart';
import 'package:zarvan_tools/src/cli/ops_cli.dart';
import 'package:zarvan_core/zarvan_core_ops.dart';
import 'package:test/test.dart';

void main() {
  test(
    'keygen creates a unique private .env key and ignores the secret',
    () async {
      final project = Directory.systemTemp.createTempSync('zarvan_keygen_');
      final out = StringBuffer();
      final err = StringBuffer();
      File('${project.path}/pubspec.yaml').writeAsStringSync('name: demo\n');
      Directory('${project.path}/assets/levels').createSync(recursive: true);
      try {
        final runner = CommandRunner<int>('zarvan', 'test')
          ..addCommand(DatabaseCommand(out: out, err: err));
        addOperationCommands(runner, buildRegistry());
        expect(
          runner.commands['db']!.subcommands.keys,
          containsAll(['keygen', 'create', 'insert', 'find', 'export']),
        );
        final code = await runner.run([
          '--project',
          project.path,
          'db',
          'keygen',
        ]);

        expect(code, 0, reason: err.toString());
        final env = File('${project.path}/.env');
        expect(env.existsSync(), isTrue);
        final key = readDatabaseKey(ProjectRoot(project.path));
        expect(key, isNotNull);
        expect(key!.length, 43);
        expect(out.toString(), isNot(contains(key)));
        expect(
          File('${project.path}/.gitignore').readAsStringSync(),
          contains('.env'),
        );
        if (!Platform.isWindows) {
          expect(FileStat.statSync(env.path).mode & 0x1ff, 0x180);
        }

        final secondOut = StringBuffer();
        final second = CommandRunner<int>('zarvan', 'test')
          ..addCommand(DatabaseCommand(out: secondOut, err: err));
        addOperationCommands(second, buildRegistry());
        expect(
          await second.run(['--project', project.path, 'db', 'keygen']),
          0,
        );
        expect(readDatabaseKey(ProjectRoot(project.path)), key);
        expect(secondOut.toString(), contains('already configured'));
      } finally {
        project.deleteSync(recursive: true);
      }
    },
  );
}
