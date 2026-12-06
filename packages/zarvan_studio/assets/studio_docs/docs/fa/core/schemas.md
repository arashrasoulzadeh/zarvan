---
title: هسته · طرح‌واره‌های مؤلفه
description: "طرح‌واره‌های دست‌نویس مؤلفه‌ها به زبان Dart خالص (۱۱۴ مؤلفهٔ ثبت‌شده) بدون وابستگی خارجی برای اعتبارسنجی JSON، تولید الگو و بازرس Studio."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">DART خالص · بدون وابستگی · ۱۱۴ طرح‌وارهٔ مؤلفه</p>

# طرح‌واره‌های مؤلفه

طرح‌واره‌های (Schema) دست‌نویس برای تمام مؤلفه‌های داخلی ثبت‌شده در `zarvan_core`، `zarvan_flutter`، `zarvan_gameplay` و `zarvan_gameplay`. از آنجا که `zarvan_core/schemas.dart` هیچ وابستگی زمان اجرا یا Flutter ندارد، دستور `zarvan studio validate`، کلاس `LevelValidator` در `zarvan_core` و ابزارهای بیرونی می‌توانند JSON مرحله را اعتبارسنجی کنند، مقادیر اولیهٔ مؤلفه‌ها را بسازند و کنترل‌های بازرس را بدون وارد کردن Flutter رسم کنند.

**زمان اجرا:** Dart خالص (`sdk: ^3.9.0`) · **مخاطبان:** سازندگان ابزار، عامل‌ها · **وابسته به:** هیچ بسته‌ای
</div>

## نصب و وارد کردن (Import)

معمولاً به‌صورت غیرمستقیم از طریق `zarvan_core` یا `zarvan_tools` در پروژه می‌آید. زمانی به صورت مستقیم به آن وابسته شوید که ابزار اعتبارسنجی یا ویرایشگر مستقل بدون موتور می‌سازید:

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
```

```dart
import 'package:zarvan_core/schemas.dart';
```

## شروع سریع: اعتبارسنجی JSON مؤلفه و ساخت الگو

```dart
import 'package:zarvan_core/schemas.dart';

void main() {
  // ۱. یافتن طرح‌وارهٔ داخلی با نام ثبت‌شدهٔ مؤلفه
  final collider = allComponentSchemas['collider']!;

  // ۲. اعتبارسنجی کامل JSON مؤلفه (تمام خطاها را برمی‌گرداند، نه فقط اولین خطا را)
  final errors = collider.validate({'radius': -4, 'pushable': 'yes'});
  print(errors);
  // => ['radius must be at least 0', 'pushable must be true or false']

  // ۳. اعتبارسنجی ویرایش یک فیلد در بازرس
  final fieldError = collider.validateField('radius', 16.0);
  print(fieldError); // => null (معتبر)

  // ۴. تولید مقادیر آغازین یا پیش‌فرض‌های اعلام‌شده برای یک مؤلفهٔ جدید
  print(collider.template); // => {'radius': 0.0, 'blocksLight': false, ...}
  print(collider.defaults); // => {'blocksLight': false, 'pushable': true, ...}

  // ۵. پیشنهاد نزدیک‌ترین نام معتبر هنگام غلط املایی
  print(didYouMean('positon', allComponentSchemas.keys));
  // => ' (did you mean "position"?)'
}
```

## چرا طرح‌واره‌های دست‌نویس؟

طرح‌واره‌ها **داده‌های سادهٔ Dart** هستند. هر `ComponentSchema` باید با کلیدهای `toJson` مؤلفهٔ خود در زمان اجرا مطابقت داشته باشد و تست‌های انحراف (drift tests) در بسته‌های موتور هنگام واگرایی میان مؤلفه و طرح‌واره‌اش به‌صورت خودکار شکست می‌خورند. [ADR 0001](../adr/0001-hand-written-component-schemas.md) و [ADR 0004](../adr/0004-schemas-in-engine-schema.md) را ببینید.

## APIها و ماژول‌های کلیدی صادرشده

| نماد / ماژول | کارکرد |
|---|---|
| `allComponentSchemas` | نقشهٔ ثابت `const Map<String, ComponentSchema>` شامل هر **۱۱۴** مؤلفهٔ ثبت‌شده با کلید نام در `World.components`. |
| `ComponentSchema` | دارای `name` و `fields`؛ ارائه‌دهندهٔ `validate(json)`، `validateField(fieldName, value, {siblings})`، `fieldNamed(name)`، `fieldNames`، `defaults` و `template`. |
| `FieldSchema` | توصیف یک فیلد (`type`، `min`، `max`، `options`، `defaultValue`، `required`، `optional`، `items`، `minItems`، `maxItems`، `properties`، `discriminator`، `variants`، `values`، `sameLengthAs`، `lengthEqualsProductOf`) و متد `validate(value)`. |
| `FieldType` | شمارندهٔ انواع JSON: `int`، `double`، `bool`، `string`، `enumeration`، `vector2`، `list`، `object`. |
| `closestMatch` / `didYouMean` | تطبیق‌دهندهٔ غلط املایی بر اساس فاصلهٔ لونشتاین (حداکثر ۲ ویرایش یا `input.length ~/ 3` برای نام‌های ۹ حرف به بالا) در پیام‌های خطا. |
| `src/core_schemas.dart` | طرح‌واره‌های فردی مؤلفه‌های هسته (`positionSchema`، `velocitySchema`، `colliderSchema`، `tileMapSchema`، `dialogueGraphSchema` و غیره). |
| `src/flutter_schemas.dart` | طرح‌واره‌های رندر و پوسته (`spriteSchema`، `animationStateSchema`، `light2dSchema`، `shaderEffectSchema` و غیره). |
| `src/platformer_schemas.dart` | طرح‌واره‌های پلتفرمر (`gravitySchema`، `platformerControllerSchema`، `healthSchema`، `weaponSchema`، `parrySchema` و غیره). |
| `src/idle_schemas.dart` و `src/idle_game_schemas.dart` | طرح‌واره‌های اقتصاد idle و مبارزهٔ موجی (`generatorSchema`، `upgradeSchema`، `prestigeRuleSchema`، `combatRoleSchema`، `enemyPowersSchema` و غیره). |

## مرجع `FieldType`

| `FieldType` | شکل مجاز در JSON | قوانین اعتبارسنجی و نکات |
|---|---|---|
| `int` | عدد صحیح JSON (`is int`) | مقدار اعشاری مثل `1.5` را رد می‌کند؛ کران‌های بستهٔ `min` / `max` را بررسی می‌نماید. |
| `double` | عدد JSON (`is num`) | هر دو `int` و `double` را می‌پذیرد؛ کران‌های بستهٔ `min` / `max` را بررسی می‌کند. |
| `bool` | `true` یا `false` | اعداد یا رشته‌هایی مانند `"true"` را رد می‌کند. |
| `string` | رشتهٔ JSON | در صورت وجود بررسی می‌شود (مگر `optional: true` و مقدار `null` باشد). |
| `enumeration` | رشته‌ای درون `options` | هنگام خطای تایپی نزدیک، خروجی `didYouMean(value, options)` را اضافه می‌کند. |
| `vector2` | آرایهٔ ۲ عددی `[x, y]` | نیازمند `value is List && value.length == 2` با اعضای عددی (`num`) است. |
| `list` | آرایهٔ JSON | `minItems`، `maxItems`، طرح‌وارهٔ بازگشتی `items`، `sameLengthAs` و `lengthEqualsProductOf` را بررسی می‌کند. |
| `object` | شیء JSON (`Map`) | فیلدهای `properties`، مقادیر کلید-پویا `values` و `discriminator` + `variants` (مانند منحنی‌های هزینهٔ `geometric`/`linear`/`table` در بازی‌های idle) را بررسی می‌کند. |

## نمونهٔ طرح‌وارهٔ سفارشی و واریانت‌های متمایزشده

```dart
import 'package:zarvan_core/schemas.dart';

const abilitySchema = ComponentSchema('ability', [
  FieldSchema('cooldown', FieldType.double, min: 0, defaultValue: 1.0),
  FieldSchema(
    'cost',
    FieldType.object,
    required: true,
    discriminator: 'kind',
    variants: {
      'mana': [FieldSchema('amount', FieldType.int, min: 1, required: true)],
      'cooldownOnly': [],
    },
  ),
]);

void main() {
  print(abilitySchema.validate({
    'cost': {'kind': 'mana', 'amount': 0},
  }));
  // => ['cost.amount must be at least 1']
}
```

!!! note "تفاوت فیلدهای اختیاری (`optional`) و حذف‌شده"
    به‌طور پیش‌فرض (`required: false` و `optional: false`)، یک فیلد می‌تواند در JSON **حذف** شود (زیرا `fromJson` مقدار پیش‌فرض می‌گذارد)، اما مقدار صریح `null` رد می‌شود. هنگامی که مؤلفه‌ای فیلد تنظیم‌نشده را به صورت `null` سریال‌سازی می‌کند، `optional: true` بگذارید و زمانی که نبود کلید در `fromJson` خطا می‌دهد، `required: true` تنظیم کنید.

## گام‌های بعدی

- [مرجع مؤلفه‌ها](../reference/components.md) — جدول خودکار تولیدشده برای تمام ۱۱۴ مؤلفه از روی `zarvan_core/schemas.dart`
- [دستورالعمل مؤلفه و سیستم سفارشی](../examples/custom-component-system.md) — ثبت یک مؤلفهٔ جدید و اتصال طرح‌وارهٔ آن
- [`zarvan_core`](../packages/zarvan_core.md) و [`zarvan_tools`](../packages/zarvan_tools.md) — کلاس `LevelValidator` و دستور `zarvan studio validate`
- [سورس و README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_core/lib/src/schemas) · [تاریخچهٔ تغییرات (Changelog)](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_core/CHANGELOG.md) · [مرجع API تولیدشده](https://meetarash.ir/zarvan/api/zarvan_core/) · [همهٔ بسته‌ها](../packages.md)
