---
title: "zarvan_ui"
description: "بستهٔ رابط کاربری قابل استفادهٔ مجدد برای اپلیکیشن‌های دسکتاپ زروان (ZARVAN) با تفکیک قرارداد مؤلفه‌ها از رندرینگ و تم پیش‌فرض."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · بستهٔ رابط کاربری · بدون وابستگی به موتور</p>

# zarvan_ui

**محیط اجرا:** Flutter · **مخاطب:** توسعه‌دهندگان ابزارهای دسکتاپ و Studio · **وابسته به:** فقط `flutter`

لایهٔ نمایش قابل استفادهٔ مجدد برای ابزارهای دسکتاپ و افزونه‌های Studio در زروان (ZARVAN). این بسته **قراردادهای مؤلفهٔ معنایی و بی‌تم** (`zarvan_ui_base.dart`) را به‌صورت شفاف از **رندرکنندهٔ دسکتاپ و پالت‌های روشن/تیره** (`zarvan_ui_desktop.dart`) جدا می‌کند و هیچ منطق شبیه‌سازی یا قاعدهٔ بازی در خود ندارد.

</div>

## نقاط ورود و لایه‌ها

| کتابخانه | خروجی‌ها | کاربرد |
|---|---|---|
| `package:zarvan_ui/zarvan_ui_base.dart` | `ZarvanUiComponents`، `ZarvanUiScope`، `ZarvanUiBuildContext` (`context.zarvanUi`)، شمارشگرها و داده‌های معنایی | قرارداد بی‌تم مؤلفه‌ها بدون تعیین رنگ یا فرضیات پلتفرم. |
| `package:zarvan_ui/zarvan_ui_desktop.dart` | `ZarvanDesktopApp`، `ZarvanDesktopComponents`، `ZarvanDesktopThemeData`، `ZarvanDesktopPalette` | رندرکنندهٔ دسکتاپ، پشتیبانی از `ThemeMode.system` و پالت‌های روشن/تیره. |
| `package:zarvan_ui/zarvan_ui.dart` | هر دو کتابخانهٔ پایه و دسکتاپ | خروجی تسهیل‌کننده برای اپلیکیشن‌هایی که از ظاهر پیش‌فرض دسکتاپ استفاده می‌کنند. |

## محتویات بسته

| خروجی | نوع | آنچه در اختیارتان می‌گذارد |
|---|---|---|
| `ZarvanDesktopApp` | ویجت ریشه | `MaterialApp` را با `ZarvanDesktopThemeData.dark` / `.light` (پیش‌فرض `ThemeMode.system`) می‌پوشاند و `ZarvanDesktopComponents` را در `ZarvanUiScope` نصب می‌کند. |
| `ZarvanUiScope` / `context.zarvanUi` | دامنه و افزونه | نزدیک‌ترین پیاده‌سازی `ZarvanUiComponents` را به ویجت‌های فرزند می‌دهد (`ZarvanUiScope.of(context)` یا `context.zarvanUi`). |
| `ZarvanUiComponents` | قرارداد رندرکننده | متدهای `button`، `iconButton`، `textField`، `select`، `toggle`، `switchControl`، `segmented`، `badge`، `surface`، `navigationItem`، `metadataRow`، `listRow`، `previewCard`، `emptyState`، `sectionHeader`، `breadcrumbs`، `progressIndicator` و `divider`. |
| `ZarvanActionVariant`، `ZarvanActionSize`، `ZarvanStatusTone` | شمارشگرهای معنایی | گونه‌ها (`primary`، `secondary`، `quiet`، `destructive`)، اندازه‌ها (`compact`، `regular`، `large`) و لحن وضعیت (`neutral`، `success`، `warning`، `danger`، `info`). |
| `ZarvanOption<T>`، `ZarvanNavigationItem`، `ZarvanMetadataItem`، `ZarvanBreadcrumbItem` | کلاس‌های داده | توصیف‌گرهای گزینه (با `icon`، `tooltip`، `enabled` اختیاری)، آیتم‌های ناوبری، ردیف‌های فراداده قابل انتخاب و مسیر راهنما. |
| `ZarvanDesktopPalette`، `ZarvanDesktopThemeData` | افزونهٔ تم | نقش‌های رنگی معنایی (`canvas`، `panel`، `elevated`، `border`، `accent`، `accentHover`، `info`، `success`، `warning`، `danger`) قابل دسترس از `ZarvanDesktopPalette.of(context)`. |

## مثال سریع

```dart
import 'package:flutter/material.dart';
import 'package:zarvan_ui/zarvan_ui.dart';

void main() => runApp(
  const ZarvanDesktopApp(
    title: 'ZARVAN Tool',
    home: ToolHome(),
    themeMode: ThemeMode.system,
  ),
);

class ToolHome extends StatelessWidget {
  const ToolHome({super.key});

  @override
  Widget build(BuildContext context) {
    final ui = context.zarvanUi;
    final palette = ZarvanDesktopPalette.of(context);

    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ui.surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ui.sectionHeader(
                title: 'Project status',
                trailing: ui.badge(
                  label: 'Loaded',
                  tone: ZarvanStatusTone.success,
                  icon: Icons.verified,
                ),
              ),
              const SizedBox(height: 12),
              ui.textField(
                initialValue: 'Main Scene',
                hintText: 'Scene title',
                labelText: 'Display name',
                onSubmitted: (value) {},
              ),
              const SizedBox(height: 12),
              Divider(color: palette.border),
              ui.button(
                variant: ZarvanActionVariant.primary,
                size: ZarvanActionSize.regular,
                icon: Icons.folder_open,
                onPressed: () {},
                child: const Text('Open Project'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

## نکات مهم و بهترین روش‌ها

!!! warning "به `textField` یا `controller` بدهید یا `initialValue`، نه هر دو را با هم"
    `ZarvanUiComponents.textField` یا یک `TextEditingController` می‌پذیرد (برای فیلدهای جست‌وجو و ویرایشگرهای ماندگار) یا `initialValue` (برای فیلدهای فشردهٔ مبتنی بر طرح‌واره)، و ویژگی‌های `labelText`، `helperText`، `errorText`، `keyboardType`، `enabled` و `onSubmitted` را در هر دو مسیر حفظ می‌کند. ارسال هم‌زمان هر دو مقدار باعث خطای assertion فلاتر می‌شود.

!!! tip "به جای رنگ‌های ثابت از `ZarvanDesktopPalette.of(context)` استفاده کنید"
    ویجت‌های دسکتاپ تمام سطوح، حاشیه‌ها و لحن‌های وضعیت را از `ZarvanDesktopPalette` (به‌عنوان یک `ThemeExtension` در Material) می‌خوانند. برای تغییر ظاهر کل ابزار در یک جا، مقادیر سفارشی `ZarvanDesktopThemeData` را به `ZarvanDesktopApp(theme: ..., lightTheme: ...)` بدهید.

!!! note "رندرکنندهٔ سفارشی با `ZarvanUiScope`"
    اگر ریشهٔ اپلیکیشن خودتان را جایگزین `ZarvanDesktopApp` می‌کنید، زیرمجموعهٔ ویجت‌ها را با `ZarvanUiScope(components: ..., child: ...)` و یک پیاده‌سازی از `ZarvanUiComponents` بپوشانید. هنگام استفاده از `segmented`، اگر `value` در ابتدا `null` است، حتماً `emptySelectionAllowed: true` را تنظیم کنید.

## نصب

هنوز روی pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابسته شوید:

```yaml
dependencies:
  zarvan_ui:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_ui
      ref: main
```

## گام‌های بعدی

- ببینید Studio و ابزارهای همراه چگونه از `zarvan_ui` استفاده می‌کنند: [اپلیکیشن‌های دسکتاپ و ZARVAN Studio](../desktop-apps.md).
- بسته‌های [`zarvan_studio`](zarvan_studio.md) و [`zarvan_studio_api`](zarvan_studio_api.md) را بررسی کنید.
- ببینید: [کد منبع و README](../../../packages/zarvan_ui/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_ui/README.md)) و [همهٔ بسته‌ها](../packages.md).
