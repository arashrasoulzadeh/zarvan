# zarvan_achievements

Portable, data-driven achievement tracking for ZARVAN and other Dart games.
The package has no Flutter or engine dependency: a game reports trusted metric
increments and saves the resulting JSON alongside its existing player state.

## Define achievements

```dart
import 'dart:convert';

import 'package:zarvan_achievements/zarvan_achievements.dart';

const jsonString =
    '{"version":1,"achievements":[{"id":"first_coin","title":"First coin","description":"Collect your first coin.","requirements":[{"metric":"coins_collected","target":1}]}]}';
final saveData = <String, dynamic>{};
void showToast(String title) => print('Unlocked: $title');
final catalog = AchievementCatalog.fromJson(jsonDecode(jsonString));
final tracker = AchievementTracker(
  catalog,
  saveData: saveData['achievements'],
);

tracker.listen((event) => showToast('Unlocked: ${event.achievement.title}'));
tracker.record('coins_collected');
saveData['achievements'] = tracker.toJson();
```

Catalogs are versioned JSON and use only declarative requirements. A game
chooses the metric names it reports, so downloaded content cannot execute Dart,
invoke arbitrary callbacks, or grant a reward by naming one. Each achievement
unlocks when **all** requirements reach their targets by default. Set `mode` to
`"any"` when one matching requirement should unlock it. Progress snapshots
include metric values, targets, unlock state, and a completion fraction.
Category keys, hidden goals, and icon keys are metadata for the game's own UI;
the package never interprets them as paths or executable behavior.

Catalogs can also change at runtime. Replacing a catalog keeps counters for
metrics it still uses, keeps earned IDs that still exist, and immediately
evaluates newly added goals against retained counters:

```dart
final newUnlocks = tracker.replaceCatalog(
  AchievementCatalog.fromJson(jsonDecode('{"version":1,"achievements":[]}')),
);
saveData['achievements'] = tracker.toJson();
```

The game's code owns metric reporting and reward delivery. This keeps the
content format open to user-authored and seasonal catalogs while keeping the
trusted actions that advance progress under game control.

```json
{
  "version": 1,
  "achievements": [
    {
      "id": "first_coin",
      "title": "A Start",
      "description": "Collect your first coin.",
      "icon": "coin",
      "category": "exploration",
      "hidden": false,
      "requirements": [{"metric": "coins_collected", "target": 1}]
    }
  ]
}
```

## Trust and validation

Catalog IDs and metrics are restricted, definitions and strings have explicit
size limits, numeric inputs are bounded, and unknown metrics are rejected.
Catalogs are copied into immutable snapshots. Save restoration accepts only
declared metrics, clamps counts to their largest target, ignores unknown IDs,
and derives unlocks from progress instead of trusting saved unlock IDs. No
local client-side package can prove that a player did not alter their save or
patch the game. Games that award valuable online entitlements
must have a server validate progress and make the final grant decision. The
package supplies the tracker and data model; games choose how to display goals,
translate strings, notify players, and deliver rewards.

Run `dart test` and `dart analyze --fatal-infos` from this package.

See the [ZARVAN package guide](../../docs/packages/zarvan_achievements.md) for
the full catalog format, trust boundary, and Git installation instructions.

## Achievement presentation order

`sortAchievementProgress` returns a stable immutable list with unlocked items
first, then higher completion fractions. Pass predicates for unlock state and
completion so the package stays independent of a game's status model and UI.
Equal progress retains the catalog or input order. Completion values are
clamped to `0..1`, non-finite values become zero, and the returned list is
immutable.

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
