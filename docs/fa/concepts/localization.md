---
title: بومی‌سازی (Localization)
description: مدیریت متون چندزبانه، متغیرهای قالب، جهت متن راست‌به‌چپ (RTL)، فرم‌های جمع و بارگذاری ترجمه‌ها با LocalizationManager و LocalizationFlutter.
---

# بومی‌سازی (Localization)

کلاس `LocalizationManager` (در `zarvan_core`) متن‌های بازی شما را به همهٔ زبان‌ها نگه می‌دارد و متن مناسب را برای محلی‌سازی (locale) فعال برمی‌گرداند. این کلاس یک singleton است، بنابراین هر بخشی از کد — یک سیستم، یک کادر گفتگو یا یک منو — می‌تواند بدون نیاز به دریافت مدیر، متن را بازیابی کند.

همهٔ موارد زیر توسط `packages/zarvan_core/test/doc_examples_localization_test.dart` اجرا می‌شوند.

## رشته‌ها

رشته‌ها در قالب JSON و با کلیدی به انتخاب شما تعریف می‌شوند، با یک ورودی به‌ازای هر زبان:

```dart
final i18n = LocalizationManager.instance;

await i18n.loadFromJson('''
{
  "menu.start": { "translations": { "en": "Start", "fr": "Commencer", "ar": "ابدأ" } },
  "hud.score":  { "translations": { "en": "Score: {points}", "fr": "Score : {points}" } },
  "hud.only_en": { "translations": { "en": "English only" } }
}
''');

'menu.start'.tr();                 // "Start"
i18n.setLocale('fr');
'menu.start'.tr();                 // "Commencer"
'hud.score'.tr({'points': 120});   // "Score : 120"
```

- عبارت `'key'.tr([args])` میان‌بری برای `LocalizationManager.instance.tr(key, args: args)` است. جای‌نگهدارهای `{name}` از `args` جایگزین می‌شوند.
- رشته‌ای که در زبان فعال ترجمه‌ای نداشته باشد به انگلیسی برمی‌گردد (زبان جایگزین را با `setFallbackLocale` تغییر دهید)؛ کلیدی که اصلاً وجود نداشته باشد خودِ کلید را برمی‌گرداند تا رشتهٔ گمشده به‌جای کرش کردن، روی صفحه دیده شود.
- متد `loadFromDirectory(path)` همهٔ فایل‌های `*.json` یک پوشه را بارگذاری می‌کند (در وب کار نمی‌کند: از `dart:io` استفاده می‌کند). در وب از `loadFromJson` همراه با `rootBundle.loadString(...)` استفاده کنید.

!!! note "قالب‌ها"
    JSON تنها قالب فایل پشتیبانی‌شده است. CSV و ARB پیاده‌سازی نشده‌اند؛ در فرایند ساخت خود آن‌ها را به این ساختار JSON تبدیل کنید.

## تغییر زبان

متد `setLocale('fr')` زبان فعال را تغییر می‌دهد و `onLocaleChanged` را (در صورت تنظیم) صدا می‌زند — اما فقط زمانی که locale واقعاً تغییر کند، بنابراین فراخوانی آن در هر فریم بی‌خطر است. هنگام فراخوانی این callback رشته‌های خود را دوباره بخوانید؛ مدیر به‌صورت خودکار متن‌هایی را که از قبل روی صفحه هستند به‌روز نمی‌کند.

```dart
i18n.onLocaleChanged = (code) => rebuildMenus();
```

در یک بازی Flutter، کلاس `LocalizationFlutter` (در `zarvan_flutter`) همین مدیر را پوشش می‌دهد و `initialize(supportedLocales: ..., initialLocale: ...)`، `textDirection`، `rtlAwareAlign` و `localeTextStyle` (که فونت اختصاصی هر زبان را اعمال می‌کند) را اضافه می‌کند.

یک فایل JSON ترجمه را از طریق خط لولهٔ بارگذاری، پیش از ساخت رابط کاربری صحنه بارگذاری کنید:

```dart
@override
List<GameLoadStep> loadingSteps(Scene scene) => [
  LocalizationFlutter.loadStep(
    id: 'translations',
    assetPath: 'assets/i18n.json',
    supportedLocales: const ['en', 'fa'],
    initialLocale: 'fa',
  ),
];
```

این گام از `Scene.assetBundle` فعال می‌خواند، بنابراین ترجمه‌های بسته‌بندی‌شده (packed) نیز کار می‌کنند. فایل‌های ترجمه یک بار به‌ازای هر بازی و مسیر دارایی کش (cache) می‌شوند؛ انتخاب زبانی دیگر در ادامه همچنان از رشته‌های ازپیش‌بارگذاری‌شده استفاده می‌کند. خواندن ناموفق از کش حذف می‌شود تا بارگذاری بعدی بتواند دوباره تلاش کند.

## راست‌به‌چپ (Right to left)

کلاس `LocaleInfo.common` حدود ۳۲ زبان را به همراه نام بومی و راست‌به‌چپ بودن آن‌ها (عربی، عبری، فارسی) می‌شناسد. ویژگی `i18n.isRTL` وضعیت زبان فعال را بازتاب می‌دهد. موتور چیدمان صفحه را به‌جای شما آینه نمی‌کند: از `isRTL` / `LocalizationFlutter.textDirection` در کد رابط کاربری که متن را چیدمان می‌کند استفاده کنید.

## جمع‌ها (Plurals)

برای یک رشته، `pluralForms` را به‌ازای هر زبان و با کلید **تعداد دقیق** تعریف کنید:

```dart
await i18n.addResource(LocalizedString(
  key: 'items',
  translations: {'en': 'items'},
  pluralForms: {
    'en': {0: 'No items', 1: 'One item', 5: '{count} items'},
  },
));

i18n.trPlural('items', 1);                         // "One item"
i18n.trPlural('items', 5, args: {'count': 5});     // "5 items"
i18n.trPlural('items', 3);                         // "No items"  (اولین فرم فهرست‌شده)
```

هیچ قاعدهٔ جمع CLDR (مثل few/many/other) وجود ندارد: عددی که فرم مخصوص خود را نداشته باشد، اولین فرم موجود در نقشه را می‌گیرد؛ بنابراین هر تعداد موردنیازتان را فهرست کنید یا فرم عمومی خود را در ابتدا بگذارید. در JSON کلیدهای تعداد به‌صورت رشته هستند (`"pluralForms": {"en": {"1": "One item"}}`).

## در استودیو

استودیو از همین مدیر برای متن رابط کاربری خود استفاده می‌کند — ببینید: [راهنمای کاربر](../studio/user-guide.md#settings).
