---
title: "تنظیم خودکار رزولوشن شیدر برای پایداری روی ۶۰ فریم"
description: "AdaptiveResolutionScaler و فیلدهای اختیاری GameConfig رزولوشن بافر شیدرهای سنگین را در دستگاه‌های ضعیف‌تر پویا تنظیم می‌کنند بدون اینکه کاراکتر یا HUD تار شوند."
date: "2026-12-30"
---
شیدرهای تمام‌صفحه و پس‌پردازش‌های اتمسفریک می‌توانند یک بازی دوبعدیِ سبک را روی گوشی‌های میان‌رده یا وب (CanvasKit) به گلوگاه GPU تبدیل کنند. پایین آوردن رزولوشن کل صفحه به قیمت از دست رفتن وضوح متن، پیکسل‌آرت و HUD تمام می‌شود. حالا انجین **ZARVAN** کلاس **`AdaptiveResolutionScaler`** را در `zarvan_core` و فیلدهای اختیاری آن را در **`GameConfig`** ارائه می‌دهد تا بازی فقط رزولوشن *بافر شیدر* را به شکل پویا تنظیم کند و گیم‌پلی روان بماند.

## چه چیزی اضافه شد

۱. **کلاس خالص Dart با نام `AdaptiveResolutionScaler` (`zarvan_core`)** — در مسیر `packages/zarvan_core/lib/src/rendering/adaptive_resolution_scaler.dart` قرار دارد و از `package:zarvan_core/zarvan_core.dart` اکسپورت می‌شود. چون هیچ وابستگی به Flutter ندارد، هم در پکیج‌های انجین، هم در رندررهای اختصاصی و هم در تست‌های بدون UI قابل استفاده است.
۲. **فیلدهای کانفیگ در `GameConfig` (`zarvan_flutter`)**:
   - `adaptiveShaderResolution` (`bool`، پیش‌فرض `false`) — رفتار ثابت قبلی را برای بازی‌های موجود حفظ می‌کند.
   - `adaptiveShaderMinScale` (`double`، پیش‌فرض `0.65`، با شرط `0 < minScale <= 1.0`) — کمترین ضریب مجاز برای کاهش رزولوشن شیدر.

هر دو فیلد از طریق `GameConfig.toJson()` و `GameConfig.fromJson()` ذخیره و بازیابی می‌شوند؛ پس می‌توان این قابلیت را تنها با ویرایش `game_config.json` فعال کرد:

```json
{
  "title": "Atash Mehr",
  "worldWidth": 26880,
  "worldHeight": 1152,
  "adaptiveShaderResolution": true,
  "adaptiveShaderMinScale": 0.65
}
```

## نحوهٔ کارکرد تنظیم‌کننده

`AdaptiveResolutionScaler` به جای واکنش عصبی به یک فریم کُند یا وقفهٔ دیباگر، میانگین متحرک نمایی (`emaFrameMs`) زمان فریم‌ها را دنبال می‌کند:

- **فیلتر پرش‌ها و توقف تب:** نمونه‌های `<= 0` یا بزرگ‌تر از `maxSampleMs` (پیش‌فرض `100.0 ms`) کاملاً نادیده گرفته می‌شوند تا تعویض تب مرورگر یا توقف روی breakpoint باعث افت اشتباه کیفیت نشود.
- **کاهش تدریجی در فشار مداوم:** وقتی `emaFrameMs` از `lowFpsThresholdMs` (`19.2 ms`، حدود `52 FPS`) عبور کند، مقدار `scale` به‌آرامی به اندازه `stepDown` (`0.03`) کم می‌شود و روی `minScale` متوقف می‌گردد.
- **بازگشت آرام:** وقتی `emaFrameMs` زیر `highFpsThresholdMs` (`14.5 ms`، حدود `69 FPS`) باقی بماند، `scale` با گام `stepUp` (`0.01`) دوباره به `maxScale` (`1.0`) برمی‌گردد.
- **باند پایداری (Hysteresis):** فاصله بین `14.5 ms` و `19.2 ms` مانع از نوسان مداوم کیفیت در مرز فریم‌ریت می‌شود.

```dart
final scaler = AdaptiveResolutionScaler(
  minScale: game.config.adaptiveShaderMinScale,
);

// داخل حلقهٔ تصویربرداری آف‌اسکرین یا پس‌پردازش:
if (game.config.adaptiveShaderResolution) {
  scaler.recordFrameMs(elapsedMs.toDouble());
}
final capturePixelRatio = dpr * (game.config.adaptiveShaderResolution ? scaler.scale : 1.0);
```

## حفظ شارپ‌بودن کاراکتر و UI

این مکانیزم مخصوص **بافرهای آف‌اسکرین و شیدرهای پس‌پردازش** (مثل افکت یخ‌زدگی تمام‌صفحه، bloom یا موج گرما) طراحی شده است. اسپرایت کاراکتر اصلی، لایه‌های تایل و دکمه‌های HUD همچنان با وضوح کامل نمایشگر رندر می‌شوند.

## راستی‌آزمایی

- `zarvan_core`: تست‌های واحد در `packages/zarvan_core/test/adaptive_resolution_scaler_test.dart` وضعیت اولیه، نادیده‌گرفتن وقفه‌های طولانی، کاهش کنترل‌شده در فریم‌های `28 ms`، بازگشت در فریم‌های `12 ms` و `reset()` را تایید می‌کنند.
- `zarvan_flutter`: تست‌های `packages/zarvan_flutter/test/adaptive_shader_config_test.dart` مقادیر پیش‌فرض، رفت‌وبرگشت JSON و سازگاری با فایل‌های کانفیگ قدیمی را بررسی می‌کنند.
- استفاده در پروژه واقعی: در بازی *آتش‌مهر (Atash Mehr)* از طریق `game_config.json` روی بافر شیدر `frozen_glass.frag` فعال شده است.

برای جزئیات بیشتر به [مستندات رندر](../../docs/fa/concepts/rendering.md) و [CHANGELOG](../../CHANGELOG.md) مراجعه کنید.
