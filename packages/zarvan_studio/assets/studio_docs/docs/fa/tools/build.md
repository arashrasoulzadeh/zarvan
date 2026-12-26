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

برای دریافت خروجی پرجزئیات Flutter از `zarvan build web --release --verbose` استفاده کنید.
خروجی در کنسول، رویدادهای JSONL و تاریخچه ثبت می‌شود. هنگام سکوت Flutter تقریباً هر ۱۵ ثانیه پیام ادامهٔ اجرا نمایش داده می‌شود. درصد پیشرفت تعداد گام‌های تمام‌شده را نشان می‌دهد و ممکن است هنگام کامپایل روی ۷۵٪ بماند. پیش از اشتراک گزارش‌ها، آرگومان‌های فرمان را بررسی کنید.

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
    خود `zarvan_tools` گردانندهٔ `CommandStepHandler` (`uses: command`) را بدون وابستگی به Flutter یا `zarvan_core` ارائه می‌دهد. میزبان CLI در `zarvan build` گام‌های `zarvan.assets.validate`، `zarvan.assets.pack` و `zarvan.assets.remote-manifest` را در کنار `command` ثبت می‌کند؛ `zarvan build-release` نیز مراحل `release.preflight`، `release.assets` و بیلدهای پلتفرمی را از طریق همین `PipelineRunner` هدایت می‌نماید.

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
- [README بسته](../../../packages/zarvan_tools/README.md) و [کارهای باقی‌ماندهٔ خط‌لولهٔ بیلد](https://github.com/arashrasoulzadeh/zarvan/blob/main/TODO.md#build-pipeline-and-remote-execution)

## پروفایل و گسترش خط لوله

پروفایل را با `--build-profile ci` انتخاب کنید. `pipeline.plugins` نام‌های
نسخه‌دار گرداننده‌ها را تعریف می‌کند. `pipeline.hooks` گام‌های `before`،
`after`، `onFailure` و `finally` را مشخص می‌کند. `when` شرط ساختاری و `matrix`
ترکیب‌های گام را تعریف می‌کند. گرداننده‌های کیفیت، پوشش، بنچمارک، ZIP، فهرست
هش، اعلان و انتشار از طریق `zarvan build --capabilities` قابل کشف هستند.
انتشار به `ZARVAN_ALLOW_DEPLOY=1` و برای HTTPS به `allowedHosts` نیاز دارد.
