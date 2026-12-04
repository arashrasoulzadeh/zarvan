---
title: "سینماتیک‌ها و گذارهای صحنه"
description: "اسکریپت‌نویسی میان‌پرده‌ها با CinematicSystem، حرکت و زوم دوربین با CameraPanStep و ScreenTintStep، تعویض صحنه‌ها با SceneTransitionConfig و پخش ویدیو با VideoPlayer."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_CORE · ZARVAN_FLUTTER · توالی‌بندی · گذار صحنه</p>

# سینماتیک‌ها و گذارهای صحنه

سه ابزار، از کوچک‌ترین به بزرگ‌ترین: یک **سینماتیک (cinematic)** توالی رویدادها را درون یک صحنه اسکریپت می‌کند، یک **گذار صحنه (scene transition)** جابه‌جایی میان صحنه‌ها را می‌پوشاند و آشکار می‌کند، و یک **ویدیو (video)** یک کلیپ ازپیش‌رندرشده را پخش می‌کند. نمونه‌های هسته‌ای سینماتیک توسط `packages/zarvan_core/test/doc_examples_cinematics_test.dart` و گام‌های دوربین/رنگ صفحه توسط `packages/zarvan_flutter/test/cinematic_camera_steps_test.dart` اجرا و بررسی می‌شوند.
</div>

## سینماتیک‌ها: اسکریپتی از گام‌ها

سیستم `CinematicSystem` گام‌های `CinematicStep` را یکی پس از دیگری اجرا می‌کند. این یک `System` معمولی است؛ بنابراین هم برای یک `Scene` میان‌پردهٔ اختصاصی و هم برای یک لحظهٔ اسکریپت‌شده درون یک مرحلهٔ قابل بازی (باز شدن در، معرفی باس) یکسان کار می‌کند.

```dart
final events = <String>[];
world.events.on<CinematicCompleteEvent>((_) => events.add('done'));

final cinematic = CinematicSystem([
  CallbackStep((w) => events.add('show line')),   // یک افکت تک‌باره
  WaitStep(1.5),                                   // یک مکث کوتاه
  TweenStep(                                       // هدایت هر مقدار از 0 -> 1
    duration: 2,
    easing: EasingType.easeInOutQuad,
    onUpdate: (w, t) => events.add('t=${t.toStringAsFixed(1)}'),
  ),
  SetFlagStep(flag: 'intro_seen'),                 // ثبت اینکه این رویداد رخ داده است
]);
world.addSystem(cinematic);
```

### گام‌های توکار

| گام | بسته | عملکرد | رفتار هنگام `skip(world)` |
|---|---|---|---|
| `WaitStep(duration)` | `zarvan_core` | به مدت `duration` ثانیه صبر می‌کند. | زمان سپری‌شده را کامل علامت می‌زند. |
| `CallbackStep(action)` | `zarvan_core` | تابع `action(world)` را یک بار در `start` اجرا کرده و بلافاصله تمام می‌شود. | اگر گام فعال باشد `start` قبلاً اجرا شده است؛ گام‌های ردشده اجرا نمی‌شوند. |
| `TweenStep(duration:, easing:, onUpdate:)` | `zarvan_core` | مقدار `t` را از `0.0` به `1.0` نرم کرده و در هر تیک `onUpdate(world, t)` را صدا می‌زند. | زمان را به `duration` می‌برد و `onUpdate(world, 1.0)` را فراخوانی می‌کند. |
| `PlaySoundStep(soundId:, volume:, waitForCompletion:, duration:)` | `zarvan_core` | هنگام `start` رویداد `PlaySoundEvent(soundId, volume: volume)` را منتشر می‌کند. | بدون انتظار کامل می‌شود. |
| `SetFlagStep(flag:, value:)` | `zarvan_core` | مقدار `state.data[flag] = value` را در `GameState` موجودیت `0` می‌نویسد. | در صورت رد شدن قبل از شروع، تغییری اعمال نمی‌کند. |
| `MoveCameraStep(...)` / `FollowEntityStep(...)` | `zarvan_core` | کمک‌کننده‌های جابه‌جایی دوربین/موجودیت در سطح هسته. | به مختصات مقصد می‌پرد / رویداد پایانی دنبال‌کردن را منتشر می‌کند. |
| `CameraPanStep(camera, toX:, toY:, duration:, easing:)` | `zarvan_flutter` | در `start` مقدار `camera.x`/`.y` را ثبت کرده و به‌نرمی تا `(toX, toY)` حرکت می‌کند. | دوربین را مستقیماً روی `camera.x = toX` و `camera.y = toY` قرار می‌دهد. |
| `CameraZoomStep(camera, toZoom:, duration:, easing:)` | `zarvan_flutter` | در `start` مقدار `camera.zoom` را ثبت کرده و تا `toZoom` زوم می‌کند. | مقدار `camera.zoom = toZoom` را تنظیم می‌کند. |
| `CameraShakeStep(camera, magnitude:, duration:)` | `zarvan_flutter` | متد `camera.shake(magnitude:, duration:)` را صدا می‌زند و `duration` ثانیه منتظر می‌ماند. | انتظار را تمام می‌کند؛ لرزش به‌طور طبیعی فروکش می‌کند. |
| `CameraFollowStep(camera, target, duration:, smoothing:)` | `zarvan_flutter` | موقعیت `Position` موجودیت `target` را به مدت `duration` دنبال می‌کند (`smoothing` بین `0..1`). | دوربین را روی `Position` فعلی `target` می‌نشاند. |
| `ScreenTintStep(colorArgb:, fromAlpha:, toAlpha:, duration:, entity:)` | `zarvan_flutter` | یک موجودیت `ScreenTint` می‌سازد (یا بازاستفاده می‌کند) و شفافیت آن را انیمیت می‌کند. | در صورت نیاز `entity` را می‌سازد و شفافیت را به `toAlpha` می‌برد. |
| `PlayVideoStep(video:, skipOnTap:)` | `zarvan_flutter` | یک `VideoPlayer` را راه‌اندازی و تا پایان پخش به‌روزرسانی می‌کند. | در صورت `skipOnTap == true` ویدیو را متوقف می‌کند. |

با ارث‌بری از `CinematicStep` (`start`، `update`، `skip`) می‌توانید گام‌های سفارشی خودتان را بنویسید.

### مثال میان‌پرده با حرکت دوربین و فلش صفحه (`zarvan_flutter`)

از آنجا که `Camera` یک شیء رندرینگ بیرون از `World` است، `CameraPanStep` و `CameraZoomStep` مقدار شروع خود را در زمان اجرای `start(world)` می‌خوانند؛ بنابراین چند حرکت پی‌درپی به‌طور طبیعی به هم زنجیر می‌شوند.

```dart
final camera = Camera(x: 0, y: 0, zoom: 1);
final flashEntity = world.spawn();

final bossIntro = CinematicSystem([
  // حرکت نرم دوربین از موقعیت فعلی به سمت تخت باس.
  CameraPanStep(
    camera,
    toX: 480,
    toY: 220,
    duration: 1.4,
    easing: EasingType.easeInOutQuad,
  ),
  // زوم دراماتیک + لرزش دوربین + پخش صدا.
  CameraZoomStep(camera, toZoom: 1.5, duration: 0.6),
  PlaySoundStep(soundId: 'sfx/boss_roar.wav', volume: 0.9),
  CameraShakeStep(camera, magnitude: 8, duration: 0.5),
  // اشتراک یک flashEntity میان دو ScreenTintStep تا شفافیت دوباره به 0 برگردد.
  ScreenTintStep(
    colorArgb: 0xFFFFFFFF,
    fromAlpha: 0,
    toAlpha: 0.7,
    duration: 0.1,
    entity: flashEntity,
  ),
  ScreenTintStep(
    colorArgb: 0xFFFFFFFF,
    fromAlpha: 0.7,
    toAlpha: 0,
    duration: 0.35,
    entity: flashEntity,
  ),
  WaitStep(0.5),
  CameraZoomStep(camera, toZoom: 1.0, duration: 0.6),
]);

world.addSystem(bossIntro);
```

!!! warning "تداخل گام‌های دوربین با `Scene.cameraFollowEntity`"
    هنگام استفاده از `CameraPanStep`، `CameraZoomStep` یا `CameraFollowStep` در یک `Scene`، تا زمانی که سینماتیک در حال پخش است خروجی `cameraFollowEntity(world)` را `null` نگه دارید؛ در غیر این صورت `EngineView` در هر فریم موقعیت `camera.x`/`.y` را دوباره به موجودیت دنبال‌شده قفل می‌کند.

!!! tip "اشتراک یک `entity` برای فلش‌های دوفازی"
    اگر دو `ScreenTintStep` را (روشن شدن سریع و محو شدن تدریجی) بدون پاس دادن یک `entity` مشترک پشت‌سرهم بگذارید، هر گام یک موجودیت `ScreenTint` جدا می‌سازد و لایهٔ اول برای همیشه روی `toAlpha` باقی می‌ماند.

### توالی‌بندی رویدادها، کنترل ورودی و رد کردن

- **اجرای کاملاً ترتیبی:** متد `CinematicSystem.update` گام `steps[_index]` را اجرا می‌کند. وقتی `update` مقدار `true` برگرداند، در همان تیک `_index` را افزایش داده و بلافاصله `start(world)` گام بعدی را صدا می‌زند.
- **زمان‌بندی گذرگاه رویداد:** رویدادهای `CinematicCompleteEvent` و `PlaySoundEvent` در `world.events` صف می‌شوند و در پایان `world.step(dt)` (پس از اجرای تمام سیستم‌ها) تخلیه می‌گردند. برای پخش صدای `PlaySoundStep` از طریق `AudioManager`، سیستم `DialogueSfxSystem(audio)..attach(world)` را متصل کنید.
- **کنترل ورودی:** `CinematicSystem` خودش ورودی را قطع نمی‌کند. پیش از خواندن ورودی بازیکن `cinematic.isPlaying` را بررسی کنید و پس از دریافت `CinematicCompleteEvent` کنترل را برگردانید.
- **رد کردن صادقانه (`skip`):** فراخوانی `cinematic.skip(world)` در صورت نیاز `start` گام فعلی و سپس `skip` تمام گام‌های باقی‌مانده را به ترتیب صدا می‌زند تا جهان در وضعیت پایانی هر گام قرار بگیرد و `CinematicCompleteEvent` منتشر شود.
- **گسترش پویا:** `cinematic.addStep(step)` تا زمانی که `isPlaying` برابر `true` است گام جدیدی به انتها اضافه می‌کند (پس از پایان، سینماتیک تمام‌شده باقی می‌ماند).

## گذارهای صحنه (Scene transitions)

برای پیش‌نمایش تعاملی هر یک از ۱۲ نوع گذار داخلی، [گالری گذارها](transitions.md) را ببینید.

`GameRunner` صحنه‌ها را از طریق `SceneController.loadSceneWithTransition(next, config)` جابه‌جا می‌کند:

```dart
const config = SceneTransitionConfig(
  type: SceneTransitionType.fade,   // fade | iris | crossfade | slideLeft/Right/Up/Down | pixelDissolve | portal | pageTurn | lanterns | ripple
  duration: 0.6,
  easing: EasingType.easeInOutQuad,
  fadeColorArgb: 0xFF000000,        // رنگی که محوشدگی (fade) از آن عبور می‌کند
  inputGraceSeconds: 0.1,           // جلوگیری از ثبت لمس ناخواسته بلافاصله پس از گذار
);
sceneController.loadSceneWithTransition(NextScene(), config);
```

| حالت | انواع | نحوهٔ اجرا | زمان کل |
|---|---|---|---|
| **مؤلفه‌های دوفازی در جهان** | `fade`، `iris` | مؤلفهٔ `ScreenTint` یا `ClipShape` می‌سازد تا صحنهٔ قبلی را بپوشاند، صحنه را عوض می‌کند و صحنهٔ جدید را آشکار می‌سازد. | `2 * duration` |
| **اسنپ‌شات تک‌فازی** (`usesSnapshot == true`) | `crossfade`، `slideLeft`، `slideRight`، `slideUp`، `slideDown`، `pixelDissolve`، `portal`، `pageTurn`، `lanterns`، `ripple` | از فریم خروجی عکس می‌گیرد، صحنهٔ جدید را بلافاصله زیر آن بارگذاری می‌کند و تصویر صحنهٔ قبلی را با افکت محو یا کنار می‌زند. | `1 * duration` |

مقدار `null` برای `config` تعویض را فوراً انجام می‌دهد. `SceneTransitionConfig` دارای `toJson()` و `fromJson()` است؛ بنابراین یک فایل مرحله یا صحنه می‌تواند گذار خود را در JSON مشخص کند.

## ویدیو

`VideoPlayer` یک فایل ویدیویی MP4 یا WebM ازپیش‌رندرشده را که زیر `flutter: assets:` در `pubspec.yaml` ثبت شده باشد پخش می‌کند:

```dart
final intro = VideoPlayer(
  assetPath: 'assets/cutscenes/intro.mp4',
  loop: false,
  volume: 0.9,
);
await intro.initialize();
intro.play();

// یا استفاده درون CinematicSystem / Scene:
final step = PlayVideoStep(video: intro, skipOnTap: true);
final scene = VideoScene(video: intro, autoPlay: true);
```

متدهای کنترل شامل `initialize()`، `play()`، `pause()`، `stop()`، `seek(Duration)`، `setVolume(double)`، `setPlaybackSpeed(double)` و `dispose()` هستند. از ویدیو برای صحنه‌هایی استفاده کنید که موتور نمی‌تواند به‌صورت پویا رسم کند؛ و از `CinematicSystem` زمانی بهره ببرید که توالی باید به وضعیت زندهٔ جهان واکنش نشان دهد یا به‌شکل قطعی رد شود.

## گام‌های بعدی

- [گالری گذارها](transitions.md)
- [توئین‌ها و ذرات](effects.md)
- [صدا](audio.md)
- [مرجع بستهٔ `zarvan_flutter`](../packages/zarvan_flutter.md)
