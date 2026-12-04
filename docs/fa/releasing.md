---
title: انتشار در فروشگاه‌ها
description: راهنمای ساخت خروجی امضاشدهٔ Android (AAB) و iOS (IPA) با دستور zarvan build-release برای انتشار بازی در فروشگاه‌ها.
---

# انتشار در فروشگاه‌ها

دستور `zarvan build-release` دستورات `flutter build appbundle` (برای Android) و `flutter build ipa` (برای iOS) را پوشش می‌دهد. این دستور چیزی را آپلود نمی‌کند؛ بلکه خروجی امضاشده‌ای تولید می‌کند که به Google Play Console یا App Store Connect تحویل می‌دهید.

## پیش از اولین انتشار

۱. **نسخه را تنظیم کنید** در `pubspec.yaml` (`version: 1.2.0+14`: نام نسخه `+` شمارهٔ بیلد). شمارهٔ بیلد باید در هر بار آپلود افزایش یابد. گزینه‌های `--build-name` / `--build-number` آن را بازنویسی می‌کنند.
۲. **شناسهٔ برنامه (app id) را بررسی کنید** (`--org` در زمان `create`، یا bundle id در Xcode / `applicationId` در Gradle). پس از اولین آپلود در فروشگاه دیگر امکان تغییر آن وجود ندارد.
۳. **لایه‌های اشکال‌زدایی را خاموش کنید**: لایه‌های collider / performance / fps در بیلدهای release به‌صورت اجباری خاموش می‌شوند، اما با این حال `assets/game_config.json` را بررسی کنید.
۴. دستور `dart analyze` / تست‌های خود را اجرا کنید، و `zarvan studio validate` را روی مراحل (Levels) خود بزنید.

## Android

Google Play الزام می‌کند که باندل با **کلید آپلود (upload key)** شما امضا شود، نه کلید دیباگ Flutter.

**یک‌بار برای همیشه:** یک keystore بسازید (آن و رمزهایش را در جای امنی نگه دارید — از دست دادن upload key دردسرساز است):

```bash
keytool -genkey -v -keystore release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

**یک‌بار برای همیشه:** کاری کنید Gradle فایل `android/key.properties` را بخواند؛ برای این کار قطعه کد زیر را به `android/app/build.gradle.kts` اضافه کنید (در صورت نبودن، دستور آن را چاپ می‌کند):

```kotlin
import java.util.Properties
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) load(f.inputStream())
}
// inside android { ... }
signingConfigs {
    create("release") {
        keyAlias = keystoreProperties["keyAlias"] as String?
        keyPassword = keystoreProperties["keyPassword"] as String?
        storeFile = keystoreProperties["storeFile"]?.let { file(it as String) }
        storePassword = keystoreProperties["storePassword"] as String?
    }
}
buildTypes { release { signingConfig = signingConfigs.getByName("release") } }
```

**در هر انتشار:**

```bash
zarvan build-release --android \
  --keystore-path release.jks --keystore-password "$KS_PASS" --key-alias upload --key-password "$KEY_PASS"
# -> build/app/outputs/bundle/release/app-release.aab
```

این دستور فایل `android/key.properties` را برای بیلد می‌نویسد و پس از پایان آن را حذف می‌کند. هرگز keystore یا آن فایل را commit نکنید.

## iOS (فقط macOS)

امضا (Signing) در Xcode پیکربندی می‌شود (**Signing & Capabilities**: تیم، bundle id، گواهی‌ها، پروفایل‌ها).

- **امضای خودکار:** `zarvan build-release --no-android --ios --team-id ABCDE12345` یک فایل `ExportOptions.plist` (روش app-store، امضای خودکار) تولید می‌کند و IPA را می‌سازد.
- **امضای دستی** (پروفایل یا گواهی توزیع مشخص): جزئیات را خودتان در یک `ExportOptions.plist` بنویسید و `--export-options-plist path/to/it.plist` را بدهید. گزینه‌های `--provisioning-profile` و `--codesign-identity` به‌تنهایی رد می‌شوند، زیرا `flutter build ipa` نمی‌تواند آن‌ها را به‌عنوان پرچم بپذیرد.
- **بیلد آزمایشی:** `--no-codesign` امضا را رد می‌کند.

IPA حاصل را با Organizer در Xcode یا `xcrun altool` / Transporter آپلود کنید.

## در CI

فایل keystore را به‌صورت یک secret با کدگذاری base64 نگه دارید، در job آن را به فایل رمزگشایی کنید، و رمزها را از متغیرهای secret بدهید (نه مقادیر ثابت در متن) — هشدار موجود در [مرجع CLI](reference/cli.md#build-release) را ببینید. ابتدا از `--dry-run` استفاده کنید تا دستور دقیق `flutter` که اجرا خواهد شد را ببینید.

## مواردی که پوشش داده نشده‌اند

ثبت و انتشار در Google Play / App Store، بررسی و عرضهٔ تدریجی (rollout)؛ توزیع وب و دسکتاپ؛ و code signing برای خود Studio (فایل `TODO.md` را ببینید).
