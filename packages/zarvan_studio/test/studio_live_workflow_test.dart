import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_studio/src/assets/asset_workflow.dart';
import 'package:zarvan_studio/src/preview/live_document_patch.dart';
import 'package:zarvan_studio/src/preview/performance_capture.dart';

void main() {
  test('live patch preserves entity ids and rejects structural changes', () {
    final before = {
      'entities': [
        {
          'name': 'hero',
          'components': {
            'health': {'current': 10},
          },
        },
      ],
    };
    final after = {
      'entities': [
        {
          'name': 'hero',
          'components': {
            'health': {'current': 20},
          },
        },
      ],
    };
    expect(liveDocumentPatch(before, after, {'hero': 7}), {
      'entities': [
        {
          'id': 7,
          'components': {
            'health': {'current': 20},
          },
        },
      ],
    });
    expect(liveDocumentPatch(before, {'entities': []}, {'hero': 7}), isNull);
    expect(liveDocumentPatch(before, after, {}), isNull);
  });

  test(
    'asset import does not overwrite and repair changes exact values',
    () async {
      final root = await Directory.systemTemp.createTemp('studio-assets-');
      addTearDown(() => root.delete(recursive: true));
      final source = File(p.join(root.path, 'image.png'))
        ..writeAsBytesSync([1, 2, 3]);
      final workflow = AssetWorkflow(root.path);
      final imported = await workflow.importFile(source, 'art');
      expect(File(p.join(root.path, imported)).readAsBytesSync(), [1, 2, 3]);
      await expectLater(workflow.importFile(source, 'art'), throwsStateError);
      expect(() => workflow.assetPath('../outside'), throwsFormatException);
      final doc = File(p.join(root.path, 'data.json'))
        ..writeAsStringSync(
          jsonEncode({
            'image': 'assets/old.png',
            'label': 'Use assets/old.png extra',
          }),
        );
      final missing = await workflow.findMissing(['data.json']);
      expect(missing.single.path, 'assets/old.png');
      expect(await workflow.repair(missing.single, 'assets/art/image.png'), 1);
      expect(
        jsonDecode(doc.readAsStringSync())['label'],
        'Use assets/old.png extra',
      );
    },
  );

  test('frame summary handles empty and ordered samples', () {
    expect(frameSummary([]), isEmpty);
    expect(frameSummary([4, 1, 2, 3])['mean'], 2.5);
    expect(frameSummary([4, 1, 2, 3])['p95'], 4);
  });
}
