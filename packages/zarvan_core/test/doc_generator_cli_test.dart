import 'dart:io';
import 'package:test/test.dart';

void main() {
  test('Core documentation generators are cwd independent and failure safe', () async {
    final work = Directory.systemTemp.createTempSync('core_docs_cli_');
    addTearDown(() => work.deleteSync(recursive: true));
    final packageConfig = File('.dart_tool/package_config.json').absolute.path;
    final component = File('tool/gen_component_docs.dart').absolute;
    final bundled = File('tool/gen_bundled_docs.dart').absolute;
    final fixture = Directory('${work.path}/packages/zarvan_core/tool')..createSync(recursive: true);
    Future<ProcessResult> run(File script, List<String> args) => Process.run(
      Platform.resolvedExecutable,
      ['--packages=$packageConfig', script.path, ...args],
      workingDirectory: work.path,
    );
    final generated = await run(component, []);
    expect(generated.exitCode, 0, reason: '${generated.stderr}');
    expect(generated.stdout, File('../../docs/reference/components.md').readAsStringSync());
    expect((await run(component, ['--unknown'])).exitCode, 64);
    expect((await run(bundled, ['--unknown'])).exitCode, 64);

    final copiedComponent = component.copySync('${fixture.path}/gen_component_docs.dart');
    final copiedBundled = bundled.copySync('${fixture.path}/gen_bundled_docs.dart');
    final out = File('${work.path}/docs/reference/components.md')
      ..createSync(recursive: true)
      ..writeAsStringSync('previous');
    final bundledOut = File('${work.path}/packages/zarvan_core/lib/src/ops/bundled_docs.g.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('previous');
    final missingInputs = await run(copiedComponent, ['--write']);
    expect(missingInputs.exitCode, isNot(0));
    expect(missingInputs.stdout, isEmpty);
    expect(out.readAsStringSync(), 'previous');
    final schemas = Directory('${work.path}/packages/zarvan_core/lib/src/schemas')
      ..createSync(recursive: true);
    for (final name in [
      'core_schemas.dart', 'flutter_schemas.dart', 'platformer_schemas.dart',
      'idle_schemas.dart', 'idle_game_schemas.dart', 'factory_puzzle_schemas.dart',
    ]) {
      File('${schemas.path}/$name').writeAsStringSync('// no schemas');
    }
    final missingGroup = await run(copiedComponent, ['--write']);
    expect(missingGroup.exitCode, 1);
    expect(missingGroup.stderr, contains('Not grouped'));
    expect(missingGroup.stdout, isEmpty);
    expect(out.readAsStringSync(), 'previous');
    expect((await run(copiedBundled, [])).exitCode, isNot(0));
    expect(bundledOut.readAsStringSync(), 'previous');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
