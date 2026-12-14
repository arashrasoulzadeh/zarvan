---
title: بنچمارک‌ها و کارایی
description: اندازه‌گیری‌های واقعی و تکرارپذیر زمان فریم و افکت‌های پس‌پردازش در ZARVAN روی وب و اندروید.
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">دادهٔ اندازه‌گیری‌شده · پروفایل‌های تکرارپذیر</p>

# بنچمارک‌ها و کارایی

زروان ادعاهای کارایی را نزدیک به خود کد و با داده‌های ثبت‌شده و تکرارپذیر نگه می‌دارد. نتایج زیر یک پروفایل واقعی از رندر ۴۰۰ اسپرایت دانه‌دار و افکت‌های پس‌پردازش است، نه یک وعدهٔ عمومی برای هر دستگاه.
</div>

<div class="zv-metrics">
<div class="zv-metric-card"><strong>3.14 ms</strong><span>میانگین وب · ۴۰۰ اسپرایت · بدون پس‌پردازش</span></div>
<div class="zv-metric-card"><strong>4.55 ms</strong><span>میانگین اندروید · ۴۰۰ اسپرایت · FrameTiming واقعی</span></div>
<div class="zv-metric-card"><strong>۲.۵× سریع‌تر</strong><span>کاهش preset کامل <code>everything</code> در وب از 36.03ms به 14.53ms با سقف ۱.۶ مگاپیکسل</span></div>
</div>

## هزینهٔ افکت‌های پس‌پردازش (میلی‌ثانیه در هر فریم)

مقادیر کمتر بهتر است. اندازه‌گیری‌ها پس از گرم‌شدن رندرر با `FrameTiming` انجام شده‌اند:

| حالت (Preset) | میانگین وب (سقف ۱.۶ MP) | میانگین اندروید |
|---|---:|---:|
| Off (خاموش) | 3.14 ms | 4.55 ms |
| Bloom | 13.83 ms | 25.38 ms |
| CRT | 13.84 ms | 11.36 ms |
| Everything (همه) | 14.53 ms | 24.22 ms |

![حالت‌های پس‌پردازش زروان](../img/postfx-presets.jpg)

![نمودار زمان فریم بر اساس حالت](../img/postfx-frame-time.svg)

![هزینهٔ اسنپ‌شات بر حسب مگاپیکسل](../img/postfx-cost-vs-pixels.svg)

## بازتولید محلی بنچمارک

```bash
cd packages/zarvan_flutter
flutter pub get
flutter test
flutter test benchmark --reporter expanded
```

## خط پایه موتور P0/P1 و نتایج واقعی روی گوشی اندروید

نتایج بنچمارک شامل ECS (تا ۱ میلیون موجودیت)، فیزیک، حافظه، همزمانی Isolate، سناریوهای واقعی گیم‌پلی و اندازه‌گیری واقعی `FrameTiming` (UI و GPU Impeller Vulkan) در حالت **Profile AOT** روی گوشی **Samsung SM-S731B** (Exynos 2400e، اندروید ۱۷، نمایشگر 1080×2340):

- **بهبود کل P0 ← P2 در پردازنده (CPU)**:
  - **دسکتاپ (Apple M1 Pro AOT)**: **۶۷.۶٪ کاهش زمان کل (۳.۰۸× سریع‌تر)** در مجموع ۱۰۶ بنچمارک CPU.
  - **موبایل (Samsung SM-S731B اندروید ۱۷ Profile AOT)**: **۸۲.۶٪ کاهش زمان کل (۵.۷۶× سریع‌تر)** در مجموع ۱۳ بنچمارک CPU و **۰ از ۹۰ فریم افتاده** در تمام ۱۰ صحنه GPU.
- **برخورد شعاع مختلط (`1x r=200 + 2,000x r=4`)**: از **42.43 ms ← 0.95 ms** روی دسکتاپ (**۴۴.۶× سریع‌تر**) و از **44.46 ms ← 1.38 ms** روی گوشی (**۳۲.۲× سریع‌تر**).
- **برخورد متراکم ۵٬۰۰۰ موجودیت روی اندروید**: از **2.92 ms ← 1.97 ms (-32.5%)**.
- **رندر ۱۰٬۰۰۰ اسپرایت دسته‌ای روی اندروید**: میانه GPU برابر **1.09 ms**، میانگین `paint` برابر **3.46 ms** (با استخر بافر `_SpriteBatchPool`) و **۰ از ۹۰ فریم افتاده** در 60 FPS.
- **نورپردازی ۸ چراغ با سایه ۴۸ پرتویی روی اندروید**: کاهش میانه UI از **2.32 ms ← 1.32 ms (-43%)** و میانه GPU برابر **4.14 ms** بدون افت فریم.
- **اجرای کامل بنچمارک‌ها**: `python3 tool/run_benchmarks.py --mode=full --aot` و برای گوشی واقعی فایل `packages/zarvan_flutter/benchmark/mobile_profile_benchmark.dart` در حالت `--profile`.

گزارش کامل مقایسه قبل/بعد و نقشه راه P2: [خط پایه کارایی P0/P1](performance-baseline.md)

مرجع کامل انگلیسی و فایل دادهٔ خام JSON: [Performance and benchmarks](../benchmarks.md) · [Performance concepts](../concepts/performance.md)
