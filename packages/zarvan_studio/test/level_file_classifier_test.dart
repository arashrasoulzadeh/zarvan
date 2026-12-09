import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/project/level_file_classifier.dart';

void main() {
  late Directory root;
  late File file;
  late int reads;
  late LevelFileClassifier classifier;

  setUp(() {
    root = Directory.systemTemp.createTempSync('level_classifier');
    file = File('${root.path}/level.json');
    reads = 0;
    classifier = LevelFileClassifier(
      read: (file) {
        reads++;
        return file.readAsStringSync();
      },
    );
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('unchanged levels and sidecars are decoded only once per stamp', () {
    file.writeAsStringSync('{"entities": []}');
    for (var i = 0; i < 10; i++) {
      expect(classifier.isLevel(file.path), isTrue);
    }
    expect(reads, 1);

    file.writeAsStringSync('{"wave": ["wolf", "boss"]}');
    for (var i = 0; i < 10; i++) {
      expect(classifier.isLevel(file.path), isFalse);
    }
    expect(reads, 2);

    classifier.clear();
    expect(classifier.isLevel(file.path), isFalse);
    expect(reads, 3);
  });

  test('missing and malformed files do not leave stale classifications', () {
    file.writeAsStringSync('{"entities": []}');
    expect(classifier.isLevel(file.path), isTrue);
    file.deleteSync();
    expect(classifier.isLevel(file.path), isFalse);

    file.writeAsStringSync('{');
    expect(classifier.isLevel(file.path), isFalse);
    expect(classifier.isLevel(file.path), isFalse);
    expect(reads, 3, reason: 'failed reads must be retried');

    file.writeAsStringSync('{"entities": []}');
    expect(classifier.isLevel(file.path), isTrue);
    expect(reads, 4);
  });
}
