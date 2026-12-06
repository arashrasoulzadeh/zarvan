---
title: "آموزش ۷: یک بازی جمع‌آوری آیتم با نمای بالا به پایین"
description: ساخت یک بازی نمای بالا (Top-down) با حرکت چهارجهته و سکه‌های جمع‌کردنی با استفاده از zarvan_core و zarvan_flutter.
---

# ۷ · یک بازی جمع‌آوری آیتم با نمای بالا به پایین (Top-Down)

**آنچه خواهید ساخت:** یک بازی با نمای بالا به پایین (Top-down) دارای حرکت چهارجهته و سکه‌های جمع‌کردنی. پروژهٔ اولیه از `zarvan_core` و `zarvan_flutter` استفاده می‌کند و نه از سیستم‌های گرانش یا پرش پلتفرمر.

## ۱. ساخت و اجرا

برای نصب CLI راهنمای [شروع سریع](../getting-started.md) را دنبال کنید.

```bash
zarvan create my_topdown --template topdown_game
cd my_topdown
flutter run
```

بازیکن را با کلیدهای جهت‌نما یا جوی‌استیک روی صفحه حرکت دهید. با لمس کردن سکه‌ها آن‌ها را حذف کنید. بازی تولیدشده اطلس اسپرایت سادهٔ خود را خودش رسم می‌کند.

## ۲. شناخت ساختار پروژهٔ اولیه

فایل `lib/main.dart` را باز کنید. صحنه یک بازیکن با مؤلفه‌های موقعیت، سرعت، برخوردگر (collider) و اسپرایت ایجاد می‌کند و سپس پنج سکهٔ برچسب‌دار (tagged) می‌سازد. سیستم ورودی در فاز `SystemPhase.prePhysics` اجرا می‌شود و سیستم حرکت موقعیت را به جلو می‌برد. سیستم برداشتن سکه از یک پرس‌وجوی نزدیکی (proximity query) و تخریبِ به تعویق‌افتاده (deferred destruction) استفاده می‌کند.

قطعهٔ زیر از کد پروژهٔ اولیه است (درون `MainScene.populate`، جایی که `world`، `input` و `_player` از پیش تعریف شده‌اند):

```dart
SystemPresets.core(world);
world.addSystemFn('topdown-input', (world, dt) {
  final s = input.state;
  final v = world.getComponent<Velocity>(_player)!;
  v.x = ((s.isPressed('right') ? 1 : 0) -
      (s.isPressed('left') ? 1 : 0)) * 160.0 + s.axis('moveX') * 160;
  v.y = ((s.isPressed('down') ? 1 : 0) -
      (s.isPressed('up') ? 1 : 0)) * 160.0 + s.axis('moveY') * 160;
}, phase: SystemPhase.prePhysics);

world.addSystemFn('coin-pickup', (world, dt) {
  final p = world.getComponent<Position>(_player)!;
  for (final id in world.findNear(p.x, p.y, 22, exclude: _player)) {
    if (world.hasTag(id, 'coin')) world.commands.destroy(id);
  }
});
```

[کد مرجع قالب اصلی](../../../packages/zarvan_tools/templates/topdown_game/lib/main.dart.tmpl) را ببینید. این قطعه فقط بخشی از کد است و به‌تنهایی یک برنامهٔ کامل نیست.

## ۳. ایجاد یک تغییر

سرعت حرکت را در هر دو محور از ۱۶۰ به ۱۰۰ تغییر دهید؛ دوباره اجرا کنید و مطمئن شوید حرکت کندتر شده است. یک سکهٔ دیگر با موقعیت منحصربه‌فرد اضافه کنید. هنگام حذف موجودیت‌ها در حین پیمایش پرس‌وجوها، همیشه از دستور به تعویق‌افتادهٔ `world.commands.destroy` استفاده کنید.

قالب اولیه جهان خود را درون کد Dart می‌سازد، بنابراین هنوز هیچ فایل مرحلهٔ طراحی‌شده‌ای وجود ندارد که یک عامل بتواند آن را ویرایش کند. برای داده‌محور کردن چیدمان، تعریف موجودیت‌ها را به فایل JSON مرحله منتقل کرده و آن‌ها را با `Level.loadInto` بارگذاری کنید؛ [محتوا به‌عنوان داده](../concepts/content-as-data.md) را ببینید.

## ۴. اعتبارسنجی

```bash
flutter analyze
flutter test
```

حرکت در تمام جهت‌ها و جمع‌آوری تک‌تک سکه‌ها را به‌صورت دستی بررسی کنید. برای بازی‌های پیچیده‌تر، با استفاده از [GameTester](../concepts/authoring.md) تست‌های بی‌صفحه (headless) اضافه کنید.

بعدی: [آیتم‌های جمع‌کردنی و موج‌ها](../examples/pickups-doors-waves.md)، [ECS](../concepts/ecs.md)، [رندرینگ](../concepts/rendering.md).
