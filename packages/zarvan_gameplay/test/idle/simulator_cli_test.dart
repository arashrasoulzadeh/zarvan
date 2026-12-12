import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('idle simulator CLI validates arguments and actual exit status', () async {
    final work = Directory.systemTemp.createTempSync('idle_cli_');
    addTearDown(() => work.deleteSync(recursive: true));
    final script = File('tool/idle/simulate.dart').absolute.path;
    final packages = File('.dart_tool/package_config.json').absolute.path;
    final game = File('example/cookie_clicker.json').absolute.path;
    final malformed = File('${work.path}/bad.json')
      ..writeAsStringSync('{');
    final array = File('${work.path}/array.json')
      ..writeAsStringSync('[]');
    Future<ProcessResult> run(List<String> args) => Process.run(
      'dart',
      ['--packages=$packages', script, ...args],
      workingDirectory: work.path,
      runInShell: Platform.isWindows,
    );
    for (final args in <List<String>>[
      [],
      [game, '--days'],
      [game, '--days', 'NaN'],
      [game, '--days', 'Infinity'],
      [game, '--days', '-1'],
      [game, '--days', 'not-number'],
      [game, '--prestige-at', '-2'],
      [game, '--unknown'],
      [game, game],
      [game, '--days', '1', '--days', '2'],
    ]) {
      final result = await run(args);
      expect(result.exitCode, 64, reason: 'args=$args; stderr=${result.stderr}');
      expect(result.stderr, contains('tool/idle/simulate.dart'));
    }
    expect((await run(['missing.json'])).exitCode, 66);
    expect((await run([malformed.path])).exitCode, 65);
    expect((await run([array.path])).exitCode, 65);
    final valid = await run(['--days', '1', game, '--no-play-challenges']);
    expect(valid.exitCode, 0, reason: '${valid.stderr}');
    expect(valid.stdout, isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
