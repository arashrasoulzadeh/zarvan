import 'dart:math';

/// Chooses distinct items for independently changing image-card slots.
///
/// The caller controls each slot's timer and animation. This controller only
/// owns the current assignment and ensures a chosen item is not already shown.
class IndependentImageCarousel<T> {
  /// Creates [initial] slots from [items], requiring unique initial values.
  IndependentImageCarousel({
    required Iterable<T> items,
    required Iterable<T> initial,
    Random? random,
  }) : _items = List.unmodifiable(items),
       _slots = List.of(initial),
       _random = random ?? Random() {
    if (_items.isEmpty ||
        _slots.isEmpty ||
        _slots.any((item) => !_items.contains(item))) {
      throw ArgumentError(
        'Items and initial slots must be non-empty and valid.',
      );
    }
    if (_slots.toSet().length != _slots.length) {
      throw ArgumentError('Initial slot values must be unique.');
    }
  }

  final List<T> _items;
  final List<T> _slots;
  final Random _random;

  /// Immutable snapshot of the current slot assignments.
  List<T> get current => List.unmodifiable(_slots);

  /// Chooses an item different from the current value and every other slot.
  /// Returns `null` when the source contains no alternate item.
  T? nextFor(int slot) {
    RangeError.checkValidIndex(slot, _slots, 'slot');
    final occupied = <T>{
      for (var index = 0; index < _slots.length; index++)
        if (index != slot) _slots[index],
    };
    final candidates = _items
        .where((item) => item != _slots[slot] && !occupied.contains(item))
        .toList();
    if (candidates.isEmpty) return null;
    return candidates[_random.nextInt(candidates.length)];
  }

  /// Assigns [item] to [slot] after its image has loaded successfully.
  void setSlot(int slot, T item) {
    RangeError.checkValidIndex(slot, _slots, 'slot');
    if (!_items.contains(item)) throw ArgumentError.value(item, 'item');
    if (_slots.asMap().entries.any(
      (entry) => entry.key != slot && entry.value == item,
    )) {
      throw ArgumentError.value(item, 'item', 'Another slot already shows it.');
    }
    _slots[slot] = item;
  }
}
