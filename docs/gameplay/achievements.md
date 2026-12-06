# Gameplay · Achievements

**Runtime:** Flutter package · **Audience:** game makers · **Depends on:** package dependencies listed in [Gameplay](../packages/zarvan_gameplay.md)

Build reusable, data-authored achievement catalogs without coupling the
tracker to a particular game, renderer, or persistence library. Your game
reports trusted metric changes, stores the tracker's JSON state with its own
save, and decides how to present unlocks or grant rewards.

## What's inside

| Piece | What it does |
|---|---|
| `AchievementCatalog` | Validates immutable definitions loaded from JSON or constructed in Dart. |
| `AchievementTracker` | Tracks declared counters, snapshots progress, restores save data, and emits first-time unlock events. |
| `AchievementRequirementMode` | Combines requirements with `all` (default) or `any` completion. |
| `replaceCatalog` | Applies a new catalog at runtime while preserving compatible counters and earned IDs. |
| `AchievementProgress` | Reports current values, targets, unlock state, and a completion fraction. |

## Quick start

```dart
import 'dart:convert';

import 'package:zarvan_gameplay/achievements.dart';

const catalogJson = '{"version":1,"achievements":[{"id":"first_coin","title":"First coin","description":"Collect your first coin.","requirements":[{"metric":"coins_collected","target":1}]}]}';
final saveData = <String, dynamic>{};
void showUnlock(String title) => print('Unlocked: $title');

final catalog = AchievementCatalog.fromJson(jsonDecode(catalogJson));
final tracker = AchievementTracker(
  catalog,
  saveData: saveData['achievements'],
);

tracker.listen((event) => showUnlock(event.achievement.title));
tracker.record('coins_collected');
saveData['achievements'] = tracker.toJson();
```

The metric names are game-owned: call `record` from gameplay code after a
validated event, such as a coin pickup. Each achievement has one or more
positive integer targets. By default every target must be reached; `"mode":
"any"` completes the achievement when any target is reached.

```json
{
  "version": 1,
  "achievements": [
    {
      "id": "first_coin",
      "title": "First coin",
      "description": "Collect your first coin.",
      "category": "exploration",
      "icon": "coin",
      "requirements": [{"metric": "coins_collected", "target": 1}]
    },
    {
      "id": "versatile",
      "title": "Versatile",
      "description": "Reach either milestone.",
      "mode": "any",
      "requirements": [
        {"metric": "coins_collected", "target": 20},
        {"metric": "enemies_defeated", "target": 5}
      ]
    }
  ]
}
```

Catalogs can be replaced during play for seasonal or downloaded content. The
tracker retains counters still declared by the replacement, keeps earned IDs
that remain in the catalog, and checks new goals against retained progress.
The game's trusted code still decides which metrics advance.

```dart
const seasonJson = '{"version":1,"achievements":[]}';
final newlyUnlocked = tracker.replaceCatalog(
  AchievementCatalog.fromJson(jsonDecode(seasonJson)),
);
saveData['achievements'] = tracker.toJson();
```

## Trust boundary

Catalog sizes, identifiers, strings, targets, and metric increments are
bounded. Unknown metrics are rejected, catalog definitions are copied into
immutable snapshots, and restored saves drop unknown data and derive unlocked
IDs from progress. Content cannot execute code or call reward handlers.

This is client-side progression, not proof against save editing or a patched
client. Validate progress on a server before granting valuable online
entitlements. The package intentionally leaves widgets, localization, storage,
and reward delivery to the consuming game.

## Install

The package is not on pub.dev yet. Depend on it through the repository's Git
source:

```yaml
dependencies:
  zarvan_gameplay:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_gameplay
      ref: main
```

See the [package README](../../packages/zarvan_gameplay/README.md) for
additional examples and the [changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_gameplay/CHANGELOG.md)
for changes.

## Achievement display ordering

The package exports `sortAchievementProgress` for a stable presentation order:
unlocked entries come first, followed by higher completion fractions, while
items with equal status retain their input order. The caller supplies unlock
and completion callbacks, so ordering works with game-specific status objects
without coupling the package to any UI framework.

```dart
final sample = [
  (earned: false, progress: .75),
  (earned: true, progress: 1.0),
];
final ordered = sortAchievementProgress(
  sample,
  isUnlocked: (status) => status.earned,
  completion: (status) => status.progress,
);
```

Completion values are clamped to `0..1`; non-finite values are treated as zero.
The returned list is immutable.
