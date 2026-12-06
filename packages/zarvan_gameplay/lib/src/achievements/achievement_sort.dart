/// Returns achievements with unlocked items first, then greatest completion.
///
/// Equal items retain their input order, so a catalog's authored order is
/// stable within the unlocked and progress groups.
List<T> sortAchievementProgress<T>(
  Iterable<T> items, {
  required bool Function(T item) isUnlocked,
  required double Function(T item) completion,
}) {
  final indexed = items.indexed.map((entry) {
    final value = completion(entry.$2);
    final fraction = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    return (
      index: entry.$1,
      item: entry.$2,
      unlocked: isUnlocked(entry.$2),
      fraction: fraction,
    );
  }).toList();
  indexed.sort((left, right) {
    if (left.unlocked != right.unlocked) return left.unlocked ? -1 : 1;
    final progressOrder = right.fraction.compareTo(left.fraction);
    return progressOrder == 0
        ? left.index.compareTo(right.index)
        : progressOrder;
  });
  return List.unmodifiable(indexed.map((entry) => entry.item));
}
