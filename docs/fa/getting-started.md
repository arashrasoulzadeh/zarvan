---
title: شروع سریع
description: از صفر تا یک بازی در حال اجرا در حدود پنج دقیقه با زروان (ZARVAN).
---

# شروع سریع

از صفر تا یک بازی در حال اجرا در حدود پنج دقیقه.

> فقط API موتور را در کمترین خطوط کد می‌خواهید؟ [نوشتن بازی با کد کمتر](concepts/authoring.md) کوتاه‌ترین راهنماست؛ `GameBuilder.create` یک شبیه‌سازی را در یک فراخوانی راه‌اندازی می‌کند.

```mermaid
flowchart LR
    A["نصب CLI"] --> B["zarvan create"] --> C["flutter run"] --> D["ویرایش داده / Dart"]
    D --> E["عملیات MCP / CLI: lint · validate · simulate"]
```

## پیش‌نیازها

| نیاز | نسخه | بررسی |
|---|---|---|
| Flutter SDK (شامل Dart) | Dart `^3.9.0` | `flutter --version` |
| Git | هر نسخهٔ اخیر | `git --version` |

Git اهمیت دارد چون پروژه‌ها از طریق یک وابستگی git به موتور متصل می‌شوند، نه pub.dev ([چرا](#why-a-git-dependency)).

## ۱. نصب CLI

```bash
dart pub global activate --source git \
  https://github.com/arashrasoulzadeh/zarvan.git \
  --git-path packages/zarvan_tools
```

اکنون دستور `zarvan` در `PATH` شما قرار دارد (اگر دستور هشداری چاپ کرد، `~/.pub-cache/bin` را اضافه کنید).

## ۲. انتخاب یک قالب اولیه و ساخت آن

=== "پلتفرمر (Platformer)"

    ```bash
    zarvan create my_game
    ```

    شامل بازیکن، زمین صلب، دشمن گشت‌زن، سکه، نوار سلامتی، صفحه‌کلید و کنترل‌های روی صفحه. با [آموزش ۱](tutorials/01-hello-world.md) ادامه دهید.

=== "نمای بالا به پایین (Top-down)"

    ```bash
    zarvan create my_topdown --template topdown_game
    ```

    حرکت چهارجهته و آیتم‌های جمع‌کردنی. با [آموزش ۷](tutorials/07-top-down-game.md) ادامه دهید.

=== "استراتژی نوبتی (Turn-based strategy)"

    ```bash
    zarvan create my_war --template strategy_game
    ```

    یک نبرد ۸×۸ در برابر هوش مصنوعی؛ نقشه و نیروها در `assets/levels/skirmish.level.json` قرار دارند (قابل ویرایش از طریق `level.*` / `strategy.simulate_turns`). با [آموزش ۲](tutorials/02-turn-based-strategy.md) ادامه دهید.

=== "Idle / افزایشی (Incremental)"

    ```bash
    zarvan create bakery --template idle_game
    ```

    مولدها، ارتقاها، پرستیژ، چالش‌ها، پیشنهادهای طلایی و جبران آفلاین — کل اقتصاد بازی در یک فایل JSON است. با [آموزش ۵](tutorials/05-idle-game.md) ادامه دهید.

برای محتوای آزمون (Quiz) هنوز قالب شروع اختصاصی وجود ندارد؛ از [آموزش ۸](tutorials/08-quiz-game.md) و `zarvan_gameplay` استفاده کنید.

سپس، برای پروژهٔ ساخته‌شده اجرا کنید:

```bash
cd my_game          # یا my_topdown / my_war / bakery
flutter run         # یک دستگاه انتخاب کنید، یا: flutter run -d chrome
```

## ۳. چه چیزی تحویل گرفتید

```text
my_game/
├── lib/main.dart            زیرکلاس Game، اولین Scene، و runGame()
├── assets/
│   ├── game_config.json     اندازهٔ جهان، جهت‌گیری، رنگ پس‌زمینه
│   └── levels/main.level.json   (پلتفرمر) مرحلهٔ شروع، به‌صورت داده
├── test/widget_test.dart    بازی را بالا می‌آورد و EngineView را پیدا می‌کند
└── pubspec.yaml             بسته‌های موتور به‌صورت وابستگی‌های git
```

### ساختار `main.dart`

```dart
class MyGame extends Game {
  @override
  GameConfig get config => _config;            // بارگذاری‌شده از game_config.json

  @override
  Scene createInitialScene() => MainScene();
}

class MainScene extends Scene {
  @override
  Future<void> populate(
    World world, SceneController scenes, GameState state,
  ) async {
    // مؤلفه‌های Core + Flutter از پیش توسط GameRunner ثبت شده‌اند.
    world.addSystem(MovementSystem());
    final player = world.spawn();
    world.setComponent(player, Position(100, 100));
    world.setComponent(player, Velocity(0, 0));
  }
}

void main() => runGame(MyGame());
```

| بخش | نقش |
|---|---|
| `Game` | پیکربندی سطح برنامه، کنترلر ورودی، اولین صحنه. |
| `Scene` | یک صفحه. مالک یک `World` تازه است؛ `populate` آن را پر می‌کند، `loadAssets` اسپرایت‌ها را بارگذاری می‌کند و `handleTap` لمس‌ها را دریافت می‌کند. |
| `GameState` | در جابه‌جایی بین صحنه‌ها باقی می‌ماند (امتیاز، قفل‌گشایی‌ها). |
| `runGame` | پوستهٔ Flutter را راه‌اندازی می‌کند. |

با `World`، `spawn` و `componentsOf` آشنا نیستید؟ [راهنمای ECS](concepts/ecs.md) را بخوانید.

## ۴. ادامهٔ مسیر

| گام بعدی | چرا |
|---|---|
| [آموزش‌ها](tutorials/README.md) | یک بازی پلتفرمر، استراتژی یا بازی عامل‌محور بسازید. |
| [آموزش ۶ · API عامل](tutorials/06-agent-api.md) | MCP / REST / CLI: ساخت ← باز کردن ← ویرایش ← اعتبارسنجی ← بازگشت (undo). |
| [مرجع عملیات](reference/operations.md) | همهٔ عملیات (یکسان روی MCP، REST، JSON-RPC، CLI). |
| [برگهٔ تقلب (Cheat sheet)](reference/cheatsheet.md) | پرکاربردترین فراخوانی‌ها، در یک صفحه. |
| [پرسش‌های متداول](faq.md) | اگر چیزی کار نکرد. |

## دستورهای روزمره

```bash
zarvan upgrade --ref main                     # جلو بردن نسخهٔ پین‌شدهٔ موتور
zarvan lint assets/levels/main.level.json     # اعتبارسنجی یک مرحله (با --playable برای بررسی قابل‌بازی بودن)
zarvan idle validate assets/idle_game.json    # بررسی تعریف بازی idle
zarvan strategy simulate-turns assets/levels/skirmish.level.json --turns 4
zarvan project problems --json               # از داخل پروژهٔ بازی شما
zarvan pack-assets --input art --output-image assets/packed/atlas.png
```

برای MCP/REST، [مرجع CLI](reference/cli.md) و [انتقال‌ها (transports)](reference/transports.md) را ببینید.

مستندات منتشرشده (وقتی `engine.docs` پوشهٔ محلی `docs/` ندارد):
<https://meetarash.ir/zarvan/> (`engine.capabilities` ← `docsUrl`).

## چرا وابستگی git؟ {#why-a-git-dependency}

بسته‌ها هنوز روی pub.dev نیستند (پیش از نسخهٔ ۱.۰). یک پروژهٔ ساخته‌شده از طریق یک **وابستگی git خودارجاع** — همان نشانی مخزن و `ref` یکسان برای هر کدام — به `zarvan_core`، `zarvan_flutter` و `zarvan_gameplay` وابسته است، نه از طریق مسیرهای محلی `path:`. بستهٔ Gameplay کتابخانه‌های پلتفرمر، استراتژی، Idle، آزمون و دستاورد را کنار هم ارائه می‌دهد. ابزار Pub یک کامیت حل‌شده و `ref: main` مصرف‌کننده را به‌عنوان دو توصیف متفاوت از یک بسته در نظر می‌گیرد و در صورت ترکیب شدن آن‌ها از حل وابستگی سر باز می‌زند؛ شکل خودارجاع از این مشکل جلوگیری می‌کند. این موارد را به‌صورت دستی به `path:` تغییر ندهید؛ از `zarvan upgrade` استفاده کنید.
جزئیات بیشتر: بخش «Non-obvious constraints» در [CLAUDE.md](https://github.com/arashrasoulzadeh/zarvan/blob/main/CLAUDE.md).

## کار روی خود موتور

```bash
git clone https://github.com/arashrasoulzadeh/zarvan.git
cd zarvan
(cd packages/zarvan_core && dart test)
(cd packages/zarvan_flutter && flutter test)
```

[CONTRIBUTING](https://github.com/arashrasoulzadeh/zarvan/blob/main/CONTRIBUTING.md) را ببینید.
