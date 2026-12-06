---
title: صفحهٔ آغازین و پیشرفت بارگذاری
description: پیکربندی صفحهٔ آغازین (splash screen)، همپوشانی بارگذاری صحنه، پایپ‌لاین گام‌های بارگذاری و گرم‌کردن GPU پیش از شروع بازی در زروان (ZARVAN).
---

# صفحهٔ آغازین و پیشرفت بارگذاری

هر بازی با یک صفحهٔ آغازین (splash screen) شروع می‌شود: لوگو، یک نوار پیشرفت که هم‌زمان با بارگذاری نخستین صحنه پر می‌شود و در پایین صفحه، نسخهٔ ساخت موتوری که بازی با آن کامپایل شده است (`ZARVAN engine · <commit>`).

## تغییر ظاهر و تصاویر

برای تغییر ظاهر، `Game.splash` را بازنویسی (override) کنید (یا `splash:` را به `WaveCombatGame` بدهید) و یک `SplashConfig` برگردانید. همهٔ فیلدها اختیاری هستند؛ مقدار پیش‌فرض لوگوی زروان (ZARVAN) است.

```dart
class MyGame extends Game {
  @override
  SplashConfig get splash => const SplashConfig(
    logo: AssetImage('assets/logo.png'),
    title: 'My Game',
    accentColor: Color(0xFFC8A66A),
    minDuration: Duration(milliseconds: 1500),
  );
}
```

| فیلد | مفهوم |
|---|---|
| `logo` | هر نوع `ImageProvider`. مقدار `null` لوگوی همراه موتور زروان (ZARVAN) را نمایش می‌دهد. |
| `logoSize` | اندازهٔ لوگو بر حسب پیکسل منطقی (logical pixels). |
| `title` | نام بازی در زیر لوگو. |
| `backgroundColor` | مقدار `null` از `GameConfig.backgroundColor` در پس‌زمینهٔ رنگ تیرهٔ پیش‌فرض صفحهٔ آغازین استفاده می‌کند. |
| `accentColor` | رنگ نوار پیشرفت و متن نسخهٔ موتور. |
| `showEngineVersion` | با مقدار `false` پاورقی نسخهٔ موتور مخفی می‌شود. |
| `minDuration` | صفحهٔ آغازین را دست‌کم به این مدت نگه می‌دارد. فقط برای نخستین صحنه اعمال می‌شود. |

برای جایگزین کردن کل صفحه، `Game.buildLoadingScreen` را بازنویسی کنید؛ این متد می‌تواند به `Game.loadingProgress` (`fraction` و `label`) گوش دهد تا همان پیشرفت را نمایش دهد.
خطاهای بارگذاری صحنه، صفحهٔ آغازین را با `Game.buildLoadingErrorScreen` جایگزین می‌کنند؛ پیاده‌سازی پیش‌فرض به بازیکن می‌گوید لاگ‌ها را بررسی کند، در حالی که بازی‌ها می‌توانند آن را برای نمایش رابط بازیابی اختصاصی خود بازنویسی کنند. استثنای زیربنایی در `Game.loadingMonitor.error` در دسترس است.

## شناسهٔ کامیت موتور در پاورقی

پاورقی مقدار `ZARVAN_COMMIT` را نمایش می‌دهد که یک تعریف زمان کامپایل (compile-time define) است:

- دستور `zarvan build-release` آن را به‌صورت خودکار ارسال می‌کند: کامیت موجود در `pubspec.lock` برای وابستگی Git، یا خروجی `git describe --tags --always --dirty` از مخزن موتور برای وابستگی محلی `path:`.
- در غیر این صورت `--dart-define=ZARVAN_COMMIT=<value>` را به `flutter run` یا `zarvan build-flutter <target>` بدهید. بدون آن، پاورقی عبارت `ZARVAN engine · dev` را نشان می‌دهد.

پیشرفت توسط `GameRunner` گزارش می‌شود: آماده‌سازی (preparing)، جهان (world)، دارایی‌ها (به‌ازای هر دارایی هنگامی که صحنه `reportAssetProgress(done, total)` را صدا بزند)، گرم‌کردن (warming up) و آماده (ready).

## همپوشانی بارگذاری صحنه

پس از بارگذاری نخستین صحنه، `GameRunner` تغییرات صحنه، همپوشانی‌های صحنه (scene overlays)، خواندن دارایی‌های بسته‌بندی‌شدهٔ محلی و کارهای بستهٔ دارایی راه‌دور را ردیابی می‌کند. اگر کار ردیابی‌شده بیش از ۱۰۰ میلی‌ثانیه طول بکشد، یک همپوشانی تیره و تار روی بازی فعلی به همراه برچسب فعال و در صورت وجود، مقدار پیشرفت ظاهر می‌شود. کارهای کوتاه باعث چشمک زدن همپوشانی نمی‌شوند. تا زمانی که این همپوشانی نمایان است، صحنهٔ در حال اجرا متوقف و ورودی مسدود می‌شود.

کارهای ناهمگام متعلق به بازی در خارج از این مسیرهای موتور به‌صورت اختیاری (opt-in) پشتیبانی می‌شوند. در یک `Scene`، از `withLoading('Saving', saveGame)` استفاده کنید یا `loadingController.begin('Uploading')` را صدا بزنید و پس از پایان عملیات، تسک بازگردانده‌شده را به پایان برسانید. این کار به موتور اجازه می‌دهد کارهای هم‌زمان را در یک همپوشانی واحد ترکیب کند.
کنترلر و همپوشانی توسط `GameRunner` مدیریت می‌شوند؛ بازی نیازی ندارد خودش ویجت یا ترد کارگر (worker thread) اضافه کند.
صفحه‌های بارگذاری سفارشی می‌توانند `game.loadingController?.tasks` را بررسی کنند؛ صحنه‌ها نیز می‌توانند از `scene.loadingController?.tasks` استفاده کنند. هر دو اسنپ‌شات‌های تغییرناپذیر (immutable) از تمام عملیات فعال، شامل برچسب و پیشرفت گزارش‌شدهٔ آن‌ها، در اختیار می‌گذارند.
همپوشانی داخلی تا سه تسک هم‌زمان را به همراه پیشرفتشان فهرست می‌کند و هنگامی که بیش از سه تسک فعال باشد، تعداد آن‌ها را نشان می‌دهد.

راستی‌آزمایی و ازفشرده‌سازی آرشیو دارایی‌های بومی (native) از طریق platform worker در یک Dart isolate اجرا می‌شود. مرز کارگر مستقل از پلتفرم است؛ وب در حال حاضر از پیاده‌سازی درون‌خطی (inline) خودش استفاده می‌کند. برای درخواست‌های شبکه و عملیات SDK که به همین رفتار بارگذاری نیاز دارند، [شبکه‌سازی مشترک](networking.md) را ببینید.

بازی‌ها و صحنه‌ها همچنین می‌توانند کارهای آماده‌سازی را در پایپ‌لاین بارگذاری ثبت کنند.
گام‌ها وابستگی‌ها و وزن‌های نسبی خود را اعلام می‌کنند؛ گام‌های مستقل به‌صورت موازی اجرا می‌شوند، در حالی که گام‌های وابسته منتظر پیش‌نیازهایشان می‌مانند. به‌طور پیش‌فرض خطاها مانع ورود صحنه می‌شوند و گام ناموفق را مشخص می‌کنند. برای کارهای با بهترین تلاش (best-effort) مانند پیش‌واکشی (prefetch) اتاق بعدی احتمالی، مقدار `failurePolicy` یک گام را روی `GameLoadFailurePolicy.continuePipeline` قرار دهید؛ خطا روی context ثبت می‌شود و گام‌های وابسته می‌توانند آن را با `failureForStep` بررسی کنند.
برای کارهای تکرارپذیر (idempotent) که ممکن است به‌صورت گذرا دچار خطا شوند، `retryPolicy` را تنظیم کنید تا به تعداد محدودی تلاش مجدد انجام شود؛ گام‌ها فقط یک بار اجرا می‌شوند مگر اینکه سیاستی ارائه شده باشد.

```dart
@override
List<GameLoadStep> loadingSteps(Scene scene) => [
  GameLoadStep(
    id: 'remote-config',
    label: 'Loading game settings',
    weight: 2,
    run: (context, progress) async {
      final config = await settings.load(client: context.network.getClient());
      context.setValue('game-config', config);
      progress.report(1);
    },
  ),
  GameLoadStep(
    id: 'player-profile',
    label: 'Loading player profile',
    dependsOn: const ['remote-config'],
    run: (context, progress) async {
      final config = context.requireValue<Map<String, dynamic>>('game-config');
      await profile.load(apiBase: config['apiBase'] as String);
      progress.report(1);
    },
  ),
  GameLoadStep(
    id: 'download-dlc',
    label: 'Loading extra content',
    dependsOn: const ['remote-config'],
    shouldRun: (context) =>
        context.requireValue<Map<String, dynamic>>('game-config')['dlcEnabled']
            as bool,
    run: (context, progress) async {
      await downloadDlc();
      progress.report(1);
    },
  ),
];
```

```dart
GameLoadStep(
  id: 'prefetch-next-room',
  label: 'Preparing next room',
  failurePolicy: GameLoadFailurePolicy.continuePipeline,
  retryPolicy: GameLoadRetryPolicy(
    maxAttempts: 3,
    delay: const Duration(milliseconds: 250),
  ),
  run: (context, progress) async {
    await downloadNextRoom();
    progress.report(1);
  },
)
```

برای کارهای مخصوص صحنه، `Scene.loadingSteps` را بازنویسی کنید. هر دو قلاب پس از در دسترس قرار گرفتن بستهٔ دارایی صحنه و پیش از `populate` اجرا می‌شوند؛ شناسه‌های گام در هر دو فهرست باید یکتا باشند. `Game.maxParallelLoadingSteps` هم‌زمانی را کنترل می‌کند و مقدار پیش‌فرض آن چهار است. برای کار با صحنهٔ در حال آماده‌سازی از `GameLoadingContext.assetBundle`، `world`، `gameState`، `scene` و `network` استفاده کنید. گام‌ها می‌توانند نتایج تایپ‌شدهٔ موقت را با `context.setValue` و `context.requireValue` به گام‌های وابسته منتقل کنند؛ این مقادیر فقط در طول یک بارگذاری صحنه زنده هستند و ذخیرهٔ دائمی نمی‌شوند. شرط `shouldRun` یک گام پس از وابستگی‌هایش بررسی می‌شود؛ شناسه‌های ردشده از طریق `context.skippedSteps` در دسترس هستند. وابستگی‌ها ترتیب را بیان می‌کنند، بنابراین یک گام وابسته همچنان پس از یک گام ردشده اجرا می‌شود مگر اینکه خودش هم پیکربندی مربوطه را بررسی کند. گام‌هایی که از سیاست ادامه (continue policy) استفاده می‌کنند در `context.stepFailures` ظاهر می‌شوند؛ گام‌های وابسته می‌توانند با `failureForStep(id)` آن‌ها را بررسی کنند.
تسک‌های ثبت‌شده توسط بازی در هر بارگذاری صحنه اجرا می‌شوند، بنابراین هر مقداردهی اولیهٔ یک‌باره را در خود بازی یا SDK به خاطر بسپارید (memoize کنید). جایگزینی یک صحنه سیگنال لغو را به گام‌های آماده‌سازی در انتظار آن می‌فرستد؛ کارهای سفارشی می‌توانند `context.cancellation.isCancelled` را بررسی کنند یا بین تکه‌های کار `throwIfCancelled()` را صدا بزنند. APIهای شبکه و پلتفرم فقط زمانی فوراً متوقف می‌شوند که فراخوانی خودشان از لغو پشتیبانی کند.

`Game.loadingMonitor` یک `ChangeNotifier` با نگاشت `steps` است که با شناسهٔ پایدار گام کلیدگذاری شده است. هر اسنپ‌شات تغییرناپذیر برچسب، وضعیت چرخهٔ حیات، پیشرفت، وابستگی‌ها، وزن، شمارهٔ تلاش، زمان سپری‌شده و خطا را گزارش می‌دهد. زمان سپری‌شده شامل زمان انتظار بین تلاش‌های مجدد (retry backoff) نیز هست. `weightedProgress` پیشرفت تجمیعی پایپ‌لاین را گزارش می‌دهد و `activeStepCount` تعداد گام‌های در حال اجرا یا تلاش مجدد را می‌شمارد. یک `buildLoadingScreen` سفارشی می‌تواند به آن گوش دهد تا کارهای موازی و گام‌های ردشده، تکرارشده یا ناموفق را در کنار نوار پیشرفت کلی `Game.loadingProgress` نمایش دهد.
مقدار `state` در مانیتور برای کل بارگذاری صحنه — شامل بارگذاری دارایی‌ها، `populate` و گرم‌کردن — یکی از مقادیر `running`، `succeeded`، `failed` یا `cancelled` است. خطاهای گام‌های اختیاری حتی زمانی که بارگذاری صحنه با موفقیت انجام شود ممکن است وجود داشته باشند.

## گرم‌کردن (Warm-up)

پس از پر شدن جهان و پیش از نخستین فریم، موتور چیزهایی را که جهان واقعاً از آن‌ها استفاده خواهد کرد گرم می‌کند: شیدرهای نورپردازی، سایهٔ GPU و normal-map را فقط در صورتی کامپایل می‌کند که جهان دارای نور یا اسپرایت‌های دارای normal-map باشد، و هر کدام را یک بار به‌صورت offscreen رسم می‌کند تا پایپ‌لاین GPU پیش از شروع بازی ساخته شود. برای آماده‌سازی کش‌ها یا poolهای خودتان، `Scene.warmUp(world)` را بازنویسی کنید؛ این متد در صفحهٔ آغازین و پیش از `onEnter` اجرا می‌شود.
