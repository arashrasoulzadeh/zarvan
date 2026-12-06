---
title: گذارها
description: تمام گذارهای صحنه در زروان (ZARVAN) همراه با نمونهٔ زندهٔ هرکدام، نحوهٔ انتخاب و چگونگی نوشتن گذار اختصاصی.
---

# گذارها

گذار صحنه جابه‌جایی میان دو صحنه را پنهان می‌کند. زروان (ZARVAN) **دوازده** نوع توکار ارائه می‌دهد؛ از یک محوشدگی (fade) ساده تا افکت‌های شیدر که صفحهٔ واقعی را خم می‌کنند. هرکدام یکی از مقادیر `SceneTransitionType` است و با یک `SceneTransitionConfig` سازگار با JSON پیکربندی می‌شود.

```dart
sceneController.loadSceneWithTransition(
  NextScene(),
  const SceneTransitionConfig(
    type: SceneTransitionType.ripple,
    duration: 0.8,
    easing: EasingType.easeInOutQuad,
  ),
);
```

مقدار `null` برای `config` تعویض را بلافاصله انجام می‌دهد.

## اجرای زندهٔ هر گذار

این زمان اجرای زندهٔ زروان (`zarvan_core` و `zarvan_flutter` کامپایل‌شده برای وب) است که با موتور واقعی میان یک صحنهٔ آبی و یک صحنهٔ قرمز جابه‌جا می‌شود: هیچ چیز اینجا ماکت نیست. یک نوع را انتخاب کنید؛ صحنه‌ها هر چند ثانیه تغییر می‌کنند، یا برای تغییر فوری روی صفحه ضربه بزنید.

<div class="zv-live-demo" data-app="../../../showcase/app/">
<div class="zv-live-bar">
<button class="is-active" data-query="demo=transitions&type=ripple" data-hint="ripple: برای تغییر صحنه روی صفحه ضربه بزنید">ripple</button>
<button data-query="demo=transitions&type=pageTurn" data-hint="pageTurn: برای تغییر صحنه روی صفحه ضربه بزنید">pageTurn</button>
<button data-query="demo=transitions&type=lanterns" data-hint="lanterns: برای تغییر صحنه روی صفحه ضربه بزنید">lanterns</button>
<button data-query="demo=transitions&type=portal" data-hint="portal: برای تغییر صحنه روی صفحه ضربه بزنید">portal</button>
<button data-query="demo=transitions&type=fade" data-hint="fade: برای تغییر صحنه روی صفحه ضربه بزنید">fade</button>
<button data-query="demo=transitions&type=iris" data-hint="iris: برای تغییر صحنه روی صفحه ضربه بزنید">iris</button>
<button data-query="demo=transitions&type=crossfade" data-hint="crossfade: برای تغییر صحنه روی صفحه ضربه بزنید">crossfade</button>
<button data-query="demo=transitions&type=pixelDissolve" data-hint="pixelDissolve: برای تغییر صحنه روی صفحه ضربه بزنید">pixelDissolve</button>
<button data-query="demo=transitions&type=slideLeft" data-hint="slideLeft: برای تغییر صحنه روی صفحه ضربه بزنید">slideLeft</button>
<button data-query="demo=transitions&type=slideRight" data-hint="slideRight: برای تغییر صحنه روی صفحه ضربه بزنید">slideRight</button>
<button data-query="demo=transitions&type=slideUp" data-hint="slideUp: برای تغییر صحنه روی صفحه ضربه بزنید">slideUp</button>
<button data-query="demo=transitions&type=slideDown" data-hint="slideDown: برای تغییر صحنه روی صفحه ضربه بزنید">slideDown</button>
<a data-open href="../../../showcase/app/?demo=transitions&type=ripple">باز کردن تمام‌صفحه ↗</a>
</div>
<div class="zv-live-stage"><div class="zv-live-box"><div class="zv-spin"><i></i>در حال بارگذاری موتور…</div><iframe src="../../../showcase/app/?demo=transitions&type=ripple" title="دموی زندهٔ گذارهای ZARVAN" loading="lazy"></iframe></div></div>
<div class="zv-live-hint">ripple: برای تغییر صحنه روی صفحه ضربه بزنید</div>
</div>

## هر نوع در کد

<div class="zv-showcase-grid" markdown>

<article class="zv-showcase-card" markdown>
### `fade`

یک رنگ یکدست صحنه را می‌پوشاند، تعویض پشت آن انجام می‌شود و سپس پاک می‌شود. اسنپ‌شات نیست: توسط یک مؤلفهٔ رنگ‌آمیزی صفحه رسم می‌شود.

```dart
SceneTransitionConfig(
  type: SceneTransitionType.fade,
  duration: 0.5,
  fadeColorArgb: 0xFF000000,
)
```
</article>

<article class="zv-showcase-card" markdown>
### `iris`

یک دایره روی صحنهٔ خروجی بسته می‌شود و روی صحنهٔ بعدی باز می‌شود. توسط یک مؤلفهٔ برش (clip) رسم می‌شود.

```dart
SceneTransitionConfig(
  type: SceneTransitionType.iris,
  duration: 0.6,
)
```
</article>

<article class="zv-showcase-card" markdown>
### `crossfade`

صحنهٔ خروجی روی صحنهٔ جدید — که از قبل در زیر بارگذاری شده — محو می‌شود.

```dart
SceneTransitionConfig(
  type: SceneTransitionType.crossfade,
  duration: 0.4,
)
```
</article>

<article class="zv-showcase-card" markdown>
### `slideLeft`

صحنهٔ خروجی به سمت چپ سر می‌خورد و خارج می‌شود. `slideRight`، `slideUp` و `slideDown` دقیقاً مشابه‌اند اما در جهت دیگر.

```dart
SceneTransitionConfig(
  type: SceneTransitionType.slideLeft,
  duration: 0.35,
)
```
</article>

<article class="zv-showcase-card" markdown>
### `slideUp`

لغزش به سمت بالا: گزینه‌ای مناسب برای باز کردن منو یا صفحهٔ مکث (pause).

```dart
SceneTransitionConfig(
  type: SceneTransitionType.slideUp,
  easing: EasingType.easeOutCubic,
)
```
</article>

<article class="zv-showcase-card" markdown>
### `pixelDissolve`

صحنهٔ خروجی به بلوک‌هایی می‌شکند که به ترتیبی پراکنده ناپدید می‌شوند. یک مقدار `seed` یکسان همیشه الگوی یکسانی تولید می‌کند.

```dart
SceneTransitionConfig(
  type: SceneTransitionType.pixelDissolve,
  duration: 0.7,
)
```
</article>

<article class="zv-showcase-card" markdown>
### `portal`

حلقه‌ای از مرکز با رنگی که انتخاب می‌کنید (`portalColorArgb`) بزرگ می‌شود؛ `portalReverse` برعکس آن را جمع می‌کند.

```dart
SceneTransitionConfig(
  type: SceneTransitionType.portal,
  portalColorArgb: 0xFF7FD6FF,
)
```
</article>

<article class="zv-showcase-card" markdown>
### `pageTurn`

صفحهٔ واقعی از لبهٔ راست بلند می‌شود و به سمت چپ روی صحنهٔ بعدی لوله می‌شود، در حالی که پشت کاغذ دیده می‌شود و سایه‌ای پیش از خمیدگی می‌افتد. توسط شیدر `pageturn.frag` رسم می‌شود.

```dart
SceneTransitionConfig(
  type: SceneTransitionType.pageTurn,
  duration: 0.9,
)
```
</article>

<article class="zv-showcase-card" markdown>
### `lanterns`

سه لایه فانوس کاغذی تاب‌خور و سوسوزن روی ریسمان، صفحه را به بالا می‌برند و دور می‌کنند، در حالی که زیر آن را روشن می‌کنند (`lanterns.frag`).

```dart
SceneTransitionConfig(
  type: SceneTransitionType.lanterns,
  duration: 1.1,
)
```
</article>

<article class="zv-showcase-card" markdown>
### `ripple`

قطره‌ای در محلی که بازیکن لمس کرده می‌افتد و حلقه‌ها هنگام عبور صفحهٔ واقعی را خم می‌کنند؛ صحنهٔ بعدی پشت حلقهٔ پیشرو ظاهر می‌شود (`ripple.frag`). با `originX` / `originY` آن را از آخرین لمس شروع کنید.

```dart
SceneTransitionConfig(
  type: SceneTransitionType.ripple,
  originX: touch.dx / size.width,
  originY: touch.dy / size.height,
)
```
</article>

</div>

## انتخاب یک گذار

| نوع | جنس | حس‌وحال | هزینه |
|---|---|---|---|
| `fade`، `iris` | مؤلفه‌های درون جهان (پوشاندن، تعویض، آشکارسازی) | کلاسیک، خنثی | کمترین |
| `crossfade`، `slideLeft/Right/Up/Down`، `pixelDissolve`، `portal` | اسنپ‌شات از صحنهٔ خروجی | ناوبری، منوها | کم |
| `pageTurn`، `lanterns`، `ripple` | اسنپ‌شات به همراه یک فرگمنت شیدر | لحظه‌ای درخور توجه | یک شیدر |

- **دوفازی در برابر تک‌فازی.** `fade` و `iris` یک فاز پوشاندن و یک فاز آشکارسازی دارند که هرکدام `duration` ثانیه طول می‌کشند؛ پس کل فراخوانی `2 * duration` زمان می‌برد. انواع مبتنی بر اسنپ‌شات (`SceneTransitionType.usesSnapshot`) فریم خروجی را ثبت می‌کنند، صحنهٔ بعدی را بلافاصله در زیر آن بارگذاری می‌کنند و یک بار اجرا می‌شوند.
- **شیدرها هنگام راه‌اندازی کامپایل می‌شوند** و پیش از شروع گذار منتظر تکمیل آن‌ها می‌مانند، تا یک افکت شیدری هرگز بی‌سروصدا به slide تنزل پیدا نکند.
- **کوتاه نگه دارید.** برای ناوبری زیر یک ثانیه باشد. `lanterns` و `pageTurn` را برای ورود به یک حالت کامل یا خروج از آن نگه دارید.

## پیکربندی

| فیلد | معنا |
|---|---|
| `type` | یکی از مقادیر بالا. |
| `duration` | ثانیه در هر فاز. |
| `easing` | هر مقدار `EasingType`. |
| `fadeColorArgb` | رنگی که `fade` از آن عبور می‌کند (پیش‌فرض مشکی). |
| `portalColorArgb`، `portalReverse`، `portalX`، `portalY` | رنگ حلقهٔ پورتال، جهت آن و مرکزش بر حسب پیکسل صفحه. |
| `originX`، `originY` | نقطهٔ شروع `ripple`، به‌صورت کسری از صفحه (0..1). |

این پیکربندی به‌صورت دوطرفه (round-trip) به JSON تبدیل می‌شود؛ بنابراین یک فایل مرحله یا صحنه می‌تواند گذار خود را نام ببرد:

```json
{ "type": "ripple", "duration": 0.8, "originX": 0.5, "originY": 0.7 }
```

## در بازی‌های معمایی (Quiz)

بستهٔ `zarvan_gameplay` یک گذار را از طریق `QuizKit` با نام انتخاب می‌کند:

| نوع | ظاهر |
|---|---|
| `ripple` (پیش‌فرض، هر دو جهت) | حلقه‌های آب از آخرین لمس بازیکن. |
| `page` | صفحه از سمت راست لوله شده و کنار می‌رود. |
| `lanterns` | فانوس‌های کاغذی صفحه را از بالا بلند می‌کنند. |
| `curtain`، `kashi`، `ink`، `veil` | افکت‌های روکش (overlay) که روی صفحهٔ بعدی رسم می‌شوند. |
| `verse` | واژگان شعر روی شست‌وشوی جوهر به درون می‌چرخند. |

```dart
QuizKit(
  transitionKind: quizPageTurnTransition,      // ورود به بازی
  returnTransitionKind: quizLanternsTransition, // بازگشت به منو
)
```

برای خاموش کردن همهٔ آن‌ها، `transitions: false` را تنظیم کنید.

## مطالب مرتبط

- [سینماتیک‌ها و گذارهای صحنه](cinematics.md): توالی‌های اسکریپت‌شده درون یک صحنه.
- [پس‌پردازش](post-processing.md) و [رندرینگ](rendering.md): خط لولهٔ شیدری که افکت‌های اسنپ‌شات از آن استفاده می‌کنند.
- [`zarvan_flutter`](../packages/zarvan_flutter.md)، [`zarvan_gameplay`](../packages/zarvan_gameplay.md).
