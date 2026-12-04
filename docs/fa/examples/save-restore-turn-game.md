---
title: "دستورالعمل: ذخیره و بازیابی یک بازی نوبتی"
description: "نحوهٔ گرفتن اسنپ‌شات JSON از وضعیت جهان با World.toJson() و بازیابی کامل آن شامل TurnState، OrderQueue و FogOfWar در بازی‌های نوبتی زروان (ZARVAN)."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">استراتژی نوبتی · اسنپ‌شات و بازیابی · تأییدشده با تست</p>

# دستورالعمل: ذخیره و بازیابی یک بازی نوبتی

کل بازی — نیروها، امتیاز جان (hit points)، ساعت نوبت و مه‌جنگ — در وضعیت جهان (`World`) نگهداری می‌شود؛ بنابراین یک اسنپ‌شات چیزی جز `World.toJson()` نیست.
</div>

## هدف و پیش‌نیازها

| مورد | جزئیات |
|---|---|
| **هدف** | سریال‌سازی وضعیت یک مسابقه استراتژی نوبتی (`TurnState`، واحدها، `OrderQueue`، `FogOfWar`) و بازیابی آن در یک `World` تازه |
| **بسته‌ها** | `zarvan_core`، `zarvan_flutter`، `zarvan_strategy` |
| **Importها** | `package:zarvan_core/zarvan_core.dart`، `package:zarvan_flutter/zarvan_flutter.dart`، `package:zarvan_strategy/zarvan_strategy.dart` |
| **ثبت مؤلفه‌ها** | `registerCoreComponents(restored)`، `registerFlutterComponents(restored)` |

## گرفتن و بازیابی اسنپ‌شات

```dart
final snapshot = world.toJson();            // Map<String, dynamic> — با jsonEncode در فایل ذخیره کنید
```

بازیابی یک نکتهٔ مهم دارد: **متد `applyPatch` فقط موجودیت‌هایی را به‌روزرسانی می‌کند که زنده هستند**
(هرگز موجودیت جدیدی نمی‌سازد). بنابراین ابتدا همان شناسه‌های موجودیت (entity ids) را دوباره بسازید و سپس patch را اعمال کنید:

```dart
final restored = World(width: 384, height: 384);
registerCoreComponents(restored);
registerFlutterComponents(restored);

for (final _ in world.entities.all) {
  restored.spawn();                         // شناسه‌ها به همان ترتیب قبلی برمی‌گردند
}
restored.applyPatch(snapshot);

turnStateOf(restored)!.activeTeam;          // 'blue' — دقیقاً همان‌جایی که بازی را متوقف کرده بودید
```

این روش فرض می‌کند پیش از گرفتن اسنپ‌شات هیچ موجودیتی نابود (destroy) نشده باشد (بنابراین شناسه‌ها متراکم و بدون فاصله هستند).
اگر برخی موجودیت‌ها نابود شده بودند، می‌توانید ابتدا `spawn()` و سپس برای جاهای خالی `destroy()` را صدا بزنید، یا شناسه‌های موجودیت را در فایل ذخیره نگه دارید و آن‌قدر موجودیت بسازید تا شناسه‌ها منطبق شوند.

سپس سیستم‌های خود را ثبت کنید (`installStrategySystems(restored, …)`) — سیستم‌ها کد هستند، نه داده، بنابراین بخشی از اسنپ‌شات نیستند.
دوباره `startTurnBasedGame` را صدا نزنید؛ ساعت نوبت از قبل بازیابی شده است.

## اجزا چگونه کنار هم کار می‌کنند

1. **قالب اسنپ‌شات:** `world.toJson()` ساختاری به شکل `{'tick': ..., 'width': ..., 'height': ..., 'entities': [{'id': ..., 'components': {...}}, ...]}` برای تمام موجودیت‌های زنده تولید می‌کند. از آنجا که `TurnState`، `FogOfWar`، `ActionPoints`، `OrderQueue`، `UnitStats`، `GridPosition`، `Team` و `Selected` همگی مؤلفه‌های ثبت‌شدهٔ هسته هستند، به‌طور خودکار ذخیره می‌شوند.
2. **بازیابی شناسه‌های دارای فاصله از JSON دیسک:** هنگام بارگذاری از فایل ذخیره (وقتی `world` قبلی در حافظه نیست)، تا بیشترین `id` موجود موجودیت بسازید، شناسه‌های غایب را `destroy` کنید، سپس `restored.applyPatch(snapshot, strict: true)` و `restored.setTick(...)` را صدا بزنید:

```dart
void restoreFromSnapshotJson(World restored, Map<String, dynamic> snapshot) {
  final entities = (snapshot['entities'] as List).cast<Map<String, dynamic>>();
  final liveIds = {for (final e in entities) e['id'] as int};
  final maxId = liveIds.isEmpty ? 0 : liveIds.reduce((a, b) => a > b ? a : b);

  for (var i = 0; i < maxId; i++) {
    final id = restored.spawn();
    if (!liveIds.contains(id)) restored.destroy(id);
  }
  restored.applyPatch(snapshot, strict: true);
  restored.setTick((snapshot['tick'] as num).toInt());
}
```

3. **ثبت دوبارهٔ سیستم‌ها:** پس از اعمال patch، `installStrategySystems` را صدا بزنید (بدون فراخوانی `startTurnBasedGame`) تا `OrderSystem`، `TurnSystem`، `WinConditionSystem`، `GridToWorldSystem` و `installCombat` بلافاصله با وضعیت بازیابی‌شده کار کنند.

## چه چیزهایی ذخیره می‌شوند و چه چیزهایی نه

| ذخیره‌شده | ذخیره‌نشده |
|---|---|
| موقعیت‌ها، جان (`hp`)، امتیازهای کنش (action points)، تیم‌ها | سیستم‌ها و گرداننده‌های رویداد (دوباره ثبتشان کنید) |
| `TurnState` (تیم فعال، راند، برنده) | رویدادهای در انتظار (تخلیه‌نشده / unflushed) |
| محتویات `OrderQueue` | تصاویر بارگذاری‌شدهٔ اسپرایت‌ها (دارایی‌ها را دوباره بارگذاری کنید) |
| خانه‌های دیده‌شده و کاوش‌شدهٔ `FogOfWar` | `Selected` نیز ذخیره می‌شود — در صورت تمایل هنگام بارگذاری پاکش کنید (`clearSelection(restored)`) |

برای رابط کاربری ذخیره از دید بازیکن (اسلات‌ها، نسخه‌بندی و مهاجرت داده)،
[دستورالعمل ذخیره و بارگذاری](save-load.md) را ببینید؛ این صفحه صرفاً به جزئیات ویژهٔ بازی‌های نوبتی می‌پردازد.

## نتیجهٔ مورد انتظار و تست بدون رابط گرافیکی

این دستورالعمل توسط `packages/zarvan_strategy/test/doc_examples_test.dart` بررسی و تأیید می‌شود:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_strategy/zarvan_strategy.dart';

void main() {
  test('save and restore a turn-based game', () {
    final world = World(width: 384, height: 384);
    registerCoreComponents(world);
    registerFlutterComponents(world);
    installStrategySystems(
      world,
      navigator: GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1),
      cellSize: 48,
    );
    spawnStrategyUnit(world, team: 'red', col: 1, row: 1, cellSize: 48);
    spawnStrategyUnit(world, team: 'blue', col: 5, row: 5, cellSize: 48);
    startTurnBasedGame(world, ['red', 'blue']);
    endTurn(world);

    final snapshot = world.toJson();

    // یک جهان تازه باید پیش از اعمال patch همان شناسه‌های موجودیت را زنده داشته باشد.
    final restored = World(width: 384, height: 384);
    registerCoreComponents(restored);
    registerFlutterComponents(restored);
    for (final _ in world.entities.all) {
      restored.spawn();
    }
    restored.applyPatch(snapshot);

    expect(turnStateOf(restored)!.activeTeam, 'blue');
    expect(turnStateOf(restored)!.round, 1);
  });
}
```

اجرای مجموعه تست:

```bash
cd packages/zarvan_strategy
flutter test test/doc_examples_test.dart
```

## خطاهای رایج و تنوع‌ها

!!! warning "پرهیز از ساخت دوگانهٔ `TurnState` یا `FogOfWar` هنگام بازیابی"
    - **هرگز `startTurnBasedGame` را روی جهان بازیابی‌شده صدا نزنید:** `TurnState` از قبل در اسنپ‌شات وجود دارد؛ فراخوانی دوبارهٔ آن یک موجودیت `TurnState` تکراری می‌سازد و امتیازهای کنش را بازنشانی می‌کند.
    - **بازیابی مسابقه‌ای با `fog: true`:** فراخوانی `installStrategySystems(restored, ..., fog: true)` یک موجودیت `FogOfWar` تازه علاوه بر موجودیت بازیابی‌شده از اسنپ‌شات می‌سازد (در حالی که `fogOf(restored)` همیشه `denseAt(0)` را می‌خواند). هنگام بازیابی بازی دارای مه، یا موجودیت اضافه را پاک کنید یا سیستم‌های `VisionSystem`، `OrderSystem.withNavigator`، `TurnSystem`، `WinConditionSystem`، `GridToWorldSystem` و `installCombat` را مستقیماً بدون ساخت مه دوم ثبت کنید.

!!! tip "اعتبارسنجی سخت‌گیرانه و پاک‌کردن انتخاب"
    - هنگام توسعه یا تست، `strict: true` را به `restored.applyPatch(snapshot, strict: true)` بدهید تا در صورت ناهماهنگی شناسه یا مؤلفه، خطای دقیق `WorldPatchException` صادر شود و به‌صورت خاموش نادیده گرفته نشود.
    - اگر نمی‌خواهید نشانگر انتخابِ نشست قبلی هنگام بارگذاری دیده شود، بلافاصله پس از `applyPatch` تابع `clearSelection(restored)` را صدا بزنید.

## دستورالعمل‌ها و آموزش‌های مرتبط

- [ذخیره و بارگذاری (اسلات‌ها و مهاجرت داده)](save-load.md)
- [مه‌جنگ همراه با دیوار](fog-of-war.md)
- [آموزش ۲ · استراتژی نوبتی](../tutorials/02-turn-based-strategy.md)
- [مفاهیم استراتژی نوبتی](../concepts/turn-based-strategy.md)

*تأییدشده توسط `doc_examples_test.dart` («save and restore a turn-based game»).*
