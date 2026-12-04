---
title: "مهاجرت از World.storeOf"
description: "راهنمای تغییر نام و به‌روزرسانی کد از World.storeOf<T>() به getComponent، setComponent، componentsOf، query/query2/query3 و WorldCommands."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">راهنمای مهاجرت · ZARVAN_CORE · دسترسی به مؤلفه‌ها و QUERYها</p>

# مهاجرت از `World.storeOf`

متد `World.storeOf<T>()` حذف شده است؛ این راهنما تغییر نام و دسترسی‌های مدرن ECS در زروان (ZARVAN) را نشان می‌دهد (پروژه روی `ref: main` پین شده بود، بنابراین هشدار منسوخ‌شدن پیش‌تر منتشر شد). هر کاری که این متد انجام می‌داد اکنون نامی روشن‌تر و ایمن‌تر دارد.
</div>

## جدول مرجع سریع

| قبل | بعد | یادداشت‌ها |
|---|---|---|
| `world.storeOf<T>()` | `world.componentsOf<T>()` | همان مجموعه، همان شیء `ComponentStore<T>`. فقط تغییر نام. |
| `world.storeOf<T>().get(id)` | `world.getComponent<T>(id)` | در صورت نبود مؤلفه یا برای موجودیت‌های ازبین‌رفته، `null` برمی‌گرداند. |
| `world.storeOf<T>().set(id, v)` | `world.setComponent(id, v)` | روی موجودیت ازبین‌رفته یا هرگز ایجادنشده **`StateError` پرتاب می‌کند**؛ در حالی که `.set` به‌صورت خاموش آن را می‌پذیرفت. |
| `world.storeOf<T>().has(id)` | `world.hasComponent<T>(id)` | بررسی می‌کند آیا `id` هم‌اکنون مؤلفهٔ `T` دارد یا خیر. |
| `world.storeOf<T>().remove(id)` | `world.removeComponent<T>(id)` | در صورت نبود مؤلفه یا زنده نبودن موجودیت بی‌اثر است (no-op). |
| حلقهٔ دستی روی `entityAt(i)` / `denseAt(i)` و `.get(id)` | `world.query<T>()` / `query2<A, B>()` / `query3<A, B, C>()` | چندین مؤلفه را به‌صورت تنبل و بدون جست‌وجوهای تودرتو ترکیب می‌کند. |

## نمونه‌های قبل و بعد

تمامی نمونه‌های زیر از `package:zarvan_core/zarvan_core.dart` استفاده می‌کنند و با پیاده‌سازی `World`، `WorldQuery` و `WorldCommands` تطبیق کامل دارند.

### ۱. خواندن، نوشتن، بررسی و حذف روی یک موجودیت

**قبل:**

```dart
final pos = world.storeOf<Position>().get(playerId);
if (pos != null && world.storeOf<Velocity>().has(playerId)) {
  world.storeOf<Position>().set(playerId, Position(pos.x + 10, pos.y));
  world.storeOf<Velocity>().remove(playerId);
}
```

**بعد:**

```dart
final pos = world.getComponent<Position>(playerId);
if (pos != null && world.hasComponent<Velocity>(playerId)) {
  world.setComponent(playerId, Position(pos.x + 10, pos.y));
  world.removeComponent<Velocity>(playerId);
}
```

!!! warning
    متد `world.setComponent(id, value)` اگر `id` از بین رفته یا اصلاً ایجاد نشده باشد، `StateError` پرتاب می‌کند تا شناسه‌های بازیافت‌شده ناخواسته دادهٔ قدیمی نگیرند. هنگام صف‌کردن تغییرات درون حلقهٔ تکرار، از `world.commands.set(id, value)` استفاده کنید.

### ۲. تکرار چندمؤلفه‌ای (`query`، `query2`، `query3`)

**قبل:**

```dart
final positions = world.storeOf<Position>();
final velocities = world.storeOf<Velocity>();
final colliders = world.storeOf<Collider>();

for (var i = 0; i < velocities.length; i++) {
  final id = velocities.entityAt(i);
  final pos = positions.get(id);
  final col = colliders.get(id);
  if (pos == null || col == null) continue;
  final vel = velocities.denseAt(i);
  pos.x += vel.x * dt;
  pos.y += vel.y * dt;
}
```

**بعد:**

```dart
for (final (id, pos, vel, col) in world.query3<Position, Velocity, Collider>()) {
  pos.x += vel.x * dt;
  pos.y += vel.y * dt;
  if (pos.x - col.radius < 0) {
    vel.x = vel.x.abs();
  }
}
```

متدهای `world.query<A>()`، `world.query2<A, B>()` و `world.query3<A, B, C>()` به‌طور خودکار کوچک‌ترین مخزن را پیمایش می‌کنند، سایر مؤلفه‌ها را با `EntityId` پیدا می‌کنند و رکوردهای Dart شامل `(id, a)`، `(id, a, b)` یا `(id, a, b, c)` برمی‌گردانند.

### ۳. تغییر ایمن موجودیت‌ها هنگام پیمایش

چون `ComponentStore<T>` از آرایهٔ فشرده با حذف جابه‌جاکننده (swap-remove) استفاده می‌کند، حذف مستقیم یک مؤلفه یا تخریب موجودیت وسط حلقهٔ query ترتیب مخزن را تغییر می‌دهد و باعث جا افتادن عناصر می‌شود (در بیلدهای debug، اگر اندازهٔ مخزن محرک تغییر کند، `world.query*` خطای `assert` می‌دهد).

**قبل:**

```dart
final healths = world.storeOf<Health>();
for (var i = healths.length - 1; i >= 0; i--) {
  final id = healths.entityAt(i);
  if (healths.denseAt(i).current <= 0) {
    world.destroy(id);
  }
}
```

**بعد:**

```dart
for (final (id, health) in world.query<Health>()) {
  if (health.current <= 0) {
    world.commands.destroy(id);
  }
}
```

متد `World.step` پس از هر سیستم و همچنین پس از تخلیهٔ رویدادها به‌صورت خودکار `world.commands.apply()` را اجرا می‌کند. `WorldCommands` پیش از اعمال، نسل (generation) موجودیت را نیز بررسی می‌کند تا `set`، `remove` و `destroy`های صف‌شده به‌سلامت از روی موجودیت‌هایی که پیش‌تر در همان گام از بین رفته‌اند رد شوند.

### ۴. پیمایش فشرده در حلقه‌های پربازده (حفظ عمدی)

حلقه‌های شبیه‌سازی داغ که به دسترسی اندیسی خام بدون سربار iterator نیاز دارند، می‌توانند همچنان از `componentsOf<T>()` استفاده کرده و `length`، `entityAt(i)` و `denseAt(i)` را مستقیماً صدا بزنند — این سریع‌ترین مسیر است و منسوخ **نشده** است:

```dart
final positions = world.componentsOf<Position>();
final velocities = world.componentsOf<Velocity>();

for (var i = 0; i < velocities.length; i++) {
  final entity = velocities.entityAt(i);
  final pos = positions.get(entity);
  if (pos == null) continue;
  final vel = velocities.denseAt(i);
  pos.x += vel.x * dt;
  pos.y += vel.y * dt;
}
```

## ترتیب امن مهاجرت

1. **هر `storeOf<T>()` را به `componentsOf<T>()` تغییر نام دهید.** رفتار کاملاً یکسان است، پس این مرحله یک جست‌وجو و جایگزینی ساده است و می‌تواند به‌تنهایی انجام شود.
2. **محل‌های فراخوانی تک‌موجودیتی را به `getComponent` / `setComponent` / `hasComponent` / `removeComponent` منتقل کنید.** این کار را دایرکتوری به دایرکتوری انجام دهید و تست‌هایش را اجرا کنید: رد شدن موجودیت‌های ازبین‌رفته توسط `setComponent` می‌تواند یک باگ نهفته را آشکار کند (نوشتن روی موجودیتی که پیش‌تر در همان گام شبیه‌سازی تخریب شده است). راه‌حل معمولاً استفاده از `world.commands` برای تغییرات معوق است.
3. **اتصال‌های دستی با `.get(id)` بین چند مخزن را با `world.query` / `query2` / `query3` جایگزین کنید** تا کد خواناتر شود و `componentsOf<T>()` را فقط برای حلقه‌های درونی پربازده نگه دارید.

!!! note
    متد `ComponentRegistry.storeOf` (`world.components.storeOf<T>()`) بدون تغییر باقی مانده است.

## گام‌های بعدی

- همهٔ مبانی ECS را در [ECS](concepts/ecs.md) مرور کنید.
- الگوهای کامل شبیه‌سازی بی‌صفحه را در [برای توسعه‌دهندگان](guides/for-developers.md) ببینید.
- همهٔ خروجی‌های عمومی هسته را در [مرجع API](api-reference.md) مرور کنید.
