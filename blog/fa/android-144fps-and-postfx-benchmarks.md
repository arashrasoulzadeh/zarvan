---
title: "۷٫۳ برابر سرعت بیشتر CPU موبایل و ۱۲ از ۱۲ صحنه روی ۱۴۴ FPS"
description: "بهینه‌سازی‌های ایمن رندرینگ، فیزیک، اسنپ‌شات و JobSystem روی گوشی واقعی Samsung SM S731B مجموع CPU را به ۲۷٫۵ میلی‌ثانیه و همه ۱۲ صحنه GPU (شامل Post-FX Bloom و CRT) را به ۰/۹۰ jank رساند."
date: "2026-12-27"
---

# ۷٫۳ برابر سرعت بیشتر CPU موبایل و ۱۲ از ۱۲ صحنه روی ۱۴۴ FPS

اجرای تازهٔ Flutter Profile AOT روی گوشی واقعی **Samsung SM S731B** (تراشه Exynos 2400e، اندروید ۱۷ / API 37، Impeller Vulkan) **۲۵ مورد** شامل ۱۳ بارکاری CPU و ۱۲ صحنهٔ زندهٔ `FrameTiming` (با دو صحنهٔ جدید **Post-FX Bloom** و **CRT**) را اندازه‌گیری کرد.

در مقایسه با خط پایهٔ P0 روی همان دستگاه:

- **مجموع CPU (۱۳ مورد مشترک):** `201.002 ms ← 27.517 ms` (**−۸۶٫۳٪ · ۷٫۳۰× سریع‌تر**)
- **مجموع GPU raster (۱۰ صحنهٔ مشترک):** `21.080 ms ← 18.288 ms` (**−۱۳٫۲٪ · ۱٫۱۵× سریع‌تر**)
- **پایداری فریم:** **۰/۹۰ فریم jank (بالای ۱۶٫۶۷ میلی‌ثانیه)** در هر ۱۲ صحنه و قبولی **۱۲ از ۱۲ صحنه** در بودجهٔ **۱۴۴ FPS** در P95.

## چه تغییراتی انجام شد

- **رندرینگ (`zarvan_rendering`):** حذف `setState` فریم‌به‌فریم در `EngineView` با `ChangeNotifier`، استفادهٔ مجدد از بافر اسنپ‌شات موقعیت‌ها در fixed-timestep، pool کردن مپ‌های اسپرایت، دسته‌بندی `HudBar`های هم-`zIndex`، حذف lookup تکراری `positions.get`، محاسبهٔ alpha ذرات با bit-ops، بیرون‌بردن `cos`/`sin` باد در `ParticleSystem`، کش کردن لیست سگمنت‌های نور GPU در هر فریم، رسم `Scanlines` با یک `Path`، خروج زودهنگام برای `TileMap`/`Text`/`HudBar` خارج از صفحه و بستن نشت‌های `codec`/`picture`/`Expando`.
- **فیزیک (`zarvan_physics`):** افزودن `expectedCapacity` در `SpatialHash`، جلوگیری از بازسازی غیرضروری جدول در صحنه‌های mixed-radius، پیمایش تفاضلی در `raycastEntities` و استفادهٔ مجدد از بافرهای scratch در `PackedBroadphaseJob`.
- **هسته (`zarvan_core`):** تبدیل `JobSystem.dispatchBatch` به ارسال دسته‌ای (chunked) با یک پیام به ازای هر worker، استفاده از `activeRegistrations()` و `serializeEntityWith` و patch درجا در `WorldSnapshot` (کاهش `capture` روی ۵ هزار موجودیت از ۱۸٫۶۳ به **۸٫۲۱ میلی‌ثانیه** با P95 **۱۴٫۲۸ میلی‌ثانیه**)، و اصلاح `world.query` و `world.snapshot(entities:)`.
- **Post-FX روی دستگاه:** `ShaderPostProcessed` اکنون از `maxFps`، `paused` و `shouldContinueTicking` پشتیبانی می‌کند. با ۴۰۰ اسپرایت متحرک روی Impeller Vulkan، میانه/P95 برای `postfx.bloom` برابر **0.773 / 1.053 ms** و برای `postfx.crt` برابر **0.838 / 1.093 ms** بود.

[گزارش کامل بنچمارک](../../docs/fa/benchmarks.md#android-profile-2026-12-27) و [دادهٔ خام اندروید](../../docs/data/android_sm_s731b_2026-12-27.json) در دسترس هستند. اندازه‌گیری روی iOS Metal، Web و دسکتاپ Windows/Linux همچنان باز است.
