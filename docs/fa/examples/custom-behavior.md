---
title: "دستورالعمل: تعریف یک Behavior سفارشی"
description: "نحوهٔ پیاده‌سازی Behavior سفارشی، نگهداری وضعیت بین تیک‌ها در AIState.memory و تعریف Action اختصاصی در زروان (ZARVAN)."
---

# دستورالعمل: تعریف یک `Behavior` سفارشی

رفتارهای آمادهٔ `PatrolBehavior`، `FollowBehavior`، `AvoidanceBehavior` و `PathFollowBehavior` (در بستهٔ `zarvan_platformer`) موارد رایج را پوشش می‌دهند؛ برای هر چیز دیگر — باس‌فایتی با فازهای حمله، یک NPC متصل به LLM، یا بازیگری در یک کات‌سین اسکریپت‌شده — مستقیماً `Behavior` را پیاده‌سازی کنید. برای آشنایی کامل با مدل سندباکسی که این ساختار در آن جای می‌گیرد،
[concepts/agent-api.md](../concepts/agent-api.md) را ببینید.

## یک رفتار سادهٔ «فرار هنگام کم‌بودن جان»

```dart
class FleeWhenHurtBehavior implements Behavior {
  FleeWhenHurtBehavior({required this.fleeToX, this.healthThreshold = 0.3, this.speed = 100});

  final double fleeToX;
  final double healthThreshold; // کسری از بیشینهٔ جان
  final double speed;

  @override
  Action decide(WorldView view, EntityId self) {
    final health = view.component<Health>(self);
    final pos = view.component<Position>(self);
    if (health == null || pos == null) return const NoOpAction();

    if (health.current / health.max > healthThreshold) {
      return const NoOpAction(); // هنوز آن‌قدر آسیب ندیده که فرار کند
    }

    final direction = fleeToX > pos.x ? 1.0 : -1.0;
    return SetVelocityAction(self, direction * speed, 0);
  }
}
```

```dart
behaviors.register('flee-when-hurt', FleeWhenHurtBehavior(fleeToX: 50));
world.componentsOf<AIState>().set(bossId, AIState('flee-when-hurt'));
```

## نگهداری وضعیت بین تیک‌ها: `AIState.memory`

```dart
class CountdownBehavior implements Behavior {
  @override
  Action decide(WorldView view, EntityId self) {
    final state = view.component<AIState>(self)!;
    final ticksLeft = (state.memory['ticksLeft'] as int?) ?? 60;
    if (ticksLeft <= 0) {
      // کاری انجام دهید، مثلاً یک کنش حمله برگردانید
    }
    state.memory['ticksLeft'] = ticksLeft - 1; // AIState بخشی از قرارداد فقط-خواندنی نیست —
    // فقط تغییر دادن World محافظت شده است، بنابراین نوشتن در AIState که از قبل
    // ارجاعش را در اختیار دارید کاملاً مجاز است.
    return const NoOpAction();
  }
}
```

## یک `Action` مختص دامنهٔ بازی شما

اگر هیچ‌کدام از کنش‌های آمادهٔ موتور (`NoOpAction` و `SetVelocityAction`) مناسب نبودند، کنش خودتان را تعریف کنید — این دقیقاً نقطهٔ توسعهٔ پیش‌بینی‌شدهٔ موتور است، نه یک حالت استثنایی:

```dart
class FireProjectileAction implements Action {
  FireProjectileAction(this.shooter, this.targetX, this.targetY);
  final EntityId shooter;
  final double targetX, targetY;

  @override
  void apply(World world) {
    // spawnProjectile یا هر سازوکار پرتابهٔ بازی شما —
    // این تنها جایی است که مجاز به تغییر دادن World برای این تصمیم است.
  }
}
```

آن را از `decide` برگردانید؛ `AISystem` در هر تیک پس از تصمیم‌گیری همهٔ رفتارها، متد `apply(world)` را برایتان صدا می‌زند.
