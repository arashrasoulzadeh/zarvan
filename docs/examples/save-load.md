# Recipe: save/load game state

`SaveGame` persists a full world snapshot and, optionally, the `GameState`
map via `SharedPreferences`, under a named slot, with schema versioning.

## Save

```dart
await SaveGame.save(
  world,
  slot: 'default',
  version: 1,
  gameState: state,
);
```

Wraps `world.toJson()` and optional `gameState.toJson()` in the save envelope
and writes it as a JSON string. Existing calls without `gameState` remain valid.

## Load

```dart
final loaded = await SaveGame.load(
  world,
  slot: 'default',
  version: 1,
  gameState: state,
);
if (!loaded) {
  // no save exists for this slot — start a fresh game
}
```

For automatic restoration during startup, register `SaveGame.restoreStep` in
`Game.loadingSteps`. It restores into the fresh scene world before
`Scene.populate`; `Scene.isRestoringFromSave` lets the scene re-register its
systems while skipping entity creation already represented by the snapshot.

```dart
@override
List<GameLoadStep> loadingSteps(Scene scene) => [
  SaveGame.restoreStep(id: 'restore-save'),
];

@override
Future<void> populate(World world, SceneController scenes, GameState state) async {
  installGameSystems(world);
  if (!isRestoringFromSave) {
    spawnStartingEntities(world);
  }
}
```

The restore step returns normally when the slot is empty, so a new game follows
the regular `populate` path. It restores the selected scene's world; games with
multiple scenes should choose the scene appropriate for the save before the
step runs (scene identity is game-specific and is not currently stored by
`SaveGame`).

For direct/manual loads, `SaveGame.load` still calls `Level.loadInto(world,
worldJson)`, so pass a fresh world with components registered and no existing
entities.

## Schema migration

If you bump `version` after already shipping a save format, pass
`migrate` to transform old save JSON forward instead of throwing
`SaveVersionException`:

```dart
final loaded = await SaveGame.load(
  world,
  version: 2,
  migrate: (savedWorldJson, savedVersion) {
    if (savedVersion == 1) {
      // e.g. add a field new components expect that v1 saves don't have
    }
    return savedWorldJson;
  },
);
```

Omitting `migrate` while `savedVersion != version` throws
`SaveVersionException(savedVersion, version)` rather than silently
loading mismatched data.

## Slots

```dart
await SaveGame.hasSave(slot: 'slot2');       // bool
await SaveGame.deleteSave(slot: 'slot2');
final slots = await SaveGame.listSlots();    // List<String>
```

`SaveSlotMenuScene` (`zarvan_flutter`) is a ready-made UI scene for a
multi-slot save/load menu built on this API — see
`packages/zarvan_flutter/README.md`.
