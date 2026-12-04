---
title: "zarvan_studio_api"
description: "قرارداد عمومی افزونه‌ها برای میزبان‌های ZARVAN Studio و بسته‌های جانبی جهت افزودن صفحات پروژه، طرح‌واره‌ها، ویرایشگرهای فیلد، گره‌های گراف و پیکربندی پیش‌نمایش."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · API توسعه‌پذیری STUDIO · وابسته به zarvan_core، zarvan_flutter و zarvan_schema</p>

# zarvan_studio_api

**زمان اجرا:** Flutter (نسخهٔ Dart `^3.10.8`) · **مخاطبان:** میزبان‌های Studio و بسته‌های جانبی · **وابسته به:** `zarvan_core`، `zarvan_flutter`، `zarvan_schema`

قرارداد توسعه‌پذیری عمومی که میان برنامهٔ ZARVAN Studio (`zarvan_studio`) و بسته‌های جانبی (مانند `zarvan_ads_studio`) که رابط کاربری ویرایشگر خود را ارائه می‌دهند مشترک است. جدا نگه داشتن این قرارداد به بسته‌های ویژگی اجازه می‌دهد بدون ایجاد وابستگی چرخه‌ای به برنامهٔ کامل Studio، مالک صفحات، طرح‌واره‌های مؤلفه و رفتار پیش‌نمایش خود باشند.

</div>

## محتویات بسته

| خروجی | نوع | کاری که انجام می‌دهد |
|---|---|---|
| `StudioPlugin` | توصیف‌گر افزونه | شامل `name`، `componentSchemas`، `fieldSchemas`، `nodeKinds`، `fieldEditors`، `projectPages` و `previewSetup`. |
| `StudioPlugins` | رجیستری ایستا | متدهای `register`، `unregister`، `clear`، `all`، `projectPages`، `schemas`، `nodeKindsFor`، `fieldEditorFor` و `configurePreview`. |
| `StudioProjectPage` | قرارداد صفحهٔ پروژه | یک صفحهٔ اختیاری (`id`، `title`، `icon`، `builder`، `ownerPackage`، `description`، `isAvailable`) را به فضای کاری پروژهٔ باز در Studio می‌افزاید. |
| `StudioProjectPageContext` | زمینهٔ میزبان صفحه | مقادیر `packageName`، `pageId`، `projectRoot`، کنش‌های پروژه، `saveRequests` و `onDirtyChanged` را در اختیار صفحه می‌گذارد. |
| `FieldEditorContext`، `FieldEditorBuilder` | قلاب بازرس (Inspector) | ویجت‌های سفارشی برای هر فیلد با کلید `'<component>.<field>'` (اعمال تغییرات از مسیر بازگشت‌پذیر و اعتبارسنجی‌شدهٔ `set`). |
| `PreviewSetupStage`، `PreviewSetupContext`، `PreviewSetup` | چرخهٔ پیش‌نمایش | قلاب‌های مرحله‌بندی‌شده (`beforeLevelLoad`، `beforePlatformerSystems`، `afterPlatformerSystems`) با دسترسی به `world`، `namedEntities` و `runtime`. |
| `PreviewRuntimeSettings`، `PreviewInputControl` | کنترل‌های پیش‌نمایش | پیکربندی دوربین، دکل دوربین (rig)، نمای دید (viewport)، نورپردازی، پس‌پردازش، رویدادهای اشاره‌گر، `inputController` و دکمه‌های سفارشی `inputControls`. |

## مثال سریع

ثبت یک افزونهٔ جانبی همراه با `StudioProjectPage` و `PreviewSetup` مرحله‌بندی‌شده در نقطهٔ ورود یک میزبان Studio:

```dart
import 'package:flutter/material.dart';
import 'package:zarvan_studio/zarvan_studio.dart';
import 'package:zarvan_studio_api/zarvan_studio_api.dart';

void registerMyCompanionPlugin() {
  StudioPlugins.register(
    StudioPlugin(
      name: 'my_game_plugin',
      projectPages: [
        StudioProjectPage(
          id: 'balance',
          title: 'Balance',
          icon: Icons.tune,
          ownerPackage: 'my_game_pkg',
          isAvailable: (projectRoot) => projectRoot.isNotEmpty,
          builder: (context, project) {
            return Center(
              child: ElevatedButton(
                onPressed: () {
                  project.onDirtyChanged(true);
                  project.openDocument('assets/balance.json');
                },
                child: Text('Editing ${project.packageName}'),
              ),
            );
          },
        ),
      ],
      previewSetup: (context) {
        if (context.stage == PreviewSetupStage.afterPlatformerSystems) {
          context.runtime?.inputControls = const [
            PreviewInputControl(action: 'attack', label: 'Attack', icon: Icons.flash_on),
          ];
        }
      },
    ),
  );
}

void main() {
  registerMyCompanionPlugin();
  runApp(const ZarvanStudioApp());
}
```

## نکات مهم و بهترین روش‌ها

!!! warning "قرارداد `StudioProjectPage`: شناسه‌های یکتا، `ownerPackage` و `onDirtyChanged`"
    - شناسهٔ `StudioProjectPage.id` باید غیرخالی و در سطح همان `StudioPlugin` یکتا باشد؛ `StudioPlugins.register` پیش از جایگزینی هر افزونهٔ قبلی با همان نام، تمام شناسه‌ها را اعتبارسنجی می‌کند تا ثبت نامعتبر نتواند به‌صورت خاموش یک افزونهٔ سالم قبلی را حذف کند.
    - اگر نام بستهٔ pub مالک صفحه با `plugin.name` متفاوت است، `ownerPackage` را تنظیم کنید؛ Studio از آن برای گروه‌بندی صفحه و تطبیق میانبر Engine با وابستگی اعلام‌شده استفاده می‌کند و با `isAvailable(projectRoot)` دسترسی بر اساس پیکربندی پروژه را بررسی می‌نماید.
    - هنگام وجود ویرایش‌های ذخیره‌نشده در فرم، حتماً `project.onDirtyChanged(true/false)` را فراخوانی کنید تا Studio از تغییر صفحه و خروج تصادفی از پروژه جلوگیری کند.
    - به `project.saveRequests` گوش دهید تا میان‌بر Save تنظیم‌شده، جریان ذخیرهٔ اختصاصی همان صفحه را اجرا کند.

!!! note "ثبت به ازای هر موتور Flutter و بازنویسی طرح‌وارهٔ فیلد"
    ثبت در `StudioPlugins` به ازای هر موتور Flutter انجام می‌شود؛ میزبان‌های دسکتاپ باید افزونه‌های جانبی را در `main()` پیش از `runApp` ثبت کنند تا هر پنجرهٔ پروژه همان ثبت‌ها را داشته باشد. هنگام استفاده از `fieldSchemas`، کلیدها باید به شکل `'<component>.<field>'` باشند، طرح‌وارهٔ مؤلفه از قبل وجود داشته باشد و `replacement.name` با نام فیلد مطابقت کند.

!!! tip "کنترل ورودی و سیستم‌های پیش‌نمایش Studio"
    از `PreviewSetupStage.beforeLevelLoad` برای ثبت مؤلفه‌های سفارشی پیش از خواندن JSON و از `beforePlatformerSystems` / `afterPlatformerSystems` برای ترتیب‌دهی سیستم‌ها استفاده کنید. تنظیم `runtime.inputControls` دکمه‌های پیش‌فرض Left/Jump/Right را با شناسه‌های کنش بازی شما جایگزین می‌کند و ارسال یک لیست خالی کنترل‌های روی صفحه را کاملاً پنهان می‌نماید.

## نصب

هنوز روی pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابسته شوید (نیازمند Dart SDK `^3.10.8`):

```yaml
dependencies:
  zarvan_studio_api:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_studio_api
      ref: main
```

## گام‌های بعدی

- برای جزئیات یکپارچه‌سازی در میزبان، [راهنمای `zarvan_studio`](zarvan_studio.md#extension-points) را بخوانید.
- بستهٔ جانبی نمونه [`zarvan_ads_studio`](zarvan_ads_studio.md) را ببینید.
- ببینید: [کد منبع و README](../../../packages/zarvan_studio_api/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_studio_api)) و [همهٔ بسته‌ها](../packages.md).
