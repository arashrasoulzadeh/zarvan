---
title: گفت‌وگو با یک NPC
description: الگوی نزدیک‌شدن به شخصیت، آغاز گفت‌وگو با DialogueRunner و اعمال اثر انتخاب‌های بازیکن بر بازی.
---

# گفت‌وگو با یک NPC

به یک شخصیت نزدیک شوید، گفت‌وگو را آغاز کنید و بگذارید یک انتخاب وضعیت بازی را تغییر دهد. گراف گفت‌وگو و رشته‌های متنی از جنس [داده](../concepts/dialogue.md) هستند و این الگو چسب گیم‌پلی پیرامون آن‌هاست.

این الگو توسط `packages/zarvan_core/test/doc_examples_talk_to_npc_test.dart` اجرا و آزموده می‌شود.

## راه‌اندازی

```dart
final world = World(width: 400, height: 200);
registerCoreComponents(world);
world.spawnWith([GameState({'name': 'Mira'})]);

final player = world.spawnAt(0, 0);
world.setName(player, 'player');
final elder = world.spawnAt(20, 0);
world.setName(elder, 'elder');

final graph = DialogueGraph.fromJson({
  'startNodeId': 'greet',
  'nodes': {
    'greet': {
      'id': 'greet',
      'textKey': 'elder.greet',
      'choices': [
        {'textKey': 'elder.accept', 'onSelectEvent': 'quest_accepted', 'nextNodeId': 'thanks'},
        {'textKey': 'elder.decline', 'onSelectEvent': 'quest_declined'},  // no nextNodeId: ends
      ],
    },
    'thanks': {'id': 'thanks', 'textKey': 'elder.thanks', 'choices': []},
  },
});
var talking = false;
final runner = DialogueRunner(
  graph: graph,
  onEnded: () => talking = false,
  stringTable: StringTable({
    'elder.greet': {'en': 'Will you help us, {name}?'},
    'elder.accept': {'en': 'Gladly'},
    'elder.decline': {'en': 'Not now'},
    'elder.thanks': {'en': 'Bless you.'},
  }),
);
```

## آغاز گفت‌وگو هنگام نزدیک‌بودن بازیکن

```dart
world.addSystemFn('talk', (world, dt) {
  if (talking) return;                         // already talking
  final me = world.getComponent<Position>(world.find('player')!)!;
  final near = world.findNear(me.x, me.y, 32, exclude: world.find('player'));
  if (near.contains(world.find('elder'))) {
    runner.reset();
    talking = true;
  }
});
```

`world.find` موجودیت‌ها را بر اساس `name` که در بالا تنظیم شد (یا از روی کلید `name` در مرحله) پیدا می‌کند. `reset()` گفت‌وگو را از `startNodeId` آغاز می‌کند.

## اثرگذاری انتخاب بر بازی

```dart
var questActive = false;
world.events.on<String>((event) {
  if (event == 'quest_accepted') questActive = true;
});

// In your UI, when the player presses choice N of `availableChoices`:
runner.advance(world, 0);
```

رویداد در فلاش (flush) بعدی (پایان `world.step`) تحویل داده می‌شود؛ بنابراین کد بازی بدون اینکه سیستم دیالوگ از وجود آن باخبر باشد، واکنش نشان می‌دهد.

## نکات مهم

- `advance` یک اندیس درون `availableChoices` دریافت می‌کند، نه فهرست کامل گره را.
- هر انتخاب به یک `onSelectEvent` نیاز دارد (موتور وجود آن را الزامی می‌داند)، حتی اگر هیچ شنونده‌ای به آن گوش ندهد. گفت‌وگویی که انتخاب برگزیدهٔ آن فاقد `nextNodeId` باشد به پایان می‌رسد و `onEnded` فراخوانی می‌شود؛ پاک‌کردن مقدار `talking` در این نقطه همان چیزی است که به سیستم مجاورت اجازه می‌دهد گفت‌وگو را دوباره آغاز کند.
- متن‌های بلند را همواره در `StringTable` قرار دهید و نه درون گره، تا یک گراف بتواند همهٔ زبان‌ها را پوشش دهد.
