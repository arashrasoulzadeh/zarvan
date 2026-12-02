import 'dart:io';

import 'package:test/test.dart';
import 'package:zarvan_build/zarvan_build.dart';

void main() {
  late Directory project;
  setUp(() => project = Directory.systemTemp.createTempSync('zarvan_command_'));
  tearDown(() => project.deleteSync(recursive: true));

  test('streams stdout and stderr as distinct step events', () async {
    final script = File('${project.path}/say.dart')
      ..writeAsStringSync('''
import 'dart:io';
void main() {
  stdout.writeln('out-line');
  stderr.writeln('err-line');
}
''');
    final events = <PipelineEvent>[];
    final context = _context(project.path, events, [script.path]);

    await const CommandStepHandler().run(context);

    expect(
      events.where((event) => event.message == 'out-line').single.stream,
      PipelineLogStream.stdout,
    );
    expect(
      events.where((event) => event.message == 'err-line').single.stream,
      PipelineLogStream.stderr,
    );
  });

  test('returns a process failure with the command exit code', () async {
    final script = File('${project.path}/fail.dart')
      ..writeAsStringSync("import 'dart:io'; void main() => exit(7);");
    final context = _context(project.path, [], [script.path]);

    await expectLater(
      const CommandStepHandler().run(context),
      throwsA(
        isA<ProcessException>().having(
          (error) => error.errorCode,
          'exit code',
          7,
        ),
      ),
    );
  });
}

PipelineStepContext _context(
  String projectDirectory,
  List<PipelineEvent> events,
  List<String> scriptArgs,
) => PipelineStepContext(
  projectDirectory: projectDirectory,
  step: PipelineStepConfig(
    id: 'run',
    uses: 'command',
    options: {'command': Platform.resolvedExecutable, 'args': scriptArgs},
  ),
  dependencyOutputs: const {},
  emit: events.add,
);
