---
title: "zarvan_physics"
description: "بستهٔ فیزیک دوبعدی قطعی زروان شامل حرکت، برخورد، مسیریابی، پرتوکاوی و پرس‌وجوهای مکانی."
---

# zarvan_physics

**محیط اجرا:** Dart خالص و بدون Flutter · **مخاطب:** توسعه‌دهندگان و بازی‌سازها · **وابستگی‌ها:** `zarvan_core` و `zarvan_core/schemas.dart`

بستهٔ `zarvan_physics` رفتارهای عمومی و قطعی فیزیک دوبعدی را نگه می‌دارد.
`zarvan_core` همچنان ECS و داده‌های مشترک جهان (`Position`، `Velocity`،
`Collider` و `TileMap`) را مالک است؛ این بسته سیستم‌های حرکت و برخورد، مسیریابی،
پرتوپیمایی، پرس‌وجوی فضایی، مفصل‌ها و ابزارهای فیزیکی جهان را فراهم می‌کند.

## نصب و استفاده

این بسته را کنار core اضافه کنید:

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
  zarvan_physics:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_physics
      ref: main
```

ابتدا داده‌های مشترک را در core ثبت کنید و سپس اجزا و سیستم‌های فیزیک را در
جهان بازی فعال کنید:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

final world = World(width: 800, height: 480);
registerCoreComponents(world);
registerPhysicsComponents(world); // داده‌های Joint، conveyor و teleporter
installPhysicsSystems(world); // حرکت، برخورد، pushable و انیمیشن کاشی
world.spawnWith([Position(100, 80), Velocity(60, 0), Collider(12)]);
world.step(1 / 60);
```

اگر از `SystemPresets.core` نیز استفاده می‌کنید، سیستم‌های فیزیک را زودتر نصب
کنید تا حرکت و برخورد پیش از tween و particle اجرا شوند. سیستم‌های ویژهٔ هر
سبک، مانند گرانش و حل برخورد پلتفرمر، در بستهٔ همان سبک باقی می‌مانند.

## دید مستقیم

`WorldView` و `AISystem` یک بررسی اختیاری برای دید مستقیم می‌پذیرند. برای درنظر
گرفتن کاشی‌های جامد هنگام تصمیم‌گیری هوش مصنوعی از `tileLineOfSight` استفاده
کنید:

```dart
world.addSystem(AISystem(behaviors, lineOfSight: tileLineOfSight));
```

به این شکل API عامل در core از فیزیک مستقل می‌ماند و بازی می‌تواند برخورد دید با
کاشی‌ها را صریحاً فعال کند.

## مالکیت و مرزها

- رفتارهای فیزیک به ECS و داده‌های جهان در core وابسته‌اند؛ core به این بسته
  وابسته نیست.
- فیزیک قطعی و Dart خالص است و به Flutter یا renderer وابستگی ندارد.
- `TileMap` و تبدیل سند TMX در core می‌مانند؛ حرکت، حل برخورد، پرتوپیمایی و
  مسیریابی عمومی در این بسته‌اند.
- سیاست پلتفرمر مانند تنظیم گرانش، پرش، نردبان و کنترل شخصیت در
  `zarvan_gameplay` می‌ماند.

## پیوندها

- [کد منبع و README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_physics)
- [مرجع API](../api-reference.md)
- [همهٔ بسته‌ها](../packages.md)
