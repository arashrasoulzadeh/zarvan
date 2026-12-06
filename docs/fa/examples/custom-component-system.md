---
title: "الگو: مؤلفه و سیستم سفارشی"
description: تعریف یک مؤلفه (Component) و سیستم سفارشی در Dart خالص با اسکیما، سریال‌سازی JSON، اعتبارسنجی و تست رگرسیون.
---

# الگو: مؤلفه و سیستم سفارشی

**مخاطب:** توسعه‌دهندگان بازی با Dart و عامل‌های کدنویسی. **زمان اجرا:** Dart خالص. از این الگو برای داده‌های گیم‌پلی استفاده کنید که باید بدون Flutter سریال‌سازی، اعتبارسنجی و در هر گام شبیه‌سازی به‌روزرسانی شوند.

## تعریف داده، اسکیما و سیستم

این مثال میزان انرژی را ذخیره می‌کند، در هر ثانیه یک واحد از آن مصرف می‌کند و مقدار را در صفر مهار (clamp) می‌کند. آن را در یک فایل Dart داخل پروژه‌ای قرار دهید که به `zarvan_core` وابسته است.

```dart
import 'package:zarvan_core/zarvan_core.dart';

class Energy {
  Energy(this.amount);
  double amount;

  Map<String, dynamic> toJson() => {'amount': amount};

  factory Energy.fromJson(Map<String, dynamic> json) {
    final amount = (json['amount'] as num).toDouble();
    if (!amount.isFinite || amount < 0) {
      throw FormatException('Energy must be finite and non-negative.');
    }
    return Energy(amount);
  }
}

const energySchema = ComponentSchema('energy', [
  FieldSchema('amount', FieldType.double, min: 0, required: true),
]);

void registerEnergy(World world) {
  world.components.register<Energy>(
    'energy',
    (energy) => energy.toJson(),
    Energy.fromJson,
    schema: energySchema,
  );
}

World makeEnergyWorld() {
  final world = World(width: 320, height: 240);
  registerEnergy(world);
  world.addSystemFn('energy-drain', (world, dt) {
    final store = world.componentsOf<Energy>();
    for (var i = 0; i < store.length; i++) {
      final energy = store.denseAt(i);
      final next = energy.amount - dt;
      energy.amount = next < 0 ? 0 : next;
    }
  });
  return world;
}
```

ثبت (Registration)، نام پایدار JSON را به نوع Dart و توابع سریال‌سازی متصل می‌کند. این کار را یک‌بار به‌ازای هر جهان و پیش از ایجاد (spawn) مؤلفه یا بارگذاری مرحله انجام دهید. اسکیما قرارداد JSON را توصیف می‌کند؛ با این حال بررسی‌های داخل سازنده و تابع بازیابی (`fromJson`) همچنان اهمیت دارند، زیرا فراخوان‌ها می‌توانند از مسیرهای API متفاوتی وارد شوند.

## آزمایش و استفاده

```dart
final world = makeEnergyWorld();
final id = world.spawnWith([Energy(5)]);
world.step(0.5);
assert(world.getComponent<Energy>(id)!.amount == 4.5);

final patch = <String, dynamic>{
  'entities': [
    {
      'id': id,
      'components': {
        'energy': {'amount': 2},
      },
    },
  ],
};
final problems = world.checkPatch(patch);
if (problems.isEmpty) world.applyPatch(patch, strict: true);
```

این کار یک موجودیتِ از پیش موجود را به‌روزرسانی می‌کند؛ موجودیت‌های غایب را به‌صورت خودکار نمی‌سازد و فیلدهای منفرد را هم با مؤلفهٔ قبلی ادغام (merge) نمی‌کند.

## یکپارچه‌سازی با عامل و استودیو

ثبت محلی در سطح بازی، مؤلفه را در همان جهان در دسترس قرار می‌دهد. این کار به‌طور خودکار اسکیما را به فهرست سراسری `allComponentSchemas` که توسط CLI پیش‌فرض، سرور MCP و استودیو استفاده می‌شود اضافه **نمی‌کند**. یک مؤلفهٔ قابل استفادهٔ مجدد در سطح موتور نیازمند صدور اسکیما در `zarvan_core/schemas.dart`، ثبت در بستهٔ زمان اجرای مناسب و بازتولید مستندات مؤلفه‌ها است. برای ابزارهای اختصاصی یک بازی، اسکیماهای آن بازی را به‌صورت صریح در اختیار اعتبارسنج (validator) قرار دهید.

صرفاً برای اینکه ابزارهای پیش‌فرض موتور یک مؤلفهٔ اختصاصی بازی را بپذیرند، آن را در هسته (`zarvan_core`) قرار ندهید.

## راستی‌آزمایی

این مثال یک تست رگرسیون در [custom_component_docs_test.dart](../../../packages/zarvan_core/test/custom_component_docs_test.dart) دارد:

```bash
cd packages/zarvan_core
dart test test/custom_component_docs_test.dart
```

موارد مرتبط: [ECS](../concepts/ecs.md)، [مرجع مؤلفه‌ها](../reference/components.md)، [محتوا به‌مثابهٔ داده](../concepts/content-as-data.md).
