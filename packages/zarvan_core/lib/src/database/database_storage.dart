/// A durable string boundary for one database snapshot.
abstract interface class DatabaseStorage {
  /// Reads the stored snapshot, or null when the database is new.
  Future<String?> read();

  /// Atomically replaces the stored snapshot.
  Future<void> write(String value);

  /// Removes the stored snapshot.
  Future<void> clear();
}

/// A test and preview backend that keeps its snapshot in memory.
class MemoryDatabaseStorage implements DatabaseStorage {
  /// Starts empty or with a snapshot useful for restore tests.
  MemoryDatabaseStorage([this.value]);

  /// The raw stored snapshot.
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;

  @override
  Future<void> clear() async => value = null;
}
