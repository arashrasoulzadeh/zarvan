/// Pure-Dart component schemas for the ZARVAN.
///
/// Holds the field lists (names, types, ranges, defaults) of every component the
/// engine registers. It depends on nothing else, so the CLI and the studio can
/// validate levels without importing Flutter.
library;

export 'src/schemas/did_you_mean.dart';
export 'src/schemas/field_schema.dart';
export 'src/schemas/core_schemas.dart';
export 'src/schemas/flutter_schemas.dart';
export 'src/schemas/platformer_schemas.dart';
export 'src/schemas/idle_schemas.dart';
export 'src/schemas/idle_game_schemas.dart';
export 'src/schemas/factory_puzzle_schemas.dart';
export 'src/schemas/all_schemas.dart';
