---
title: "انتشار موتور"
description: "چک‌لیست و دستورات قابل اجرای اعتبارسنجی برای انتشار یکپارچهٔ نسخه‌های موتور زروان (ZARVAN) در همهٔ ۱۹ بسته، قالب‌ها و مستندات."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">نگهدارندگان · انتشار مونوریپو · نسخه‌گذاری یکپارچه</p>

# انتشار موتور

(انتشار یک *بازی* در فروشگاه‌ها راهنمای دیگری است: [انتشار در فروشگاه‌ها](releasing.md).)

موتور به‌صورت یک واحد یکپارچه عرضه می‌شود. هر بسته زیر `packages/` دارای `version` یکسان است و همهٔ آن‌ها تا زمان اجرای برنامهٔ pub.dev در `TODO.md` دارای `publish_to: none` هستند؛ آزمون `release_consistency_test.dart` در `zarvan_core` هر دو مورد را اعمال می‌کند، بنابراین افزودن یک بسته (مانند `zarvan_idle`) بدون آن‌ها باعث شکست CI می‌شود.
</div>

## چک‌لیست انتشار

1. مطمئن شوید همهٔ workflowها و بررسی‌های محلی روی شاخهٔ `main` سبز هستند (بسته‌های Dart خالص، بسته‌های Flutter، Studio، CLI و مستندات).
2. مقدار `version:` را در **تمامی** فایل‌های `packages/*/pubspec.yaml` به یک مقدار یکسان ارتقا دهید، و ورودی‌های `[Unreleased]` در `CHANGELOG.md` را زیر نسخهٔ جدید منتقل کنید.
3. آزمون `release_consistency_test.dart` را اجرا کنید تا یکسان بودن `version`، وجود `publish_to: none` و وجود فایل‌های `LICENSE`، `README.md` و `CHANGELOG.md` در همهٔ بسته‌ها (به‌جز برنامهٔ `zarvan_studio`) تأیید شود.
4. بررسی سرتاسری (end-to-end) از [CLAUDE.md](../../CLAUDE.md) را اجرا کنید: اجرای `zarvan create` برای هر قالب (`default_game`، `topdown_game`، `strategy_game`، `idle_game`) در برابر مخزن pushشده، سپس اجرای analyze و test روی هر پروژهٔ ساخته‌شده.
5. تگ `vX.Y.Z` را بزنید و تگ را push کنید. پروژه‌های ساخته‌شده `ref: main` را پین می‌کنند مگر اینکه با `--ref` ساخته شوند؛ اگر انتشار باید یک تگ را پین کند، همهٔ `ref:`های خودارجاع را **در همان کامیت** به آن به‌روزرسانی کنید (محدودیت شناخته‌شده در [CLAUDE.md](../../CLAUDE.md) را ببینید).
6. وقتی انتشار روی pub.dev آغاز شد: `publish_to: none` را برای هر بسته بردارید، به ترتیب وابستگی منتشر کنید (`zarvan_schema`، `zarvan_core`، `zarvan_flutter`، سپس `zarvan_platformer`، `zarvan_strategy`، `zarvan_idle`، `zarvan_cli`، `zarvan_api` و سایر بسته‌های همراه/برگ)، و وابستگی‌های git را با محدودیت‌های نسخه (version constraints) جایگزین کنید.

!!! warning
    بدون مجوز صریح، کامیت، تگ یا push انتشار انجام ندهید. همیشه قالب‌های تولیدشده را در برابر ref پوش‌شده آزمایش کنید و صرفاً به `pubspec_overrides.yaml` محلی تکیه نکنید.

## دستورات قابل اجرای اعتبارسنجی

تمامی دستورات زیر را از ریشهٔ مخزن اجرا کنید.

### ۱. بررسی یکپارچگی انتشار

یکسان بودن نسخه، `publish_to: none` و فرادادهٔ بسته‌ها را در `packages/*` بررسی می‌کند:

```bash
(cd packages/zarvan_core && dart test test/release_consistency_test.dart)
```

### ۲. حلقهٔ تست و تحلیل بسته‌های Dart خالص

تمامی ۹ بستهٔ Dart خالص (Dart `^3.9.0`) را پوشش می‌دهد:

```bash
for pkg in zarvan_schema zarvan_database zarvan_core zarvan_assets zarvan_achievements zarvan_eye zarvan_api zarvan_build zarvan_cli; do
  echo "=== $pkg ==="
  (cd packages/$pkg && dart pub get && dart analyze --fatal-infos && dart test) || exit 1
done
```

### ۳. حلقهٔ تست و تحلیل بسته‌های Flutter

۷ بستهٔ Flutter دارای دایرکتوری `test/` به همراه ۳ بستهٔ بدون تست (`zarvan_ui`، `zarvan_studio_api`، `zarvan_ads_studio` فقط با analyze) را پوشش می‌دهد:

```bash
for pkg in zarvan_flutter zarvan_platformer zarvan_strategy zarvan_idle zarvan_quiz zarvan_ads zarvan_studio; do
  echo "=== $pkg ==="
  (cd packages/$pkg && flutter pub get && flutter analyze --fatal-infos && flutter test) || exit 1
done

for pkg in zarvan_ui zarvan_studio_api zarvan_ads_studio; do
  echo "=== $pkg (analyze only) ==="
  (cd packages/$pkg && flutter pub get && flutter analyze --fatal-infos) || exit 1
done
```

!!! note
    بسته‌های `zarvan_studio_api`، `zarvan_studio` و `zarvan_ads_studio` نیازمند Dart `^3.10.8` هستند.

### ۴. تست دود `zarvan create` (هر ۴ قالب)

ساخت پروژه در برابر Git ref پوش‌شده (در صورت بررسی تگ انتشار، `--ref main` را جایگزین کنید) و پاکسازی در `/tmp`:

```bash
SMOKE_DIR=$(mktemp -d /tmp/zarvan_smoke.XXXXXX)
for tpl in default_game topdown_game strategy_game idle_game; do
  echo "=== Smoke: $tpl ==="
  dart run packages/zarvan_cli/bin/zarvan.dart create "smoke_$tpl" \
    --template "$tpl" \
    --output-dir "$SMOKE_DIR" \
    --ref main || exit 1
  (cd "$SMOKE_DIR/smoke_$tpl" && flutter analyze --fatal-infos && flutter test) || exit 1
done
rm -rf "$SMOKE_DIR"
```

### ۵. بررسی سخت‌گیرانهٔ مستندات و تازگی مراجع تولیدشده

هوک‌های MkDocs، صحت لینک‌ها و تصاویر، تولید `llms.txt` / `agent-docs/` و به‌روز بودن مراجع مؤلفه‌ها و عملیات‌ها را بررسی می‌کند:

```bash
python -m unittest discover -s hooks -p 'test_*.py'
mkdocs build --strict
test -s site/llms.txt && test -s site/llms-full.txt
test -s site/agent-docs/manifest.json

# بررسی تازگی مراجع تولیدشده و مستندات بسته‌بندی‌شده
(cd packages/zarvan_api && dart test test/docs_test.dart)
(cd packages/zarvan_core && dart test test/ops/engine_docs_test.dart)
```

## آمادگی انتشار (بررسی‌شده)

اجرای `dart pub publish --dry-run` روی `zarvan_schema` (با حذف `publish_to: none` در یک کپی موقت) **۰ هشدار** گزارش می‌دهد: دارای `LICENSE`، `README.md`، `CHANGELOG.md` و فرادادهٔ معتبر است. سایر بسته‌ها فعلاً فقط به این دلیل نمی‌توانند dry-run شوند که وابستگی آن‌ها به `zarvan_schema`/`zarvan_core` از نوع وابستگی git است؛ به محض اینکه آن دو روی pub.dev قرار گیرند، بلوک‌های git را با محدودیت‌های `^0.1.0` جایگزین کنید و dry-run را به ترتیب وابستگی دوباره اجرا کنید.

## گام‌های بعدی

- تنظیمات محلی و overrideهای وابستگی را در [CONTRIBUTING.md](../../CONTRIBUTING.md) ببینید.
- برای ساخت نسخهٔ فروشگاه بازی‌ها (Android AAB / iOS IPA)، [انتشار در فروشگاه‌ها](releasing.md) را بخوانید.
- قواعد بازسازی مستندات تولیدشده را در [کار روی مستندات](contributing-docs.md) بررسی کنید.
