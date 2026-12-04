---
title: "الگو: رویدادهای فریم انیمیشن (SFX، هیت‌باکس، لرزش، ذرات)"
description: اتصال نشانه‌های رویداد به فریم‌های AnimationClip برای پخش صدا، فعال‌سازی هیت‌باکس، لرزش دوربین و ایجاد ذرات.
---

# الگو: رویدادهای فریم انیمیشن (SFX، هیت‌باکس، لرزش، ذرات)

به فریم‌های منفرد یک `AnimationClip` نشانه (cue) متصل کنید. هنگامی که پخش انیمیشن وارد آن فریم می‌شود (از جمله فریم آغازینِ یک کلیپِ تازه‌متصل‌شده)، `AnimationSystem` یک `AnimationFrameEvent` منتشر می‌کند. سیستم‌های واسط (bridge) نیز جفتِ غیرشفاف `type` و `data` را به رخداد گیم‌پلی تبدیل می‌کنند.

```dart
final attack = AnimationClip(
  'attack',
  ['atk_0', 'atk_1', 'atk_2', 'atk_3'],
  frameDurationSeconds: 0.06,
  loop: false,
  frameEvents: [
    [],
    [AnimationEvent('sfx', {'id': 'swing'})],
    [
      AnimationEvent('hitbox_on'),
      AnimationEvent('shake', {'magnitude': 3, 'duration': 0.12, 'impulse': true}),
      AnimationEvent('particle', {'count': 10}),
    ],
    [AnimationEvent('hitbox_off')],
  ],
);

world.componentsOf<AnimationState>().set(player, AnimationState(attack));
world.componentsOf<ParticleEmitter>().set(player, ParticleEmitter()); // for particle cues
world.addSystem(AnimationSystem());

// Or wire each bridge yourself — installAnimationCueSystems does both:
installAnimationCueSystems(
  world,
  audio: audio,
  camera: camera,
  soundIds: {'swing': 'sfx/sword.wav'},
);

// Melee that opens only during hitbox_on … hitbox_off:
world.componentsOf<Weapon>().set(
  player,
  Weapon(kind: WeaponKind.melee, meleeHitboxFromAnimation: true),
);
```

## انواع نشانه‌هایی که موتور پل می‌زند

| `type` | سیستم واسط | `data` |
|---|---|---|
| `sfx` | `AnimationSfxSystem` | `id` یا `asset`، و به‌صورت اختیاری `volume` |
| `hitbox_on` / `hitbox_off` | `AttackSystem` هنگام فعال‌بودن `Weapon.meleeHitboxFromAnimation` | (ندارد) |
| `shake` | `AnimationShakeSystem` | `magnitude` (اجباری)، `duration`، `frequency`، `impulse`، `axis`، `stack` |
| `particle` | `AnimationParticleSystem` | `count` (پیش‌فرض 8)؛ موجودیت به یک `ParticleEmitter` نیاز دارد |

هر نوع دیگری نیز مجاز است — در کد بازی با `world.events.on<AnimationFrameEvent>(...)` به آن مشترک شوید.

## صدای دیالوگ و سینماتیک (مرتبط)

`DialogueRunner.advance` و گام سینماتیکی `PlaySoundStep` رویداد `PlaySoundEvent` را منتشر می‌کنند. آن را یک‌بار متصل کنید:

```dart
final dialogueSfx = DialogueSfxSystem(audio, soundIds: {
  'ui.click': 'sfx/ui_click.wav',
});
dialogueSfx.attach(world);
```

عامل‌ها و CLI می‌توانند همین JSON کلیپ را بدون Flutter ویرایش کنند و استودیو نیز JSONهای دارای ساختار کلیپ را به‌صورت خودکار در `ClipEditorScreen` باز می‌کند:

```bash
zarvan animation set_event assets/anims/attack.json --frame 2 --type sfx --data '{"id":"swing"}' --apply
zarvan animation set_pivot assets/anims/attack.json --frame 1 --offsetY -4 --apply
```

پیشنهاد فنی مرتبط را در [docs/proposals/animation-events-and-ide.md](../../proposals/animation-events-and-ide.md) ببینید.
