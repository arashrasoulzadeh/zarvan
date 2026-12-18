---
title: بسته‌ها
description: ۹ بستهٔ Dart و Flutter زروان و گراف جهت‌دار وابستگی آن‌ها.
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">زیست‌بوم ماژولار · ۹ بسته · گراف یک‌طرفه</p>

# بسته‌ها

زروان موتور خود را بر اساس ۹ مرز وابستگی سازمان‌دهی می‌کند. کتابخانه‌های ویژگی، APIهای پلتفرمر، استراتژی، Idle، آزمون، معمای کارخانه و دستاوردها را در یک بستهٔ گیم‌پلیِ قابل کشف نگه می‌دارند. فیزیک و رندرینگ بسته‌های جداگانه هستند.
</div>

## بسته‌ها

| بسته | مسئولیت | زمان اجرا |
|---|---|---|
| [`zarvan_core`](packages/zarvan_core.md) | ECS، وضعیت جهان، طرح‌واره، ذخیره‌سازی، محتوا و قالب دارایی. | Dart خالص |
| [`zarvan_physics`](packages/zarvan_physics.md) | حرکت قطعی، برخورد، مسیریابی و پرس‌وجوهای فضایی عمومی. | Dart خالص |
| [`zarvan_rendering`](packages/zarvan_rendering.md) | رندرر مشترک، دوربین، سیستم‌های رسم، جلوه‌ها، نورپردازی و shaderها. | Flutter |
| [`zarvan_flutter`](packages/zarvan_flutter.md) | چرخهٔ عمر صحنه، ورودی، صدا، ماندگاری و سرویس‌های پلتفرم. | Flutter |
| [`zarvan_gameplay`](packages/zarvan_gameplay.md) | کتابخانه‌های پلتفرمر، استراتژی، Idle، آزمون، مچ‌۳، معمای کارخانه و دستاوردها؛ همراه سیستم‌ها و سازگارکننده‌های ویژهٔ ژانر. | Flutter |
| [`zarvan_tools`](packages/zarvan_tools.md) | CLI `zarvan`، APIهای MCP/HTTP، عملیات مشترک و خط‌لوله‌های ساخت. | Dart خالص |
| [`zarvan_studio`](packages/zarvan_studio.md) | ویرایشگر دسکتاپ، UI، افزونه‌ها و تألیف پروژه. | Flutter دسکتاپ |
| [`zarvan_ads`](packages/zarvan_ads.md) | ارائه‌دهندگان تبلیغ، رضایت و زمان‌بندی اختیاری. | Flutter |
| [`zarvan_analytics`](packages/zarvan_analytics.md) | کلاینت تحلیل‌گر و صف آفلاین اختیاری. | Dart خالص |

## گراف وابستگی

پیکان از بستهٔ وابستگی به بستهٔ استفاده‌کننده می‌رود. کتابخانه‌های داخلی ویژگی، یال بسته‌ای اضافه نمی‌کنند.

```mermaid
flowchart TD
  core[zarvan_core] --> physics[zarvan_physics]
  core --> rendering[zarvan_rendering]
  physics --> rendering
  core --> flutter[zarvan_flutter]
  physics --> flutter
  rendering --> flutter
  core --> gameplay[zarvan_gameplay]
  physics --> gameplay
  rendering --> gameplay
  flutter --> gameplay
  core --> tools[zarvan_tools]
  physics --> tools
  core --> studio[zarvan_studio]
  flutter --> studio
  gameplay --> studio
  ads[zarvan_ads]
  analytics[zarvan_analytics]
```

این گراف ۱۵ یال مستقیم و هیچ چرخه‌ای ندارد. Ads و Analytics اختیاری هستند و وابستگی اجباری موتور، گیم‌پلی، ابزارها یا Studio نیستند.

## به چه بسته‌ای نیاز دارم؟

| نیاز من | بسته |
|---|---|
| موجودیت، سیستم، وضعیت جهان یا دادهٔ محتوا | `zarvan_core` |
| برخورد، حرکت یا مسیریابی عمومی | `zarvan_physics` |
| پیاده‌سازی رندر دوبعدی مشترک | `zarvan_rendering` |
| چرخهٔ عمر برنامه، ورودی، صدا یا یکپارچگی پلتفرم | `zarvan_flutter` |
| ویژگی پلتفرمر، استراتژی، Idle، آزمون، مچ‌۳، معمای کارخانه یا دستاورد | `zarvan_gameplay` و کتابخانهٔ مربوطه |
| CLI، APIهای MCP/HTTP، گردانندهٔ عملیات یا خط‌لولهٔ ساخت | `zarvan_tools` |
| تألیف پروژهٔ دسکتاپ یا UI افزونه | `zarvan_studio` |
| یکپارچگی تبلیغ یا تحلیل‌گر | `zarvan_ads` یا `zarvan_analytics` |

واردسازی ویژگی‌ها صریح باقی می‌ماند:

```dart
import 'package:zarvan_gameplay/platformer.dart';
import 'package:zarvan_gameplay/quiz.dart';
```
