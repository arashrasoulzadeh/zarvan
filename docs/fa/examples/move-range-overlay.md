---
title: "دستورالعمل: نمایش محدودهٔ حرکت یک واحد"
description: "محاسبهٔ خانه‌های قابل دسترس با GridNavigator.reachable و رسم لایهٔ هم‌پوشان محدودهٔ حرکت با CustomPainter، Camera یا MoveRangeHighlightSystem در زروان (ZARVAN)."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">استراتژی نوبتی · ناوبری شبکه‌ای و HUD · تأییدشده با تست</p>

# دستورالعمل: نمایش محدودهٔ حرکت یک واحد

متد `GridNavigator.reachable` تمام خانه‌هایی را که یک واحد می‌تواند با یک بودجهٔ مشخص به آن‌ها برسد برمی‌گرداند، همراه با کمترین هزینه برای رسیدن به هر خانه — دقیقاً همان چیزی که یک لایهٔ آبی «می‌توانی به اینجا بروی» نیاز دارد.
</div>

## هدف و پیش‌نیازها

| مورد | جزئیات |
|---|---|
| **هدف** | محاسبهٔ خانه‌های قابل دسترس یک واحد انتخاب‌شده و رسم آن‌ها روی صفحه بدون مسدود کردن لمس‌های بازی |
| **بسته‌ها** | `zarvan_core`، `zarvan_flutter` (و `zarvan_strategy` در صورت استفاده از `MoveRangeHighlightSystem`) |
| **Importها** | `package:flutter/widgets.dart hide Velocity`، `package:zarvan_core/zarvan_core.dart`، `package:zarvan_flutter/zarvan_flutter.dart hide Text` |
| **ثبت مؤلفه‌ها** | `registerCoreComponents(world)`، `registerFlutterComponents(world)` |

## محاسبهٔ خانه‌های قابل دسترس

```dart
final cells = nav.reachable(
  GridPosition(3, 3),                       // جایی که واحد قرار دارد
  2,                                        // امتیاز کنش کنونی آن
  blocked: (col, row) => col == 4 && row == 3,   // خانه‌های واحدهای دیگر
);

cells[(5, 3)];                // ۲ — با دور زدن مانع به آن رسیده است
cells.containsKey((4, 3));    // false — اشغال‌شده است
cells.containsKey((3, 3));    // false — خانهٔ شروع حذف شده است
```

هزینه‌های زمین رعایت می‌شوند (یک خانهٔ جنگل با هزینهٔ ۳ با بودجهٔ ۲ غیرقابل دسترس است)، و حرکت‌های مورب از قوانین ناوبر (navigator) پیروی می‌کنند.

در یک بازی زنده، از تابع کمکی `occupiedBy` در `zarvan_core` استفاده کنید تا سایر واحدهای روی شبکه به‌طور خودکار حرکت را مسدود کنند (بدون اینکه خودِ واحد مسدود شود):

```dart
final unitPos = world.componentsOf<GridPosition>().get(unit)!;
final ap = world.componentsOf<ActionPoints>().get(unit)!;
final cells = nav.reachable(
  unitPos,
  ap.current,
  blocked: occupiedBy(world.componentsOf<GridPosition>(), unit),
);
```

## رنگ‌آمیزی آن

یک `CustomPainter` که بالای `EngineView` قرار می‌گیرد و `Camera` آن را به اشتراک می‌گذارد:

```dart
class MoveRangePainter extends CustomPainter {
  MoveRangePainter(this.cells, this.camera, {this.cellSize = 48});

  final Iterable<(int, int)> cells;
  final Camera camera;
  final double cellSize;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = const Color(0x5540E0D0);
    for (final (col, row) in cells) {
      final topLeft = camera.worldToScreen(col * cellSize, row * cellSize, size);
      final bottomRight = camera.worldToScreen((col + 1) * cellSize, (row + 1) * cellSize, size);
      canvas.drawRect(Rect.fromPoints(topLeft, bottomRight), fill);
    }
  }

  @override
  bool shouldRepaint(MoveRangePainter old) => old.cells != cells || old.camera != camera;
}
```

استفاده از آن:

```dart
Stack(children: [
  EngineView(/* … */),
  IgnorePointer(
    child: CustomPaint(
      size: Size.infinite,
      painter: MoveRangePainter(cells.keys, camera),
    ),
  ),
]);
```

`IgnorePointer` باعث می‌شود لمس‌ها همچنان به بازی عبور کنند. مقدار `cells` را تنها هنگام تغییر انتخاب یا حرکت کردن یک واحد دوباره محاسبه کنید — نه در هر فریم.

## جایگزین آماده با اسپرایت: `MoveRangeHighlightSystem`

اگر به‌جای `CustomPainter` در Flutter ترجیح می‌دهید از یک کاشی اسپرایتِ اطلس برای هر خانهٔ قابل دسترس استفاده کنید، بستهٔ `zarvan_strategy` سیستم `MoveRangeHighlightSystem` را دارد. کافی است `moveHighlight` را به `installStrategySystems` بدهید:

```dart
installStrategySystems(
  world,
  navigator: nav,
  cellSize: 48,
  moveHighlight: (atlasId: 'terrain', region: 'highlight'),
);
```

`MoveRangeHighlightSystem` واحدِ تک‌انتخابی را زیر نظر می‌گیرد، فقط هنگام تغییر کلید `'$unit:${pos.col},${pos.row}:${points.current}'` بازمحاسبه می‌کند و موجودیت‌های موقت `MoveRangeMarker` را پشت واحدها (`zIndex: -5` به‌طور پیش‌فرض) قرار می‌دهد.

## سیم‌کشی کامل در ویجت و صحنه

```dart
import 'package:flutter/widgets.dart' hide Velocity;
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;

Widget buildBoardWithOverlay({
  required World world,
  required AtlasRegistry atlasRegistry,
  required Camera camera,
  required GridNavigator nav,
}) {
  final selected = selectedEntities(world);
  final Iterable<(int, int)> cells;
  if (selected.length == 1) {
    final unit = selected.single;
    final pos = world.componentsOf<GridPosition>().get(unit);
    final ap = world.componentsOf<ActionPoints>().get(unit);
    cells = (pos != null && ap != null)
        ? nav
            .reachable(
              pos,
              ap.current,
              blocked: occupiedBy(world.componentsOf<GridPosition>(), unit),
            )
            .keys
        : const [];
  } else {
    cells = const [];
  }

  return Stack(
    children: [
      EngineView(
        world: world,
        atlasRegistry: atlasRegistry,
        camera: camera,
      ),
      IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: MoveRangePainter(cells, camera, cellSize: 48),
        ),
      ),
    ],
  );
}
```

## چه بودجه‌ای را ارسال کنیم

| می‌خواهید چه چیزی را نمایش دهید… | بودجه |
|---|---|
| کجاها در این نوبت می‌تواند برود | `ActionPoints.current` |
| توان کامل آن در نوبت بعدی | `ActionPoints.max` |
| محدودهٔ حمله | با این API نیست — محدودهٔ حمله فاصلهٔ چبیشف است (`GridPosition.chebyshev`) |

## نتیجهٔ مورد انتظار و تست بدون رابط گرافیکی

هم نقشهٔ دسترسی Dijkstra و هم رسم بوم در `MoveRangePainter` در `packages/zarvan_strategy/test/doc_examples_test.dart` آزمایش می‌شوند:

```dart
import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;

void main() {
  test('reachable cells respect blockers and painter draws without error', () {
    final nav = GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1);
    final cells = nav.reachable(
      GridPosition(3, 3),
      2,
      blocked: (c, r) => c == 4 && r == 3,
    );

    expect(cells.containsKey((4, 3)), isFalse);
    expect(cells[(5, 3)], 2);

    final painter = MoveRangePainter(cells.keys, Camera(x: 192, y: 192));
    final recorder = PictureRecorder();
    painter.paint(Canvas(recorder), const Size(384, 384));
    recorder.endRecording();

    expect(painter.shouldRepaint(MoveRangePainter(cells.keys, painter.camera)), isFalse);
    expect(painter.shouldRepaint(MoveRangePainter({(0, 0)}, painter.camera)), isTrue);
  });
}
```

اجرای مجموعه تست:

```bash
cd packages/zarvan_strategy
flutter test test/doc_examples_test.dart
```

## خطاهای رایج و تنوع‌ها

!!! tip "کش‌کردن `cells` و انتخاب `occupiedBy`"
    - متد `MoveRangePainter.shouldRepaint` عبارت `old.cells != cells` را با ارجاع مقایسه می‌کند. بنابراین `cells` را تنها هنگام تغییر انتخاب، `GridPosition` یا `ActionPoints.current` دوباره بسازید و ذخیره کنید؛ نه در هر بار اجرای `build()`.
    - توجه کنید که `occupiedBy` تمام واحدهای دیگر (هم‌تیمی و دشمن) را مانع در نظر می‌گیرد، مطابق با منطق `OrderSystem.withNavigator`. اگر در بازی شما عبور از روی هم‌تیمی‌ها مجاز است، یک تابع `blocked` اختصاصی بنویسید که فقط `Team.id != unitTeam` را مسدود کند.

!!! note "محدودهٔ حمله در برابر محدودهٔ حرکت"
    `GridNavigator.reachable` از هزینهٔ مسیر (`terrainCost`) استفاده می‌کند و از برش مورب گوشهٔ دیوارهای غیرقابل عبور جلوگیری می‌کند. محدودهٔ حمله (`AttackProfile.range`) بر اساس فاصلهٔ مستقیم چبیشف (`from.chebyshev(to) <= attackRange`) سنجیده می‌شود؛ بنابراین برجسته‌سازی برد حمله را جداگانه محاسبه کنید.

## دستورالعمل‌ها و آموزش‌های مرتبط

- [آموزش ۲ · استراتژی نوبتی](../tutorials/02-turn-based-strategy.md)
- [مه‌جنگ همراه با دیوار](fog-of-war.md)
- [هوش مصنوعی نوبتی سفارشی](custom-turn-ai.md)
- [مفاهیم استراتژی نوبتی](../concepts/turn-based-strategy.md)

*تأییدشده توسط `doc_examples_test.dart` (`"move-range overlay"`).*
