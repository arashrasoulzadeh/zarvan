import 'dart:convert';
import 'dart:io';

import 'package:zarvan_studio/src/prefs/recent_projects.dart';
import 'package:zarvan_studio/src/project/project_open_screen.dart';
import 'package:zarvan_studio/src/project/studio_project.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'test_support/studio_ui_test_builder.dart';

void main() {
  test('rememberRecentProject prepends and caps the list', () {
    final dir = Directory.systemTemp.createTempSync('recent_prefs');
    addTearDown(() => dir.deleteSync(recursive: true));
    final prefs = File('${dir.path}/studio_prefs.json');
    rememberRecentProject('${dir.path}/a', prefs);
    rememberRecentProject('${dir.path}/b', prefs);
    rememberRecentProject('${dir.path}/a', prefs);
    final recent = loadRecentProjects(prefs);
    expect(recent.first, p.normalize(p.absolute('${dir.path}/a')));
    expect(recent.where((e) => e.endsWith('/a')).length, 1);
    expect(recent.length, 2);
  });

  test('forgetRecentProject removes only the selected entry', () {
    final dir = Directory.systemTemp.createTempSync('recent_forget');
    addTearDown(() => dir.deleteSync(recursive: true));
    final prefs = File('${dir.path}/studio_prefs.json');
    rememberRecentProject('${dir.path}/a', prefs);
    rememberRecentProject('${dir.path}/b', prefs);

    forgetRecentProject('${dir.path}/a', prefs);

    expect(loadRecentProjects(prefs), [
      p.normalize(p.absolute('${dir.path}/b')),
    ]);
  });

  testWidgets('empty project entry explains how to create a starter', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('empty_recent');
    addTearDown(() => dir.deleteSync(recursive: true));
    final prefs = File('${dir.path}/studio_prefs.json');

    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectOpenScreen(
          prefsFile: prefs,
          onOpened: (_, _) => fail('should not open'),
        ),
      ),
    );

    expect(find.byKey(const Key('project-entry-empty')), findsOneWidget);
    expect(find.textContaining('zarvan create my_game'), findsOneWidget);
  });

  testWidgets('open screen lists recent projects and opens one', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('recent_ui');
    addTearDown(() => dir.deleteSync(recursive: true));
    final game = Directory('${dir.path}/game')..createSync();
    File('${game.path}/pubspec.yaml').writeAsStringSync('name: g\n');
    Directory('${game.path}/assets/levels').createSync(recursive: true);
    final prefs = File('${dir.path}/studio_prefs.json')
      ..writeAsStringSync(
        jsonEncode({
          'recentProjects': [game.path],
        }),
      );

    StudioProject? opened;
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectOpenScreen(
          prefsFile: prefs,
          onOpened: (_, project) => opened = project,
        ),
      ),
    );
    expect(find.byKey(const Key('recent-projects')), findsOneWidget);
    await tester.tap(find.byKey(const Key('recent-0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(opened?.root, p.normalize(p.absolute(game.path)));
  });

  testWidgets('recent project can be removed from the list', (tester) async {
    final dir = Directory.systemTemp.createTempSync('recent_remove_ui');
    addTearDown(() => dir.deleteSync(recursive: true));
    final prefs = File('${dir.path}/studio_prefs.json');
    rememberRecentProject('${dir.path}/missing-game', prefs);

    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectOpenScreen(
          prefsFile: prefs,
          onOpened: (_, _) => fail('should not open'),
        ),
      ),
    );
    expect(find.textContaining('Folder not found'), findsOneWidget);

    await tester.tap(find.byKey(const Key('remove-recent-0')));
    await tester.pump();

    expect(find.byKey(const Key('recent-projects')), findsNothing);
    expect(find.byKey(const Key('project-entry-empty')), findsOneWidget);
    expect(loadRecentProjects(prefs), isEmpty);
  });
}
