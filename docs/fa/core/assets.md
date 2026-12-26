---
title: هسته · آرشیو دارایی‌ها و بسته‌های زمان اجرا
description: "بستهٔ Dart خالص برای قالب کانتینر ایندکس‌شدهٔ .zarvanasset، سازندهٔ قطعی بسته‌های دارایی و مانیفست‌های راه‌دور با هش قطعه‌ای."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">DART خالص · بدون FLUTTER · آرشیوهای ایندکس‌شدهٔ دارایی</p>

# آرشیو دارایی‌ها و بسته‌های زمان اجرا

the Core asset module بستهٔ Dart خالص زروان (ZARVAN) برای قالب کانتینر نسخه‌بندی‌شدهٔ `.zarvanasset` و سازندهٔ بسته‌های دارایی پروژه است. این بسته رمزگذاری و رمزگشایی آرشیو، تجزیهٔ مانیفست `zarvan.assets.yaml`، تولید قطعی بسته‌های مشترک (`shared`)، به‌ازای هر صحنه (`scenes`) و گروه‌های تنبل (`groups`)، مانیفست‌های راه‌دور با هش قطعه‌ای (chunk-hashed) و دریافت بازهٔ بایت با بررسی یکپارچگی و کش قابل تعویض را فراهم می‌کند. یکپارچه‌سازی زمان اجرای Flutter توسط [`zarvan_flutter`](../packages/zarvan_flutter.md) ارائه می‌شود.

**زمان اجرا:** Dart خالص (`sdk: ^3.9.0`) · **مخاطبان:** بازی‌سازها، ابزارهای بیلد · **وابستگی‌های داخلی:** ندارد (فقط `archive`، `crypto`، `path`، `yaml`)
</div>

## نصب و وارد کردن (Import)

این بسته هنوز در pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق Git در `pubspec.yaml` به آن وابسته شوید:

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
```

```dart
import 'package:zarvan_core/assets.dart';
```

## شروع سریع: بسته‌بندی، بررسی و اعتبارسنجی آرشیو

```dart
import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/assets.dart';

Future<void> main() async {
  // ۱. رمزگذاری قطعی بایت‌ها در قالب کانتینر .zarvanasset
  final archiveBytes = ZarvanAssetArchive.encode({
    'assets/i18n/en.json': utf8.encode('{"title":"Zarvan"}'),
    'assets/levels/main.level.json': utf8.encode('{"entities":[]}'),
  });

  // ۲. باز کردن و بررسی فرادادهٔ ایندکس بدون از حالت فشرده درآوردن بارداده‌ها
  final archive = ZarvanAssetArchive.open(archiveBytes);
  final levelEntry = archive.entries['assets/levels/main.level.json']!;
  print('Compression: ${levelEntry.compression}, SHA-256: ${levelEntry.sha256}');

  // ۳. خواندن و بررسی یکپارچگی یک ورودی مشخص
  final levelBytes = archive.read('assets/levels/main.level.json');
  print(utf8.decode(levelBytes));

  // ۴. یا ساخت همهٔ بسته‌های پروژه از روی zarvan.assets.yaml
  final outputs = await const ZarvanAssetPackBuilder().build(
    projectRoot: Directory.current.path,
    manifestPath: 'zarvan.assets.yaml',
    outputDirectory: 'assets/packs',
  );
  print('Built outputs: $outputs');
}
```

## مانیفست پروژه (`zarvan.assets.yaml`)

هر فایل منبع در `zarvan.assets.yaml` فقط یک مالک دارد. دارایی‌های `shared` در همهٔ صحنه‌ها در دسترس هستند، کلیدهای `scenes` به شناسه‌های پایدار صحنه نگاشت می‌شوند و کلیدهای `groups` بسته‌های تنبل (lazy) می‌سازند که تنها هنگام درخواست کد برای یکی از مسیرهای نگاشت‌شده باز می‌شوند:

```yaml
version: 1
shared:
  - assets/i18n/en.json
scenes:
  main:
    - assets/levels/main.level.json
    - assets/images/player.png
  cave:
    - assets/levels/cave.level.json
    - assets/images/cave-background.png
groups:
  world-atlas:
    - assets/packed/world-atlas.webp
```

اجرای `ZarvanAssetPackBuilder.build` فایل‌های زیر را تولید می‌کند:

- `assets/packs/shared.zarvanasset`
- `assets/packs/scenes/<sceneId>.zarvanasset` برای هر صحنه
- `assets/packs/groups/<groupId>.zarvanasset` برای هر گروه تنبل
- `assets/packs/catalog.json` شامل نگاشت مسیر بسته‌ها، خلاصه‌های SHA-256 و مالک هر دارایی

!!! note "جاسازی خودکار فایل جانبی اطلس"
    هنگامی که یک تصویر فهرست‌شده (`.png`، `.jpg`، `.jpeg`، `.bmp`، `.gif`، `.webp`) دارای فایل جانبی `.json` هم‌نام با نگاشت سطح بالای `regions` باشد (مانند `assets/packed/world-atlas.json`)، سازنده به‌صورت خودکار آن مانیفست برش را درون همان بسته جاسازی می‌کند. ورودی JSON به‌طور جداگانه فشرده‌سازی و با SHA-256 بررسی شده و به کاتالوگ زمان اجرا اضافه می‌شود.

!!! warning "قوانین مانیفست و قطعیت ساخت"
    - شناسه‌ها در `scenes` و `groups` باید با الگوی `^[A-Za-z0-9][A-Za-z0-9._-]*$` مطابقت داشته باشند و شناسهٔ صحنه نمی‌تواند `shared` باشد.
    - مالکیت تکراری میان `shared`، `scenes` و `groups` با خطای `FormatException` رد می‌شود.
    - مسیرهای تولیدشدهٔ `assets/packs/` به عنوان ورودی منبع رد می‌شوند.
    - ساخت‌ها قطعی هستند: ورودی‌های یکسان آرشیوهای کاملاً همسان بایت‌به‌بایت تولید می‌کنند و زمان تغییر (modification time) بسته‌های تغییرنکرده را حفظ می‌کنند.

## APIهای کلیدی صادرشده

| نماد | نقش | اعضای کلیدی |
|---|---|---|
| `ZarvanAssetArchive` | خواننده و نویسندهٔ دودویی ایندکس‌شدهٔ `.zarvanasset` | `formatVersion` (`1`)، `alignment` (`16`)، `entries`، `byteLength`، `encode(files)`، `open(bytes)`، `read(name)`، `storedBytes(name)`، `decodeEntry(entry, stored)` |
| `ZarvanAssetEntry` | فرادادهٔ یک فایل بسته‌بندی‌شده | `name`، `offset`، `size`، `uncompressedSize`، `compression` (`'none'` یا `'zlib'`)، `sha256` |
| `ZarvanAssetArchiveFile` | کمکی `dart:io` برای فایل‌های آرشیو | `open(path)`، `write(path, files)` |
| `ZarvanAssetManifest` | تجزیه‌گر و اعتبارسنج `zarvan.assets.yaml` | `shared`، `scenes`، `groups`، `fromYaml(source)`، `fromJson(source)`، `toJson()`، `resolveFiles(projectRoot)` |
| `ZarvanAssetPackBuilder` | سازندهٔ قطعی بسته‌ها و کاتالوگ پروژه | `build(projectRoot:, manifestPath:, outputDirectory:, incremental:, onPack:)` |
| `ZarvanRemoteAssetManifest` | کاتالوگ راه‌دور مبتنی بر محتوا برای بسته‌ها و قطعات | `version`، `formatVersion`، `packs`، `assets`، `fromJson(source)`، `toJson()` |
| `ZarvanRemotePackDescriptor` | نشانی، اندازه، هش کامل و قطعات یک بستهٔ راه‌دور | `url`، `size`، `sha256`، `chunks`، `fromMap(map)`، `toJson()` |
| `ZarvanRemotePackChunk` | قطعهٔ پیوستهٔ بازهٔ بایت با SHA-256 | `offset`، `length`، `sha256`، `fromMap(map)`، `toJson()` |
| `ZarvanRemoteAssetManifestBuilder` | تولید `remote_manifest.json` از `catalog.json` | `build(projectRoot:, baseUri:, catalogPath:, outputPath:, chunkSize:)` |
| `ZarvanRemotePackClient` | دریافت‌کنندهٔ موازی بازهٔ بایت با بررسی هش | `loadPack(packId)`، `maxParallelChunks`، `onChunkProgress` |
| `ZarvanAssetPackCache` | رابط کش قطعات مبتنی بر هش محتوا | `read(contentSha256)`، `write(contentSha256, bytes)`، `remove(contentSha256)` |
| `MemoryZarvanAssetPackCache` | پیاده‌سازی درون‌حافظه‌ای `ZarvanAssetPackCache` برای تست و وب | پیاده‌سازی `ZarvanAssetPackCache` |
| `DirectoryZarvanAssetPackCache` | کش دیسکی قطعات (`dart:io`؛ در وب `UnsupportedError` می‌دهد) | `DirectoryZarvanAssetPackCache(directory)` |

## مانیفست‌های راه‌دور و تحویل قطعه‌ای

یک مانیفست CDN قطعه‌بندی‌شده را از روی `assets/packs/catalog.json` محلی با استفاده از `ZarvanRemoteAssetManifestBuilder` (یا گام خط‌لولهٔ `zarvan.assets.remote-manifest` در [`zarvan_tools`](../packages/zarvan_tools.md)) بسازید:

```dart
final manifestPath = await const ZarvanRemoteAssetManifestBuilder().build(
  projectRoot: '.',
  baseUri: Uri.parse('https://cdn.example/game/assets/packs/'),
  catalogPath: 'assets/packs/catalog.json',
  outputPath: 'assets/packs/remote_manifest.json',
  chunkSize: 1024 * 1024, // قطعات ۱ مگابایتی
);
```

نمونهٔ خروجی `remote_manifest.json`:

```json
{
  "version": 1,
  "formatVersion": 1,
  "packs": {
    "shared": {
      "url": "https://cdn.example/game/assets/packs/shared.zarvanasset",
      "size": 4096,
      "sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
      "chunks": [
        {
          "offset": 0,
          "length": 4096,
          "sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        }
      ]
    }
  },
  "assets": {
    "assets/i18n/en.json": "shared"
  }
}
```

در زمان اجرا (یا در تست‌ها و ابزارهای Dart خالص)، `ZarvanRemotePackClient` قطعات را تا سقف `maxParallelChunks` دریافت می‌کند، هر قطعه را بر اساس SHA-256 آن در `ZarvanAssetPackCache` کش می‌کند، هش کل بستهٔ سرهم‌شده را تأیید می‌کند و یک `ZarvanAssetArchive` بازشده برمی‌گرداند:

```dart
final client = ZarvanRemotePackClient(
  manifest: remoteManifest,
  manifestUri: Uri.parse('https://cdn.example/game/assets/packs/remote_manifest.json'),
  fetchRange: myHttpRangeFetcher,
  cache: DirectoryZarvanAssetPackCache('.zarvan/cache/remote-packs'),
  maxParallelChunks: 4,
);
final sharedPack = await client.loadPack('shared');
```

## ساختار قالب باینری (نسخهٔ ۱)

| بخش / آفست | اندازه | توضیح |
|---|---|---|
| سرآیند جادویی (Magic) | ۸ بایت | رشتهٔ ASCII برابر `ZARVANAS` (`0x5a 41 52 56 41 4e 41 53`) |
| نسخهٔ قالب | ۴ بایت | عدد `uint32` با ترتیب little-endian (`1`) |
| طول بایتی ایندکس | ۸ بایت | عدد `uint64` با ترتیب little-endian برای طول ایندکس JSON با کدگذاری UTF-8 |
| ایندکس JSON | متغیر | `{"version": 1, "entries": {path: {offset, size, uncompressedSize, compression, sha256}}}` |
| لایه‌گذاری (Padding) | ۰ تا ۱۵ بایت | صفرگذاری تا مرز هم‌ترازی ۱۶ بایتی |
| بارداده‌ها (Payloads) | متغیر | هر ورودی در آفست هم‌تراز ۱۶ بایتی آغاز می‌شود (`zlib` در صورت کوچک‌تر شدن، در غیر این صورت `none`) |

## گام‌های بعدی

- [بسته‌های دارایی زروان](../concepts/zarvan-assets.md) — بارگذاری صحنه در زمان اجرا، کشف کاتالوگ در `GameRunner` و پیش‌واکشی راه‌دور
- [پرامپت مهاجرت به بسته‌های دارایی](../guides/zarvan-assets-migration-prompt.md) — مهاجرت پروژهٔ دارای دارایی‌های پراکنده به `zarvan.assets.yaml`
- [`zarvan_tools`](../packages/zarvan_tools.md) — اجرای `zarvan.assets.validate`، `zarvan.assets.pack` و `zarvan.assets.remote-manifest` از CLI یا خط‌لوله‌های ساخت
- [README و کد منبع بسته](../../../packages/zarvan_core/README.md#core-modules) — نقطهٔ ورود منبع در مخزن

## بسته‌بندی افزایشی

`ZarvanAssetPackBuilder.build` از فایل‌های هر بسته اثر انگشت می‌سازد و
پیش از استفادهٔ دوباره، آرشیو موجود را بررسی می‌کند. اطلاعات محلی در
`.zarvan/cache/asset-packs` قرار می‌گیرند. بستهٔ تغییرکرده یا آسیب‌دیده دوباره
ساخته می‌شود. برای غیرفعال کردن از `incremental: false` استفاده کنید.
تابع اختیاری `onPack` مسیر خروجی و وضعیت استفادهٔ مجدد را دریافت می‌کند.
