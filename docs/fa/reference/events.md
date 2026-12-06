---
title: مرجع رویدادها
description: فهرست کامل رویدادهای سیستم و جهان در بسته‌های موتور زروان (ZARVAN).
---

# مرجع رویدادها

رویدادها اشیای سادهٔ Dart هستند که از طریق `world.events` تحویل داده می‌شوند.

```dart
world.events.on<UnitDamagedEvent>((e) => print('${e.target} took ${e.amount}'));
world.events.emit(MyEvent());      // در صف قرار می‌گیرد؛ در پایان گام تحویل داده می‌شود
```

- تحویل رویدادها در فراخوانی پایانی `flush()` در `World.step`، پس از اجرای همهٔ سیستم‌ها انجام می‌شود.
- یک رسیدگی‌کننده (handler) می‌تواند رویدادهای بیشتری منتشر کند؛ این رویدادها در **همان** تخلیه تحویل داده می‌شوند (حداکثر تا ۲۰ دور، برای جلوگیری از چرخه‌های بی‌پایان رسیدگی‌کننده‌ها).
- رسیدگی‌کننده‌ها بر اساس نوع دقیق زمان اجرا کلیدگذاری می‌شوند — بنابراین به کلاس مشخص (concrete) اشتراک بگیرید.

## `zarvan_core` — عمومی

| رویداد | فیلدها | منتشرکننده |
|---|---|---|
| `CollisionEvent` | `a`، `b` | `CollisionSystem` |
| `TriggerEvent` | `triggerId`، `zone`، `other`، `data` | `installTriggerZones` |
| `TweenCompleteEvent` | `entity` | `TweenSystem` |
| `CinematicCompleteEvent` | — | `CinematicSystem` |
| `PlaySoundEvent` | `audioKey`، `volume` | `DialogueRunner`، گام سینمایی `PlaySoundStep`؛ پخش توسط `DialogueSfxSystem` |

## `zarvan_core` — نوبتی

| رویداد | فیلدها | منتشرکننده |
|---|---|---|
| `TurnStartedEvent` | `team`، `round` | `startTurnBasedGame`، `endTurn` |
| `TurnEndedEvent` | `team`، `round` | `endTurn` |
| `MovedEvent` | `entity`، `col`، `row` | `OrderSystem` (به‌ازای هر گام) |
| `AttackResolvedEvent` | `attacker`، `target` | `OrderSystem` |
| `UnitDamagedEvent` | `attacker`، `target`، `amount` | `installCombat` |
| `UnitDefeatedEvent` | `unit`، `team` | `installCombat` (درست پیش از نابودی) |
| `OrderFailedEvent` | `entity`، `order`، `reason` | `OrderSystem` |
| `VictoryEvent` | `team` | `WinConditionSystem` |
| `OverwatchTriggeredEvent` | `watcher`، `target` | `OrderSystem` (هنگام شلیک دیده‌بان) |
| `ObjectiveCapturedEvent` | `objective`، `team`، `previousOwner` | ساعت نوبت (`resolveObjectives`) |
| `FlagPickedUpEvent` | `flag`، `carrier` | `onUnitMoved` |
| `FlagDroppedEvent` | `flag`، `formerCarrier` | `resolveAttack` (کشته‌شدن حامل پرچم) |
| `FlagCapturedEvent` | `flag`، `team`، `total` | `onUnitMoved` (هنگام تحویل) |
| `UnitProducedEvent` | `producer`، `unit` | `ProductionSystem` |
| `ProductionStalledEvent` | `producer`، `missing` | `ProductionSystem` (یک بار در هر توقف) |
| `StatusAppliedEvent` | `entity`، `id` | `applyStatus` |
| `StatusExpiredEvent` | `entity`، `id` | ساعت نوبت (`tickStatusEffects`) |
| `ProductionLockedEvent` | `producer`، `missing` | `ProductionSystem` (یک بار در هر قفل‌شدن) |
| `ResourceDeliveredEvent` | `unit`، `team`، `resource`، `amount` | `GatherSystem` (تحویل محموله به انبار) |
| `ResourceDepletedEvent` | `node` | `GatherSystem` (درست پیش از نابودی گره منبع) |
| `BuildingCompletedEvent` | `building` | `ConstructionSystem` |

`OrderFailure` یکی از مقادیر `blocked`، `outOfRange` یا `invalidTarget` است.

## `zarvan_core` — هوش مصنوعی و تحلیل‌داده

| نوع | فیلدها | یادداشت‌ها |
|---|---|---|
| `SoundEvent` | `x`، `y`، `loudness`، `tag?`، `data?` | رویداد جهانی که بازی شما هنگام تولید صدا منتشر می‌کند؛ `HearingSystem` آن را به شنوندگان تحویل می‌دهد (ببینید: `InvestigateBehavior`). |
| `AnalyticsEvent` | `name`، `payload`، `timestamp`، `userId?`، `sessionId?` | یک رویداد `world.events` **نیست**: رکوردی است که توسط `AnalyticsManager` به ارائه‌دهندگان تحلیل‌داده تحویل داده می‌شود. به‌خاطر نامش اینجا فهرست شده است. |

## `zarvan_flutter`

| رویداد | فیلدها | منتشرکننده |
|---|---|---|
| `AnimationFrameEvent` | `entity`، `clipName`، `type`، `data`، `frameIndex` | `AnimationSystem` (به‌ازای هر نشانه هنگامی که پخش وارد فریمی می‌شود که `frameEvents` آن نشانه‌ای دارد؛ `installAnimationCueSystems` نشانه‌های `shake` / `particle` / `sfx` را به لرزش دوربین، انفجار ذرات و صدا تبدیل می‌کند) |
| `AnimationEvent` | `type`، `data` | یک رویداد `world.events` **نیست**: دادهٔ نشانهٔ تألیف‌شده در `AnimationClip.frameEvents` / `SpriteClip.frameEvents`. به‌خاطر نامش اینجا فهرست شده است. |

## `zarvan_gameplay`

| رویداد | فیلدها | منتشرکننده |
|---|---|---|
| `DamageEvent` | `entity`، `amount`، `source?` | `damageEntity` |
| `BlockedEvent` | `entity`، `originalDamage`، `stabilityLost`، `source?` | منطق گارد/دفاع |
| `GuardBreakEvent` | `entity`، `source?` | منطق گارد/دفاع |
| `DeathEvent` | `entity` | `damageEntity` |
| `MeleeHitEvent` | `attacker`، `target`، `damage` | حملات تن‌به‌تن |
| `ParrySuccessEvent` | `defender`، `attacker` | `ParrySystem` |
| `ItemCollectedEvent` | `holder`، `itemId`، `amount` | `collectItem` |
| `BossPhaseChangedEvent` | `entity`، `patternId`، `phaseIndex` | `BossPhaseSystem` |
| `EnemyTelegraphEvent` | `enemy`، `previousState`، `telegraphDuration` | `EnemyCombatBehavior` |
| `EnemyAttackEvent` | `enemy`، `attackDuration` | `EnemyCombatBehavior` |

## `zarvan_gameplay`

| رویداد | فیلدها | منتشرکننده |
|---|---|---|
| `AchievementUnlockedEvent` | `id` | `checkAchievements` |
| `GoldenOfferedEvent` | `lifetime` | `GoldenEventSystem` |
| `ChallengeCompletedEvent` | `id` | `checkChallenges` |

## `zarvan_gameplay`

این‌ها رویداد جهان نیستند: `QuizSession.events` یک جریان (stream) است تا برنامه بتواند اتفاقات رخ‌داده را ثبت کند (برای مثال به‌عنوان تحلیل‌داده).

| رویداد | فیلدها | منتشرکننده |
|---|---|---|
| `QuizEvent` | `round` (کلاس پایهٔ sealed برای رویدادهای زیر) | `QuizSession` |
| `RoundStarted` | — | `QuizSession.begin` |
| `AnswerGiven` | `question`، `result` | `QuizSession` |
| `HintUsed` | `question` | `QuizSession` |
| `ContinueOffered` / `ContinueResolved` | — | حالت بی‌پایان |
| `RoundEnded` | — | `QuizSession` |

## `zarvan_analytics`

| رویداد | فیلدها | منتشرکننده |
|---|---|---|
| `EyeEvent` | `eventId`، `sessionId`، `eventName`، `clientTimestamp`، `payload`، `dims` | `EyeClient` (رکورد قالب سیم‌ارتباطی در صف؛ رویداد جهان نیست) |

## الگوها

**درون رسیدگی‌کنندهٔ یک رویداد، جهانی را که در حال پیمایش آن هستید تغییر ندهید.**
رسیدگی‌کننده‌ها پس از سیستم‌ها اجرا می‌شوند، بنابراین نابود کردن موجودیت‌ها در آنجا امن است (این همان کاری است که `installCombat` هنگام مرگ یک واحد انجام می‌دهد).

**رویدادها را به سرکشی مداوم (polling) ترجیح دهید.** یک HUD که به `UnitDamagedEvent` گوش می‌دهد، به‌جای بررسی همهٔ واحدها در هر فریم، فقط یک بار به‌ازای هر ضربه به‌روزرسانی می‌شود.
