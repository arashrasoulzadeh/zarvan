import 'package:zarvan_database/zarvan_database.dart';

import '../content/key_value_store.dart';

/// Adapts Zarvan's platform-neutral save store to one database snapshot.
class KeyValueDatabaseStorage implements DatabaseStorage {
  /// Creates an adapter with an isolated key for this database.
  const KeyValueDatabaseStorage(this.store, {required this.key});

  /// Game-provided storage, such as memory or secure platform preferences.
  final KeyValueStore store;

  /// Unique key used by the backing store.
  final String key;

  @override
  Future<String?> read() => store.getString(key);

  @override
  Future<void> write(String value) => store.setString(key, value);

  @override
  Future<void> clear() => store.remove(key);
}
