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
<div class="zv-metric-card"><strong>۳۵ / ۸۱</strong><span>صحنهٔ اندروید · قفل ۱۴۴ FPS (بر اساس P95 و dRSS)</span></div>
<div class="zv-metric-card"><strong>1.41 / 4.89 ms</strong><span>پلتفرمر با نقشهٔ ۱ میلیونی · UI / GPU · ۰/۳۶ جَنک</span></div>
<div class="zv-metric-card"><strong>3.14 ms</strong><span>میانگین وب · ۴۰۰ اسپرایت · بدون پس‌پردازش</span></div>
</div>

!!! tip "راهنمای خواندن نمودارها و جدول‌ها"
    - **زمان‌ها (`ms`، `µs`، `P95`):** **↓ کمتر بهتر است** — زمان کمتر یعنی حاشیهٔ امن بیشتر درون بودجهٔ `16.7 ms` (۶۰ FPS)، `8.3 ms` (۱۲۰ FPS) و `6.9 ms` (۱۴۴ FPS).
    - **تعداد صحنه‌های قفل‌شده در FPS بالا و امتیازهای تکمیل (`F / 100`، `٪`):** **↑ بیشتر بهتر است**.

## ۱. پروفایل واقعی اندروید · ۲۷ دسامبر ۲۰۲۶ { #android-profile-2026-12-27 }

اجرای **Flutter Profile AOT** روی گوشی فیزیکی **Samsung SM S731B** (تراشهٔ Exynos 2400e، اندروید ۱۷ / API 37، رندرر Impeller Vulkan، نمای منطقی `384×832` با DPR برابر `2.8125`) شامل **۱۳۰ سناریوی تمام‌صفحه**. دادهٔ خام: [android_sm_s731b_2026-12-27.json](../data/android_sm_s731b_2026-12-27.json).

**جمع‌بندی گرید GPU (۸۱ صحنهٔ رندر، با گیت سخت‌گیرانهٔ P95، جَنک صفر و `dRSS < 25 MB` · ↑ سهم بیشتر در رده‌های سبز بهتر است):**
**۳۵** `144 FPS Lock` (۴۳٫۲٪) · **۸** `120 FPS Lock` (۹٫۹٪) · **۲۳** `60 FPS Lock` (۲۸٫۴٪) · **۱۴** `Over 60 Jank` (۱۷٫۳٪) · **۱** `Critical Drop` (۱٫۲٪، `unity2d.shapes_100k_mixed`).

![نمرات GPU آخرین اجرای اندروید زروان (۸۱ صحنه) — سهم بیشتر در سبز بهتر است](../img/runtime-suite-comparison.svg)

### رندرینگ، تایل‌مپ و پارالاکس (↓ زمان کمتر بهتر است)

| سناریو | میانهٔ UI ↓ | میانهٔ GPU ↓ | P95 GPU ↓ | جَنک (60 FPS) ↓ | گرید ↑ |
|---|---:|---:|---:|---:|---|
| `mobile.render.sprites.batched.n10000` | 1.56 ms | 0.81 ms | 1.51 ms | 0/90 | `144 FPS Lock` |
| `mobile.render.parallax.5_layers` | 0.34 ms | 0.64 ms | 0.82 ms | 0/75 | `144 FPS Lock` |
| `mobile.render.tilemap.128x128.cached` | 0.41 ms | 0.80 ms | 1.64 ms | 0/90 | `144 FPS Lock` |
| `mobile.stress.tilemap_cache_zoom.512x512` | 2.68 ms | 0.94 ms | 2.41 ms | 0/45 | `144 FPS Lock` |
| `algo.render.frame_pacing_soak.180f` | 3.91 ms | 1.15 ms | 2.42 ms | 0/180 | `144 FPS Lock` |
| `unity2d.sprite_animation.10k_animated` | 3.59 ms | 1.30 ms | 1.96 ms | 0/36 | `144 FPS Lock` |
| `unity2d.lighting_night_city.128_lights` | 2.99 ms | 1.96 ms | 3.90 ms | 0/36 | `144 FPS Lock` |
| `mobile.brutal.nineslice_storm.1k_panels` | 2.56 ms | 1.74 ms | 2.90 ms | 0/36 | `144 FPS Lock` |
| `algo.render.fillrate_overdraw.16x` | 0.92 ms | 1.96 ms | 3.41 ms | 0/45 | `144 FPS Lock` |
| `mobile.brutal.hudbar_hell.10k_anim` | 4.71 ms | 1.54 ms | 2.87 ms | 0/36 | `120 FPS Lock` |
| `algo.render.frustum_cull.50k_98pct` | 5.48 ms | 1.38 ms | 1.68 ms | 0/45 | `120 FPS Lock` |
| `unity2d.ribbon_bullet_trails.2500_x16` | 5.01 ms | 3.34 ms | 3.77 ms | 0/36 | `120 FPS Lock` |
| `unity2d.rts_army.20k_units_selection` | 5.58 ms | 4.21 ms | 5.11 ms | 0/36 | `120 FPS Lock` |
| `unity2d.platformer.huge_level_1024` | 1.41 ms | 4.89 ms | 13.35 ms | 0/36 | `60 FPS Lock` |

![میانه و P95 زمان GPU در آخرین اجرا (کمتر بهتر است)](../img/runtime-workload-snapshot.svg)

### سقف‌های سنگین (Stress Ceilings · ↓ زمان کمتر بهتر است)

| سناریو | میانهٔ UI ↓ | میانهٔ GPU ↓ | P95 GPU ↓ | گرید ↑ |
|---|---:|---:|---:|---|
| `unity2d.grand_finale.all_systems_60k` | 20.88 ms | 4.91 ms | 7.09 ms | `Over 60 Jank` |
| `unity2d.sprites_250k_static` | 26.19 ms | 10.66 ms | 13.06 ms | `Over 60 Jank` |
| `unity2d.sprites_250k_moving` | 27.60 ms | 10.32 ms | 14.34 ms | `Over 60 Jank` |
| `unity2d.shapes_100k_mixed` | 37.99 ms | 22.41 ms | 26.79 ms | `Critical Drop` |

### ECS، فیزیک و هم‌زمانی (AOT روی گوشی · ↓ زمان کمتر بهتر است)

| بخش | سناریو | میانه ↓ | P95 ↓ |
|---|---|---:|---:|
| ECS | `MovementSystem` · ۱٬۰۰۰٬۰۰۰ موجودیت | 5.266 ms/tick | 5.773 ms |
| ECS | پیمایش پیوسته · ۵۰۰٬۰۰۰ موجودیت | 1.132 ms/pass | 1.168 ms |
| ECS | `FixedStepper` · ۱۰۰٬۰۰۰ موجودیت | 0.547 ms/tick | 0.657 ms |
| ECS | ساخت و حذف ساختاری · ۲۰٬۰۰۰ موجودیت | 0.826 ms/pass | 5.179 ms |
| ECS | ارسال رویداد نوع‌دار `EventBus` · ۱۰۰٬۰۰۰ رویداد | 5.537 ms/100k | 6.573 ms |
| فیزیک | `RigidBodyWorld2D` · ۲٬۰۰۰ جسم | 1.088 ms/tick | 1.163 ms |
| فیزیک | پشتهٔ `RigidBodyWorld2D` · ۵۰۰ جسم (۴ تکرار) | 0.418 ms/tick | 0.967 ms |
| فیزیک | برخورد متراکم · ۵٬۰۰۰ موجودیت | 1.041 ms/tick | 1.662 ms |
| فیزیک | برخورد با شعاع ترکیبی · ۲٬۰۰۰ موجودیت | 1.081 ms/tick | 1.099 ms |
| فیزیک | پرتوکاوی پیوسته (CCD) · ۲٬۰۰۰ گلوله در برابر ۱۰٬۰۰۰ جسم | 2.584 ms | 3.068 ms |
| فیزیک | زنجیره‌های Verlet · ۵۰×۴۸ (۲٬۴۰۰ گره) | 2.128 ms/tick | 2.253 ms |
| مسیریابی | مارپیچ A* · ۱۲۸×۱۲۸ | 0.077 ms/path | 0.081 ms |
| هم‌زمانی | دستهٔ ۶۴ مسیریابی روی `JobSystem` (۴ کارگر) | 3.590 ms/batch | 4.182 ms |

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
