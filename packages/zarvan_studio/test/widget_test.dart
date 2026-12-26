import 'dart:io';

import 'package:zarvan_studio/src/project/project_open_screen.dart';
import 'package:zarvan_studio/src/project/studio_project.dart';
import 'package:zarvan_studio/src/project/create_project.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support/studio_ui_test_builder.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('studio_screen'));
  tearDown(() => root.deleteSync(recursive: true));

  testWidgets('shows the reason a folder cannot be opened', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectOpenScreen(onOpened: (_, _) => fail('should not open')),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('project-path')),
      '${root.path}/missing',
    );
    await tester.tap(find.byKey(const Key('open-project')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const Key('open-error')), findsOneWidget);
    expect(find.textContaining('does not exist'), findsOneWidget);
  });

  testWidgets('opens a valid project and reports it', (tester) async {
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: my_game\n');
    Directory('${root.path}/assets/levels').createSync(recursive: true);

    StudioProject? opened;
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectOpenScreen(onOpened: (_, project) => opened = project),
      ),
    );
    await tester.enterText(find.byKey(const Key('project-path')), root.path);
    await tester.tap(find.byKey(const Key('open-project')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(opened, isNotNull);
    expect(find.byKey(const Key('open-error')), findsNothing);
  });

  testWidgets('creates a starter and opens it', (tester) async {
    StudioProject? opened;
    String? requestedTemplate;
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectOpenScreen(
          onOpened: (_, project) => opened = project,
          createProject:
              ({
                required name,
                required template,
                required outputDirectory,
              }) async {
                requestedTemplate = template;
                final project = Directory('$outputDirectory/$name')
                  ..createSync();
                File('${project.path}/pubspec.yaml')
                    .writeAsStringSync('name: $name\n');
                Directory('${project.path}/assets/levels')
                    .createSync(recursive: true);
                return const CreateProjectResult(0, 'created');
              },
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('create-project')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('new-project-name')),
      'new_game',
    );
    await tester.enterText(
      find.byKey(const Key('new-project-directory')),
      root.path,
    );
    await tester.tap(find.byKey(const Key('confirm-create-project')));
    await tester.pumpAndSettle();

    expect(requestedTemplate, 'default_game');
    expect(opened?.root, '${root.path}/new_game');
  });

  testWidgets('shows CLI setup output when starter creation fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectOpenScreen(
          onOpened: (_, _) => fail('should not open'),
          createProject:
              ({
                required name,
                required template,
                required outputDirectory,
              }) async => const CreateProjectResult(
                -1,
                'Install or expose the ZARVAN CLI on PATH.',
              ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('create-project')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('new-project-name')),
      'new_game',
    );
    await tester.enterText(
      find.byKey(const Key('new-project-directory')),
      root.path,
    );
    await tester.tap(find.byKey(const Key('confirm-create-project')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('create-project-error')), findsOneWidget);
    expect(find.textContaining('expose the ZARVAN CLI'), findsOneWidget);
  });
}
