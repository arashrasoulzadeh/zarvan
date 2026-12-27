---
title: "روش‌شناسی بنچمارک"
description: "روش اندازه‌گیری، محیط سخت‌افزاری و دستورات بازتولید بنچمارک‌های واقعی زروان."
---

# روش‌شناسی بنچمارک

این صفحه توضیح می‌دهد بنچمارک‌های زروان چگونه اجرا، سنجیده و بازتولید می‌شوند. برای دیدن **آخرین اعداد اندازه‌گیری‌شده** به صفحهٔ [بنچمارک‌ها و کارایی](benchmarks.md) و دادهٔ خام [android_sm_s731b_2026-12-27.json](../data/android_sm_s731b_2026-12-27.json) مراجعه کنید.

## ۱. محیط‌ها و ابزارهای اندازه‌گیری

| هدف | ابزار | چه چیزی را می‌سنجد؟ |
|---|---|---|
| اندروید (Profile AOT، Impeller Vulkan) | `packages/zarvan_flutter/benchmark/mobile_profile_benchmark.dart` | زمان واقعی UI، `CustomPainter.paint`، نورپردازی، رستر GPU (`FrameTiming`)، `P95`، تعداد فریم‌های جَنک و تغییر RSS در ۱۳۰ سناریوی تمام‌صفحه |
| دسکتاپ بومی AOT (macOS arm64 / Linux) | `python3 tool/run_benchmarks.py --mode=full --aot` | توان عملیاتی ECS، فیزیک، حافظه و هم‌زمانی با Dart خالص و بدون نوسان JIT |
| تست بدون رابط Flutter (CPU paint) | `flutter test --no-pub benchmark/rendering_stress_benchmark_test.dart` | فقط زمان رسم CPU در سمت Dart (نه رستر سخت‌افزاری GPU) |
| وب (CanvasKit / Wasm) | `package:zarvan_core/benchmark.dart` | زمان‌بندی شبیه‌سازی و افکت‌های پس‌پردازش در مرورگر |

## ۲. قواعد اندازه‌گیری

- **بذر تصادفی ثابت:** تمام سناریوها با `seed = 42` اجرا می‌شوند تا نتایج تکرارپذیر باشند.
- **جداسازی گرم‌کردن:** زمان مقداردهی اولیه (`initMs`) و فریم‌های warm-up خارج از بازهٔ اندازه‌گیری هستند.
- **گزارش توزیع آماری:** برای هر سناریو مقدارهای `mean`، `median`، `min`، `max`، `p95`، `p99`، `stdDev` و `ops/s` ثبت می‌شود.
- **گریدبندی سخت‌گیرانهٔ بودجهٔ فریم (روی گوشی):** صحنه‌های رندر در برابر بودجه‌های 30 FPS (`33.33 ms`)، 60 FPS (`16.67 ms`)، 90 FPS (`11.11 ms`)، 120 FPS (`8.33 ms`) و 144 FPS (`6.94 ms`) بر اساس **`P95`**، جَنک صفر و رشد محدود حافظه (`dRSS < 25 MB`) ارزیابی می‌شوند.
- **گزارش فقط آخرین نتیجه:** صفحات عمومی (`README.md`، `docs/benchmarks.md`، `docs/fa/benchmarks.md`) و نمودارهای SVG فقط آخرین اجرای اندازه‌گیری‌شده را نشان می‌دهند.

## ۳. یادداشت‌های بنچمارک زیرسیستم‌ها

### فیلتر مکانی ناحیه‌های مرحله { #level-zones-spatial-filtering }

سیستم‌های نوار انتقال و انتقال آنی در صحنه‌های بزرگ و پراکنده از نمایهٔ مکانی هر گام استفاده می‌کنند و ترتیب قطعی پردازش موجودیت‌ها را حفظ می‌کنند. برای اجرای محلی:

```bash
cd packages/zarvan_physics
dart compile exe benchmark/level_zones_benchmark.dart -o /tmp/level_zones_bench && /tmp/level_zones_bench
```

### فضای ذخیرهٔ متغیر (Variable Store)

```bash
cd packages/zarvan_core
dart run benchmark/variable_store_benchmark.dart
```

### ترتیب رسم و حذف خارج از نما

```bash
cd packages/zarvan_flutter
flutter test --no-pub benchmark/rendering_stress_benchmark_test.dart --reporter expanded
```

## ۴. بازتولید کامل مجموعه‌ها

```bash
# اجرای مجموعه‌های دسکتاپ AOT
python3 tool/run_benchmarks.py --mode=full --aot --suites=ecs,physics,memory,concurrency,rendering --out-dir=build/benchmarks/YYYY-MM-DD
python3 tool/run_benchmarks.py --mode=full --suites=gameplay --out-dir=build/benchmarks/YYYY-MM-DD

# اجرای Profile AOT روی گوشی اندروید
cd packages/zarvan_flutter
flutter run --profile -d <device-id> -t benchmark/mobile_profile_benchmark.dart
```

## راهنماهای مرتبط

- [بنچمارک‌ها و کارایی](benchmarks.md)
- [مفاهیم عملکرد](concepts/performance.md)
- [پایپ‌لاین رندرینگ](concepts/rendering.md)
