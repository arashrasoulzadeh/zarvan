import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_studio/src/project/create_project.dart';
import 'package:zarvan_studio/src/project/studio_tool_paths.dart';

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

  test('findBundledZarvanCli locates CLI next to desktop executable', () {
    final directory = Directory.systemTemp.createTempSync('bundled_cli');
    addTearDown(() => directory.deleteSync(recursive: true));
    final cliName = Platform.isWindows ? 'zarvan.exe' : 'zarvan';
    final fakeStudioExe = p.join(directory.path, 'zarvan_studio');
    final bundledCli = File(p.join(directory.path, 'zarvan', 'bin', cliName))
      ..createSync(recursive: true);

    expect(
      findBundledZarvanCli(executablePath: fakeStudioExe),
      p.normalize(bundledCli.absolute.path),
    );
  });

  test('inspectCreateProjectTools reports configured CLI and missing Flutter', () {
    final directory = Directory.systemTemp.createTempSync('preflight_tools');
    addTearDown(() => directory.deleteSync(recursive: true));
    final fakeCli = File(p.join(directory.path, 'zarvan'))..createSync();

    final preflight = inspectCreateProjectTools(
      toolPaths: StudioToolPaths(zarvanCli: fakeCli.path, environment: const {}),
      configuredCliPath: fakeCli.path,
      environment: const {},
    );

    expect(preflight.hasCli, isTrue);
    expect(preflight.cliSource, ZarvanCliSource.configured);
    expect(preflight.hasFlutter, isFalse);
    expect(preflight.ready, isFalse);
  });
}
