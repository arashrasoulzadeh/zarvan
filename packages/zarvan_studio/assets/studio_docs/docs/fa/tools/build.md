---
title: "zarvan_tools"
description: "بستهٔ Dart خالص برای خط‌لوله‌های اعلانی بیلد بازی‌های زروان با گراف وابستگی، اجرای موازی محدود، کش محتوا و رویدادهای JSONL."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">DART خالص · بدون FLUTTER · اجراکنندهٔ گراف بیلد</p>

# Build pipeline

`zarvan_tools` موتور اعلانی خط‌لولهٔ بیلد زروان (ZARVAN) به زبان Dart خالص است. این بسته گراف‌های نسخه‌بندی‌شدهٔ `zarvan.build.yaml` را تجزیه می‌کند، شناسه‌ها، وابستگی‌ها و نبود چرخه را پیش از اجرا اعتبارسنجی می‌نماید، گام‌های مستقل آماده را تا سقف `maxParallel` زمان‌بندی می‌کند، خروجی‌های تغییرنکرده را از کش مبتنی بر محتوا بازیابی می‌نماید و رویدادهای ساختاریافتهٔ JSONL برای پیشرفت، لاگ و مصنوعات (artifacts) منتشر می‌کند.

**زمان اجرا:** Dart خالص (`sdk: ^3.9.0`) · **مخاطبان:** سازندگان ابزار، میزبان‌های CLI و CI · **وابستگی‌های داخلی:** ندارد (فقط `crypto`، `path`، `yaml`)
</div>

## نصب و وارد کردن (Import)

این بسته هنوز در pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق Git در `pubspec.yaml` به آن وابسته شوید:

```yaml
dependencies:
  zarvan_tools:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_tools
      ref: main
```

```dart
import 'package:zarvan_tools/build.dart';
```

## ساخت بازی از CLI

```bash
zarvan build web --project-dir ../my_game --release
zarvan build android --project-dir ../my_game --release
```

دستور وابستگی‌های Flutter را دریافت می‌کند، خط لولهٔ اختیاری پروژه را اجرا
می‌کند و سپس هدف را می‌سازد. Android خروجی App Bundle می‌دهد. برای ساخت بدون
هدف صریح، `gameBuild.defaultTarget` را در YAML خط لوله تنظیم کنید. بخش
`pipeline.steps` نیز باید وجود داشته باشد و می‌تواند یک نگاشت خالی باشد.
هدف‌ها و گزینه‌ها در [مرجع CLI](../reference/cli.md#build) آمده‌اند.

## شروع سریع: اجرای یک خط‌لوله در Dart

```dart
import 'package:zarvan_tools/build.dart';

const configYaml = '''
version: 1
pipeline:
  maxParallel: 3
  onFailure: stop
  steps:
    validate:
      uses: command
      with:
        command: dart
        args: [--version]
    report:
      uses: command
      needs: [validate]
      with:
        command: dart
        args: [--version]
      onFailure: continue
''';

Future<void> main() async {
  final config = PipelineConfig.fromYaml(configYaml);
  final result = await PipelineRunner(
    projectDirectory: '.',
    handlers: const [CommandStepHandler()],
    cache: FilePipelineCache(projectDirectory: '.'),
    eventLogFile: '.zarvan/build/runs.jsonl',
  ).run(
    config,
    onEvent: (event) {
      print('${event.kind.name} (${event.stepId ?? 'pipeline'})');
    },
  );

  print('Run ${result.runId} succeeded: ${result.succeeded}');
}
```

## طرح‌وارهٔ YAML خط‌لوله (`zarvan.build.yaml`)

```yaml
version: 1
pipeline:
  maxParallel: 4
  onFailure: stop        # "stop" (پیش‌فرض) یا "continue"
  steps:
    validate_assets:
      uses: zarvan.assets.validate
      with:
        manifest: zarvan.assets.yaml
    pack_assets:
      uses: zarvan.assets.pack
      needs: [validate_assets]
      inputs:
        - zarvan.assets.yaml
        - assets/i18n/en.json
      outputs:
        - assets/packs
      with:
        manifest: zarvan.assets.yaml
        outputDirectory: assets/packs
    analyze_code:
      uses: command
      with:
        command: dart
        args: [analyze, --fatal-infos]
        cwd: .
        env:
          CI: "true"
      onFailure: continue
```

| فیلد | دامنه | کارکرد |
|---|---|---|
| `version` | سطح بالا | باید `1` باشد (در صورت نبودن به طور پیش‌فرض `1` در نظر گرفته می‌شود). |
| `pipeline.maxParallel` | خط‌لوله | عدد صحیح مثبت برای سقف گام‌های آمادهٔ هم‌زمان (پیش‌فرض `4`). |
| `pipeline.onFailure` | خط‌لوله / گام | `stop` (توقف زمان‌بندی گام‌های جدید هنگام خطا) یا `continue` (ادامهٔ شاخه‌های مستقل و مسدود کردن وابسته‌ها). |
| `steps.<id>.uses` | گام | مقدار `PipelineStepHandler.type` ثبت‌شده (مانند `command` یا گرداننده‌های میزبان). |
| `steps.<id>.needs` | گام | فهرست شناسه‌های گام‌های پیش‌نیاز که باید به وضعیت `succeeded` برسند. |
| `steps.<id>.inputs` | گام | فایل‌ها یا پوشه‌های نسبی پروژه که برای `FilePipelineCache` هش می‌شوند. |
| `steps.<id>.outputs` | گام | فایل‌ها یا پوشه‌های نسبی پروژه که کش و بازیابی می‌شوند و به عنوان رویداد `artifactPublished` منتشر می‌گردند. |
| `steps.<id>.with` | گام | نگاشت دلخواه YAML که از طریق `context.step.options` به گرداننده تحویل داده می‌شود. |

!!! note "گرداننده‌های اختصاصی میزبان"
    خود `zarvan_tools` گردانندهٔ `CommandStepHandler` (`uses: command`) را بدون وابستگی به Flutter یا `zarvan_core` ارائه می‌دهد. میزبان CLI در `zarvan build` گام‌های `zarvan.flutter`، `zarvan.assets.validate`، `zarvan.assets.pack` و `zarvan.assets.remote-manifest` را در کنار `command` ثبت می‌کند؛ `zarvan build-release` نیز مراحل `release.preflight`، `release.assets` و بیلدهای پلتفرمی را از طریق همین `PipelineRunner` هدایت می‌نماید.

برای دریافت خروجی پرجزئیات Flutter از `zarvan build web --release --verbose` استفاده کنید.
خروجی در کنسول، رویدادهای JSONL و تاریخچه ثبت می‌شود. هنگام سکوت Flutter تقریباً هر ۱۵ ثانیه پیام ادامهٔ اجرا نمایش داده می‌شود. درصد پیشرفت تعداد گام‌های تمام‌شده را نشان می‌دهد و ممکن است هنگام کامپایل روی ۷۵٪ بماند. پیش از اشتراک گزارش‌ها، آرگومان‌های فرمان را بررسی کنید.

## گام‌های Flutter و ثبت ساخت

دستور `zarvan build <platform> --json` دریافت وابستگی‌ها، خط لولهٔ پروژه
و کامپایل را با یک شناسهٔ اجرا انجام می‌دهد. دستور `build-install` نصب را
نیز ثبت می‌کند و `build-release --json` آماده‌سازی انتشار و ساخت پلتفرم را
ثبت می‌کند. خروجی استاندارد و خطای Flutter به رویدادهای `stepLog` تبدیل
می‌شوند. رویدادها شناسهٔ اجرا، شناسهٔ گام و شمارهٔ ترتیب دارند و در
`.zarvan/build/runs.jsonl` ذخیره می‌شوند. برای تاریخچه از
`zarvan build --history --json` استفاده کنید.

برای دریافت وابستگی‌ها از کش محلی می‌توانید
`zarvan build web --release --offline` را اجرا کنید. نبود بسته در کش باعث
شکست گام دریافت وابستگی می‌شود.

برای گام سفارشی از گردانندهٔ زیر استفاده کنید.

```yaml
version: 1
pipeline:
  steps:
    compile_web:
      uses: zarvan.flutter
      with:
        args: [build, web, --release, --no-pub]
```

این نمونه هنگام اجرای `zarvan build` بدون پلتفرم کامپایل می‌کند. در
`zarvan build web` کامپایل خودکار افزوده می‌شود. گرداننده از `pub get`،
`build` و `install` پشتیبانی می‌کند. گام ساخت سفارشی به `--no-pub` نیاز دارد.
در صورت نیاز به دریافت وابستگی‌ها، گام `pub get` را پیش‌نیاز قرار دهید.
اجرای مستقیم Flutter در گام
`command` رد می‌شود. عامل‌ها باید از دستورهای موتور یا عملیات
`game.build` و `release.build` استفاده کنند. دستورهای پوسته و فرایندهای
بیرونی مورد اعتماد خارج از این محدودیت هستند. از چاپ اسرار در خروجی بپرهیزید.

## خروجی کنسول

حالت پیش‌فرض `--console=auto` در ترمینال تعاملی نوار پیشرفت و نتیجهٔ رنگی
گام‌ها را نشان می‌دهد. در پایپ، CI و ترمینال ساده هر رویداد در یک خط با
فیلدهای `event`، `run`، `seq`، `time`، `step`، `progress` و
`message` چاپ می‌شود. رشته‌ها با قالب JSON نقل‌قول می‌شوند. خطاها و خروجی
خطای فرایند به stderr می‌روند. نویسه‌های کنترلی از پیام‌های خوانای فرایند
حذف می‌شوند.

```bash
zarvan build web --release --console=plain
zarvan build web --release --ascii --no-color
zarvan build web --release --json > build-events.jsonl
```

`--console=plain` خروجی خطی را اجباری می‌کند. `--console=pretty` در صورت
وجود ترمینال مناسب، نمایش تعاملی را در CI نیز فعال می‌کند. در پایپ و
`TERM=dumb` همچنان خروجی خطی است. `--no-color` و `NO_COLOR` رنگ را
غیرفعال می‌کنند و `--ascii` نمادهای ASCII را انتخاب می‌کند. این گزینه‌ها
برای `build-flutter`، `build-install` و `build-release` نیز کار می‌کنند.
برای رویدادهای نسخه‌دار از `--json` و برای خلاصهٔ واحد از
`--json-summary` استفاده کنید. JSON پیام اصلی فرایند را حفظ می‌کند.


## توسعه با `PipelineStepHandler` سفارشی

میزبان‌های سفارشی یا سرورهای بیلد می‌توانند `PipelineStepHandler` را پیاده‌سازی کرده و به `PipelineRunner` بدهند:

```dart
class PrintSummaryHandler implements PipelineStepHandler {
  const PrintSummaryHandler();

  @override
  String get type => 'custom.summary';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    context.reportProgress(0.5, 'Reading dependency outputs');
    final upstream = context.dependencyOutputs['validate'];
    context.log('Upstream outputs: $upstream');
    context.reportProgress(1.0, 'Done');
    return const StepResult(outputs: {'summaryReady': true});
  }
}
```

## APIهای کلیدی صادرشده

| نماد | نقش | اعضای کلیدی |
|---|---|---|
| `PipelineConfig` | تعریف تجزیه‌شدهٔ خط‌لولهٔ نسخهٔ ۱ | `version`، `maxParallel`، `onFailure`، `steps`، `PipelineConfig.fromYaml(source)` |
| `PipelineStepConfig` | پیکربندی یک گره در گراف DAG | `id`، `uses`، `needs`، `inputs`، `outputs`، `options`، `onFailure`، `PipelineStepConfig.fromMap(id, map)` |
| `FailurePolicy` | شمارندهٔ سیاست مدیریت خطا | `stop`، `continueOnError` (معادل `'continue'` در YAML) |
| `PipelineRunner` | اعتبارسنجی گراف، زمان‌بندی گام‌ها و ثبت JSONL | `run(config, {runId, onEvent})`، `handlers`، `projectDirectory`، `cache`، `eventLogFile` |
| `PipelineStepHandler` | قرارداد اجراکننده‌های گام | `type`، `run(PipelineStepContext context)` |
| `PipelineStepContext` | زمینهٔ زمان اجرای ارائه‌شده به گام | `projectDirectory`، `step`، `dependencyOutputs`، `emit`، `log(message)`، `reportProgress(fraction, [message])` |
| `CommandStepHandler` | اجراکنندهٔ داخلی گام `command` (`runInShell: false`) | پشتیبانی از `with.command`، `with.args`، `with.cwd`، `with.env`؛ ارسال مجزای `stdout`/`stderr` |
| `PipelineCache` / `FilePipelineCache` | رابط کش مبتنی بر محتوا و پیاده‌سازی محلی آن | `keyFor(step, dependencyOutputs)`، `restore(step, key)`، `store(step, key, outputs)` (پیش‌فرض `.zarvan/cache/build`) |
| `PipelineEvent` | رویداد ساختاریافته همراه با `overallProgress` | `runId`، `kind`، `stepId`، `timestamp`، `message`، `progress`، `exitCode`، `stream`، `artifactPath`، `artifactSize`، `artifactSha256`، `cacheKey`، `overallProgress`، `toJson()` |
| `PipelineEventKind` | انواع رویداد چرخهٔ حیات و خروجی | `pipelineStarted`، `pipelineSucceeded`، `pipelineFailed`، `stepStarted`، `stepProgress`، `stepLog`، `stepSucceeded`، `stepCacheHit`، `artifactPublished`، `stepFailed`، `stepBlocked` |
| `PipelineResult` / `PipelineStepResult` | وضعیت نهایی اجرا و خروجی‌ها | `runId`، `steps`، `succeeded`، `state` (`PipelineStepState`)، `outputs`، `error`، `exitCode` |

## کش محتوا و جریان رویدادهای JSONL

هنگامی که یک گام **هر دو** فیلد غیرخالی `inputs` و `outputs` را اعلام کند، `FilePipelineCache` موارد زیر را هش می‌کند:

- `id` گام، `uses`، `options` (`with`) مرتب‌شده و `outputs`
- مقدار مستقیم `dependencyOutputs`
- هر فایل یا درخت دایرکتوری ورودی زیر `projectDirectory`

در صورت برخورد به کش (cache hit)، `PipelineRunner` فایل‌ها/دایرکتوری‌های کش‌شده را بازیابی می‌کند، از اجرا صرف‌نظر می‌نماید و رویدادهای `stepCacheHit` و `artifactPublished` را منتشر می‌کند. هر اجرا یک شیء JSON در هر خط به `eventLogFile` (در `zarvan build` مسیر `.zarvan/build/runs.jsonl`) می‌افزاید:

```json
{"runId":"local-1733356800","kind":"pipelineStarted","stepId":null,"timestamp":"2026-12-05T00:00:00.000Z","overallProgress":0.0}
{"runId":"local-1733356800","kind":"stepStarted","stepId":"pack_assets","timestamp":"2026-12-05T00:00:00.010Z","overallProgress":0.0}
{"runId":"local-1733356800","kind":"artifactPublished","stepId":"pack_assets","timestamp":"2026-12-05T00:00:00.120Z","artifactPath":"assets/packs/shared.zarvanasset","artifactSize":2048,"artifactSha256":"...","overallProgress":0.5}
{"runId":"local-1733356800","kind":"pipelineSucceeded","stepId":null,"timestamp":"2026-12-05T00:00:00.125Z","overallProgress":1.0}
```

!!! warning "نبود تفسیر شل در گام‌های `command`"
    `CommandStepHandler` فرایندها را با `runInShell: false` اجرا می‌کند. فایل اجرایی را در `with.command` و هر آرگومان را به عنوان یک رشتهٔ جداگانه در `with.args` قرار دهید؛ عملگرهای شل مانند `&&`، پایپ‌ها یا globها توسط شل تفسیر نمی‌شوند.

## قابلیت‌های سازگار با عامل (Agent)، خلاصه‌ها و نگهداری کش

`zarvan build` پرچم‌های زیر را برای خروجی فشرده، بازرسی و مدیریت کش اضافه می‌کند:

- `--json-summary` — چاپ یک شیء JSON فشرده در پایان اجرا (`version`، `runId`، `status`، `exitCode`، `durationMs`، اطلاعات هر گام شامل `state`/`durationMs`/`cacheStatus`/`cacheReason`/`exitCode`/`errorTail` و `artifacts`) به‌جای جریان کامل خطوط `stepLog`.
- `--no-color` — غیرفعال کردن رنگ‌های ANSI در خروجی ترمینال (همراه با پشتیبانی از متغیر محیطی `NO_COLOR`).
- `--dry-run --format=mermaid|dot` — خروجی گراف وابستگی اعتبارسنجی‌شده در قالب Mermaid یا Graphviz DOT. حالت متنی و JSON دستور `--dry-run` در صورت فعال بودن `--cache` وضعیت کش هر گام را نیز بررسی می‌کند.
- `--schema` — چاپ JSON Schema برای `zarvan.build.yaml`.
- `--explain <stepId>` — نمایش پیکربندی نهایی، وابستگی‌ها، نتیجهٔ بررسی کش و آخرین وضعیت ثبت‌شدهٔ یک گام.
- `--prune-cache` — حذف ورودی‌های منقضی یا اضافی از `.zarvan/cache/build` با `--cache-max-age-days` و `--cache-max-bytes`.
- فیلترهای `--history` — ترکیب `--latest`، `--limit <N>`، `--status <succeeded|failed|incomplete>` و `--step <id>` برای محدود کردن تاریخچه.

در خروجی متنی، `zarvan build` یک جدول خلاصهٔ پایانی شامل وضعیت، زمان اجرا، وضعیت کش و اندازهٔ مصنوعات به‌همراه انتهای `stderr` گام‌های شکست‌خورده چاپ می‌کند. هنگام فعال بودن `--json` یا `--json-summary` خطاهای اعتبارسنجی پرچم‌ها نیز به‌صورت JSON ساختاریافته چاپ می‌شوند.

`PipelineEvent` در نسخهٔ `1` فیلدهای اختیاری `durationMs`، `cacheStatus` و `cacheReason` را می‌پذیرد و `PipelineRunner.run` از `stepDurationHints` برای زمان‌بندی بر اساس مسیر بحرانی (critical path) پشتیبانی می‌کند. `FilePipelineCache` نیز از هش جریانی (streaming SHA-256)، کپی+هش تک‌گذره، هش هم‌زمان ورودی‌ها و کش سریع `(size, modifiedMicros)` بهره می‌برد.

## گام‌های بعدی

- [`zarvan_tools`](../packages/zarvan_tools.md) و [مرجع CLI (`build`)](../reference/cli.md#build) — اجرای `zarvan build --json` و `zarvan build-release`
- [`zarvan_core/assets.dart`](../core/assets.md) و [بسته‌های دارایی زروان](../concepts/zarvan-assets.md) — پیکربندی گام‌های `zarvan.assets.*`
- [README بسته](../../../packages/zarvan_tools/README.md) و [کارهای باقی‌ماندهٔ خط‌لولهٔ بیلد](../../../TODO.md#build-pipeline-and-remote-execution)

## ابزارهای کمکی ساخت برای عامل‌ها

```bash
zarvan build web --plan --json
zarvan build web --preflight --json
zarvan build --plan --json --target package
zarvan build --diagnose=RUN_ID --json
zarvan build --compare=RUN_A --against=RUN_B --json
zarvan build --resume=FAILED_RUN_ID --json
```

برنامه‌ریزی و بررسی اولیه یک شیء JSON نسخه‌بندی‌شده برمی‌گردانند و گام‌های
ساخت را اجرا نمی‌کنند. برنامه ورودی‌ها را هش می‌کند و در صورت امکان
مانیفست کش را بررسی می‌کند. بررسی گام‌های وابسته و نسخهٔ ابزارها به زمان
اجرا موکول می‌شود. تخمین مسیر بحرانی از زمان‌های تاریخی استفاده می‌کند و
ممکن است موجود نباشد. بررسی اولیه وجود ابزار، pubspec و سازگاری میزبان را
می‌سنجد. نسخهٔ SDK و امضا نیازمند بررسی جداگانه هستند.

رویداد شکست شامل کد پایدار، امکان تلاش دوباره و اقدامات پیشنهادی در
`diagnostic` است. در صورت وجود تاریخچه، `estimatedRemainingMs` زمان
تقریبی باقی‌مانده را نشان می‌دهد. زمان کامپایل Flutter در این تخمین نیست.
گزارش مقایسه زمان، وضعیت کش و تغییر هش خروجی‌ها را نشان می‌دهد.

ازسرگیری، خط لولهٔ فعلی را با کش اجرا می‌کند. گام‌های موفق قبلی باید از
کش تأییدشده بازیابی شوند وگرنه با `RESUME_CACHE_UNAVAILABLE` شکست می‌خورند.
برای گام‌های قابل استفادهٔ مجدد، ورودی و خروجی تعریف کنید. گام‌های ناتمام
به‌صورت عادی اجرا می‌شوند. ازسرگیری اثرهای خارجی را بازیابی نمی‌کند و ممکن
است پیش از کشف یک ورودی کش گمشده، گام مستقل دیگری شروع شده باشد.

## صحت کش و محدودیت منابع

```yaml
version: 1
pipeline:
  maxParallel: 4
  resourceLimits:
    memoryUnits: 4
  steps:
    validate:
      uses: command
      inputs: [assets, zarvan.assets.yaml]
      outputs: [build/validation.txt]
      cacheEnv: [BUILD_VARIANT]
      cacheTools: [dart]
      resourceCosts: {memoryUnits: 1}
      with:
        command: dart
        args: [tool/validate_assets.dart]
```

کلید کش شامل نسخهٔ Dart و سیستم‌عامل، ورودی‌ها، گزینه‌ها، خروجی وابستگی‌ها،
متغیرهای محیطی و خروجی `--version` ابزارهای مورد اعتماد است. پرس‌وجوی
نسخه هنگام اجرا انجام می‌شود و ده ثانیه مهلت دارد. نبود ابزار کش را برای
آن گام غیرفعال می‌کند. ابزارها و متغیرهای مؤثر را صریحاً تعیین کنید.
قفل‌های انحصاری `resources` همراه محدودیت ظرفیت کار می‌کنند.

با `--cache-dir=/trusted/shared/cache` می‌توان کش فایل‌سیستمی را میان
عامل‌های CI مورد اعتماد به اشتراک گذاشت. هنگام بازیابی، صحت فایل‌ها بررسی
می‌شود. دسترسی نوشتن را به عامل‌های مورد اعتماد محدود کنید. پاک‌سازی را
با اجراهای فعال هماهنگ کنید.

بسته‌بندی دارایی‌ها با اثر انگشت محتوایی هر بسته، آرشیوهای بدون تغییر را
پس از بررسی صحت استفاده می‌کند. برای غیرفعال کردن، `incremental: false`
را در گزینه‌های `zarvan.assets.pack` قرار دهید.

## بنچمارک ساخت

در `packages/zarvan_tools` اجرا کنید

```bash
dart run tool/build_pipeline_benchmark.dart 100
```

بنچمارک زمان و تعداد اجراهای ساخت سرد، بدون تغییر و با تغییر یک ورودی را
به‌صورت JSON چاپ می‌کند. نتیجه به دستگاه و فایل‌سیستم وابسته است.

## سرویس ساخت مورد اعتماد

برای پروژه‌ای دارای `zarvan.build.yaml` سرویس را اجرا کنید.

```bash
export ZARVAN_BUILD_TOKEN="$(openssl rand -hex 32)"
zarvan build-server --project-dir /srv/game --state-dir /srv/zarvan-builds
```

توکن باید دست‌کم ۳۲ نویسه داشته باشد. آن را محرمانه نگه دارید و در Studio
از **ابزارهای پروژه → سرویس ساخت** وارد کنید. سرویس به‌طور پیش‌فرض روی
`127.0.0.1:7422` گوش می‌دهد. برای دسترسی راه دور از پراکسی معکوس TLS
با کنترل دسترسی استفاده کنید و نشانی HTTPS آن را در Studio وارد کنید.
پراکسی باید سربرگ Authorization را منتقل کند.

هر اجرا در یک کپی جداگانه از پروژه انجام می‌شود. کلاینت نمی‌تواند فرمان یا
مسیر پروژه را تعیین کند. ساخت می‌تواند با مجوز حساب سرویس کد دلخواه اجرا کند.
از حساب یا میزبان اختصاصی استفاده کنید و از ثبت اسرار در گزارش‌ها بپرهیزید.
پیوندهای نمادین پروژه پذیرفته نمی‌شوند.

API به توکن نیاز دارد. `POST /runs` ساخت را آغاز می‌کند،
`GET /runs` تاریخچه را می‌دهد و `GET /runs/{id}/events?offset=0`
تا ۵۰۰ رویداد و مقدار `nextOffset` را برمی‌گرداند.
`GET /runs/{id}/stream` رویدادهای JSON Lines را تا پایان اجرا جاری می‌کند.
`POST /runs/{id}/cancel` لغو را درخواست می‌کند و
`GET /runs/{id}/artifacts/{index}` فایل نگهداری‌شده را دریافت می‌کند.
Studio هش SHA-256 را بررسی می‌کند و دریافت را به ۲۵۶ مِبی‌بایت محدود می‌کند.
دریافت دایرکتوری پشتیبانی نمی‌شود. سرویس یک ساخت هم‌زمان و ۲۰ اجرای اخیر
را نگه می‌دارد.

لغو در ویندوز از `taskkill` و در یونیکس از فهرست فرایندها استفاده می‌کند.
فرایندهای جداشده یا تازه ایجادشده ممکن است باقی بمانند. اگر بررسی فرایندها
ممکن نباشد، تنها فرایند مستقیم متوقف می‌شود.

## بنچمارک بازی واقعی

```bash
python3 tool/benchmark_game_build.py --project path/to/game --target web --offline
python3 tool/benchmark_game_build.py --project path/to/game --offline --change-file lib/main.dart
```

اسکریپت زمان ساخت انتشار در یک کپی موقت و سپس ساخت بدون تغییر را گزارش می‌کند.
اجرای اختیاری سوم یک خط خالی به فایل Dart در کپی اضافه می‌کند. خروجی JSON
شامل زمان و خلاصهٔ گام‌هاست. پروژهٔ اصلی تغییر نمی‌کند و کش SDK ممکن است
میان اجراها مشترک باشد.

### نمونهٔ ثبت‌شده

در macOS arm64 با Flutter 3.50.2 و Dart 3.14.2، یک بنچمارک آفلاین
ساخت انتشار وب adad_bazi در کپی موقت، برای ساخت سرد ۸۳٫۱ ثانیه،
بدون تغییر ۵۲٫۰ ثانیه و پس از تغییر Dart حدود ۵۱٫۳ ثانیه طول کشید.
زمان کامپایل Flutter به‌ترتیب ۶۵٫۸، ۴۳٫۸ و ۴۳٫۸ ثانیه بود.
آزمون‌های دیگری نیز هم‌زمان اجرا می‌شدند و این نتیجه فقط یک نمونه است.

## پروفایل‌ها، افزونه‌ها و هوک‌های چرخهٔ اجرا

با `zarvan build web --build-profile ci --release` پروفایل را انتخاب کنید.
پروفایل‌ها زیر کلید `profiles` در سطح اصلی قرار می‌گیرند و تنظیمات `pipeline`
را بازنویسی می‌کنند. فهرست‌ها جایگزین می‌شوند. `pipeline.profile` پیش‌فرض را
تعیین می‌کند. گزینهٔ `--profile` همچنان حالت پروفایل Flutter است.

افزونه‌های YAML نام‌های نسخه‌دار برای گرداننده‌های ثبت‌شده هستند. نمونه
و قرارداد کامل در [راهنمای انگلیسی](../../tools/build.md#profiles-plugins-and-lifecycle-hooks)
آمده است. هوک‌های `before`، `after`، `onFailure` و `finally` به شناسهٔ گام‌هایی
بدون `needs` اشاره می‌کنند. `finally` پس از شکست و لغو نیز اجرا می‌شود.
`when` از `profile`، `platform`، `env`، `output`، `all`، `any` و `not` پشتیبانی
می‌کند. گام ردشده با خروجی `skipped: true` موفق محسوب می‌شود. ویژگی `matrix`
برای هر ترکیب محور یک گام می‌سازد و حداکثر ۶۴ ترکیب می‌پذیرد.

## گرداننده‌های کیفیت و انتشار

`zarvan.quality` تحلیل و آزمون Dart یا Flutter را اجرا می‌کند. `zarvan.coverage`
حداقل پوشش LCOV و `zarvan.benchmark` تغییر معیارهای عددی را بررسی می‌کنند.
`zarvan.archive` فایل ZIP و `zarvan.artifact.manifest` فهرست هش SHA-256 می‌سازد.
`zarvan.notify` پیام را ثبت می‌کند و می‌تواند به وب‌هوک HTTPS بفرستد.
`zarvan.deploy.http` فایل را با PUT می‌فرستد و `zarvan.deploy.command` ابزار مورد
اعتماد انتشار وب، فروشگاه یا CDN را اجرا می‌کند. انتشار به
`ZARVAN_ALLOW_DEPLOY=1` در محیط میزبان نیاز دارد. میزبان HTTPS باید در
`allowedHosts` باشد و تغییر مسیر پذیرفته نمی‌شود.

نام‌های محرمانه را در `pipeline.secrets` به متغیرهای محیطی نگاشت کنید.
برای HTTP از `tokenSecret` و برای فرمان از `secretEnv` استفاده کنید. مقدارهای
شناخته‌شده در پیام رویدادها پوشانده می‌شوند و کش در این اجراها غیرفعال است.
فرمان مورد اعتماد همچنان به محیط میزبان دسترسی دارد. از نوشتن مقدار محرمانه در
آرگومان‌ها و خروجی‌ها خودداری کنید.

## عملیات ساخت و انتشار

فرمان‌های `zarvan build-ops lock` و `zarvan build --doctor` نسخه ابزارها را
ثبت و بررسی می‌کنند. در صورت وجود فایل قفل، ساخت نسخه‌ها را پیش از اجرا بررسی
می‌کند. با `--tool dart=dart` و `--tool flutter=flutter` ابزارها را انتخاب کنید.
مسیر ابزار را می‌توان با `ZARVAN_TOOL_FLUTTER` و متغیرهای مشابه تغییر داد.

`zarvan build --profile-report` مسیر بحرانی تخمینی را از تاریخچه و گراف فعلی
گزارش می‌کند. `--explain-cache STEP` وضعیت کش را توضیح می‌دهد.
`zarvan build --watch web` تغییر ورودی‌ها را بررسی می‌کند. با Ctrl+C متوقف شوید.

`zarvan build-ops provenance --artifact build/web` گزارش بدون امضا و
`zarvan build-ops sbom` فهرست وابستگی‌های Dart در قالب CycloneDX را می‌سازد.
`zarvan build-ops reproduce --platform web --release --artifact build/web`
دو نسخه موقت را بدون کش خط لوله می‌سازد و مقایسه می‌کند.
`zarvan build --verify-reproducible --first A --second B` خروجی‌های موجود را
مقایسه می‌کند. ساخت تکراری به پروژه مستقل و وابستگی‌های محلی آماده نیاز دارد.

### افزونه و زیرساخت مورد اعتماد

با `zarvan build plugins install --registry PATH --name check@1 --executable ABS_PATH`
افزونه محلی را ثبت کنید. متغیر `ZARVAN_PLUGIN_REGISTRY` مسیر رجیستری را مشخص
می‌کند. هش فایل اجرایی پیش از اجرا بررسی می‌شود. افزونه با مجوزهای میزبان اجرا
می‌شود. قرارداد JSON ورودی و خروجی نسخه ۱ در راهنمای انگلیسی آمده است.

`zarvan build-ops cache-serve --directory PATH` سرویس کش محلی را راه‌اندازی
می‌کند. توکن حداقل ۳۲ نویسه‌ای را در `ZARVAN_REMOTE_CACHE_TOKEN` قرار دهید.
برای اتصال از HTTPS یا HTTP حلقه محلی و `ZARVAN_REMOTE_CACHE_URL` استفاده
کنید. نویسندگان کش باید مورد اعتماد باشند. خطای سرویس به اجرای محلی منجر می‌شود.

گام `zarvan.worker` خط لوله میزبان را با توکن و نسخه پاک Git اجرا می‌کند و
فایل‌های تأییدشده با SHA-256 را دریافت می‌کند. گام‌های مستقل می‌توانند همزمان
اجرا شوند. دستگاه واقعی یا شبیه‌ساز برای `zarvan.device-test` لازم است.
`zarvan.sign` به ابزار معتبر و `ZARVAN_ALLOW_SIGNING=1` نیاز دارد.

### ارتقا و بازگشت

`zarvan release record --file PATH` فایل را با هش ذخیره می‌کند.
`zarvan release promote ID --env staging` اشاره‌گر محیط را تغییر می‌دهد.
`zarvan release rollback --env staging` نسخه پیشین را بازیابی می‌کند.
برای انتشار واقعی از گام‌های `zarvan.release.promote` و
`zarvan.release.rollback` با ابزار ارائه‌دهنده و مجوز
`ZARVAN_ALLOW_DEPLOY=1` استفاده کنید. جزئیات گزینه‌ها و محدودیت‌های امنیتی
در [راهنمای انگلیسی](../../tools/build.md#build-operations-and-release-infrastructure) آمده است.

برای بسته Dart محلی، نسخه و metadata با نام `zarvan_plugin` و فیلدهای
`protocol: 1` و `executable` را در pubspec تعریف کنید. پس از حل وابستگی‌ها
از گزینه `--package-dir` در فرمان نصب افزونه استفاده کنید. نسخه اصلی افزونه
باید با نسخه اصلی بسته یکسان باشد. نصب، فایل اجرایی را محلی کامپایل می‌کند.
