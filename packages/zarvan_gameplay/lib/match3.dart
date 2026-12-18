/// Reusable rules for detecting runs on a rectangular match-3 board.
library;

import 'dart:math' as math;

/// Finds horizontal and vertical equal-value runs in a row-major board.
///
/// Overlapping runs are merged into one group, so a T or L intersection is
/// returned as one match. This utility does not own the board or apply game
/// effects; callers decide how to swap, clear, score, refill, or animate it.
abstract final class Match3Matcher {
  /// Returns every group containing at least [minimumRun] equal cells.
  ///
  /// [cells] must contain a whole number of rows and [width] must be positive.
  /// Groups and their cell indices are ordered by their lowest row-major index.
  static List<Set<int>> findMatches<T>(
    List<T> cells, {
    required int width,
    int minimumRun = 3,
  }) {
    if (width <= 0) {
      throw ArgumentError.value(width, 'width', 'Must be positive');
    }
    if (cells.length % width != 0) {
      throw ArgumentError.value(
        cells.length,
        'cells.length',
        'Must be a multiple of width',
      );
    }
    if (minimumRun < 2) {
      throw ArgumentError.value(minimumRun, 'minimumRun', 'Must be at least 2');
    }

    final height = cells.length ~/ width;
    final groups = <Set<int>>[];
    for (var start = 0; start < cells.length; start++) {
      final row = start ~/ width;
      final column = start % width;
      for (final (step, space) in [
        (1, width - column),
        (width, height - row),
      ]) {
        final run = {start};
        for (var offset = 1; offset < space; offset++) {
          final index = start + step * offset;
          if (cells[index] != cells[start]) break;
          run.add(index);
        }
        if (run.length < minimumRun) continue;

        for (final group
            in groups.where((group) => group.any(run.contains)).toList()) {
          run.addAll(group);
          groups.remove(group);
        }
        groups.add(run);
      }
    }
    return groups
      ..sort((a, b) => a.reduce(math.min).compareTo(b.reduce(math.min)));
  }
}
