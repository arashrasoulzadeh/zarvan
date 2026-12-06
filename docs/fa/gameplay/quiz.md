---
title: "zarvan_gameplay"
description: "ساخت بازی‌های آزمون چندگزینه‌ای و جای‌خالی با صحنه‌های رسم‌شده توسط موتور زروان، QuizSession، پایگاه‌دادهٔ محتوای رمزنگاری‌شده و آنالیتیکس."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · بستهٔ ژانر · وابسته به zarvan_core، zarvan_flutter، `zarvan_core/database.dart` و `zarvan_core/schemas.dart`</p>

# Gameplay · Quiz

**زمان اجرا:** Flutter · **مخاطب:** توسعه‌دهندگان، بازی‌سازان · **وابستگی‌ها:** `zarvan_core`، `zarvan_flutter`، `zarvan_core/database.dart`، `zarvan_core/schemas.dart`

بازی‌های چندگزینه‌ای و جای‌خالی. قوانین بدون وابستگی به Flutter (`QuizBank`، `QuestionFactory`، `QuizRound`، `QuizScoring`، `QuizRun`، `QuizProgress` و `validateBank`) در `zarvan_core` (`package:zarvan_core/zarvan_core_quiz.dart` که اینجا بازصدور شده است) قرار دارند و از طریق عملیات `quiz.*` و دستورات `zarvan quiz` نیز در دسترس هستند. **تمام صفحه‌ها توسط خود موتور** به‌صورت `Scene` با شکل‌ها، متن‌ها و شیدرهای موتور رسم می‌شوند (بدون ویجت‌های Flutter). هیچ چیز وابسته به زبان در موتور نیست: کلمات توقف، رشته‌ها، فونت و تم‌ها را بازی شما ارسال می‌کند.

</div>

## محتویات بسته

| خروجی | نوع | کاربرد |
|---|---|---|
| `QuizSession` | کنترلر نشست | مالک `QuizRound` فعال و `QuizProgress`؛ اجرای ساعت مسابقه با `tick`، ذخیره‌سازی پس از هر پاسخ در یک `KeyValueStore`، ثبت دور پایان‌یافته (ستاره‌ها، سکه‌ها، رکوردها)، ارائهٔ فرصت ادامه در حالت بی‌پایان و انتشار جریان رویدادها (`RoundStarted`، `AnswerGiven`، `HintUsed`، `ContinueOffered`، `ContinueResolved`، `RoundEnded`). |
| `QuizContentRepository` | بارگذار دارایی | بارگذاری `QuizBank` و فایل JSON کلمات توقف زبان از دارایی‌های Flutter (`load`) یا رشته‌های خام (`parse`) و ساخت `QuestionFactory`. |
| `QuizContentDatabase` | پایگاه دادهٔ محتوا | خواندن پایگاه‌داده‌های آزمون تصویری نسخه‌بندی‌شده به صورت JSON یا رمزنگاری‌شده با AES-GCM (`loadEncrypted`)، اعتبارسنجی روابط دسته/پرسش/والد و جست‌وجوی سریع. |
| `QuizKit`، `QuizSettings`، `QuizStrings`، `QuizThemes`، `QuizAdGate` | پیکربندی مشترک | تجمیع نشست، `QuestionFactory`، رشته‌های بومی‌سازی، انتخابگر تم، تنظیمات ذخیره‌شده، درگاه اختیاری تبلیغ جایزه‌دار، قلاب اشتراک‌گذاری، چهره‌نگارها (`QuizPortraits`)، تصویر کارت‌ها (`QuizCardArt`) و گذارهای شیدری. |
| `QuizScreen`، `QuizGroup` | کلاس پایهٔ `Scene` | صحنهٔ عمودی (`360 x 640`، `QuizScreen.worldWidth` در `QuizScreen.worldHeight`) که با `QuizTheme` رسم می‌کند و لمس‌ها را به `UiButton` می‌فرستد. |
| `QuizHomeScreen`، `QuizStagesScreen`، `QuizGameScreen`، `QuizResultScreen` | صفحه‌های اصلی | جریان اصلی بازیکن از انتخاب نویسنده/فصل تا بازی و دریافت پاداش. |
| `QuizSettingsScreen`، `QuizAboutScreen`، `QuizTutorialScreen` | صفحه‌های پشتیبان | تنظیمات (تم، صدا، لرزش)، درباره (`QuizAbout`) و آموزش نخستین اجرا. |
| `QuizAnalyticsObserver` | پل آنالیتیکس | اشتراک در `QuizSession.events` و نگاشت آن به رویدادهای مستقل از ارائه‌دهنده شامل `run_start`، `answer`، `hint`، `continue_offered`، `continue` و `run_end`. |

حالت‌های بازی (بازصدورشده از `zarvan_core_quiz.dart`): `StageMode`، `EndlessMode` (با یک فرصت ادامه)، `RaceMode` (زمان‌دار) و `DailyMode` (یک نوبت در روز).

## مثال سریع

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_gameplay/quiz.dart';

Future<QuizKit> buildQuizKit({
  required KeyValueStore store,
  required QuizStrings strings,
  required QuizThemes themes,
}) async {
  final repo = await QuizContentRepository.load(
    bankAsset: 'assets/quiz_bank.json',
    stopWordsAsset: 'assets/stop_words.json',
  );
  final session = await QuizSession.open(store);
  final settings = await QuizSettings.load(store);

  return QuizKit(
    session: session,
    factory: repo.factory,
    strings: strings,
    themes: themes,
    settings: settings,
  );
}

class MyQuizGame extends Game {
  MyQuizGame(this.kit);
  final QuizKit kit;

  @override
  GameConfig get config => const GameConfig(
    title: 'Word Quiz',
    worldWidth: QuizScreen.worldWidth,
    worldHeight: QuizScreen.worldHeight,
    orientation: GameOrientation.portrait,
    onScreenControls: OnScreenControlsMode.off,
    fixedTimestepSeconds: 1 / 60,
  );

  @override
  ViewportConfig get viewportConfig => const ViewportConfig.fittingWorld(
    QuizScreen.worldWidth,
    QuizScreen.worldHeight,
  );

  @override
  Scene createInitialScene() =>
      kit.session.progress.flags['tutorialDone'] == true
          ? QuizHomeScreen(kit)
          : QuizTutorialScreen(kit);
}
```

## نکات مهم و بهترین روش‌ها

!!! note "صحنه‌های رسم‌شده با موتور، نه ویجت‌های Flutter"
    تمام کلاس‌های `Quiz*Screen` از `Scene` ارث می‌برند (نه `Widget`) و جهان عمودی `360 x 640` (`QuizScreen.worldWidth` در `QuizScreen.worldHeight`) را هدف می‌گیرند. در `Game` خود `ViewportConfig.fittingWorld(QuizScreen.worldWidth, QuizScreen.worldHeight)` و `OnScreenControlsMode.off` را تنظیم کنید. همچنین `QuizHomeScreen` از شیدر `shaders/brand_logo.frag` موجود در `pubspec.yaml` بسته استفاده می‌کند.

!!! warning "تفکیک هسته از Flutter و قواعد گیم‌پلی"
    منطق Dart خالص (`QuizBank`، `QuestionFactory`، `QuizRound`، `QuizProgress`، `validateBank`) در `zarvan_core_quiz.dart` قرار دارد تا تست‌های بی‌سر CI و دستورات `zarvan quiz` بدون Flutter اجرا شوند. در بازی، هر راهنما (hint) **۲۰ سکه** هزینه دارد و در حالت مسابقه (`RaceMode`) **ارائه نمی‌شود**؛ همچنین چالش روزانه (`DailyMode`) که در تاریخ `QuizKit.today` بازی شده باشد در همان روز دوباره قابل شروع نیست.

!!! tip "پایگاه‌دادهٔ رمزنگاری‌شدهٔ محتوا و آنالیتیکس"
    برای بسته‌های آزمون تصویری از `QuizContentDatabase.loadEncrypted(assetPath, key: key)` (مبتنی بر `AesGcmDatabaseCipher` از `zarvan_core/database.dart`) استفاده کنید تا دسته‌ها و پرسش‌ها درون یک بستهٔ احرازشده اعتبارسنجی شوند. هنگام راه‌اندازی، `QuizAnalyticsObserver(session, event: ..., flush: ...).start()` را یک بار متصل کنید تا رویدادهای `QuizSession.events` به `zarvan_analytics` یا `AnalyticsManager` منتقل شوند.

## نصب

هنوز در pub.dev منتشر نشده است (پیش از نسخهٔ ۱.۰). از طریق git به آن وابستگی اضافه کنید، همان‌طور که دستور `zarvan create` پروژه‌های تولیدشده را متصل می‌کند:

```yaml
dependencies:
  zarvan_gameplay:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_gameplay
      ref: main
```

## گام‌های بعدی

- برای ساختار بانک پرسش، امتیازدهی و قوانین حالت‌ها، [بازی‌های آزمون](../concepts/quiz-games.md) را بخوانید.
- برای اعتبارسنجی بی‌سر [آموزش ۸: بازی آزمون](../tutorials/08-quiz-game.md) و برای ساخت یک اپلیکیشن کامل [آموزش ۹: اپلیکیشن آزمون Flutter](../tutorials/09-flutter-quiz-app.md) را دنبال کنید.
- ببینید: [سورس و README](../../../packages/zarvan_gameplay/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_gameplay)) و [فهرست تغییرات](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_gameplay/CHANGELOG.md).
- مشاهدهٔ [همهٔ بسته‌ها](../packages.md).
