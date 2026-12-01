import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/project/create_project.dart';

void main() {
  test('missing CLI returns actionable setup guidance', () async {
    final directory = Directory.systemTemp.createTempSync('create_project');
    addTearDown(() => directory.deleteSync(recursive: true));

    final result = await runCreateProject(
      name: 'sample_game',
      template: 'default_game',
      outputDirectory: directory.path,
      executable: 'missing-zarvan-cli-for-test',
    );

    expect(result.succeeded, isFalse);
    expect(result.output, contains('Install or expose the ZARVAN CLI on PATH'));
  });
}
