import 'dart:io';

import 'package:test/test.dart';
import 'package:zarvan_tools/src/build/process_tree.dart';

void main() {
  test('termination stops a child process as well as its parent', () async {
    final temp = await Directory.systemTemp.createTemp('zarvan-tree-test-');
    addTearDown(() => temp.delete(recursive: true));
    final child = File('${temp.path}/child.dart')
      ..writeAsStringSync("""
import 'dart:io';
Future<void> main() async {
  File('ready').writeAsStringSync('ready');
  await Future<void>.delayed(const Duration(seconds: 3));
  File('survived').writeAsStringSync('survived');
}
""");
    final parent = File('${temp.path}/parent.dart')
      ..writeAsStringSync("""
import 'dart:io';
Future<void> main() async {
  final child = await Process.start(r'${Platform.resolvedExecutable}', [r'${child.path}']);
  await child.exitCode;
}
""");
    final process = await Process.start(Platform.resolvedExecutable, [
      parent.path,
    ], workingDirectory: temp.path);
    process.stdout.drain<void>();
    process.stderr.drain<void>();
    addTearDown(() => process.kill());
    for (var i = 0; i < 100 && !File('${temp.path}/ready').existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(File('${temp.path}/ready').existsSync(), isTrue);
    await terminateBuildProcess(process);
    await process.exitCode;
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(File('${temp.path}/survived').existsSync(), isFalse);
  });
}
