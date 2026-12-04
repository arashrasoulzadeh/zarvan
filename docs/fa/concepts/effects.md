---
title: "توئین‌ها و ذرات"
description: "آشنایی با مؤلفه‌های Tween، TweenSystem، ParticleEmitter، ParticleSystem، ParticleForces و ParticlePresets در زروان برای افکت‌های قطعی و قابل ذخیره."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_CORE · قطعی · قابل سریال‌سازی · ECS</p>

# توئین‌ها و ذرات

هر دو به‌صورت مؤلفه‌های (Component) معمولی هستند که توسط سیستم‌های Dart خالص هدایت می‌شوند؛ بنابراین در تمام پلتفرم‌ها به‌شکل یکسان ذخیره، بارگذاری و بازپخش (replay) می‌شوند. نمونه‌های زیر توسط `packages/zarvan_core/test/doc_examples_effects_test.dart` اجرا و بررسی می‌شوند.
</div>

## توئین‌ها (Tweens)

یک `Tween` عددی تک‌مقداری (`double`) را در طول `duration` ثانیه و با یک منحنی نرمی (`EasingType`) از مقدار `from` به `to` درون‌یابی می‌کند. طبق طراحی، `Tween` صرفاً نگه‌دارندهٔ مقدار است و مستقیماً درون هیچ مؤلفهٔ دیگری نمی‌نویسد: مقدار `tween.value` را در یک `System` (یا رابط کاربری) بخوانید تا شفافیت، مقیاس، جابه‌جایی یا لرزش دوربین را هدایت کند، در حالی که `TweenSystem` در هر گام مقدار `elapsed` را جلو می‌برد.

```dart
world.addSystem(TweenSystem());

final fade = world.spawn();
world.componentsOf<Tween>().set(
  fade,
  Tween(from: 1, to: 0, duration: 2, easing: EasingType.easeOutQuad),
);

world.events.on<TweenCompleteEvent>((e) => print('${e.entity} finished'));
```

### اعمال مقدار توئین در یک سیستم

یک `Tween` را با هر مؤلفهٔ هدف همراه کنید — برای نمونه، بالا و پایین رفتن `Position` یک موجودیت با توئین `pingPong`:

```dart
class BobbingSystem implements System {
  BobbingSystem(this.target, this.tweenEntity);
  final EntityId target;
  final EntityId tweenEntity;

  @override
  String get name => 'bobbing';

  @override
  void update(World world, double dt) {
    final tween = world.componentsOf<Tween>().get(tweenEntity);
    final pos = world.componentsOf<Position>().get(target);
    if (tween == null || pos == null) return;
    world.componentsOf<Position>().set(target, Position(pos.x, tween.value));
  }
}

world.addSystem(TweenSystem());
final bob = world.spawn();
world.componentsOf<Tween>().set(
  bob,
  Tween(
    from: 100,
    to: 112,
    duration: 0.8,
    pingPong: true,
    easing: EasingType.easeInOutQuad,
  ),
);
world.addSystem(BobbingSystem(coinId, bob));
```

- یک توئین ساده در `to` متوقف می‌شود، `isComplete` را برابر `true` می‌گذارد و رویداد `TweenCompleteEvent` را **یک بار** منتشر می‌کند.
- `loop: true` مقدار `elapsed` را به `0` برمی‌گرداند (`from` ← `to`، تکرار).
- `pingPong: true` در هر انتها وضعیت `reversed` را برعکس می‌کند (`from` ↔ `to`). اگر هر دو مقدار `loop` و `pingPong` برابر `true` باشند، `pingPong` برنده می‌شود. هیچ‌کدام هرگز کامل نمی‌شوند (`isComplete` برابر `false` باقی می‌ماند).
- هر دو فیلد `elapsed` و `reversed` به JSON سریال‌سازی می‌شوند؛ بنابراین جهان ذخیره‌شده از میانهٔ انیمیشن ادامه می‌یابد.

### مرجع زمان‌بندی و منحنی‌های نرمی (`EasingType`)

نوع `EasingType` یک `enum` ساده است (نه یک closure در Dart) تا `Tween` به‌صورت JSON خالص باقی بماند. همچنین می‌توانید هر منحنی را مستقیماً با `easing.apply(t)` ارزیابی کنید:

| `EasingType` | فرمول ($t \in [0, 1]$) | الگوی حرکت | بهترین کاربرد |
|---|---|---|---|
| `EasingType.linear` | $t$ | سرعت ثابت | نوار پیشرفت، چرخش چرخ‌دنده‌ها، اسکرول یکنواخت |
| `EasingType.easeInQuad` | $t^2$ | شروع آهسته و شتاب‌گیری | اجسام در حال سقوط، خروج عناصر UI از صفحه |
| `EasingType.easeOutQuad` | $t(2 - t)$ | شروع سریع و کاهش شتاب | نمایش اعداد آسیب، ورود منوها، محوشدن |
| `EasingType.easeInOutQuad` | $2t^2$ ($t < 0.5$)، $-1 + (4 - 2t)t$ ($t \ge 0.5$) | شتاب‌گیری و توقف نرم | حرکت دوربین، سکوهای معلق، نوسان اشیا |

## ذرات (Particles)

مؤلفهٔ `ParticleEmitter` روی موجودیتی که دارای `Position` است، موجودیت‌های `Particle` (هرکدام با `Position`، `Velocity` و `Particle`) تولید می‌کند؛ و `ParticleSystem` آن‌ها را منتشر می‌کند، نیروها را اعمال می‌کند، گسیلنده‌ها را دنبال می‌کند، عمرشان را پیش می‌برد و ذرات منقضی‌شده را نابود می‌سازد. حتماً `MovementSystem()` را همراه با `ParticleSystem` ثبت کنید تا ذرات تولیدشده واقعاً با سرعت (`Velocity`) خود حرکت کنند.

```dart
world.addSystem(ParticleSystem(random: Random(1)));   // مقداردهی بذر تصادفی برای افکت‌های تکرارپذیر
world.addSystem(MovementSystem());                    // انتگرال‌گیری Velocity ذرات

final fire = world.spawn();
world.componentsOf<Position>().set(fire, Position(100, 100));
world.componentsOf<ParticleEmitter>().set(
  fire,
  ParticleEmitter(burstCount: 20, lifetimeMin: 0.5, lifetimeMax: 0.5),
);
```

### حالت‌های گسیل، شکل‌ها و پیش‌تنظیم‌ها (`ParticlePresets`)

- **`burstCount`** در گام بعدی به همان تعداد ذره تولید می‌کند و به `0` بازنشانی می‌شود — برای شلیک انفجار بعدی دوباره مقداردهی‌اش کنید.
- **`rate`** به‌طور پیوسته بر حسب ثانیه ذره تولید می‌کند (مقادیر کسری در `accumulator` جمع می‌شوند؛ بنابراین نرخ `30/s` در ۶۰ فریم بر ثانیه دقیقاً یک ذره در هر دو فریم تولید می‌کند).
- **شیب تغییر:** هر ذره سرعت (`speedMin..speedMax`)، زاویه (`angleMin..angleMax` به رادیان) و طول عمر (`lifetimeMin..lifetimeMax`) تصادفی می‌گیرد و مقیاس و شفافیت آن به‌صورت خطی از `startScale`/`endScale` و `startAlpha`/`endAlpha` تغییر می‌کند.
- **`followEmitter: true`** در هر تیک ذرات تولیدشده را به سمت `Position` موجودیت گسیلنده می‌کشد.

| `EmissionShape` | فیلدهای لازم | توزیع تولید |
|---|---|---|
| `EmissionShape.point` | *(ندارد)* | دقیقاً در `Position` گسیلنده (پیش‌فرض). |
| `EmissionShape.circle` | `emissionRadius` | زاویهٔ یکنواخت $0..2\pi$ و شعاع $0..\text{emissionRadius}$. |
| `EmissionShape.rect` | `emissionHalfWidth`، `emissionHalfHeight` | مستطیل با مرکز `Position` گسیلنده. |
| `EmissionShape.edge` | `edgeStartX/Y`، `edgeEndX/Y` | پاره‌خط نسبت به `Position` گسیلنده. |

برای افکت‌های رایج بدون پر کردن بیست فیلد، از `ParticlePresets` استفاده کنید:

```dart
final hit = world.spawn();
world.componentsOf<Position>().set(hit, Position(240, 120));
world.componentsOf<ParticleEmitter>().set(hit, ParticlePresets.sparks());
```

| پیش‌تنظیم | `burstCount` / `rate` | `colorArgb` پیش‌فرض | کاربرد |
|---|---|---|---|
| `ParticlePresets.explosion()` | `burstCount: 40` | `0xFFFFA030` | انفجار شعاعی با محوشدن سریع |
| `ParticlePresets.sparks()` | `burstCount: 12` | `0xFFFFE070` | پاشش جرقه‌های رو به بالا برای ضربه یا کمانه |
| `ParticlePresets.smoke()` | `rate: 12` | `0xFF8A8A8A` | ستون دود پیوسته که بزرگ و محو می‌شود |
| `ParticlePresets.dust()` | `burstCount: 8` | `0xFFC8B89A` | گردوغبار کوچک هنگام فرود یا قدم‌زدن |

### میدان‌های نیرو (`ParticleForces`)

مؤلفهٔ `ParticleForces` را روی هر موجودیت دارای `Position` قرار دهید تا ذرات نزدیک را با باد، جاذب (`strength > 0`) یا دافع (`strength < 0`) منحرف کند:

```dart
final wind = world.spawn();
world.componentsOf<Position>().set(wind, Position(0, 0));
world.componentsOf<ParticleForces>().set(
  wind,
  ParticleForces(isWind: true, windDirection: 0, strength: 120),
);
```

### تکرارپذیری و رندرینگ

- `ParticleSystem()` به‌طور پیش‌فرض از `Random(0)` استفاده می‌کند تا بازپخش‌ها، اسنپ‌شات‌ها و تست‌های headless ذرات یکسانی بسازند. برای بذر متفاوت `ParticleSystem(random: Random(seed))` یا برای تنوع بصری در هر اجرا `Random()` را پاس دهید.
- `zarvan_flutter` ذرات را درون `EngineView` رسم می‌کند (با اعمال `Particle.scale`، `Particle.alpha`، `Particle.colorArgb`، `Particle.zIndex` و در صورت وجود `Sprite`). بخش شبیه‌سازی کاملاً به Dart خالص محدود می‌ماند.

## نکات کارایی

- **حاصل‌ضرب `rate * lifetimeMax` را محدود کنید:** هر ذرهٔ زنده یک موجودیت کامل در `world.toJson()`، `MovementSystem` و `ParticleSystem` است. گسیلنده‌های پیوسته را محدود نگه دارید (برای مثال `rate: 20` با `lifetimeMax: 0.8` به‌طور میانگین حدود ۱۶ موجودیت فعال دارد).
- **مقادیر `zIndex` مشترک استفاده کنید:** ذراتی که از `Sprite` استفاده می‌کنند وقتی اطلس و `zIndex` یکسان دارند در یک دسته (batch) رسم می‌شوند.
- **گسیلنده‌های انفجاری مصرف‌شده را پاک کنید:** اگر موجودیتی فقط برای اجرای یک `ParticlePresets.explosion()` ساخته شده، پس از بازنشانی `burstCount` به `0` موجودیت گسیلنده را نابود (یا بازاستفاده) کنید.
- **میدان‌های نیرو را در صورت نیاز اضافه کنید:** وقتی `world.componentsOf<ParticleForces>().length == 0` باشد، `ParticleSystem` محاسبات نیرو را به‌طور کامل رد می‌کند.
- **اندازه‌گیری با بنچمارک داخلی:** در پوشهٔ `packages/zarvan_core` دستور `dart run benchmark/particle_system_benchmark.dart` را اجرا کنید تا نرخ تولید و عمر ذرات را بسنجید.

## گام‌های بعدی

- [سینماتیک‌ها و گذارهای صحنه](cinematics.md)
- [رندرینگ](rendering.md)
- [کارایی](performance.md)
- [راهنمای بستهٔ `zarvan_core`](../../../packages/zarvan_core/README.md)
