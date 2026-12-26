import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_studio/src/workspace/content_index.dart';
import 'package:zarvan_studio/src/workspace/json_structure.dart';

void main() {
  test('indexes script directives and JSON references without levels', () async {
    final root = await Directory.systemTemp.createTemp('studio-content-test-');
    addTearDown(() => root.delete(recursive: true));
    void put(String path, String content) {
      final file = File(p.join(root.path, path));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    put('pubspec.yaml', 'name: sample');
    put('lib/main.dart', "import 'rules.dart';\nexport 'rules.dart';");
    put('lib/rules.dart', 'void rules() {}');
    put('data/economy.json', jsonEncode({'script': 'lib/rules.dart', 'image': 'art/icon.png'}));
    put('art/icon.png', 'image');
    put('data/broken.json', '{');
    final index = await ContentIndex.read(root.path);
    expect(index.files.any((file) => file.kind == ContentKind.json), isTrue);
    expect(index.outgoing(p.join('lib', 'main.dart')).map((link) => link.target),
        [p.join('lib', 'rules.dart')]);
    expect(index.incoming(p.join('lib', 'rules.dart')), hasLength(2));
    expect(index.incoming(p.join('art', 'icon.png')).single.source, p.join('data', 'economy.json'));
    expect(index.problems.any((problem) => problem.contains('broken.json')), isTrue);
  });

  test('JSON pointers preserve escaped keys and array indices', () {
    dynamic root = jsonDecode('{"a/b":{"~key":[1,2]}}');
    expect(jsonAt(root, '/a~1b/~0key/1'), 2);
    root = replaceJsonAt(root, '/a~1b/~0key/1', 3);
    expect(jsonAt(root, '/a~1b/~0key/1'), 3);
    expect(() => jsonAt(root, '/a~2b'), throwsFormatException);
    expect(() => jsonAt(root, '/a~1b/~0key/01'), throwsFormatException);
    expect(replaceJsonAt(root, '', false), false);
  });

  test('schema checks report nested paths and supported constraints', () {
    final issues = validateStructure(
      {'items': [{'price': -1}, {}]},
      {
        'type': 'object',
        'required': ['items'],
        'properties': {
          'items': {
            'type': 'array',
            'items': {
              'type': 'object',
              'required': ['price'],
              'properties': {'price': {'type': 'number', 'minimum': 0}},
            },
          },
        },
      },
    );
    expect(issues.map((issue) => issue.pointer), ['/items/0/price', '/items/1/price']);
  });
}
