---
title: "دستورالعمل: مه‌جنگ همراه با دیوار"
description: فعال‌سازی مه‌جنگ (FogOfWar)، موانع مسدودکنندهٔ دید، بررسی خط دید با canSee و رسم لایهٔ مه با FogShadeSystem در زروان (ZARVAN).
---

# دستورالعمل: مه‌جنگ همراه با دیوار

```dart
final walls = {(4, 3)};                                   // خانه‌هایی که دید را مسدود می‌کنند

final fogEntity = installStrategySystems(
  world,
  navigator: GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1),
  cellSize: 48,
  fog: true,
  blocksSight: (col, row) => walls.contains((col, row)),
)!;                                                       // موجودیت مه را برمی‌گرداند

final scout = spawnStrategyUnit(world,
    team: 'red', col: 2, row: 3, cellSize: 48, visionRange: 4);
final near  = spawnStrategyUnit(world, team: 'blue', col: 3, row: 3, cellSize: 48);
final spy   = spawnStrategyUnit(world, team: 'blue', col: 6, row: 3, cellSize: 48);
startTurnBasedGame(world, ['red', 'blue']);
world.step(1 / 60);                                       // VisionSystem اجرا می‌شود
```

حالا از آن پرس‌وجو کنید:

```dart
final fog = world.componentsOf<FogOfWar>().get(fogEntity)!;

fog.isVisible('red', 3, 3);        // true  — داخل دایره، خط دید باز
fog.isVisible('red', 5, 3);        // false — پشت دیوار در (4, 3)
fog.isExplored('red', 3, 3);       // true  — وقتی یک بار دیده شد، همیشه کشف‌شده است

canSee(world, 'red', near);        // true
canSee(world, 'red', spy);         // false — و AttackOrder روی آن شکست می‌خورد
canSee(world, 'red', scout);       // true  — همیشه واحدهای خودتان را می‌شناسید
```

## رسم کردن مه

سریع‌ترین راه از پیش آماده است: `fogShade` را به `installStrategySystems` بدهید.

```dart
installStrategySystems(world,
    navigator: nav, cellSize: 48, fog: true,
    fogShade: (
      team: 'red',                       // نمای چه کسی نمایش داده شود
      atlasId: 'terrain',
      unknownRegion: 'fog_unknown',      // مات، هرگز دیده نشده
      exploredRegion: 'fog_explored',    // نیمه‌شفاف، قبلاً دیده شده
      clearRegion: 'fog_clear',          // کاملاً شفاف، در خط دید
    ));
```

`FogShadeSystem` برای هر خانه یک کاشیِ سایه نگه می‌دارد (و فقط هنگام تغییر وضعیت یک کاشی به آن دست می‌زند) و `Sprite` هر دشمنی را که در نقطه‌ای ایستاده است که `red` نمی‌تواند ببیند، در یک مؤلفهٔ `FogHidden` پارک می‌کند و هنگام دیده شدن آن را بازمی‌گرداند. اگر می‌خواهید خودتان آن را رسم کنید، روی شبکه حلقه بزنید و بر اساس وضعیت سایه بزنید:

روی شبکه حلقه بزنید و بر اساس وضعیت سایه بزنید:

| وضعیت | بررسی | رسم |
|---|---|---|
| قابل مشاهده (Visible) | `fog.isVisible(team, c, r)` | هیچ‌چیز |
| کشف‌شده، غیرقابل مشاهده | `fog.isExplored(team, c, r)` | پوشش کم‌نور (زمین به‌خاطر سپرده‌شده) |
| ناشناخته (Unknown) | هیچ‌کدام | سیاه مات |

اسپرایت دشمنانی را که خانه‌شان قابل مشاهده نیست پنهان کنید — `canSee(world, localTeam, e)` بررسی مناسبی برای استفاده است و همان چیزی است که فرمان‌های حمله و `AggressiveAI` هم اکنون از آن استفاده می‌کنند.

## قوانینی که باید به خاطر بسپارید

- **`visible` در هر تیک دوباره محاسبه می‌شود؛ `explored` فقط بزرگ‌تر می‌شود.**
- **دید و راه رفتن جدا از هم هستند.** `blocksSight` یک callback مستقل است، بنابراین آب می‌تواند حرکت را مسدود کند اما دید را نه (و یک پرچین می‌تواند برعکس عمل کند).
- **نقاط انتهایی خط دید هرگز مسدود نمی‌شوند.** واحدی که مجاور یک دیوار است خود دیوار را می‌بیند.
- **واحدهای خودی همیشه برای تیم خودشان قابل مشاهده هستند** صرف‌نظر از مه.
- **مه‌جنگ اختیاری است.** وقتی هیچ `FogOfWar` در جهان نباشد، `canSee` همیشه `true` است.

*تأییدشده توسط `doc_examples_test.dart` (`"fog of war with walls"`).*
