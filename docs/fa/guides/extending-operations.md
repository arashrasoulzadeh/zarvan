---
title: گسترش رجیستری عملیات
description: راهنمای مشارکت‌کنندگان موتور برای افزودن عملیات جدید به رجیستری مشترک در CLI، MCP، REST و JSON-RPC.
---

# گسترش رجیستری عملیات

**مخاطب:** مشارکت‌کنندگان موتور. رجیستری قرارداد مشترک برای کشف توسط عامل، CLI، MCP، REST و JSON-RPC است.

## یافتن لایهٔ صحیح

- اعلان عملیات: `packages/zarvan_core/lib/src/ops/groups/`.
- اسمبل رجیستری: [all_operations.dart](../../../packages/zarvan_core/lib/src/ops/all_operations.dart).
- نوع‌های پارامتر و نتیجه: [param.dart](../../../packages/zarvan_core/lib/src/ops/param.dart)، [result.dart](../../../packages/zarvan_core/lib/src/ops/result.dart).
- آداپتورهای انتقال (Transport): کتابخانهٔ API در `zarvan_tools`.

## مثال: یک عملیات خواندن خالص

این یک اعلان عملیات نمونه است، نه یکی از عملیات نصب‌شدهٔ زروان (ZARVAN). تنها در صورتی آن را اضافه کنید که این قابلیت واقعاً مورد نیاز باشد.

```dart
Operation(
  name: 'example.echo',
  summary: 'Return the supplied text unchanged.',
  description: 'Returns the supplied text without changing state.',
  kind: OperationKind.read,
  scope: OperationScope.pure,
  idempotent: true,
  params: const [
    Param('text', ParamType.string,
      required: true, description: 'Text to return unchanged.'),
  ],
  handler: (ctx, args) => OpOutcome.data({'text': args['text']}),
  examples: const [
    Example('Echo text', {'text': 'hello'}, expect: {'text': 'hello'}),
  ],
)
```

هنگام استفاده از نوع‌های عمومی عملیات، `package:zarvan_core/zarvan_core_ops.dart` را import کنید. هنگام افزودن یک عملیات توکار در هسته، از importهای فایل‌های هم‌جوار پیروی کنید و آن را در گروه مناسب ثبت نمایید.

## چک‌لیست قرارداد

نوع عملیات (`OperationKind`) را بر اساس اثرات واقعی آن انتخاب کنید. یک عملیات با دسته‌بندی خواندن (read) همچنان ممکن است یک نشست داخل حافظه را تغییر دهد؛ این اثرات را به‌صراحت مستند کنید و هرگز از این دسته‌بندی برای دور زدن سیاست نوشتن فایل استفاده نکنید. نوشتن در محتوای پروژه باید یک `OpOutcome.proposal` همراه با یک `Proposal` از رکوردهای `FileChange` را برای خط لولهٔ ایمنی برگرداند. محتوای پروژه را مستقیماً از داخل handler ننویسید. ویرایش‌های مخرب نیازمند پیش‌نمایش و تأیید هستند.

هر پارامتر، مقدار پیش‌فرض، واحد و محدودیت را توصیف کنید. کدهای خطای پایدار به همراه مسیرها و راهنماهای مفید برگردانید. اطلاعات محرمانه (secrets) را از مثال‌ها، لاگ‌ها و خروجی‌ها دور نگه دارید. مثال‌ها، تست‌هایی برای ورودی نامعتبر و مجوزها، و در صورت امکان طرح‌وارهٔ (schema) خروجی اضافه کنید.

## اعتبارسنجی و بازتولید

```bash
(cd packages/zarvan_core && dart analyze --fatal-infos && dart test)
(cd packages/zarvan_tools && dart run tool/gen_api_docs.dart > ../../docs/reference/operations.md)
(cd packages/zarvan_tools && dart run tool/gen_api_docs.dart --transports > ../../docs/reference/transports.md)
(cd packages/zarvan_core && dart run tool/gen_bundled_docs.dart)
(cd packages/zarvan_tools && dart test)
mkdocs build --strict
```

اطمینان حاصل کنید که عملیات از طریق `engine.operation` قابل کشف است، مثال تعریف‌شدهٔ آن کار می‌کند و تمام لایه‌های انتقال مرتبط پاکت پاسخ (envelope) یکسانی برمی‌گردانند. [قراردادهای مستندسازی](../contributing-docs.md) را ببینید.
