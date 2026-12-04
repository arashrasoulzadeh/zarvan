---
title: تنظیمات و گزینه‌های دسترس‌پذیری
description: مدل دادهٔ PlayerOptions، مدیریت ذخیره‌سازی با PlayerOptionsManager، ساخت منوی تنظیمات با SettingsMenuScene و آنچه موتور به‌صورت خودکار اعمال می‌کند.
---

# تنظیمات و گزینه‌های دسترس‌پذیری

کلاس `PlayerOptions` مدل دادهٔ تنظیمات بازیکن است؛ `PlayerOptionsManager` آن‌ها را بارگذاری، تغییر، ذخیره و اعلان می‌کند؛ `SettingsMenuScene` یک منوی متصل به آن‌ها ترسیم می‌کند. **موتور این گزینه‌ها را ذخیره و نمایش می‌دهد. اعمال آن‌ها روی بازی بر عهدهٔ کد شماست** — ببینید: [آنچه موتور اعمال می‌کند](#what-the-engine-applies).

نمونه‌ها توسط `packages/zarvan_core/test/doc_examples_player_options_test.dart` و `packages/zarvan_flutter/test/doc_examples_settings_test.dart` اجرا می‌شوند.

## گزینه‌ها

| گروه | فیلدها |
|---|---|
| صدا | `masterVolume`، `musicVolume`، `sfxVolume` (بازهٔ ۰ تا ۱) |
| کنترل‌ها | `controlScheme`، `keyboardBindings`، `gamepadBindings`، `touchBindings` (کنش ← کلید/دکمه) |
| دسترس‌پذیری | `textScale` (۰٫۵ تا ۳)، `highContrast`، `colorblindMode` (`none`، `protanopia`، `deuteranopia`، `tritanopia`)، `reduceMotion`، `screenShakeIntensity` (۰ تا ۱)، `dialogueSpeed` |
| سایر | `locale`، `showFpsOverlay` و یک نقشهٔ آزاد `custom` برای کلیدهای اختصاصی شما |

همه‌چیز مقدار پیش‌فرض دارد و `PlayerOptions.fromJson` هر چیزی را که در فایل ذخیره‌شده نباشد پر می‌کند، بنابراین افزودن یک گزینه در نسخه‌های بعدی هرگز فایل ذخیرهٔ قدیمی را نمی‌شکند.

## بارگذاری، تغییر، ذخیره و شنود

```dart
final storage = InMemoryPlayerOptionsStorage();           // برای تست‌ها؛ بخش ماندگاری را ببینید
final options = PlayerOptionsManager(storage);
options.addListener((o) => audio.setMasterVolume(o.masterVolume));

await options.load();                                     // اگر چیزی ذخیره نشده باشد مقادیر پیش‌فرض

await options.setOption('masterVolume', 0.4);             // یک مقدار
await options.update((o) => o.copyWith(reduceMotion: true, textScale: 1.5));   // چند مقدار
await options.setOption('difficulty', 'hard');            // کلید ناشناخته ← options.custom
options.getOption('masterVolume');                        // 0.4
```

- هر تغییر **محدود (clamp)** می‌شود (سطوح صدا به ۰..۱، `textScale` به ۰٫۵..۳، لرزش به ۰..۱)، در حافظهٔ ماندگار ذخیره شده و سپس به شنوندگان ارسال می‌شود.
- متد `load()` نیز اعلان ارسال می‌کند، بنابراین رابط کاربری ساخته‌شده از گزینه‌ها از یک نقطه مقداردهی اولیه می‌شود.
- مدیر را در جایی با طول عمر بالا (مانند `Game` خودتان) نگه دارید، نه درون یک صحنه.

## ماندگاری (Persistence)

حافظهٔ ذخیره‌سازی یک رابط (`PlayerOptionsStorage`: `load`، `save`، `clear`) است. بستهٔ `zarvan_flutter` پیاده‌سازی `SharedPreferencesPlayerOptionsStorage` را ارائه می‌دهد و `createPlayerOptionsManager()` یک مدیر روی آن می‌سازد و بارگذاری‌اش می‌کند:

```dart
final options = await createPlayerOptionsManager();       // در همهٔ پلتفرم‌ها بین اجراها باقی می‌ماند
```

مقدار ذخیره‌شدهٔ ناخوانا به‌جای کرش کردن، به‌عنوان «چیزی ذخیره نشده» در نظر گرفته می‌شود.

## منوی تنظیمات

از `SettingsMenuScene` ارث‌بری کنید، مدیر را به آن بدهید و ویجت‌ها را فهرست کنید؛ هر ویجت به یک کلید گزینه متصل می‌شود و از طریق مدیر بازنویسی می‌کند. نوع‌ها: toggle، slider، dropdown، list، key binding و section header.

```dart
class MySettings extends SettingsMenuScene {
  @override
  String? get title => 'Settings';

  @override
  List<SettingsWidgetSpec> get widgets => const [
        SettingsSliderSpec(id: 'vol', label: 'Volume', optionKey: 'masterVolume', min: 0, max: 1),
        SettingsToggleSpec(id: 'motion', label: 'Reduce motion', optionKey: 'reduceMotion'),
      ];

  @override
  void onValueChanged(String key, dynamic value) {
    // فوراً اعمال کنید؛ مثلاً audio.setMasterVolume(value) وقتی key == 'masterVolume'.
  }
}

scenes.pushSettingsMenu(MySettings()..optionsManager = options);   // به‌صورت همپوشان (overlay)
```

منوی `AccessibilitySettingsMenu` به‌صورت آماده شامل کنتراست بالا، حالت کوررنگی، کاهش حرکت، اندازهٔ متن و شدت لرزش است.

## آنچه موتور اعمال می‌کند {#what-the-engine-applies}

هنگام انتشار یک منوی دسترس‌پذیری دربارهٔ این موضوع شفاف باشید:

- **لرزش دوربین کلید دارد:** ویژگی `Camera.shakeIntensity` در هر لرزش ضرب می‌شود (`0` بدون لرزش، `1` مطابق مقدار تعریف‌شده). یک بار متصلش کنید: `options.addListener((o) => camera.shakeIntensity = o.screenShakeIntensity);`. موتور خودش `PlayerOptions` را نمی‌خواند.
- **مواردی که موتور اعمال نمی‌کند:** سطوح صدا، `textScale`، `highContrast`، `reduceMotion` و `dialogueSpeed`. این‌ها مقادیری هستند که سیستم‌های *شما* باید رعایت کنند (وقتی `reduceMotion` روشن است انیمیشن‌های خودتان را رد کنید، متن رابط کاربری خودتان را مقیاس دهید و موارد مشابه).
- **`colorblindMode`:** ویژگی `Game.colorblindMode` را override کنید (الگوها از `PlayerOptions` می‌خوانند) تا `GameRunner` آن را در هر فریم به فیلتر ماتریس رنگ `EngineView` بدهد.
- **`screenShakeIntensity`:** ویژگی `Game.screenShakeIntensity` را به همین شکل override کنید؛ `GameRunner` آن را روی دوربین صحنه اعمال می‌کند.
- ویژگی `showFpsOverlay` به‌عنوان یک فیلد در `GameConfig` کار می‌کند (در ساخت‌های debug)؛ گزینهٔ تنظیمات صرفاً کلید رو به بازیکن برای اتصال به آن است.

تنظیمی که بازیکن بتواند تغییرش دهد اما هیچ اثری نگذارد بدتر از نبودن آن تنظیم است؛ پس گزینه‌هایی را که نمایش می‌دهید سیم‌کشی کنید و بقیه را از منویتان کنار بگذارید.
