---
title: "نمایشگاه زنده"
description: "خروجی‌های واقعی بازی و شبیه‌سازی ZARVAN با نمونه‌کدهای متمرکز."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">زمان اجرای زنده و خروجی‌های تأییدشده</p>

# نمایشگاه زنده

بازی‌های واقعی کامپایل‌شده با `zarvan_core` + `zarvan_flutter` را مستقیماً در مرورگر خود بازی کنید و خروجی‌های ملموس شبیه‌سازی، رندرینگ، پایگاه‌داده و پیشرفت بازیکن را که با آزمون‌های خودکار و بنچمارک‌های ثبت‌شده در مخزن پشتیبانی می‌شوند، بررسی کنید.
</div>

## بازی با زمان اجرای زنده

این یک بیلد زندهٔ Flutter Web است که از `zarvan_core` و `zarvan_flutter` استفاده می‌کند — نه یک تصویر ثابت. یک دمو از پایین انتخاب کنید؛ همان زمان اجرای کامپایل‌شده همهٔ حالت‌ها را از طریق پارامتر پرس‌وجوی `?demo=` بارگذاری می‌کند.

<div class="zv-live-demo" data-app="../../showcase/app/">
<div class="zv-live-bar">
<button class="is-active" data-demo="pong" data-hint="W/S یا ↑/↓ برای حرکت · اولین امتیاز ۱۱ · R برای شروع مجدد">Pong</button>
<button data-demo="snake" data-hint="کلیدهای جهت یا WASD · جمع‌آوری طلا · R برای شروع مجدد">Snake</button>
<button data-demo="breakout" data-hint="A/D یا ←/→ · پاک‌سازی دیوار · ۳ جان · R برای شروع مجدد">Breakout</button>
<button data-demo="transitions" data-hint="کلیک یا فشردن Space برای چرخش زنده میان گذارهای داخلی صحنه">Transitions</button>
<button data-demo="features" data-hint="نمایشگاه واکنش‌گرای ۷ صحنه (دسکتاپ / تبلت / موبایل) با دیباگر زنده در هر صحنه">Features</button>
<a data-open href="../../showcase/app/?demo=pong">باز کردن تمام‌صفحه ↗</a>
</div>
<div class="zv-live-stage"><div class="zv-live-box"><div class="zv-spin"><i></i>در حال بارگذاری زمان اجرای واقعی ZARVAN…</div><iframe src="../../showcase/app/?demo=pong" title="بازی زندهٔ ZARVAN" loading="lazy" allow="autoplay"></iframe></div></div>
<div class="zv-live-hint">W/S یا ↑/↓ برای حرکت · اولین امتیاز ۱۱ · R برای شروع مجدد</div>
</div>

## نمایشگاه تعاملی قابلیت‌ها

با باز کردن `?demo=features` نمایشگاه واکنش‌گرا اجرا می‌شود و بر اساس عرض صفحه بین **دسکتاپ** (`>= 960px`: سایدبار + صحنه + دیباگر ثابت)، **تبلت** (`600–959px`: تب‌های بالا + دیباگر قابل جمع‌شدن) و **موبایل** (`< 600px`: نوار بالا + دیباگر پایین) تغییر می‌کند. هر صحنه دیباگر زنده شامل تعداد entity، زمان رندر، وضعیت دوربین، کنترل‌های تعاملی و پیش‌نمایش `world.toJson()` دارد:

| صحنه | پارامتر | قابلیت‌های نمایش‌داده‌شده |
|---|---|---|
| Physics & Raycast | `?demo=features&scene=physics` | `raycastTileMap`، `raycastEntitiesAll`، نرمال برخورد، `RigidBodyWorld2D` |
| Rendering & Y-Sort | `?demo=features&scene=rendering` | `EngineView.ySort`، `zIndex`، پریمیتیوهای `Shape` (`roundedRect`، `diamond`، `ring`، `ribbon`) |
| Camera & Rotation | `?demo=features&scene=camera` | `Camera.rotation`، `zoom`، `shake()`، `worldToScreen` / `screenToWorld` |
| Lighting & Particles | `?demo=features&scene=lighting` | `Light2D` نقطه‌ای/مخروطی/رنگی، `LightFlickerSystem`، `ParticleEmitter` |
| Post-FX & Shaders | `?demo=features&scene=postFx` | `PostProcessed` (`ColorGrade`/`Vignette`/`Scanlines`) و `ShaderPostFx` (`crt`، `bloomOnly`) |
| Procedural Gen | `?demo=features&scene=procedural` | `MazeGenerator`، `ValueNoise2D.fbm`، `BSPGenerator`، `CellularAutomataGenerator` |
| Input, AI & Replay | `?demo=features&scene=aiInput` | `InputBuffer`، `BTRandomSelector` دترمینیستیک، snapshot جی‌سان جهان |

## بازی‌ها

<div class="zv-showcase-grid" markdown>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--agent"><span class="zv-agent-node">WorldView</span><span class="zv-agent-arrow">→</span><span class="zv-agent-node">Action</span><span class="zv-agent-arrow">→</span><span class="zv-agent-node">World</span></div>

### بازی عامل‌محور

عامل وضعیت جهان را به‌صورت JSON می‌بیند، فرمان‌ها را انتخاب می‌کند و وقتی حرکت غیرمجازی پیشنهاد دهد، رد می‌شود. موتور همچنان داور باقی می‌ماند.

```dart
final view = world.viewFor(agentId);
final action = policy.choose(view);
world.apply(action);
```

[تأییدشده در آموزش ۳ · ساخت بازی عامل‌محور](tutorials/03-agent-driven-game.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--network"><span>HOST</span><i></i><span>CLIENT A</span><i></i><span>CLIENT B</span></div>

### جهان چندنفره

یک میزبان مالک شبیه‌سازی است؛ دو کلاینت تصویر لحظه‌ای (snapshot) دریافت می‌کنند و فرمان‌ها را ارسال می‌کنند. جهان‌های آینه‌ای هرگز به‌صورت محلی شبیه‌سازی انجام نمی‌دهند یا مرجعیت را تغییر نمی‌دهند.

```dart
final host = GameServer(world: world, transport: WebSocketTransport());
host.listen();
```

[تأییدشده در آموزش ۴ · ساخت بازی چندنفره](tutorials/04-multiplayer.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
![خروجی بازی Idle](../img/idle-game.png)

### اقتصاد بازی Idle

اقتصادی ساخته‌شده از یک فایل JSON: درآمد آفلاین، تولیدکننده‌ها، ارتقاها، پرستیژ، چالش‌ها و اعتبارسنجی بدون نیاز به اجرای Flutter.

```dart
final session = IdleSession.load(store);
final reward = session.applyOffline(elapsed: elapsed);
session.save();
```

[تأییدشده در آموزش ۵ · ساخت بازی Idle](tutorials/05-idle-game.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
![ویرایشگر مرحلهٔ استودیوی زروان](../img/studio-level-editor.png)

### فضای کاری ZARVAN Studio

ابزار طراحی بصری دسکتاپ برای مراحل، اسپرایت‌های اطلس، لایه‌های پارالاکس، گراف‌های دیالوگ، تصویر لحظه‌ای پایگاه‌داده و بسته‌های `.zarvanasset`.

```bash
cd packages/zarvan_studio && flutter run -d macos
```

[آشنایی با اپ‌های دسکتاپ و Studio](desktop-apps.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
![نبرد استراتژی نوبتی](../img/strategy-skirmish.png)

### نبرد استراتژی نوبتی

سیم‌کشی تک‌فراخوانی روی قوانین نوبت `zarvan_core` و `zarvan_flutter`: دید، اجرای فرمان‌ها، نوبت هوش مصنوعی، شرط پیروزی، همگام‌سازی شبکه با جهان و نشانگرهای انتخاب به ترتیب قطعی.

```dart
installStrategySystems(
  world,
  navigator: GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1),
  cellSize: 48,
  fog: true,
  aiTeams: {'blue': AggressiveAI()},
);
spawnStrategyUnit(world, team: 'red', col: 1, row: 6, cellSize: 48);
spawnStrategyUnit(world, team: 'blue', col: 5, row: 1, cellSize: 48);
startTurnBasedGame(world, ['red', 'blue']);
```

[تأییدشده در آموزش ۲ · استراتژی نوبتی](tutorials/02-turn-based-strategy.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
![پیش‌تنظیم‌های پس‌پردازش](../img/postfx-presets.jpg)

### پشتهٔ پس‌پردازش و نورپردازی

دو لایهٔ ترکیب‌پذیر در `zarvan_flutter`: لایهٔ بدون اسنپ‌شات `PostProcessed` (`ColorGrade`، `Vignette`، `Scanlines`) و شیدر تک‌گذرهٔ `ShaderPostFx` (bloom، انحراف رنگی، پیکسلی‌کردن، CRT، نویز فیلم) همراه با سایه‌های `Light2D` و `DayNightCycle`.

```dart
game.postFx.value = const ShaderPostFx.crt();

PostProcessed(
  effects: const [
    ColorGrade(saturation: 0.7, brightness: 0.85, tint: Color(0xFF8CC8FF)),
    Vignette(strength: 0.5),
  ],
  child: GameRunner(game: game),
);
```

[مطالعهٔ پس‌پردازش و افکت‌های صفحه](concepts/post-processing.md){ .md-button }
</article>

</div>

## شبیه‌سازی‌ها

<div class="zv-showcase-grid" markdown>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--ecs"><b>Entity</b><span>Position</span><span>Velocity</span><span>Health</span></div>

### گام شبیه‌سازی جهان ECS

کوچک‌ترین واحد زمان اجرای موتور: مؤلفه‌های (Component) ثبت‌شده، سیستم‌های مرتب‌شده و یک گام ثابت که می‌توان آن را در یک آزمون Dart خالص بررسی و تأیید کرد.

```dart
world.addSystem(MovementSystem());
world.step(const Duration(milliseconds: 16));
expect(world.get<Position>(player).x, 11);
```

[مفهوم بنیادین · مطالعهٔ مدل ECS](concepts/ecs.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--json"><span>{</span><span>"entity": "player",</span><span>"position": [10, 12],</span><span>"velocity": [60, 0]</span><span>}</span></div>

### تصویر لحظه‌ای JSON جهان

همین نمایش می‌تواند از مرز فرایند عبور کند، به فایل ذخیره تبدیل شود یا به یک مشاهده (observation) برای عامل کاهش یابد.

```dart
final snapshot = world.toJson();
final restored = World.fromJson(snapshot);
```

[مفهوم بنیادین · مطالعهٔ محتوا به‌عنوان داده](concepts/content-as-data.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--fog"><span class="visible"></span><span class="visible"></span><span class="hidden"></span><span class="visible"></span><span class="hidden"></span><span class="visible"></span></div>

### مه‌جنگ

دیدپذیری یک ترفند رندرینگ نیست: دیوارها دید را مسدود می‌کنند، خانه‌های کشف‌شده پایدار می‌مانند و حملات غیرمجاز وقتی هدف بیرون از دید تیم باشد شکست می‌خورند.

```dart
final visible = fog.canSee(observer, target);
final view = fog.filter(world.viewFor(observer));
```

[مثال تأییدشده · افزودن مه‌جنگ](examples/fog-of-war.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--bars"><span style="--value:82%"></span><span style="--value:46%"></span><span style="--value:64%"></span></div>

### بنچمارک رندرینگ

شبیه‌سازی و رندرینگ را جداگانه اندازه بگیرید. مجموعه دادهٔ ثبت‌شدهٔ پس‌پردازش، شرایط دستگاه، وضوح تصویر، پیش‌تنظیم و زمان فریم را ثبت می‌کند.

```dart
benchmark('world step', () {
  for (var i = 0; i < 1000; i++) world.step(dt);
});
```

[داده‌های ثبت‌شده · مشاهدهٔ بنچمارک‌ها](benchmarks.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--timeline"><span>input</span><i></i><span>systems</span><i></i><span>snapshot</span><i></i><span>replay</span></div>

### شبیه‌سازی قابل بازپخش

فرمان‌ها و تصویرهای لحظه‌ای یک اجرا را برای آزمون‌ها، اشکال‌زدایی چندنفره و ارزیابی عامل تکرارپذیر می‌کنند. خروجی مهم یک وضعیت قابل مقایسه است، نه یک ویدئوی بازپخش.

```dart
final replay = Replay.from(commands);
replay.run(seed: 42);
expect(replay.snapshot, expected);
```

[مفهوم + پروفایلر · مطالعهٔ مدل کارایی](concepts/performance.md){ .md-button }
</article>

</div>

## داده و پیشرفت

<div class="zv-showcase-grid" markdown>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--json"><span>AES-GCM</span><span>_id</span><span>findBy</span><span>transaction</span></div>

### پایگاه‌دادهٔ سند JSON رمزنگاری‌شده (`zarvan_core/database.dart`)

مجموعه‌های Dart خالص از سندهای JSON با شناسه‌های رشته‌ای پایدار `_id`، ایندکس‌های مقدار-دقیق، مهاجرت‌های تک‌نسخه‌ای صریح، تراکنش‌های سریال‌شده با بازگردانی خودکار و رمزنگاری اختیاری `AesGcmDatabaseCipher` — بدون SQL یا SQLite.

```dart
final database = await Database.open(
  name: 'quiz-content',
  storage: KeyValueDatabaseStorage(store, key: 'quiz-content'),
  cipher: AesGcmDatabaseCipher.fromBase64Url(base64Key),
  schema: const DatabaseSchema(
    version: 1,
    indexedFields: {'questions': {'categoryId'}},
  ),
);
await database.transaction((tx) async {
  tx.insert('questions', {'_id': 'space.earth', 'categoryId': 'space'});
});
final planets = database.collection('questions').findBy('categoryId', 'space');
```

[راهنمای بسته · `zarvan_core/database.dart`](packages/../core/database.md){ .md-button }
</article>

<article class="zv-showcase-card" markdown>
<div class="zv-output zv-output--ecs"><b>AchievementCatalog</b><span>metric</span><span>target</span><span>toJson()</span></div>

### دستاوردهای داده‌محور (`zarvan_gameplay`)

کاتالوگ‌های JSON اعلانی بدون هیچ وابستگی خارجی، همراه با حالت‌های `all` و `any`، ورودی‌های کران‌دار، جایگزینی زمان اجرای کاتالوگ (`replaceCatalog`)، جریان رویدادهای بازشدن و وضعیت ذخیرهٔ JSON قابل‌حمل.

```dart
final catalog = AchievementCatalog.fromJson(jsonDecode(jsonString));
final tracker = AchievementTracker(
  catalog,
  saveData: saveData['achievements'],
);
tracker.listen((event) => showToast('Unlocked: ${event.achievement.title}'));
tracker.record('coins_collected');
saveData['achievements'] = tracker.toJson();
```

[راهنمای بسته · `zarvan_gameplay`](packages/zarvan_gameplay.md){ .md-button }
</article>

</div>

!!! note
    نمایشگاه عمداً خروجی سمت بازیکن را از خروجی شبیه‌سازی جدا می‌کند. برای مسیر کامل قابل اجرا یا آزمون‌شده صفحهٔ پیوندداده‌شده را دنبال کنید؛ قطعه‌کدهای اینجا عمداً کوتاه هستند.

## گام‌های بعدی

- [شروع سریع](getting-started.md) — نصب `zarvan_tools` و ساخت یک پروژهٔ آغازین در پنج دقیقه
- [آموزش‌ها](tutorials/README.md) — راهنماهای گام‌به‌گام برای پلتفرمر، استراتژی، بازی Idle، آزمون، چندنفره و عامل‌ها
- [مثال‌ها](examples/README.md) — دستورالعمل‌های قابل کپی برای گیم‌پلی، هوش مصنوعی، ECS و ذخیره/بازپخش
- [بنچمارک‌ها](benchmarks.md) — داده‌های ثبت‌شدهٔ پس‌پردازش و کارایی شبیه‌سازی
- [برنامه‌های دسکتاپ و ZARVAN Studio](desktop-apps.md) — ابزارهای بصری ویرایش مرحله، گراف، پایگاه‌داده و بسته‌های `.zarvanasset`
