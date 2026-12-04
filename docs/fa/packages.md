---
title: بسته‌های زروان (۱۹ بسته)
description: معرفی هر ۱۹ بستهٔ ماژولار Dart و Flutter در اکوسیستم ZARVAN با فیلتر دسته‌بندی.
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">اکوسیستم ماژولار · ۱۹ بسته · گراف یک‌سویه</p>

# بسته‌های زروان

زروان از **۱۹ بستهٔ متمرکز** روی یک گراف وابستگی یک‌سویه (DAG) ساخته شده است. شبیه‌سازی، پایگاه‌داده، طرح‌واره‌ها و ابزارهای عامل به صورت **Dart خالص** هستند و هیچ وابستگی به Flutter ندارند.
</div>

## کاوش بر اساس دسته

<div class="zv-filter-bar" data-zv-pkg-filter="zv-fa-pkg-grid" role="tablist" aria-label="فیلتر بسته‌ها">
<button type="button" class="is-active" data-cat="all">همه (۱۹)</button>
<button type="button" data-cat="core">هسته و داده (۵)</button>
<button type="button" data-cat="shell">پوسته و UI (۲)</button>
<button type="button" data-cat="genres">ژانرها (۴)</button>
<button type="button" data-cat="tooling">عامل و بیلد (۳)</button>
<button type="button" data-cat="studio">استودیو (۳)</button>
<button type="button" data-cat="services">سرویس‌ها (۲)</button>
</div>

<div class="zv-pkg-grid" id="zv-fa-pkg-grid">
<a class="zv-pkg-card" data-cat="core" href="zarvan_core/"><div class="zv-pkg-card__top"><code>zarvan_core</code><span class="zv-rt zv-rt--dart">Dart خالص</span></div><p>هستهٔ موتور: ECS، فیزیک پایه، TileMap، API عامل، قوانین نوبتی/idle/آزمون و رجیستری عملیات.</p></a>
<a class="zv-pkg-card" data-cat="core" href="zarvan_schema/"><div class="zv-pkg-card__top"><code>zarvan_schema</code><span class="zv-rt zv-rt--dart">Dart خالص</span></div><p>طرح‌واره‌های دست‌نویس مؤلفه‌ها و اعتبارسنجی JSON مورد استفادهٔ CLI و Studio.</p></a>
<a class="zv-pkg-card" data-cat="core" href="zarvan_database/"><div class="zv-pkg-card__top"><code>zarvan_database</code><span class="zv-rt zv-rt--dart">Dart خالص</span></div><p>پایگاه‌دادهٔ سندمحور JSON با ایندکس، تراکنش، مهاجرت طرح‌واره و رمزنگاری AES-GCM (بدون SQLite).</p></a>
<a class="zv-pkg-card" data-cat="core" href="zarvan_assets/"><div class="zv-pkg-card__top"><code>zarvan_assets</code><span class="zv-rt zv-rt--dart">Dart خالص</span></div><p>آرشیوهای نسخه‌بندی‌شدهٔ ‎.zarvanasset، مانیفست صحنه، سازندهٔ قطعی و کش بازه‌ای از راه دور.</p></a>
<a class="zv-pkg-card" data-cat="core" href="zarvan_achievements/"><div class="zv-pkg-card__top"><code>zarvan_achievements</code><span class="zv-rt zv-rt--dart">Dart خالص</span></div><p>کاتالوگ‌های معتبر دستاوردهای JSON، پیگیری پیشرفت، رویدادهای بازشدن و ذخیرهٔ قابل‌حمل.</p></a>
<a class="zv-pkg-card" data-cat="shell" href="zarvan_flutter/"><div class="zv-pkg-card__top"><code>zarvan_flutter</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>پوستهٔ رندر Flutter، اطلس‌های گروهی، نورپردازی، پس‌پردازش، دوربین، ورودی، صدا و ابزارهای صحنه.</p></a>
<a class="zv-pkg-card" data-cat="shell" href="zarvan_ui/"><div class="zv-pkg-card__top"><code>zarvan_ui</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>قراردادهای بی‌تم کامپوننت‌های دسکتاپ به همراه ویجت‌ها و تم‌های روشن و تیرهٔ زروان.</p></a>
<a class="zv-pkg-card" data-cat="genres" href="zarvan_platformer/"><div class="zv-pkg-card__top"><code>zarvan_platformer</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>گرانش، پرش، برخورد کاشی و سکو، مبارزه، هوش مصنوعی گشت‌زنی و تعقیب، و انیمیشن حرکت.</p></a>
<a class="zv-pkg-card" data-cat="genres" href="zarvan_strategy/"><div class="zv-pkg-card__top"><code>zarvan_strategy</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>راه‌اندازی یک‌خطی استراتژی نوبتی و ساخت نیروها روی قوانین نوبت و مه‌جنگ هسته.</p></a>
<a class="zv-pkg-card" data-cat="genres" href="zarvan_idle/"><div class="zv-pkg-card__top"><code>zarvan_idle</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>بازی‌های idle و افزایشی: ویجت‌ها، کنترلر، درآمد آفلاین، پرستیژ و ذخیرهٔ نشست.</p></a>
<a class="zv-pkg-card" data-cat="genres" href="zarvan_quiz/"><div class="zv-pkg-card__top"><code>zarvan_quiz</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>بازی‌های آزمون و جای‌خالی: نشست، زمان‌سنج مسابقه‌ای، پیشرفت و صحنه‌های رسم‌شده توسط موتور.</p></a>
<a class="zv-pkg-card" data-cat="tooling" href="zarvan_api/"><div class="zv-pkg-card__top"><code>zarvan_api</code><span class="zv-rt zv-rt--dart">Dart خالص</span></div><p>سرور MCP و APIهای HTTP REST و JSON-RPC برای دسترسی به بیش از ۱۱۵ عملیات معتبر.</p></a>
<a class="zv-pkg-card" data-cat="tooling" href="zarvan_cli/"><div class="zv-pkg-card__top"><code>zarvan_cli</code><span class="zv-rt zv-rt--dart">Dart خالص</span></div><p>دستور zarvan: ساخت پروژه، ارتقا، lint، پایگاه‌داده، بسته‌بندی دارایی و هم‌ارزی ۱:۱ عملیات.</p></a>
<a class="zv-pkg-card" data-cat="tooling" href="zarvan_build/"><div class="zv-pkg-card__top"><code>zarvan_build</code><span class="zv-rt zv-rt--dart">Dart خالص</span></div><p>گراف قابل‌پیکربندی خط‌لولهٔ بیلد، اجرای موازی محدود، کش محتوا و رویدادهای JSONL.</p></a>
<a class="zv-pkg-card" data-cat="studio" href="zarvan_studio/"><div class="zv-pkg-card__top"><code>zarvan_studio</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>میزکار دسکتاپ: ویرایشگرهای مرحله، گراف و کلیپ، ویرایشگر دیتابیس و نمایشگر دارایی.</p></a>
<a class="zv-pkg-card" data-cat="studio" href="zarvan_studio_api/"><div class="zv-pkg-card__top"><code>zarvan_studio_api</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>قرارداد عمومی افزونه‌ها برای صفحات اختصاصی بسته‌ها، طرح‌واره‌ها و پیش‌نمایش در Studio.</p></a>
<a class="zv-pkg-card" data-cat="studio" href="zarvan_ads_studio/"><div class="zv-pkg-card__top"><code>zarvan_ads_studio</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>صفحهٔ تنظیمات تبلیغات اختصاصی zarvan_ads برای میزبانی در ZARVAN Studio.</p></a>
<a class="zv-pkg-card" data-cat="services" href="zarvan_eye/"><div class="zv-pkg-card__top"><code>zarvan_eye</code><span class="zv-rt zv-rt--dart">Dart خالص</span></div><p>کلاینت تحلیلی Eye بدون نیاز به Flutter با نشست‌ها، صف آفلاین و گزارش خطا.</p></a>
<a class="zv-pkg-card" data-cat="services" href="zarvan_ads/"><div class="zv-pkg-card__top"><code>zarvan_ads</code><span class="zv-rt zv-rt--flutter">Flutter</span></div><p>تبلیغات بنری، میان‌صفحه‌ای و جایزه‌دار پشت یک AdService یکپارچه با کنترل نرخ نمایش.</p></a>
</div>

## کدام بسته را نیاز دارم؟

| چه می‌سازم؟ | بستهٔ پیشنهادی |
|---|---|
| شبیه‌سازی بی‌صفحه یا محیط تست | `zarvan_core` |
| کاتالوگ بازی، اسناد ذخیره یا دادهٔ محلی رمزنگاری‌شده | `zarvan_database` |
| بازی پلتفرمر | `zarvan_platformer` (شامل core و flutter) |
| استراتژی نوبتی | `zarvan_strategy` |
| بازی idle / افزایشی | `zarvan_idle` |
| دستاوردهای داده‌محور برای هر بازی | `zarvan_achievements` |
| بازی پرسش و پاسخ (Quiz) | `zarvan_quiz` |
| تبلیغات یا آنالیتیکس در بازی منتشرشده | `zarvan_ads`، `zarvan_eye` |
| ابزار یا عامل هوش مصنوعی برای هدایت جهان‌ها | `zarvan_api` یا `zarvan_cli` |
| سرویس بیلد یا خط‌لولهٔ سفارشی | `zarvan_build` |

نمودار وابستگی و جزئیات کامل هر بسته (انگلیسی): [Packages](../packages.md)
