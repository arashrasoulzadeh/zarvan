---
title: "آموزش ۳: یک بازی عامل‌محور"
description: "ساخت برنامه‌ای در Dart خالص که یک بازی نوبتی کامل را تنها با مشاهدهٔ JSON و ارسال دستورهای JSON بازی کرده و هوش مصنوعی داخلی را شکست می‌دهد."
---

# آموزش ۳: یک بازی عامل‌محور

**آنچه خواهید ساخت:** برنامه‌ای که یک بازی نوبتی کامل را طوری بازی می‌کند که
**هیچ چیز جز JSON** نمی‌بیند و **تنها با ارسال دستورهای JSON** عمل می‌کند — دقیقاً همان
قراردادی که یک LLM، یک ربات دوردست یا یک ابزار تست از آن استفاده می‌کند. این برنامه سپس
هوش مصنوعی داخلی را شکست می‌دهد.

**پیش‌نیاز:** صفحهٔ [مفاهیم نوبتی](../concepts/turn-based-strategy.md)
(یا [آموزش ۲](02-turn-based-strategy.md)). نیازی به Flutter نیست — این
آموزش تماماً با Dart خالص است.

کد توسط
`packages/zarvan_core/test/agent_turn_based_test.dart` اجرا می‌شود.

## چرا این موضوع مهم است

```mermaid
flowchart LR
    W[("World")] -->|toJson| O["مشاهده JSON"]
    O --> A{{"عامل<br/>اسکریپت · LLM · سیاست RL"}}
    A -->|دستور JSON| V["Order.fromJson"]
    V -->|submitOrder| W
    W -. رد کردن غیرمجازها .-> A
```

موتور نقش داور را دارد. عامل می‌تواند اشتباه کند، مخرب باشد یا گیج شود و
بدترین نتیجه یک دستور ردشده است — نمی‌تواند مستقیماً حتی یک امتیاز سلامتی را تغییر دهد.

## گام ۱ — ساخت یک بازی بدون رابط گرافیکی

بدون `Game`، بدون `Scene`، بدون رندرینگ:

```dart
World buildGame() {
  final world = World(width: 8, height: 8);
  registerCoreComponents(world);
  final nav = GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1);
  world.addSystem(OrderSystem.withNavigator(nav));
  world.addSystem(AITurnSystem({'blue': AggressiveAI()}));
  world.addSystem(WinConditionSystem());
  installCombat(world);

  EntityId unit(String team, int col, int row, {int hp = 10, int attack = 4}) {
    final id = world.spawn();
    world.setComponent(id, Team(team));
    world.setComponent(id, GridPosition(col, row));
    world.setComponent(id, ActionPoints(4, current: 0));
    world.setComponent(id, UnitStats(maxHp: hp, attack: attack));
    return id;
  }

  unit('red', 0, 0, hp: 14, attack: 5);
  unit('red', 0, 1);
  unit('blue', 6, 6, hp: 8);
  unit('blue', 7, 6, hp: 8);
  startTurnBasedGame(world, ['red', 'blue']);
  return world;
}
```

(`installStrategySystems` همین سیم‌کشی را در یک فراخوانی انجام می‌دهد؛ اینجا به‌صورت باز نوشته شده
تا ببینید هیچ چیز پنهانی وجود ندارد.)

## گام ۲ — مشاهده (Observe)

تمام دید عامل از جهان، `World.toJson()` است. آن را به آنچه
سیاست (policy) نیاز دارد تقلیل دهید:

```dart
Map<String, dynamic> observe(World world, String me) {
  final snapshot = world.toJson();
  final units = <Map<String, dynamic>>[];
  for (final e in snapshot['entities'] as List) {
    final c = (e['components'] as Map).cast<String, dynamic>();
    if (!c.containsKey('unitStats')) continue;
    units.add({
      'id': e['id'],
      'team': c['team']['id'],
      'col': c['gridPosition']['col'],
      'row': c['gridPosition']['row'],
      'hp': c['unitStats']['hp'],
      'ap': c['actionPoints']['current'],
    });
  }
  final turn = (snapshot['entities'] as List)
      .map((e) => (e['components'] as Map)['turnState'])
      .firstWhere((t) => t != null) as Map;
  return {'active': turn['order'][turn['activeIndex']], 'winner': turn['winner'], 'units': units};
}
```

یک تصویر لحظه‌ای (snapshot) از یک واحد درون `toJson()` چنین شکلی دارد (شکل‌ها در
[مرجع مؤلفه‌ها](../reference/components.md) فهرست شده‌اند):

```json
{
  "id": 0,
  "components": {
    "team": {"id": "red"},
    "gridPosition": {"col": 0, "row": 0},
    "actionPoints": {"current": 4, "max": 4},
    "unitStats": {"hp": 14, "maxHp": 14, "attack": 5, "defense": 0}
  }
}
```

مشاهده صرفاً JSON ساده است: از `jsonEncode` / `jsonDecode` بدون تغییر عبور می‌کند،
بنابراین همین تابع در فراسوی مرز پردازش یا شبکه نیز کار می‌کند.

## گام ۳ — تصمیم‌گیری (Decide)

یک سیاست صرفاً `observation → orders` است. این یکی هر واحد آماده را به سمت
ضعیف‌ترین دشمن می‌فرستد:

```dart
List<Map<String, dynamic>> decide(Map<String, dynamic> view, String me) {
  final units = (view['units'] as List).cast<Map<String, dynamic>>();
  final enemies = units.where((u) => u['team'] != me).toList()
    ..sort((a, b) => (a['hp'] as int).compareTo(b['hp'] as int));
  if (enemies.isEmpty) return [];
  return [
    for (final u in units.where((u) => u['team'] == me && (u['ap'] as int) > 0))
      {'unit': u['id'], 'order': {'type': 'attack', 'target': enemies.first['id']}},
  ];
}
```

این تابع را با فراخوانی یک مدل زبانی جایگزین کنید: `view` و
[طرح‌وارهٔ دستور](#the-order-format) زیر را به آن بدهید و پاسخش را به همین
لیست تجزیه کنید.

## گام ۴ — کنش (Act)

```dart
final accepted = submitOrder(
  world,
  move['unit'] as int,
  Order.fromJson((move['order'] as Map).cast<String, dynamic>()),
);
```

اگر نوبت تیم آن واحد نباشد، `submitOrder` مقدار `false` برمی‌گرداند (و هیچ کاری نمی‌کند).
`Order.fromJson` روی نوع دستور ناشناخته `FormatException` پرتاب می‌کند — یک دستور
بدشکل هرگز به جهان نمی‌رسد.

## گام ۵ — حلقهٔ بازی

```dart
final world = buildGame();
for (var round = 0; round < 12; round++) {
  final view = observe(world, 'red');
  if (view['winner'] != null) break;

  for (final move in decide(view, 'red')) {
    submitOrder(world, move['unit'] as int,
        Order.fromJson((move['order'] as Map).cast<String, dynamic>()));
  }
  world.step(1 / 60);           // دستورها اجرا می‌شوند
  endTurn(world);               // واگذاری نوبت
  for (var i = 0; i < 4; i++) {
    world.step(1 / 60);         // هوش مصنوعی آبی بازی می‌کند و نوبت را برمی‌گرداند
  }
}
// observe(world, 'red')['winner'] == 'red'
```

## قالب دستور {#the-order-format}

| `type` | فیلدها | مثال |
|---|---|---|
| `move` | `col`, `row` | `{"type":"move","col":3,"row":5}` |
| `attack` | `target` (شناسه موجودیت) | `{"type":"attack","target":17}` |

دستورها برای شناسهٔ یک واحد مشخص ارسال می‌شوند؛ هر دو آرگومان دادهٔ ساده هستند.

## عادلانه کردن بازی: مه‌جنگ

برای یک بازیکن بیرونی، پیش از فراخوانی سیاست آن، یک مشاهدهٔ فیلترشده بر اساس تیم بسازید: واحدهای خودش، دشمنانِ در حال حاضر قابل مشاهده و اطلاعات مجاز زمین را بگنجانید. تصویر لحظه‌ای کامل `World.toJson()` را ارسال نکنید و فرض نکنید که گنجاندن داده‌های مه سایر مؤلفه‌ها را پنهان می‌کند. هوش مصنوعی داخلی از `canSee` استفاده می‌کند و دستورهای حمله علیه واحدهای نادیده شکست می‌خورند، اما اعتبارسنجی دستور یک مرز محرمانگی نیست.

## تکرارپذیر کردن بازی

- قوانین هیچ تصادفی‌بودن و هیچ زمان ساعت دیواری ندارند؛ یک بازی
  تابعی از دستورهایش است. جریان دستورها را ضبط کنید تا یک بازپخش (replay) داشته باشید.
- اگر سیاست شما از تصادفی‌بودن استفاده می‌کند، از
  `DeterministicRandom(seed)` استفاده کنید تا اجراها قابل تکرار باشند.

## فراتر از نوبتی: عامل‌های بی‌درنگ (Real-time)

برای بازی‌های بی‌درنگ (پلتفرمرها) همین ایده از درِ دیگری اعمال می‌شود:
یک `Behavior` یک `WorldView` زنده (کد Dart مورد اعتماد) دریافت می‌کند و یک `Action` برمی‌گرداند.
[API عامل](../concepts/agent-api.md) و
[دستورالعمل Behavior سفارشی](../examples/custom-behavior.md) را ببینید.

## نقطهٔ بررسی

- می‌توانید کل رابط کاربریِ عامل را در دو جمله توصیف کنید.
- جایگزین کردن `decide` با چیزی هوشمندانه‌تر، هیچ کد دیگری را تغییر نمی‌دهد.
- تلاش برای دستور دادن به یک واحد آبی در طول نوبت قرمز `false` برمی‌گرداند.
