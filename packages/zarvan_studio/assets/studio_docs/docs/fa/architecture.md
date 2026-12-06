# معماری

بسته‌ها چگونه کنار هم قرار می‌گیرند و در هر فریم چه می‌گذرد.

## گراف وابستگی

وابستگی‌ها بدون چرخه‌اند. نمودار مسیرهای اصلی را نشان می‌دهد، نه همه‌ی وابستگی‌های مستقیم. برای جزئیات به [بسته‌ها](packages.md) و فایل‌های `pubspec.yaml` مراجعه کنید.

```mermaid
flowchart LR
    core[zarvan_core] --> physics[zarvan_physics]
    core --> rendering[zarvan_rendering]
    physics --> rendering
    core --> flutter[zarvan_flutter]
    physics --> flutter
    rendering --> flutter
    core --> gameplay[zarvan_gameplay]
    physics --> gameplay
    rendering --> gameplay
    flutter --> gameplay
    core --> tools[zarvan_tools]
    physics --> tools
    core --> studio[zarvan_studio]
    flutter --> studio
    gameplay --> studio
    ads[zarvan_ads]
    analytics[zarvan_analytics]
```

قاعده: **داده‌ی عمومی ژانر در `zarvan_core` می‌ماند حتی اگر فقط یک ژانر امروز از آن استفاده کند؛ فقط منطق مخصوص ژانر به راست می‌رود.**

## یک فریم

1. نمای Flutter مقدار `world.step(dt)` را صدا می‌زند (یک بار یا چند بار با گام ثابت).
2. هر system به ترتیب فاز و سپس ترتیب ثبت اجرا می‌شود و ممکن است رخداد (event) بفرستد.
3. رخدادها یک بار در هر گام، بعد از همه‌ی systemها، تحویل داده می‌شوند (flush).
4. رندر انجام می‌شود.

- systemها هرگز یکدیگر را صدا نمی‌زنند؛ فقط از طریق componentها و رخدادها ارتباط دارند.
- با `EngineView.fixedTimestepSeconds` (معمولاً `1 / 60`) شبیه‌سازی از نرخ نمایش جدا می‌شود ؛ برای رفتار قطعی، ورودی‌ها، ترتیب سیستم‌ها و seed نیز باید یکسان باشند.

## صحنه و وضعیت

هر `Scene` یک `World` تازه دارد. با عوض‌شدن صحنه، جهان دور ریخته می‌شود؛ هرچه باید بماند (امتیاز، قفل‌ها) در `GameState` نگه‌داری می‌شود.

## کجا چه چیزی را بگذارم؟

| نیاز | جای آن |
|---|---|
| نوع تازه‌ای از داده روی موجودیت‌ها | یک کلاس component و ثبت آن |
| قانونی که هر گام اجرا شود | یک `System` |
| واکنش به یک اتفاق | handler روی `world.events` |
| تصمیم AI یا LLM | `Behavior` (بی‌درنگ) یا `TurnAI` (نوبتی) |
| محتوای طراح یا عامل | JSON با `Level.loadInto` |

مرجع کامل (انگلیسی): [Architecture](../concepts/architecture.md)
