---
title: "zarvan_rendering"
description: "رندرر دوبعدی مبتنی بر Flutter زروان شامل دوربین، اسپرایت، نورپردازی، شیدرها و افکت‌های بصری."
---

# zarvan_rendering

بستهٔ `zarvan_rendering` رندرر دوبعدی مبتنی بر Flutter زروان را نگه می‌دارد: دوربین، اسپرایت، انیمیشن، رسم متن و شکل، نورپردازی، شیدر، افکت‌های بصری، مؤلفه‌های ECS مرتبط با رندر و سیستم‌های آن‌ها. این بسته دادهٔ مشترک جهان را از `zarvan_core` می‌خواند و برای پرس‌وجوهای مکانی مانند پرتوکاوی سایهٔ کاشی‌ها از `zarvan_physics` استفاده می‌کند. چرخهٔ بازی و صحنه، ورودی، صدا و قوانین گیم‌پلی در این بسته نیستند.

```dart
import 'package:zarvan_rendering/zarvan_rendering.dart';
```

انواع و سیستم‌های ECS رندر را به‌صورت صریح ثبت و نصب کنید:

```dart
registerCoreComponents(world);
registerPhysicsComponents(world);
registerRenderingComponents(world);
installPhysicsSystems(world);
installRenderingSystems(world);
```

بستهٔ `zarvan_flutter` این رندرر را با چرخهٔ بازی و صحنه ترکیب می‌کند و برای سازگاری، API رندر را از کتابخانهٔ عمومی خود بازصادر می‌کند.
