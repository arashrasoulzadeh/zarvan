# zarvan_achievements

Portable, data-driven achievement tracking for ZARVAN and other Dart games.
The package has no Flutter or engine dependency: a game reports trusted metric
increments and saves the resulting JSON alongside its existing player state.

## Define achievements

```dart
final catalog = AchievementCatalog.fromJson(jsonDecode(jsonString));
final tracker = AchievementTracker(
  catalog,
  saveData: gameState.data['achievements'],
);

tracker.listen((event) => showToast('Unlocked: ${event.achievement.title}'));
tracker.record('coins_collected');
gameState.data['achievements'] = tracker.toJson();
```

Catalogs are versioned JSON and use only declarative requirements. A game
chooses the metric names it reports, so downloaded content cannot execute Dart,
invoke arbitrary callbacks, or grant a reward by naming one. Each achievement
unlocks when **all** of its requirements reach their targets. Multiple metrics,
optional icon keys, and any number of independent catalogs support expansion.

```json
{
  "version": 1,
  "achievements": [
    {
      "id": "first_coin",
      "title": "A Start",
      "description": "Collect your first coin.",
      "icon": "coin",
      "requirements": [{"metric": "coins_collected", "target": 1}]
    }
  ]
}
```

## Trust and validation

Catalog IDs and metrics are restricted, definitions and strings have explicit
size limits, numeric inputs are bounded, and unknown metrics are rejected.
Save restoration accepts only declared metrics, clamps values to the largest
declared target, and recomputes unlocks from progress instead of trusting saved
unlock IDs. No local client-side package can prove that a player did not alter
their save or patch the game. Games that award valuable online entitlements
must have a server validate progress and make the final grant decision.

Run `dart test` and `dart analyze --fatal-infos` from this package.
