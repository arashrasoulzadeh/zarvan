import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_gameplay/match3.dart';

void main() {
  test('finds horizontal and vertical runs and merges their intersection', () {
    final matches = Match3Matcher.findMatches<String>([
      'a',
      'b',
      'c',
      'x',
      'a',
      'x',
      'x',
      'x',
      'a',
      'b',
      'c',
      'x',
      'a',
      'b',
      'c',
      'x',
    ], width: 4);

    expect(matches, [
      {0, 4, 8, 12},
      {3, 5, 6, 7, 11, 15},
    ]);
  });

  test('keeps disjoint runs separate and honors minimumRun', () {
    final matches = Match3Matcher.findMatches<int>(
      [1, 1, 1, 2, 3, 3, 3, 4],
      width: 8,
      minimumRun: 3,
    );

    expect(matches, [
      {0, 1, 2},
      {4, 5, 6},
    ]);
  });

  test('rejects invalid board dimensions and run lengths', () {
    expect(
      () => Match3Matcher.findMatches([1, 2, 3], width: 0),
      throwsArgumentError,
    );
    expect(
      () => Match3Matcher.findMatches([1, 2, 3], width: 2),
      throwsArgumentError,
    );
    expect(
      () => Match3Matcher.findMatches([1, 2], width: 2, minimumRun: 1),
      throwsArgumentError,
    );
  });
}
