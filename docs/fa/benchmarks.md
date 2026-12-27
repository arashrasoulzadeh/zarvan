---
title: "بنچمارک‌ها و کارایی"
description: "آخرین نتایج اندازه‌گیری‌شدهٔ زروان روی اندروید و دسکتاپ، به همراه مقایسهٔ فنی با Godot، Unity و Unreal."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">آخرین نتایج واقعی · پروفایل‌های تکرارپذیر</p>

# بنچمارک‌ها و کارایی

این صفحه فقط **آخرین وضعیت واقعی عملکرد زروان** را نمایش می‌دهد؛ بدون تاریخچه و بدون جدول‌های قبل/بعد. مقایسه‌های بین‌موتوری نیز در بخشی جداگانه و با شفافیت کامل دربارهٔ روش اندازه‌گیری آمده‌اند.
</div>

<div class="zv-metrics">
<div class="zv-metric-card"><strong>۴۲ / ۸۳</strong><span>صحنهٔ اندروید · قفل ۱۴۴ FPS (بر اساس P95 و dRSS)</span></div>
<div class="zv-metric-card"><strong>1.88 / 2.48 ms</strong><span>پلتفرمر با نقشهٔ ۱ میلیونی · UI / GPU · ۰/۵۴ جَنک</span></div>
<div class="zv-metric-card"><strong>3.14 ms</strong><span>میانگین وب · ۴۰۰ اسپرایت · بدون پس‌پردازش</span></div>
</div>

!!! tip "راهنمای خواندن نمودارها و جدول‌ها"
    - **زمان‌ها (`ms`، `µs`، `P95`):** **↓ کمتر بهتر است** — زمان کمتر یعنی حاشیهٔ امن بیشتر درون بودجهٔ `16.7 ms` (۶۰ FPS)، `8.3 ms` (۱۲۰ FPS) و `6.9 ms` (۱۴۴ FPS).
    - **تعداد صحنه‌های قفل‌شده در FPS بالا و امتیازهای تکمیل (`F / 100`، `٪`):** **↑ بیشتر بهتر است**.

## ۱. پروفایل واقعی اندروید · ۲۸ دسامبر ۲۰۲۶ { #android-profile-2026-12-28 }

اجرای **Flutter Profile AOT** روی گوشی فیزیکی **Samsung SM S731B** (تراشهٔ Exynos 2400e، اندروید ۱۷ / API 37، رندرر Impeller Vulkan، نمای منطقی `384×832` با DPR برابر `2.8125`) شامل **۱۴۱ سناریوی تمام‌صفحه** (گرم‌کردن ≥ ۳۰ فریم و نمونه‌برداری ۱٫۵ برابر). دادهٔ خام: [android_sm_s731b_2026-12-28.json](../data/android_sm_s731b_2026-12-28.json).

**جمع‌بندی گرید GPU (۸۳ صحنهٔ رندر، با گیت سخت‌گیرانهٔ P95، جَنک صفر و `dRSS < 25 MB` · ↑ سهم بیشتر در رده‌های سبز بهتر است):**
**۴۲** `144 FPS Lock` (۵۰٫۶٪) · **۹** `120 FPS Lock` (۱۰٫۸٪) · **۱۶** `60 FPS Lock` (۱۹٫۳٪) · **۱۳** `Over 60 Jank` (۱۵٫۷٪) · **۳** `Critical Drop` (۳٫۶٪: `unity2d.sprites_250k_static`، `unity2d.sprites_250k_moving`، `mobile.ultra.shapes_150k_mixed`).

![نمرات GPU آخرین اجرای اندروید زروان (۸۱ صحنه) — سهم بیشتر در سبز بهتر است](../img/runtime-suite-comparison.svg)

### رندرینگ، تایل‌مپ و پارالاکس (↓ زمان کمتر بهتر است)

| سناریو | میانهٔ UI ↓ | میانهٔ GPU ↓ | P95 GPU ↓ | جَنک (60 FPS) ↓ | گرید ↑ |
|---|---:|---:|---:|---:|---|
| `mobile.render.sprites.batched.n10000` | 1.59 ms | 0.68 ms | 0.89 ms | 0/90 | `144 FPS Lock` |
| `mobile.render.parallax.5_layers` | 0.42 ms | 0.78 ms | 1.02 ms | 0/75 | `144 FPS Lock` |
| `mobile.render.tilemap.128x128.cached` | 1.04 ms | 2.09 ms | 2.48 ms | 0/90 | `144 FPS Lock` |
| `mobile.stress.tilemap_cache_zoom.512x512` | 2.56 ms | 0.96 ms | 2.70 ms | 0/45 | `144 FPS Lock` |
| `algo.render.frame_pacing_soak.180f` | 4.69 ms | 0.64 ms | 1.13 ms | 0/180 | `144 FPS Lock` |
| `unity2d.sprite_animation.10k_animated` | 3.18 ms | 1.29 ms | 2.91 ms | 0/36 | `144 FPS Lock` |
| `unity2d.lighting_night_city.128_lights` | 3.05 ms | 1.08 ms | 1.98 ms | 0/36 | `144 FPS Lock` |
| `mobile.brutal.nineslice_storm.1k_panels` | 2.73 ms | 1.72 ms | 2.52 ms | 0/36 | `144 FPS Lock` |
| `algo.render.fillrate_overdraw.16x` | 1.24 ms | 2.09 ms | 2.83 ms | 0/45 | `144 FPS Lock` |
| `unity2d.ribbon_bullet_trails.2500_x16` | 4.73 ms | 2.38 ms | 2.86 ms | 0/36 | `144 FPS Lock` |
| `mobile.ultra.shape_hell.45k_mixed` | 7.50 ms | 4.14 ms | 4.26 ms | 0/54 | `120 FPS Lock` |
| `mobile.stress.lighting_64_halfres` | 4.25 ms | 5.11 ms | 8.11 ms | 0/60 | `120 FPS Lock` |
| `mobile.brutal.lighting_64_gpu_shadows` | 3.88 ms | 23.86 ms | 24.76 ms | 53/54 | `Over 60 Jank` |
| `algo.render.frustum_cull.50k_98pct` | 6.89 ms | 1.17 ms | 1.81 ms | 0/45 | `60 FPS Lock` |
| `unity2d.rts_army.20k_units_selection` | 5.69 ms | 2.93 ms | 3.96 ms | 0/36 | `60 FPS Lock` |
| `unity2d.platformer.huge_level_1024` | 1.12 ms | 4.53 ms | 9.95 ms | 0/36 | `60 FPS Lock` |

![میانه و P95 زمان GPU در آخرین اجرا (کمتر بهتر است)](../img/runtime-workload-snapshot.svg)

### سقف‌های سنگین (Stress Ceilings · ↓ زمان کمتر بهتر است)

| سناریو | میانهٔ UI ↓ | میانهٔ GPU ↓ | P95 GPU ↓ | گرید ↑ |
|---|---:|---:|---:|---|
| `unity2d.grand_finale.all_systems_60k` | 20.12 ms | 5.72 ms | 10.84 ms | `Over 60 Jank` |
| `unity2d.shapes_100k_mixed` | 18.65 ms | 11.58 ms | 12.80 ms | `Over 60 Jank` |
| `unity2d.sprites_250k_static` | 33.60 ms | 11.51 ms | 13.94 ms | `Critical Drop` |
| `unity2d.sprites_250k_moving` | 36.09 ms | 13.57 ms | 15.76 ms | `Critical Drop` |

### ECS، فیزیک و هم‌زمانی (AOT روی گوشی · ↓ زمان کمتر بهتر است)

| بخش | سناریو | میانه ↓ | P95 ↓ |
|---|---|---:|---:|
| ECS | `MovementSystem` · ۱٬۰۰۰٬۰۰۰ موجودیت | 4.412 ms/tick | 9.046 ms |
| ECS | پیمایش پیوسته · ۵۰۰٬۰۰۰ موجودیت | 1.160 ms/pass | 1.198 ms |
| ECS | `FixedStepper` · ۱۰۰٬۰۰۰ موجودیت | 0.359 ms/tick | 0.401 ms |
| ECS | ساخت و حذف ساختاری · ۲۰٬۰۰۰ موجودیت | 0.805 ms/pass | 6.389 ms |
| ECS | ارسال رویداد نوع‌دار `EventBus` · ۱۰۰٬۰۰۰ رویداد | 5.483 ms/100k | 5.997 ms |
| فیزیک | `RigidBodyWorld2D` · ۲٬۰۰۰ جسم | 1.306 ms/tick | 1.460 ms |
| فیزیک | پشتهٔ `RigidBodyWorld2D` · ۵۰۰ جسم (۴ تکرار) | 0.286 ms/tick | 0.314 ms |
| فیزیک | برخورد متراکم · ۵٬۰۰۰ موجودیت | 0.826 ms/tick | 0.851 ms |
| فیزیک | برخورد با شعاع ترکیبی · ۲٬۰۰۰ موجودیت | 0.931 ms/tick | 0.957 ms |
| ECS | اسنپ‌شات و دلتای باینری · ۲۰٬۰۰۰ موجودیت | 36.476 ms/cycle | 68.709 ms |
| ECS | ذخیره و بارگذاری JSON · ۲۰٬۰۰۰ موجودیت | 208.676 ms/cycle | 224.074 ms |
| فیزیک | هش فضایی broadphase · ۱۰۰٬۰۰۰ موجودیت | 15.570 ms | 15.942 ms |
| فیزیک | پرتوکاوی پیوسته (CCD) · ۲٬۰۰۰ گلوله در برابر ۱۰٬۰۰۰ جسم | 2.297 ms | 6.121 ms |
| فیزیک | زنجیره‌های Verlet · ۵۰×۴۸ (۲٬۴۰۰ گره) | 2.280 ms/tick | 2.419 ms |
| مسیریابی | مارپیچ A* · ۱۲۸×۱۲۸ | 0.070 ms/path | 0.076 ms |
| هم‌زمانی | دستهٔ ۶۴ مسیریابی روی `JobSystem` (۴ کارگر) | 2.248 ms/batch | 2.636 ms |

![سریع‌ترین ۱۲ بنچمارک CPU و فیزیک روی دستگاه — میانه و P95 (کمتر بهتر است)](../img/runtime-scaling.svg)

دمای گوشی و تغییر فرکانس پردازنده می‌تواند روی میانهٔ اجرای تکی GPU اثر بگذارد.

## ۲. مقایسهٔ بین‌موتوری

### بنچمارک رسمی Bunnymark دوبعدی (روی یک گوشی یکسان · ↓ کمتر بهتر است)

نسخهٔ رسمی Sprite2D در **Godot 4.5.1 Mobile** و پیاده‌سازی **زروان (Flutter Profile AOT / Impeller)** هر دو روی یک گوشی **Samsung SM S731B** با Vulkan، ۳۰ فریم گرم‌کردن و ۵ ثانیه اندازه‌گیری اجرا شدند. دادهٔ خام: [zarvan_godot_bunnymark.json](../data/zarvan_godot_bunnymark.json).

![میانهٔ زمان CPU و GPU بنچمارک Bunnymark در Godot و زروان روی یک گوشی، با میله‌های P95 (کمتر بهتر است)](../img/bunnymark-engine-comparison.svg)

<!-- BUNNYMARK_RESULTS_START -->
| تعداد اسپرایت | Godot CPU render ↓ · میانه / P95 (ms) | زروان CPU paint ↓ · میانه / P95 (ms) | Godot GPU render ↓ · میانه / P95 (ms) | زروان GPU raster ↓ · میانه / P95 (ms) |
|---:|---:|---:|---:|---:|
| 5,000 | 1.049 / 1.211 | 0.909 / 2.386 | 3.748 / 4.631 | 0.908 / 2.174 |
| 10,000 | 1.371 / 1.546 | 2.870 / 5.559 | 5.112 / 5.860 | 1.437 / 8.967 |
| 20,000 | 2.485 / 2.824 | 3.530 / 5.048 | 7.164 / 8.485 | 9.947 / 13.574 |
<!-- BUNNYMARK_RESULTS_END -->

ستون‌های CPU و GPU را جداگانه بخوانید: زمان‌سنج‌های Godot و Flutter دقیقاً هم‌دامنه نیستند و اسپرایت زروان یک سیلوئت هم‌ابعاد `26×37` است. منبع سناریو: [اسکریپت رسمی Bunnymark (`ff8e67a`)](https://github.com/godotengine/godot-benchmarks/blob/ff8e67af1eac6054f011ee7137163b64bd0bf7fb/benchmarks/rendering/bunnymark.gd).

### امتیاز ساخت بازی با عامل‌های هوش مصنوعی (CEGame-Bench · ↑ بیشتر بهتر است)

[CEGame-Bench (arXiv، ۱۹ اکتبر ۲۰۲۶)](https://arxiv.org/abs/2610.26098) کیفیت بازی‌های ساخته‌شده توسط عامل‌ها را می‌سنجد، **نه نرخ فریم یا سرعت موتور را**. زروان در آن پژوهش حضور نداشته و این جدول صرفاً برای دید کلی از اکوسیستم آورده شده است.

| موتور | میانگین امتیاز F از ۱۰۰ ↑ | یکپارچه‌سازی D1 ↑ | گیم‌پلی D2–D5 ↑ |
|---|---:|---:|---:|
| Godot | 27.6 | 88.7٪ | 23.4٪ |
| Unity | 55.2 | 97.0٪ | 56.9٪ |
| Unreal Engine | 33.7 | 94.6٪ | 30.4٪ |

## ۳. هزینهٔ پس‌پردازش (Post-FX · ↓ کمتر بهتر است)

اندازه‌گیری‌شده با ۴۰۰ اسپرایت تولیدی از طریق `FrameTiming` (`ms/frame` — **↓ کمتر بهتر است**). دادهٔ خام: [`docs/data/postfx-benchmark.json`](https://github.com/arashrasoulzadeh/zarvan/blob/main/docs/data/postfx-benchmark.json).

| حالت | وب (سقف ۱.۶ MP) ↓ | اندروید ↓ |
|---|---:|---:|
| خاموش (Off) | 3.14 ms | 4.55 ms |
| Bloom | 13.83 ms | 25.38 ms |
| CRT | 13.84 ms | 11.36 ms |
| همهٔ افکت‌ها (Everything) | 14.53 ms | 24.22 ms |

![حالت‌های پس‌پردازش زروان](../img/postfx-presets.jpg)

![نمودار زمان فریم وب بر اساس حالت — قبل و بعد از سقف ۱.۶ MP (کمتر بهتر است)](../img/postfx-frame-time.svg)

![نمودار زمان فریم اندروید با بودجهٔ ۱۲۰ و ۶۰ FPS (کمتر بهتر است)](../img/postfx-phone-frame-time.svg)

![هزینهٔ اسنپ‌شات بر حسب مگاپیکسل (کمتر بهتر است)](../img/postfx-cost-vs-pixels.svg)

## ۴. میکروبنچمارک‌های زیرسیستم‌ها (آخرین اجرا · ↓ کمتر بهتر است)

### مشاهده و خروجی ایجنت { #observation-diagnostics }

آخرین نتایج بومی AOT روی macOS arm64 ([observation_profiles.json](../data/observation_profiles.json)، [filtered_snapshots.json](../data/filtered_snapshots.json)):

| سناریو | میانه |
|---|---:|
| اسنپ‌شات فیلترشده با شناسه · ۱۰ از ۱۰۰٬۰۰۰ موجودیت (بدون کدگذاری JSON) | 7.4 µs |
| خروجی دلتای قابل‌اعتماد · ۱۰٬۰۰۰ موجودیت، ۵٪ تغییر | 586 µs |
| خروجی تطبیقی · ۱۰٬۰۰۰ موجودیت، ۵٪ تغییر | 608 µs |
| تصویرسازی مکانی · ۵٪ از فضای ۱۰٬۰۰۰ موجودیت | 557 µs |

### خروجی دلتا و اسپرایت آینه‌ای { #performance-tuning }

آخرین نتایج macOS arm64 ([performance_tuning.json](../data/performance_tuning.json)):

| سناریو | میانه | P95 |
|---|---:|---:|
| خروجی ایجنت · ۱۰٬۰۰۰ موجودیت · ۵٪ تغییر | 588 µs | 743 µs |
| خروجی ایجنت · ۱۰٬۰۰۰ موجودیت · ۱۰۰٪ تغییر | 12,363 µs | 13,953 µs |
| رسم CPU اسپرایت‌های آینه‌ای · ۱۰٬۰۰۰ | 1.429 ms | 1.980 ms |

### فیلتر مکانی ناحیه‌های مرحله { #level-zones-spatial-filtering }

آخرین نتایج Dart AOT روی macOS arm64 ([level_zones_aot.json](../data/level_zones_aot.json)، میلی‌ثانیه بر به‌روزرسانی):

| سناریو | میانه | P95 |
|---|---:|---:|
| نوار انتقال · ۱٬۰۰۰ جسم / ۱۰ ناحیهٔ پراکنده | 0.028 ms | 0.029 ms |
| انتقال آنی · ۱٬۰۰۰ جسم / ۱۰ ناحیهٔ پراکنده | 0.087 ms | 0.129 ms |
| نوار انتقال · ۲۰٬۰۰۰ جسم / ۲۰۰ ناحیهٔ پراکنده | 2.621 ms | 10.322 ms |
| انتقال آنی · ۲۰٬۰۰۰ جسم / ۲۰۰ ناحیهٔ پراکنده | 2.882 ms | 12.282 ms |
| نوار انتقال · ۴٬۰۰۰ جسم / ۸۰ ناحیهٔ متراکم | 0.855 ms | 0.922 ms |
| انتقال آنی · ۴٬۰۰۰ جسم / ۸۰ ناحیهٔ متراکم | 2.546 ms | 2.701 ms |

### ترتیب رسم و حذف خارج از نما { #render-order-and-sprite-culling }

آخرین نتایج رسم CPU در آزمون Flutter روی macOS arm64 ([render_order_tuning.json](../data/render_order_tuning.json)):

| سناریو | میانه | P95 |
|---|---:|---:|
| ۱۰٬۰۰۰ شکل هم‌عمق | 8.690 ms | 13.938 ms |
| ۱۰٬۰۰۰ شکل با عمق ترکیبی | 12.210 ms | 17.795 ms |
| ۱۰٬۰۰۰ اسپرایت دسته‌ای | 1.142 ms | 2.171 ms |
| ۱۰٬۰۰۰ اسپرایت آینه‌ای | 2.030 ms | 2.476 ms |
| ۵٬۰۰۰ اسپرایت، ۹۰٪ خارج از کادر | 0.383 ms | 0.923 ms |

### فضای ذخیرهٔ متغیر (Variable Store)

آخرین اجرای محلی JIT روی macOS arm64 ([variable_store_benchmark.dart](../../packages/zarvan_core/benchmark/variable_store_benchmark.dart)، Dart 3.14.2):

| سناریو | میانه (µs) | P95 (µs) |
|---|---:|---:|
| ۱۰٬۰۰۰ خواندن از مخزن متغیرها | 413 | 480 |
| ۱۰٬۰۰۰ خواندن از `Map` ساده | 270 | 513 |
| ۱٬۰۰۰ نوشتن با ۱٬۰۰۰ تریگر نمایه‌شده | 1,145 | 3,941 |
| ۱٬۰۰۰ نوشتن روی یک وابستگی از ۱٬۰۰۰ تریگر | 672 | 974 |
| ۱۰٬۰۰۰ اتصال و آزادسازی موجودیت | 4,204 | 5,378 |
| ۱٬۰۰۰ فعال‌سازی قاعده | 2,146 | 3,383 |
| ۱۰۰ نوشتن زنجیره‌ای | 94 | 97 |

## ۵. بازتولید محلی و روی گوشی

```bash
# اجرای کامل دسکتاپ (AOT)
python3 tool/run_benchmarks.py --mode=full --aot --suites=ecs,physics,memory,concurrency,rendering --out-dir=build/benchmarks/YYYY-MM-DD
python3 tool/run_benchmarks.py --mode=full --suites=gameplay --out-dir=build/benchmarks/YYYY-MM-DD
python3 tool/gen_runtime_benchmark_charts.py --input-dir=build/benchmarks/YYYY-MM-DD --date=YYYY-MM-DD

# اجرای Profile AOT روی گوشی اندروید
cd packages/zarvan_flutter
flutter run --profile -d <device-id> -t benchmark/mobile_profile_benchmark.dart

# گارد عملکرد بوم Studio
cd packages/zarvan_studio
flutter test test/level_canvas_performance_test.dart --reporter expanded
```

!!! warning "تفسیر درست نتایج"
    زمان فریم به رزولوشن، نرخ نوسازی، بک‌اند رندر، دمای دستگاه و پیچیدگی صحنه وابسته است. برای هر سناریوی حساس به تجربهٔ کاربر، حتماً مقدار `P95` را در کنار میانه بررسی کنید.

## راهنماهای مرتبط

- [پایپ‌لاین رندرینگ](../concepts/rendering.md)
- [مفاهیم عملکرد](../concepts/performance.md)
- [پس‌پردازش و افکت‌های صفحه](../concepts/post-processing.md)
- [روش‌شناسی پایه](../performance-baseline.md)
