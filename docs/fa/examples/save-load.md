---
title: "الگو: ذخیره و بارگذاری وضعیت بازی"
description: ذخیره‌سازی و بازیابی اسنپ‌شات کامل جهان و GameState با SaveGame، گام بازیابی هنگام راه‌اندازی، مهاجرت اسکیما و مدیریت اسلات‌ها.
---

# الگو: ذخیره و بارگذاری وضعیت بازی

`SaveGame` یک اسنپ‌شات کامل از جهان و به‌صورت اختیاری نقشهٔ `GameState` را از طریق `SharedPreferences`، زیر یک اسلات نام‌گذاری‌شده و همراه با نسخه‌بندی اسکیما ماندگار می‌کند.

## ذخیره

```dart
await SaveGame.save(
  world,
  slot: 'default',
  version: 1,
  gameState: state,
);
```

این فراخوانی خروجی `world.toJson()` و در صورت وجود، `gameState.toJson()` را در پوشش ذخیره (save envelope) قرار می‌دهد و به‌صورت یک رشتهٔ JSON می‌نویسد. فراخوانی‌های قبلی بدون `gameState` همچنان معتبرند.

## بارگذاری

```dart
final loaded = await SaveGame.load(
  world,
  slot: 'default',
  version: 1,
  gameState: state,
);
if (!loaded) {
  // no save exists for this slot — start a fresh game
}
```

برای بازیابی خودکار هنگام راه‌اندازی، `SaveGame.restoreStep` را در `Game.loadingSteps` ثبت کنید. این گام، وضعیت را پیش از اجرای `Scene.populate` در جهان تازهٔ صحنه (scene) بازیابی می‌کند؛ ویژگی `Scene.isRestoringFromSave` به صحنه اجازه می‌دهد سیستم‌هایش را دوباره ثبت کند و در عین حال از ساخت مجدد موجودیت‌هایی که از پیش در اسنپ‌شات وجود دارند صرف‌نظر کند.

```dart
@override
List<GameLoadStep> loadingSteps(Scene scene) => [
  SaveGame.restoreStep(id: 'restore-save'),
];

@override
Future<void> populate(World world, SceneController scenes, GameState state) async {
  installGameSystems(world);
  if (!isRestoringFromSave) {
    spawnStartingEntities(world);
  }
}
```

گام بازیابی هنگامی که اسلات خالی باشد به‌طور عادی برمی‌گردد؛ بنابراین یک بازی جدید مسیر معمول `populate` را طی می‌کند. این گام جهانِ صحنهٔ انتخاب‌شده را بازیابی می‌کند؛ بازی‌هایی که چند صحنه دارند باید پیش از اجرای این گام، صحنهٔ متناسب با فایل ذخیره را انتخاب کنند (هویت صحنه وابسته به بازی است و در حال حاضر توسط `SaveGame` ذخیره نمی‌شود).

برای بارگذاری‌های مستقیم و دستی، `SaveGame.load` همچنان `Level.loadInto(world, worldJson)` را فراخوانی می‌کند؛ بنابراین یک جهان تازه با مؤلفه‌های ثبت‌شده و بدون موجودیتِ از پیش موجود به آن بدهید.

## مهاجرت اسکیما

اگر پس از انتشار یک قالب ذخیره، مقدار `version` را افزایش دادید، به‌جای اینکه اجازه دهید `SaveVersionException` پرتاب شود، یک تابع `migrate` بدهید تا JSON ذخیرهٔ قدیمی را به نسخهٔ جدید تبدیل کند:

```dart
final loaded = await SaveGame.load(
  world,
  version: 2,
  migrate: (savedWorldJson, savedVersion) {
    if (savedVersion == 1) {
      // e.g. add a field new components expect that v1 saves don't have
    }
    return savedWorldJson;
  },
);
```

حذف `migrate` در شرایطی که `savedVersion != version` است، به‌جای بارگذاری بی‌صدای داده‌های ناسازگار، خطای `SaveVersionException(savedVersion, version)` پرتاب می‌کند.

## اسلات‌ها

```dart
await SaveGame.hasSave(slot: 'slot2');       // bool
await SaveGame.deleteSave(slot: 'slot2');
final slots = await SaveGame.listSlots();    // List<String>
```

`SaveSlotMenuScene` (در `zarvan_flutter`) یک صحنهٔ رابط کاربری آماده برای منوی چنداسلاتی ذخیره و بارگذاری بر پایهٔ همین API است — فایل `packages/zarvan_flutter/README.md` را ببینید.
