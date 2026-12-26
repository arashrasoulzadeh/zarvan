import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_core/schemas.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_studio/src/assets/asset_references.dart';
import 'package:zarvan_studio/src/code/code_editor_screen.dart';
import 'package:zarvan_studio/src/graph/graph_canvas_screen.dart';
import 'package:zarvan_studio/src/level/level_screen.dart';
import 'package:zarvan_studio/src/project/atomic_file.dart';
import 'package:zarvan_studio/src/project/document_recovery.dart';
import 'package:zarvan_studio/src/project/project_problems.dart';
import 'package:zarvan_studio/src/project/studio_diagnostics.dart';
import 'package:zarvan_studio/src/tools/database_editor_screen.dart';

import 'test_support/studio_ui_test_builder.dart';

void main() {
  group('diagnostics & asset reference routing', () {
    test('fieldNamedByLevelIssue matches nested paths and asset fields', () {
      const nestedList = LevelIssue(
        entityIndex: 0,
        entityName: null,
        component: 'tileMap',
        message: 'tiles[3] must be an integer',
        severity: IssueSeverity.error,
      );
      expect(fieldNamedByLevelIssue(nestedList, allComponentSchemas), 'tiles');

      const nestedObject = LevelIssue(
        entityIndex: 0,
        entityName: null,
        component: 'animationState',
        message: 'clip.frameRegions must not be empty',
        severity: IssueSeverity.error,
      );
      expect(fieldNamedByLevelIssue(nestedObject, allComponentSchemas), 'clip');

      const assetField = LevelIssue(
        entityIndex: 0,
        entityName: null,
        component: 'sprite',
        message: 'normalAtlasId: atlas "missing" is not declared',
        severity: IssueSeverity.error,
      );
      expect(
        fieldNamedByLevelIssue(assetField, allComponentSchemas),
        'normalAtlasId',
      );
    });

    test('checkAssetReferences validates extended sprite/atlas components', () {
      final doc = LevelDocument.fromJson({
        'entities': [
          {
            'name': 'bg',
            'components': {
              'parallaxLayer': {'atlasId': 'missing_bg', 'region': 'sky'},
              'nineSliceSprite': {'atlasId': 'ui', 'region': 'missing_box'},
              'weapon': {'atlasId': 'ui', 'spriteRegion': 'missing_sword'},
              'sprite': {
                'atlasId': 'ui',
                'region': 'ok',
                'normalAtlasId': 'missing_norm',
              },
              'spriteStates': {
                'clips': {
                  'idle': {
                    'atlasId': 'ui',
                    'frameRegions': ['missing_frame'],
                  },
                },
              },
              'dialogueGraph': {
                'nodes': {
                  'start': {
                    'portraitAtlasId': 'ui',
                    'portraitRegion': 'missing_face',
                  },
                },
              },
            },
          },
        ],
      });

      final issues = checkAssetReferences(doc, {
        'ui': {'ok'},
      });
      final components = issues.map((i) => i.component).toSet();
      expect(
        components,
        containsAll([
          'parallaxLayer',
          'nineSliceSprite',
          'weapon',
          'sprite',
          'spriteStates',
          'dialogueGraph',
        ]),
      );
      for (final issue in issues) {
        expect(
          fieldNamedByLevelIssue(issue, allComponentSchemas),
          isNotNull,
          reason: 'issue "${issue.message}" should resolve to a schema field',
        );
      }
    });

    test('parseStudioDiagnostics strips flutter prefixes and recognizes platform failures', () {
      final dir = Directory.systemTemp.createTempSync('diag_parse');
      addTearDown(() => dir.deleteSync(recursive: true));
      final mainFile = File(p.join(dir.path, 'lib', 'main.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync('void main() {}\n');
      final ktsFile =
          File(p.join(dir.path, 'android', 'app', 'build.gradle.kts'))
            ..createSync(recursive: true)
            ..writeAsStringSync('// gradle\n');

      final transcript = [
        'flutter: Unhandled exception: StateError: boom',
        'I/flutter (12345): #0 main (file://${mainFile.path}:12:5)',
        'e: ${ktsFile.path}:4:10: Unresolved reference: foo',
        'Error (Xcode): Undefined symbol: _foo',
        'ld: symbol(s) not found for architecture arm64',
        '[!] CocoaPods could not find compatible versions for pod "Firebase"',
        'Because app depends on a >=1.0.0 which depends on b >=2.0.0, version solving failed.',
        '{"kind":"stepFailed","stepId":"compile","message":"${mainFile.path}:1:1: Error: syntax error"}',
        '{"kind":"pipelineFailed"}',
      ].join('\n');

      final diagnostics = parseStudioDiagnostics(
        transcript,
        projectRoot: dir.path,
      );
      expect(
        diagnostics.any(
          (d) => d.file == 'lib/main.dart' && d.line == 12 && d.column == 5,
        ),
        isTrue,
      );
      expect(
        diagnostics.any(
          (d) =>
              d.file == 'android/app/build.gradle.kts' &&
              d.line == 4 &&
              d.column == 10,
        ),
        isTrue,
      );
      expect(
        diagnostics.any((d) => d.message.contains('Error (Xcode):')),
        isTrue,
      );
      expect(
        diagnostics.any((d) => d.message.contains('ld: symbol(s)')),
        isTrue,
      );
      expect(
        diagnostics.any((d) => d.message.contains('[!] CocoaPods')),
        isTrue,
      );
      expect(
        diagnostics.any((d) => d.message.contains('version solving failed.')),
        isTrue,
      );
      // stepFailed already matched a compiler location, so generic pipelineFailed
      // should not be duplicated.
      expect(
        diagnostics.where((d) => d.message == 'Build pipeline failed.'),
        isEmpty,
      );
    });
  });

  group('recovery & lifecycle resilience', () {
    test('atomic saves preserve unrelated temporary files', () {
      final root = Directory.systemTemp.createTempSync('studio_atomic');
      addTearDown(() => root.deleteSync(recursive: true));
      final target = File(p.join(root.path, 'level.json'))
        ..writeAsStringSync('old');
      final unrelated = File('${target.path}.tmp')..writeAsStringSync('keep');
      writeTextAtomically(target, 'new');
      expect(target.readAsStringSync(), 'new');
      expect(unrelated.readAsStringSync(), 'keep');
      expect(root.listSync().length, 2);
    });

    test('recovery supports deeply nested paths and legacy snapshots', () {
      final root = Directory.systemTemp.createTempSync('studio_recovery');
      addTearDown(() => root.deleteSync(recursive: true));
      final deepPath = p.joinAll([
        root.path,
        ...List.filled(20, 'long-directory'),
        'level.json',
      ]);
      final recovery = ProjectDocumentRecovery(
        projectRoot: root.path,
        filePath: deepPath,
      );
      expect(recovery.write('draft'), isTrue);
      expect(recovery.read(), 'draft');
      expect(recovery.clear(), isTrue);
      expect(recovery.read(), isNull);

      final legacyRelative = p.joinAll([
        ...List.filled(17, 'directory'),
        'abc',
        'file.json',
      ]);
      final legacyPath = p.join(root.path, legacyRelative);
      final key = base64Url
          .encode(utf8.encode(legacyRelative))
          .replaceAll('=', '');
      final legacy =
          File(
              p.join(
                root.path,
                '.studio',
                'autosave',
                'documents',
                '$key.json',
              ),
            )
            ..createSync(recursive: true)
            ..writeAsStringSync(
              jsonEncode({
                'version': 1,
                'path': legacyRelative,
                'content': 'old',
              }),
            );
      final migrated = ProjectDocumentRecovery(
        projectRoot: root.path,
        filePath: legacyPath,
      );
      expect(migrated.read(), 'old');
      expect(migrated.write('new'), isTrue);
      expect(migrated.read(), 'new');
      expect(migrated.clear(), isTrue);
      expect(legacy.existsSync(), isFalse);
    });

    testWidgets(
      'CodeEditorScreen skips writing recovery draft when disposed after discard',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('code_discard');
        addTearDown(() => dir.deleteSync(recursive: true));
        final file = File(p.join(dir.path, 'lib', 'a.dart'))
          ..createSync(recursive: true)
          ..writeAsStringSync('void main() {}\n');
        final recovery = ProjectDocumentRecovery(
          projectRoot: dir.path,
          filePath: file.path,
        );
        recovery.write('void main() { /* old draft */ }\n');

        await tester.pumpWidget(
          MaterialApp(
            builder: studioUiTestBuilder,
            home: CodeEditorScreen(
              filePath: file.path,
              projectRoot: dir.path,
              useLanguageServer: false,
              shouldSaveRecoveryOnDispose: () => false,
            ),
          ),
        );
        await tester.pump();
        // Unmount the editor as if the user confirmed Discard.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        expect(recovery.read(), isNull);
      },
    );

    testWidgets(
      'GraphCanvasScreen handles malformed JSON without crashing initState',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('graph_bad');
        addTearDown(() => dir.deleteSync(recursive: true));
        final file = File(p.join(dir.path, 'graphs', 'ai', 'broken.json'))
          ..createSync(recursive: true)
          ..writeAsStringSync('{not valid json');

        await tester.pumpWidget(
          MaterialApp(
            builder: studioUiTestBuilder,
            home: GraphCanvasScreen(
              graphPath: file.path,
              projectRoot: dir.path,
            ),
          ),
        );
        await tester.pump();

        expect(
          find.textContaining('Could not read graph file'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'CodeEditorScreen handles missing file without crashing initState',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('code_missing');
        addTearDown(() => dir.deleteSync(recursive: true));
        final missing = p.join(dir.path, 'lib', 'missing.dart');

        await tester.pumpWidget(
          MaterialApp(
            builder: studioUiTestBuilder,
            home: CodeEditorScreen(
              filePath: missing,
              projectRoot: dir.path,
              useLanguageServer: false,
            ),
          ),
        );
        await tester.pump();

        expect(find.textContaining('Could not read file'), findsOneWidget);
      },
    );

    testWidgets(
      'LevelScreen save detects external disk modification before overwriting',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final dir = Directory.systemTemp.createTempSync('level_prewrite');
        addTearDown(() => dir.deleteSync(recursive: true));
        final levelFile = File(p.join(dir.path, 'assets', 'levels', 'one.json'))
          ..createSync(recursive: true)
          ..writeAsStringSync(
            jsonEncode({
              'entities': [
                {
                  'name': 'hero',
                  'components': {
                    'position': {'x': 10.0, 'y': 20.0},
                  },
                },
              ],
            }),
          );

        var conflictReported = false;
        await tester.pumpWidget(
          MaterialApp(
            builder: studioUiTestBuilder,
            home: LevelScreen(
              levelPath: levelFile.path,
              projectRoot: dir.path,
              autosaveInterval: null,
              watchInterval: null,
              onExternalConflictChanged: (value) => conflictReported = value,
            ),
          ),
        );
        await tester.pump();

        // Make an in-editor edit so Save is enabled.
        await tester.ensureVisible(find.byKey(const Key('scene-add-entity')));
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('scene-add-entity')),
            matching: find.byType(IconButton),
          ),
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(const Key('palette-search')),
          'pushable',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('palette-pushable')));
        await tester.pump();
        await tester.tapAt(
          tester.getTopLeft(find.byKey(const Key('level-canvas'))) +
              const Offset(40, 30),
        );
        await tester.pump();

        // Modify the file on disk outside Studio (between watch ticks).
        final externalJson = jsonEncode({
          'entities': [
            {
              'name': 'external_change_must_not_be_overwritten',
              'components': {
                'position': {'x': 99.0, 'y': 99.0},
              },
            },
          ],
        });
        levelFile.writeAsStringSync(externalJson);

        // Press Save: pre-write stamp check must detect conflict and keep disk intact.
        await tester.tap(find.byKey(const Key('save')));
        await tester.pump();
        await tester.pump();

        expect(levelFile.readAsStringSync(), externalJson);
        expect(conflictReported, isTrue);
      },
    );

    testWidgets(
      'DatabaseEditorScreen shows conflict banner on external change with reload & overwrite',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final dir = Directory.systemTemp.createTempSync('db_conflict');
        addTearDown(() => dir.deleteSync(recursive: true));
        final dbFile = File(p.join(dir.path, 'data.json'))
          ..writeAsStringSync(
            jsonEncode({
              'formatVersion': 1,
              'collections': {
                'items': [
                  {'_id': 'a', 'name': 'Sword'},
                ],
              },
            }),
          );

        await tester.pumpWidget(
          MaterialApp(
            builder: studioUiTestBuilder,
            home: const DatabaseEditorScreen(),
          ),
        );
        await tester.pumpAndSettle();

        // Open the database via the path text field.
        final pathField = find.byType(TextField).first;
        await tester.enterText(pathField, dbFile.path);
        await tester.pump();
        tester.widget<TextField>(pathField).onSubmitted!(dbFile.path);
        for (var i = 0; i < 100 && find.text('items').evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(find.text('items'), findsOneWidget);

        // Modify file externally on disk with a different size/content.
        final externalPayload = jsonEncode({
          'formatVersion': 1,
          'collections': {
            'items': [
              {'_id': 'a', 'name': 'External Shield'},
            ],
          },
        });
        dbFile.writeAsStringSync(externalPayload);

        // Trigger Save; conflict banner should appear and keep external file intact.
        await tester.tap(find.text('Save'));
        await tester.pump();
        for (
          var i = 0;
          i < 100 &&
              find
                  .byKey(const Key('database-conflict-banner'))
                  .evaluate()
                  .isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }

        expect(
          find.byKey(const Key('database-conflict-banner')),
          findsOneWidget,
        );
        expect(dbFile.readAsStringSync(), externalPayload);

        // Clicking Overwrite disk writes our in-memory snapshot and clears the banner.
        await tester.tap(find.byKey(const Key('database-conflict-overwrite')));
        final overwriteDeadline = Stopwatch()..start();
        while (overwriteDeadline.elapsed < const Duration(seconds: 10)) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
          if (find
              .byKey(const Key('database-conflict-banner'))
              .evaluate()
              .isEmpty) {
            break;
          }
        }

        expect(find.byKey(const Key('database-conflict-banner')), findsNothing);
        expect(dbFile.readAsStringSync(), contains('Sword'));
      },
    );
  });
}
