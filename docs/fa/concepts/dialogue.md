---
title: گفتگو
description: مدل گراف گره‌ها (DialogueGraph)، اجراکنندهٔ گفتگو (DialogueRunner)، بومی‌سازی، جلوهٔ تایپ‌رایتری و ویرایش بصری گفتگو در زروان.
---

# گفتگو

یک گفتگو **گرافی از گره‌ها** (`DialogueGraph`) است که توسط یک `DialogueRunner` اجرا می‌شود؛ این اجراکننده موقعیت فعلی بازیکن، انتخاب‌های در دسترس و نمایش تدریجی متن (typewriter) را ردیابی می‌کند. گراف به‌صورت JSON ساده است و بنابراین به‌عنوان داده نگاشته می‌شود — به‌صورت دستی، توسط یک عامل، یا در [ویرایشگر گراف استودیو](../studio/user-guide.md#graphs).

تمام کدهای زیر توسط تست `packages/zarvan_core/test/doc_examples_dialogue_test.dart` اجرا و بررسی می‌شوند.

## گراف

```dart
final graph = DialogueGraph.fromJson({
  'startNodeId': 'greet',
  'nodes': {
    'greet': {
      'id': 'greet',
      'textKey': 'shop.greet',
      'speaker': 'Shopkeeper',
      'choices': [
        {'textKey': 'shop.buy', 'onSelectEvent': 'bought_potion', 'nextNodeId': 'sold'},
        {
          'textKey': 'shop.vip',
          'conditionEventFlag': 'is_vip',
          'onSelectEvent': 'vip_order',
          'nextNodeId': 'sold',
        },
        {'textKey': 'shop.leave', 'onSelectEvent': 'left_shop'},   // بدون nextNodeId: پایان گفتگو
      ],
    },
    'sold': {'id': 'sold', 'textKey': 'shop.sold', 'choices': []},
  },
});
```

- متن هرگز مستقیماً داخل گره نوشته نمی‌شود. هر گره یک `textKey` دارد که از یک **`StringTable`** (`{key: {locale: text}}`) خوانده می‌شود؛ بنابراین همان گراف برای همهٔ زبان‌ها کار می‌کند.
- هر انتخابی که `nextNodeId` نداشته باشد، **گفتگو را به پایان می‌رساند**.
- فیلدهای اختیاری گره: `speaker`، `portrait` (یا `portraitAtlasId` + `portraitRegion`)، `audioKey` / `localizedAudioKeys`، `typewriterDuration`، `skippable`، `autoAdvance`، `onShowEvent`.
- فیلدهای اختیاری انتخاب که در صورت برقرار نبودن شرط، انتخاب را مخفی می‌کنند: `conditionEventFlag` (یک پرچم در `GameState`)، `conditionInventory`، `conditionExpression`.

## اجرای گفتگو

```dart
final strings = StringTable({
  'shop.greet': {'en': 'Welcome, {name}!'},
  'shop.buy': {'en': 'Buy a potion'},
  // ...
});

final runner = DialogueRunner(
  graph: graph,
  stringTable: strings,
  onNodeShown: (node) => print('now showing ${node.id}'),
  onEnded: () => print('done'),
);

final view = WorldView(world);
runner.currentText(view);            // "Welcome, Mira!"
runner.availableChoices(view);       // فقط انتخاب‌هایی که شرطشان برقرار است
runner.advance(world, 0);            // انتخابِ اولین گزینهٔ *در دسترس*
```

- جای‌نگهدارهای `{name}` از پرچم‌های **`GameState`** جهان پر می‌شوند، بنابراین یک گفتگو می‌تواند بازیکن را با نامی که بازی قبلاً ذخیره کرده است خطاب کند.
- متد `advance(world, index)` اندیس را در فهرست `availableChoices` می‌گیرد، نه در فهرست کامل گره؛ بنابراین یک انتخاب مخفی هرگز ترتیب چیزی را که بازیکن فشار داده جابه‌جا نمی‌کند.
- انتخاب کردن یک گزینه، رویداد `onSelectEvent` آن را روی `world.events` منتشر می‌کند (در صورت نوشتن رشته، به شکل یک `String`)، تا منطق بازی بدون آنکه گفتگو از آن باخبر باشد واکنش نشان دهد: `world.events.on<String>((e) { if (e == 'bought_potion') ... })`. مانند هر رویداد دیگری، این رویداد در تخلیهٔ (flush) بعدی — یعنی در پایان `world.step` — تحویل داده می‌شود.

## جلوهٔ تایپ‌رایتری و رد کردن

گره‌ای که `typewriterDuration > 0` داشته باشد، متن خود را در طول آن مدت‌زمان به‌تدریج آشکار می‌کند. در هر فریم `updateTypewriter(dt, view)` را صدا بزنید و `visibleText(view)` را رسم کنید. فراخوانی `skip(view)` ابتدا آشکارسازی متن را کامل می‌کند و در فراخوانی بعدی، گره‌ای را که هیچ انتخابی ندارد به پایان می‌رساند.

!!! warning "autoAdvance"
    ویژگی `autoAdvance` یک گرهٔ *بدون انتخاب* را پس از `autoAdvanceDelay` با استفاده از یک زمان‌سنج بلادرنگ (real-time) به پایان می‌رساند، نه ساعت شبیه‌سازی؛ بنابراین از مکث‌ها (pause) یا گام زمانی ثابت تبعیت نمی‌کند. اگر این موضوع برایتان مهم است، پایان گفتگو را از طریق سیستم‌های خودتان هدایت کنید.

## ذخیره‌سازی

متد `runner.toJson()` گرهٔ فعلی و وضعیت تایپ‌رایتری را ثبت می‌کند؛ `DialogueRunner.fromJson(json, graph, strings)` آن را از سر می‌گیرد. خود گراف به‌صورت داده است و آن را از فایلش دوباره بارگذاری می‌کنید.

## رسم آن

در یک بازی Flutter، کلاس `DialogueBoxScene` (در `zarvan_flutter`) یک صحنهٔ هم‌پوشان (overlay) انتزاعی است که متن فعلی و انتخاب‌های یک اجراکننده را به‌صورت دکمه‌های چیده‌شده روی هم رندر می‌کند. از آن ارث‌بری کنید تا اجراکننده را تأمین کرده و به انتخاب‌ها واکنش نشان دهید، سپس آن را با `SceneController.pushOverlay` در پشته قرار دهید.

## از گراف‌های بصری استودیو

استودیو گفتگو را به‌صورت یک گراف گره (گره‌های `say` و `choice`) ویرایش می‌کند. تابع `compileDialogueGraph` چنین `Graph`ای را به `DialogueGraph` بالا تبدیل می‌کند و در صورت مواجهه با مورد پشتیبانی‌نشده، به‌جای نادیده گرفتن بی‌صدا، خطای `DialogueCompileError` پرتاب می‌کند. درخت‌های رفتار و ماشین‌های حالت نیز از همین بوم با کامپایلرهای مخصوص به خود استفاده می‌کنند؛ [محتوا به‌مثابه داده](content-as-data.md) را ببینید.
