---
title: "آموزش ۴: یک بازی دونفره روی شبکه"
description: ساخت یک میزبان صاحب اقتدار و دو کلاینت متصل روی WebSocket در Dart خالص که هر کدام تیم خودشان را کنترل می‌کنند.
---

# آموزش ۴: یک بازی دونفره روی شبکه

**آنچه خواهید ساخت:** یک فرایند میزبان (Host) که بازی را اجرا می‌کند و دو کلاینت که از طریق WebSocket به آن متصل می‌شوند و هر یک تیم خود را کنترل می‌کنند. تماماً با Dart خالص — برای شبکه‌سازی نیازی به Flutter نیست، بنابراین می‌توانید هر سه فرایند را در ترمینال اجرا کنید.

**پیش‌نیازها:** [آموزش ۲](02-turn-based-strategy.md) (منطق بازی) و [مفاهیم شبکه‌سازی](../concepts/networking.md). کد زیر در آزمون `packages/zarvan_core/test/websocket_transport_test.dart` نیز آزموده شده است.

## چه چیزی کجا اجرا می‌شود

```mermaid
sequenceDiagram
    participant A as کلاینت A (قرمز)
    participant H as میزبان (Host)
    participant B as کلاینت B (آبی)
    A->>H: connect
    H-->>A: welcome {player: 1, team: red}
    B->>H: connect
    H-->>B: welcome {player: 2, team: blue}
    A->>H: order {unit: 0, move (4,1)}
    H->>H: submitOrder و سپس world.step
    H-->>A: delta
    H-->>B: delta
```

## گام ۱ — میزبان

```dart
import 'dart:async';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/zarvan_core_io.dart';

Future<void> main() async {
  final world = World(width: 12, height: 12);
  registerCoreComponents(world);
  world.addSystem(OrderSystem.withNavigator(
      GridNavigator(cols: 12, rows: 12, terrainCost: (c, r) => 1)));
  installCombat(world);

  // دو ارتش (هر طور دوست دارید آن‌ها را بسازید — آموزش ۲ روش spawnStrategyUnit را نشان می‌دهد).
  for (var i = 0; i < 3; i++) {
    for (final (team, col) in [('red', 1), ('blue', 10)]) {
      final e = world.spawn();
      world.setComponent(e, Team(team));
      world.setComponent(e, ActionPoints(6, current: 0));
      world.setComponent(e, GridPosition(col, 3 + i));
      world.setComponent(e, UnitStats(maxHp: 10, attack: 3));
    }
  }
  startTurnBasedGame(world, ['red', 'blue']);

  final host = HostSession(world: world, teams: ['red', 'blue']);
  final server = await WebSocketListener.bind(host.accept, port: 4040);
  print('listening on ${server.localUrl}');

  Timer.periodic(const Duration(milliseconds: 50), (_) {
    world.step(0.05);
    host.afterStep();                 // همگام‌سازی تغییرات با همهٔ کلاینت‌ها
  });
}
```

تابع `WebSocketListener.bind(host.accept)` هر اتصال جدید را به میزبان تحویل می‌دهد و میزبان تیم آزاد بعدی را به آن اختصاص می‌دهد. اتصال سوم پیام `full` دریافت کرده و بسته می‌شود.

## گام ۲ — یک کلاینت

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/zarvan_core_io.dart';

Future<void> main() async {
  final world = World(width: 12, height: 12);
  registerCoreComponents(world);             // همان مؤلفه‌های میزبان

  final endpoint = await connectWebSocket('ws://127.0.0.1:4040');
  final session = ClientSession(world: world, endpoint: endpoint);

  session.onWelcome = () => print('I am player ${session.playerId} on ${session.team}');
  session.onRejected = (unit, reason) => print('refused: $reason');

  // صبر برای اولین تصویر لحظه‌ای (snapshot)، سپس ارسال فرمان برای یکی از واحدهای خودمان.
  await Future<void>.delayed(const Duration(seconds: 1));
  final mine = [
    for (final e in world.entities.all)
      if (world.getComponent<Team>(e)?.id == session.team) e,
  ];
  session.sendOrder(mine.first, const MoveOrder(4, 3));
}
```

متغیر `world` در اینجا یک **آینه (mirror)** است: نشست کلاینت با دریافت هر تصویر لحظه‌ای (snapshot) یا تغییر جزئی (delta) آن را بازنویسی می‌کند. برای رسم بازی آن را بخوانید؛ هرگز روی آن شبیه‌سازی اجرا نکنید.

## گام ۳ — امتحان کنید

```bash
dart run host.dart          # ترمینال ۱
dart run client.dart        # ترمینال ۲ -> red
dart run client.dart        # ترمینال ۳ -> blue
```

خروجی مورد انتظار (این برنامه‌ها دقیقاً به همین شکل اجرا شده‌اند):

```text
# terminal 1 (host)
listening on ws://127.0.0.1:4040
# terminal 2 (first client)
I am player 1 on red
# terminal 3 (second client)
I am player 2 on blue
refused: order not allowed now
```

فرمان کلاینت آبی **رد می‌شود** — نوبت تیم قرمز است و میزبان فارغ از اینکه کلاینت چه تلاشی کند این قانون را اعمال می‌کند. کافی است کلاینت آبی منتظر نوبت خودش بماند (`TurnState` را در جهان آینه یا رخداد `TurnStartedEvent` را زیر نظر بگیرید) تا فرمانش پذیرفته شود.

## میزبان از شما در برابر چه چیزهایی محافظت می‌کند

همه‌چیز در قالب یک *فرمان (order)* می‌رسد و میزبان آن را بررسی می‌کند:

| آنچه کلاینت می‌فرستد | پاسخ میزبان |
|---|---|
| فرمان برای یک واحد دشمن | `rejected: not your unit` |
| فرمان برای واحدی که وجود ندارد | `rejected: no such unit` |
| `{"type":"teleport"}` | `rejected: malformed order` |
| فرمان در طول نوبت تیم دیگر | `rejected: order not allowed now` |
| بایت‌های تصادفی | بی‌صدا نادیده گرفته می‌شود؛ اتصال برقرار می‌ماند |

## افزودن اندازه‌گیری تأخیر (Latency)

```dart
final sw = Stopwatch()..start();
final session = ClientSession(
  world: world,
  endpoint: endpoint,
  clock: () => sw.elapsedMilliseconds,
);
Timer.periodic(const Duration(seconds: 2), (_) => session.ping());
// بعداً: session.rttMs
```

## قدم‌های بعدی

- جهان آینه را به چیزی قابل‌مشاهده تبدیل کنید: از `EngineView` با جهان آینه‌شده و از `GridTapController(cell, localTeam: session.team)` برای ورودی استفاده کنید — اما فرمان‌های تولیدشده را به‌جای `submitOrder` با `session.sendOrder` بفرستید.
- بازی بلادرنگ (Real-time) می‌خواهید؟ [پیش‌بینی و بازگشت (Prediction and Rollback)](../concepts/networking.md#prediction-and-rollback) را اضافه کنید.
- کلاینت‌های مرورگر: رابط `NetEndpoint` را روی `web_socket_channel` پیاده‌سازی کنید.

## نقطهٔ بررسی

- دو ترمینال می‌توانند در تیم‌های مقابل یک میزبان بازی کنند.
- می‌توانید سه کاری را نام ببرید که یک کلاینت مخرب قادر به انجام آن‌ها نیست.
- می‌دانید چرا `World` در سمت کلاینت هیچ سیستمی ندارد.
