import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_quiz/zarvan_quiz.dart';

void main() {
  const category = {
    'id': 'space',
    'name': {'en': 'Space', 'fa': 'فضا'},
    'coverAsset': 'assets/images/space/cover.webp',
  };
  const child = {
    'id': 'planets',
    'parentId': 'space',
    'name': {'en': 'Planets', 'fa': 'سیاره‌ها'},
  };
  const question = {
    'id': 'planets.earth',
    'categoryId': 'planets',
    'name': {'en': 'Earth', 'fa': 'زمین'},
    'images': ['assets/images/space/earth.webp'],
    'tags': ['planet'],
  };

  QuizContentDatabase database(Map<String, dynamic> changes) =>
      QuizContentDatabase.fromJson({
        'schemaVersion': 1,
        'categories': [category, child],
        'questions': [question],
        ...changes,
      });

  test('queries hierarchical categories and their assigned questions', () {
    final db = database({});

    expect(db.categoriesUnder(null).map((c) => c.id), ['space']);
    expect(db.categoriesUnder('space').map((c) => c.id), ['planets']);
    expect(db.questionsFor('planets').single.id, 'planets.earth');
    expect(db.questionsFor('space'), isEmpty);
    expect(db.questionById('planets.earth')!.categoryId, 'planets');
  });

  test('round-trips its catalog without changing relations', () {
    final restored = QuizContentDatabase.fromJson(database({}).toJson());

    expect(restored.categoryById('planets')!.parentId, 'space');
    expect(restored.questionById('planets.earth')!.imageAssets, [
      'assets/images/space/earth.webp',
    ]);
  });

  test('rejects questions that refer to an unknown category', () {
    expect(
      () => database({
        'questions': [
          {...question, 'categoryId': 'missing'},
        ],
      }),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('unknown category'),
        ),
      ),
    );
  });

  test('rejects invalid image paths and category cycles', () {
    expect(
      () => database({
        'questions': [
          {...question, 'images': ['assets/images/../secret.webp']},
        ],
      }),
      throwsFormatException,
    );
    expect(
      () => QuizContentDatabase.fromJson({
        'schemaVersion': 1,
        'categories': [
          {...category, 'parentId': 'planets'},
          child,
        ],
        'questions': [],
      }),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('cycle'),
        ),
      ),
    );
  });
}
