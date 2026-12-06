---
title: "آموزش‌ها"
description: "راهنماهای گام‌به‌گام و خطی زروان (ZARVAN) در سبک‌های پلتفرمر، استراتژی نوبتی، Idle، آزمون، چندنفره و گردش کار عامل هوش مصنوعی."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">راهنماهای خطی · خروجی قابل اجرا</p>

# آموزش‌ها

نُه راهنمای گام‌به‌گام و خطی که هر یک به یک بازی قابل اجرا، شبیه‌سازی بدون رابط گرافیکی (headless) یا گردش کار تأییدشدهٔ عامل بر پایهٔ APIهای عمومی بسته‌های ZARVAN ختم می‌شوند.
</div>

## مسیرهای یادگیری

**تازه با موتور آشنا شده‌اید؟** ابتدا [شروع سریع](../getting-started.md) را برای نصب `zarvan_tools` و بررسی Flutter (`Dart ^3.9.0`) انجام دهید و سپس مسیر متناسب با بازی یا ابزار خود را انتخاب کنید. اگر می‌خواهید یک عامل هوش مصنوعی، ربات یا مدل زبانی بزرگ (LLM) بازی شما را بازی یا آزمایش کند، آموزش ۳ را دنبال کنید.

| شماره | سبک / تمرکز | آموزش | بسته‌های استفاده‌شده | آنچه می‌سازید | پیش‌نیازها | زمان |
|---|---|---|---|---|---|---|
| 1 | پلتفرمر | [یک پلتفرمر کوچک](01-hello-world.md) | `zarvan_core`، `zarvan_flutter`، `zarvan_gameplay` | بازیکن، زمین صلب، دشمن گشت‌زن، سکه، نوار سلامتی | [شروع سریع](../getting-started.md) | ~۳۰ دقیقه |
| 2 | استراتژی نوبتی | [استراتژی نوبتی](02-turn-based-strategy.md) | `zarvan_core`، `zarvan_flutter`، `zarvan_gameplay` | نبرد ۸×۸ روی شبکه در برابر `AggressiveAI`، هزینهٔ زمین، مه‌جنگ و رویداد پیروزی | [شروع سریع](../getting-started.md) | ~۳۰ دقیقه |
| 3 | بازی عامل‌محور | [یک بازی عامل‌محور](03-agent-driven-game.md) | `zarvan_core`، `zarvan_gameplay` | عامل صرفاً مبتنی بر JSON که `FogOfWar` و وضعیت جهان را می‌خواند، فرمان ارسال می‌کند و AI داخلی را می‌برد | [مفاهیم استراتژی نوبتی](../concepts/turn-based-strategy.md)، آموزش ۲ | ~۲۰ دقیقه |
| 4 | چندنفره | [چندنفره (Multiplayer)](04-multiplayer.md) | `zarvan_core` | میزبان مرجع به زبان Dart خالص و دو کلاینت WebSocket، هرکدام در تیم خودشان | [آموزش ۲](02-turn-based-strategy.md)، [مفاهیم شبکه](../concepts/networking.md) | ~۲۵ دقیقه |
| 5 | Idle / افزایشی | [یک بازی Idle](05-idle-game.md) | `zarvan_core`، `zarvan_gameplay`، `zarvan_tools` | اقتصاد داده‌محور در `assets/idle_game.json`، اعتبارسنجی CLI و شبیه‌سازی تعادل | [شروع سریع](../getting-started.md) | ~۳۰ دقیقه |
| 6 | API عامل و ابزار | [هدایت موتور از طریق یک عامل](06-agent-api.md) | `zarvan_tools` | راه‌اندازی عملیات MCP / REST / CLI، ساخت و lint یک مرحله و بازگردانی (undo) تمیز | [شروع سریع](../getting-started.md) | ~۱۵ دقیقه |
| 7 | اکشن از نمای بالا | [یک بازی جمع‌آوری از نمای بالا](07-top-down-game.md) | `zarvan_core`، `zarvan_flutter` | حرکت چهارجهته و آیتم‌های برچسب‌دار بدون گرانش پلتفرمر | [شروع سریع](../getting-started.md) | ~۲۰ دقیقه |
| 8 | بانک پرسش headless | [ساخت و تست یک بانک پرسش](08-quiz-game.md) | `zarvan_core`، `zarvan_gameplay`، `zarvan_tools` | بانک پرسش قطعی، JSON دورها و شبیه‌سازی تعادل از طریق CLI | [شروع سریع](../getting-started.md) | ~۲۰ دقیقه |
| 9 | اپلیکیشن آزمون Flutter | [ساخت یک اپلیکیشن آزمون با Flutter](09-flutter-quiz-app.md) | `zarvan_core`، `zarvan_flutter`، `zarvan_gameplay` | اپلیکیشن عمودی کامل، صفحه‌های رندرشده با موتور و ذخیرهٔ پایدار پیشرفت | [آموزش ۸](08-quiz-game.md) | ~۳۰ دقیقه |

## راه‌اندازی سریع با CLI

ابزار `zarvan_tools` را یک بار نصب کنید و قالب آغازین متناسب با آموزش خود را بسازید:

```bash
dart pub global activate --source git \
  https://github.com/arashrasoulzadeh/zarvan.git \
  --git-path packages/zarvan_tools

zarvan create my_game                          # پلتفرمر (default_game)
zarvan create my_topdown --template topdown_game
zarvan create my_war --template strategy_game
zarvan create bakery --template idle_game

cd my_game
flutter run
```

!!! tip "بررسی قالب‌های تولیدشده بدون اجرای Flutter"
    هر چهار قالب از وابستگی‌های Git خودارجاعی (`ref: main`) استفاده می‌کنند. پیش از ویرایش `lib/main.dart` می‌توانید مراحل و اقتصاد را بدون رابط گرافیکی با `zarvan lint assets/levels/main.level.json --playable` یا `zarvan idle validate assets/idle_game.json` بررسی کنید.

## ترتیب پیشنهادی

```mermaid
flowchart LR
    GS["شروع سریع"] --> T1["۱ · پلتفرمر"]
    GS --> T2["۲ · استراتژی"]
    GS --> T5["۵ · بازی Idle"]
    GS --> T6["۶ · API عامل"]
    GS --> T7["۷ · نمای بالا"]
    GS --> T8["۸ · آزمون"]
    T8 --> T9["۹ · اپلیکیشن آزمون"]
    T2 --> T3["۳ · عامل‌محور"]
    T2 --> T4["۴ · چندنفره"]
    T1 -.-> T3
    T6 -.-> T1
    T6 -.-> T5
```

## گام‌های بعدی

- [مثال‌ها](../examples/README.md) — دستورالعمل‌های مستقل و قابل کپی برای گیم‌پلی، هوش مصنوعی، توسعهٔ ECS و ذخیره/بازپخش
- [راهنمای کاربری ZARVAN Studio](../studio/user-guide.md) — ویرایش بصری همان فایل‌های JSON مرحله و گراف در macOS، Windows و Linux
- [مرجع CLI](../reference/cli.md) — مرجع کامل دستورهای `zarvan` (`create`، `lint`، `pack-assets`، `build`، `studio`)
- [نمایشگاه زنده](../showcase.md) — اجرای دموهای زندهٔ Flutter Web و مقایسهٔ خروجی‌های موتور
