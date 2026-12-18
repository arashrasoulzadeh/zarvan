---
title: zarvan_flutter
description: پوستهٔ Flutter موتور زروان (ZARVAN) برای رندر، ورودی، دوربین، صدا و ذخیره/بارگذاری بدون منطق گیم‌پلی.
---

# zarvan_flutter

**محیط اجرا:** Flutter · **مخاطب:** توسعه‌دهندگان · **وابسته به:** `zarvan_core`

پوستهٔ Flutter: رندر، ورودی، دوربین، صدا و ذخیره/بارگذاری. این بسته **هیچ منطق گیم‌پلی‌ای** ندارد. گیم‌پلی، فیزیک و هوش مصنوعی در `zarvan_core` قرار می‌گیرند.

## محتویات بسته

| بخش | آنچه در اختیارتان می‌گذارد |
|---|---|
| `Game`، `Scene`، `runGame` | کلاس `Game` را گسترش می‌دهید و نخستین `Scene` را برمی‌گردانید؛ `runGame` جهت‌گیری صفحه، بارگذاری دارایی‌ها، چرخهٔ حیات، تعویض صحنه و حلقهٔ رندر را مدیریت می‌کند. |
| خط‌لولهٔ بارگذاری | گام‌های آماده‌سازی بازی و صحنه وابستگی‌های خود را اعلام می‌کنند، در صورت امکان به‌صورت موازی اجرا می‌شوند، پیشرفت وزن‌دار گزارش می‌دهند و در صورت خطا بارگذاری را متوقف می‌کنند. |
| شبکه‌سازی مشترک | `Game.network` / `Scene.network` یک کلاینت مشترک `package:http` و ردیابی اختیاری بارگذاری را برای درخواست‌ها و عملیات SDK فراهم می‌کنند. |
| `GameConfig` | اطلس‌ها، صدا، تحویل صفحهٔ آغازین (splash) و تنظیمات اختصاصی هر بازی. |
| رندر | اسپرایت‌ها و اطلس‌ها، رندر کاشی (tile)، پارالاکس، ذرات، نورپردازی (`Light2D`)، ترتیب رسم z-index، ماسک‌گذاری `ClipShape`، اشکال تخت، پس‌پردازش و ثبت تصویر. |
| ورودی | صفحه‌کلید، اشاره‌گر، کنترل‌های لمسی موبایل، جوی‌استیک و بازخورد لمسی (haptics). |
| دوربین | دنبال‌کردن، محدوده‌ها و لرزش دوربین. |
| صدا | `AudioManager` و رویدادهای صوتی. |
| ذخیره/بارگذاری | ذخیره‌سازی و بازیابی یک `World`. |
| رابط کاربری | صفحهٔ آغازین و سازندهٔ رابط کاربری. |
| گزارش خطا | `ErrorReportingManager` و گزارشگرها. |
| تست | ویجت‌های پشتیبانی تست برای آزمون‌های بی‌صفحه (headless) صحنه. |

تابع `registerFlutterComponents(world)` را در کنار `registerCoreComponents(world)` فراخوانی کنید تا مؤلفه‌های (Component) سمت Flutter نیز مانند بقیه سریال‌سازی شوند.

## مثال سریع

```dart
class MyGame extends Game {
  @override
  GameConfig get config => const GameConfig();

  @override
  Scene createInitialScene() => MyScene();
}

void main() => runGame(MyGame());
```

ببینید: [رندر](../concepts/rendering.md)، [نورپردازی](../concepts/lighting.md)،
[پس‌پردازش](../concepts/post-processing.md)،
[صفحهٔ آغازین و بارگذاری](../concepts/splash-screen.md)،
[شبکه‌سازی مشترک](../concepts/networking.md) و [صدا](../concepts/audio.md).

## نصب

هنوز روی pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابسته شوید، همان‌طور که `zarvan create` پروژه‌های ساخته‌شده را متصل می‌کند:

```yaml
dependencies:
  zarvan_flutter:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_flutter
      ref: main
```

## پیوندها

- [کد منبع و README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_flutter)
- [تغییرات نسخه (Changelog)](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_flutter/CHANGELOG.md)
- [مرجع API تولیدشده](https://meetarash.ir/zarvan/api/zarvan_flutter/)
- [همهٔ بسته‌ها](../packages.md)

## ابزارهای کمکی رابط کاربری صحنه

`zarvan_flutter` ابزارهای کمکی قابل استفادهٔ مجدد برای صحنه را بدون تحمیل چیدمان ویجت یا تصمیم‌گیری دربارهٔ نحوهٔ رسم صفحات بازی صادر می‌کند:

- `composeImageCardArtwork` یک تصویر را در یک رستر ثابت جا می‌دهد، گوشه‌های گرد را برش می‌زند و به‌صورت اختیاری یک ته‌رنگ تار برای زیرنویس پایین کارت پیش‌رندر می‌کند. از `CardImageFit.cover` برای پر کردن کارت یا `contain` برای حفظ کل تصویر استفاده کنید؛ `ui.Image` برگردانده‌شده متعلق به فراخواننده است و باید `dispose` شود.
- `ResponsiveWorldLayout` مستطیل‌های بوم طراحی را با یک ضریب مقیاس به جهان کنونی نگاشت می‌کند. `fromTop` ارتفاع اضافی را بر اساس سهم توزیع می‌کند، در حالی که `fromBottom` کنترل‌ها را چسبیده به پایین نمای دید (viewport) نگه می‌دارد.
- `WorldTextFitter` با معیارهای فونت Flutter اندازهٔ برچسب را در یک کادر ثابت جا می‌دهد و جهت راست‌به‌چپ و متن چندخطی را پشتیبانی می‌کند. آن را هنگام تغییر برچسب اجرا کنید و اندازهٔ برگشتی را به مؤلفهٔ `Text` بازی بدهید.
- `ViewportScrollController` آفست‌ها را محدود (clamp) می‌کند، مسافت کشیدن تجمعی را می‌پذیرد و با استفاده از `dt` شبیه‌سازی به نرمی به سمت آفست‌های درخواستی حرکت می‌کند.
- `TabTransitionController` یک موقعیت تب اعشاری و یک مقدار تاری کوتاه را در اختیار بازی قرار می‌دهد تا در گذار اختصاصی خود اعمال کند.
- `IndependentImageCarousel` مقادیر یکتا را برای اسلات‌ها انتخاب می‌کند؛ مالکیت تایمر، بارگذاری تصویر و انیمیشن هر اسلات بر عهدهٔ بازی است.

```dart
import 'dart:ui' as ui;

final card = await composeImageCardArtwork(
  source: sourceImage,
  size: const ui.Size(320, 220),
  style: const ImageCardArtworkStyle(
    fit: CardImageFit.cover,
    cornerRadius: 20,
    bottomOverlayFraction: .36,
    bottomBlurSigma: 10,
  ),
);
// تا زمانی که از `card` استفاده می‌شود آن را نگه دارید، سپس card.dispose() را صدا بزنید.

final layout = ResponsiveWorldLayout(
  designSize: const ui.Size(400, 800),
  viewport: ui.Rect.fromLTWH(0, 0, world.width, world.height),
);
final panelRect = layout.fromTop(
  const ui.Rect.fromLTWH(20, 120, 360, 180),
  extraHeightShare: .4,
);

final scroll = ViewportScrollController(maxOffset: 900);
scroll.scrollTo(240, smooth: true);
scroll.update(dt); // فراخوانی از حلقهٔ به‌روزرسانی صحنه.
```
