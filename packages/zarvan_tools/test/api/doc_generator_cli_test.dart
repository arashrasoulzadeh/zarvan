import 'dart:io';
import 'package:test/test.dart';

void main() {
  test('API documentation generator validates flags and supports safe writes', () async {
    final work = Directory.systemTemp.createTempSync('api_docs_cli_');
    addTearDown(() => work.deleteSync(recursive: true));
    final config = File('.dart_tool/package_config.json').absolute.path;
    final script = File('tool/gen_api_docs.dart').absolute;
    final fixture = Directory('${work.path}/packages/zarvan_tools/tool')..createSync(recursive: true);
    final copied = script.copySync('${fixture.path}/gen_api_docs.dart');
    Directory('${work.path}/docs/reference').createSync(recursive: true);
    Future<ProcessResult> run(List<String> args) => Process.run(
      Platform.resolvedExecutable,
      ['--packages=$config', copied.path, ...args],
      workingDirectory: work.path,
    );
    for (final name in ['operations', 'transports']) {
      final target = File('${work.path}/docs/reference/$name.md')..writeAsStringSync('previous');
      final flags = <String>[if (name == 'transports') '--transports'];
      final invalid = await run([...flags, '--write', '--unknown']);
      expect(invalid.exitCode, 64);
      expect(target.readAsStringSync(), 'previous');
      final generated = await run([...flags, '--write']);
      expect(generated.exitCode, 0, reason: '${generated.stderr}');
      expect(target.readAsStringSync(), File('../../docs/reference/$name.md').readAsStringSync());
      expect((await run(flags)).stdout, target.readAsStringSync());
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
