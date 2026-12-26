---
title: "مشارکت در مستندات و وب‌سایت یکپارچه"
description: "نحوهٔ ساخت وب‌سایت یکپارچهٔ دوزبانه (فارسی و انگلیسی) ZARVAN بدون MkDocs، فعال‌سازی هوک pre-push و بازتولید مراجع."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">وب‌سایت یکپارچه · بدون MKDOCS · برابری ۱۰۰٪ فارسی و انگلیسی</p>

# مشارکت در مستندات و وب‌سایت

وب‌سایت زروان در نشانی `https://meetarash.ir/zarvan/` به‌وسیلهٔ سازندهٔ یکپارچه و عامل‌محور [`tool/build_site.py`](../../tool/build_site.py) ساخته می‌شود که صفحهٔ فرود (`landing/index.html`)، تمام صفحات انگلیسی (`docs/`) و تمام همتایان ۱:۱ فارسی (`docs/fa/`) را در یک سیستم طراحی واحد ترکیب می‌کند و در هر پوش به `main` توسط `.github/workflows/docs.yml` منتشر می‌شود.
</div>

## ساخت و پیش‌نمایش محلی

```bash
python3 -m venv .venv && . .venv/bin/activate
pip install -r tool/site_requirements.txt

# اجرای تست‌های سازنده + بیلد سخت‌گیرانه (دقیقاً همان بررسی CI و pre-push)
python3 -m unittest discover -s tool -p 'test_build_site.py'
python3 tool/build_site.py --strict --out site

# پیش‌نمایش محلی
python3 -m http.server 8765 --directory site
```

## هوک خودکار پیش از Push (حفظ سبک واحد و برابری دوزبانه)

برای فعال‌سازی هوک گیت در هر کلون مخزن، یک‌بار دستور زیر را اجرا کنید:

```bash
bash tool/install_hooks.sh
```

در هر `git push` که فایل‌های `docs/`، `landing/`، `tool/` یا کدهای طرح‌واره/API را تغییر دهد، `.githooks/pre-push` به‌طور خودکار `python3 tool/build_site.py --strict --check` را اجرا می‌کند و موارد زیر را تضمین می‌کند:

- **برابری ۱۰۰٪ فارسی و انگلیسی** برای تمام مسیرهای ثبت‌شده در `tool/site_nav.yaml`
- **معتبر بودن YAML frontmatter** (قرار دادن `title` و `description` درون گیومهٔ دوتایی)
- **نبود هیچ پیوند داخلی شکسته یا تصویر گم‌شده**
- **حفظ سبک بصری یکپارچه و تولید کامل فایل‌های هوش مصنوعی** (`llms.txt`، `llms-full.txt`، `agent-docs/manifest.json`، `search-index.json`، `sitemap.xml`)

## قواعد نگارش

- هر صفحه یک ایدهٔ روشن داشته باشد و مخاطب، پیش‌نیازها، import عمومی و نتیجهٔ مورد انتظار را بیان کند.
- نیازمندی‌های محصول را در `prd/` و نسخهٔ فارسی را در `prd/fa/` نگه دارید. راهنمای کاربر، مرجع API و مستندات فنی در `docs/` قرار می‌گیرند.
- **برابری فارسی و انگلیسی را هم‌زمان حفظ کنید**: هرگاه `docs/<path>.md` را اضافه یا ویرایش کردید، همتای `docs/fa/<path>.md` را نیز در همان تغییر به‌روزرسانی کنید و در `tool/site_nav.yaml` ثبت کنید.
- **برای انتشارهای بزرگ پست وبلاگ بنویسید**: اگر مستندات همراه یک به‌روزرسانی بزرگ و قابل‌مشاهدهٔ انجین تغییر می‌کنند (قابلیت عمومی تازه، تغییر مهم رفتار یا کارایی، پشتیبانی پلتفرم، سازگاری یا امنیت)، در همان تغییر فایل‌های هم‌نام `blog/en/<slug>.md` و `blog/fa/<slug>.md` را اضافه کنید. وبلاگ تحریریه‌ای و جدا از مستندات فنی است و `tool/build_site.py` آن را خودکار می‌سازد؛ برای رفع ایرادهای کوچک یا تغییر صرفاً مستنداتی پست لازم نیست. در فرانت‌متر، `title`، `description` و تاریخ ISO را داخل گیومه قرار دهید.
- پیوند به سایر صفحات را با مسیر نسبی `.md` بنویسید؛ پیوندهایی که از `docs/` خارج می‌شوند به‌طور خودکار توسط `tool/build_site.py` به نشانی GitHub تبدیل می‌شوند.
- نام فایل‌ها و تاریخ نوشته‌های `blog/en/` و `blog/fa/` را هماهنگ نگه دارید. سازندهٔ سایت مسیرهای `/blog/` و `/fa/blog/`، صفحهٔ هر نوشته و حداکثر سه کارت تازه در صفحهٔ اصلی را منتشر می‌کند.
- نمودارها را در بلوک‌های `mermaid` بنویسید تا به‌صورت خودکار با تم تیره و روشن هماهنگ شوند.

## واقعی بودن نمونه‌کدها

- هر امضای Dart و پرچم CLI را با کد واقعی بسته‌ها (`packages/<pkg>/README.md` و `packages/<pkg>/lib/<pkg>.dart`) تطبیق دهید.
- هرگز `const` را با `Position`، `Velocity` یا `Collider` به‌کار نبرید.

## بازتولید مراجع خودکار

پس از تغییر طرح‌وارهٔ مؤلفه‌ها در `zarvan_core/schemas.dart`:

```bash
cd packages/zarvan_core
dart run tool/gen_component_docs.dart > ../../docs/reference/components.md
```

پس از افزودن یا تغییر عملیات در `zarvan_tools`:

```bash
cd packages/zarvan_tools
dart run tool/gen_api_docs.dart > ../../docs/reference/operations.md
dart run tool/gen_api_docs.dart --transports > ../../docs/reference/transports.md
```

## خروجی‌های آماده برای عامل‌های هوش مصنوعی

سازندهٔ `tool/build_site.py` تمامی فایل‌های کشف خودکار برای عامل‌های LLM را مستقیم در `site/` می‌سازد:

- `llms.txt` و `llms-full.txt`
- `agent-docs/manifest.json` با هش‌های SHA-256 و تفکیک زبان `en`/`fa`
- `agent-docs/pages/<src_uri>` (نسخهٔ خام Markdown هر صفحه، متصل به تگ `<link rel="alternate" type="text/markdown">` و دکمهٔ «کپی Markdown»)
- `agent-docs/operations/<group>.md` برای هر ۱۷ گروه عملیات
