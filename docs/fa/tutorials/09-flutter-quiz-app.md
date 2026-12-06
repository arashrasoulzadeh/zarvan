---
title: ۹ · ساخت اپلیکیشن آزمون در Flutter
description: ساخت یک بازی آزمون پرتره با صفحه‌های رندرشده توسط موتور، پرسش‌های قطعی و ذخیرهٔ پایدار پیشرفت بازیکن در Flutter.
---

# ۹ · ساخت اپلیکیشن آزمون در Flutter

**آنچه می‌سازید:** یک آزمون پرترهٔ کوچک با صفحه‌های رسم‌شده توسط موتور، پرسش‌های قطعی و پیشرفت پایدار بازیکن. اگر می‌خواهید پیش از یکپارچه‌سازی رابط کاربری، قوانین را درک کنید یا یک بانک پرسش واقعی را اعتبارسنجی کنید، از [آموزش ۸](08-quiz-game.md) شروع کنید.

## ۱. ساخت یک پروژهٔ مصرف‌کننده (Consumer Project)

یک اپلیکیشن Flutter (خارج از مخزن موتور) ایجاد کنید:

```bash
flutter create word_garden
cd word_garden
```

سه وابستگی موتور را در بخش موجود `dependencies:` در فایل `pubspec.yaml` اضافه کنید. وابستگی Flutter SDK را حفظ کنید. این ارجاعات Git باید با ارجاعات وابستگی‌های هم‌خانوادهٔ خود موتور همخوانی داشته باشند؛ این مثال از چیدمان فعلی شاخهٔ `main` استفاده می‌کند.

```yaml
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
  zarvan_flutter:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_flutter
      ref: main
  zarvan_gameplay:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_gameplay
      ref: main
```

## ۲. افزودن کد اپلیکیشن

محتوای `lib/main.dart` را با دموی کامل زیر جایگزین کنید. این بانک به‌جای محتوای خارجی دارای حق نشر، شامل جملات انگلیسی کوتاه و اصیل است. هر سطح دشواری (Tier) دو آیتم دارد؛ مرحله به‌عمد به دو پرسش کوتاه شده است. رشته‌های رابط کاربری و تم‌ها پیکربندی متعلق به خود بازی هستند، نه مقادیر پیش‌فرض پنهان. بازی‌های نهایی (Production) باید بانک بزرگ‌تری، فونت‌های مناسب زبان خود، و محتوا و برندینگ اختصاصی خود را تأمین کنند.

```dart
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:zarvan_core/zarvan_core.dart' show KeyValueStore;
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_gameplay/quiz.dart';

Future<QuizKit> createKit(KeyValueStore store) async {
  final bank = QuizBank.fromJson({
    'version': 1,
    'authors': [
      {'id': 'garden', 'name': 'Word Garden'},
    ],
    'items': [
      for (final (tier, sentences) in [
        ('easy', [
          'bright flowers grow beside rivers',
          'gentle birds sing above trees',
        ]),
        ('medium', [
          'silver moonlight covers quiet valleys',
          'autumn leaves drift across meadows',
        ]),
        ('hard', [
          'distant thunder echoes through mountains',
          'morning mist surrounds ancient forests',
        ]),
        ('literary', [
          'amber twilight softens silent horizons',
          'patient tides polish weathered stones',
        ]),
      ])
        for (var i = 0; i < sentences.length; i++)
          {
            'id': '$tier-$i',
            'author': 'garden',
            'tier': tier,
            'fame': 10 - i,
            'lines': [sentences[i]],
          },
    ],
  });
  return QuizKit(
    session: await QuizSession.open(store),
    factory: QuestionFactory(bank, const {}),
    strings: strings,
    themes: themes,
    settings: await QuizSettings.load(store),
    stageMode: const StageMode(
      questionCount: 2,
      passAt: 1,
      starAt: [1, 2],
    ),
    transitions: false,
  );
}

class WordGarden extends Game {
  WordGarden(this.kit);
  final QuizKit kit;

  @override
  GameConfig get config => const GameConfig(
    title: 'Word Garden',
    worldWidth: QuizScreen.worldWidth,
    worldHeight: QuizScreen.worldHeight,
    orientation: GameOrientation.portrait,
    onScreenControls: OnScreenControlsMode.off,
    fixedTimestepSeconds: 1 / 60,
  );

  @override
  ViewportConfig get viewportConfig => const ViewportConfig.fittingWorld(
    QuizScreen.worldWidth, QuizScreen.worldHeight,
  );

  @override
  Scene createInitialScene() =>
      kit.session.progress.flags['tutorialDone'] == true
          ? QuizHomeScreen(kit)
          : QuizTutorialScreen(kit);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await PreferencesKeyValueStore.open();
  runGame(WordGarden(await createKit(store)));
}

const strings = QuizStrings(
  appName: 'Word Garden',
  coins: 'coins',
  settings: 'Settings',
  about: 'About',
  dailyChallenge: 'Daily',
  dailyDone: 'Done',
  dailyTodayPlay: 'Five new questions',
  chapters: 'Chapters',
  wallTitle: 'Collections',
  chaptersDone: 'complete',
  outOf: 'of',
  continueGame: 'Continue',
  endless: 'Endless',
  race: 'Race',
  stageLockedHint: 'Pass the previous stage',
  stars: 'stars',
  stage: 'Stage',
  next: 'Next',
  hint: 'Hint',
  lives: 'Lives',
  clock: 'Time',
  score: 'Score',
  streak: 'Streak',
  result: 'Result',
  stageResultPassed: 'Passed',
  stageResultFailed: 'Try again',
  newRecord: 'New record',
  coinsEarned: 'Coins earned',
  backToMenu: 'Menu',
  playAgain: 'Again',
  share: 'Share',
  copied: 'Copied',
  shareFailed: 'Could not share',
  continueWithAd: 'Continue with an ad',
  continueQuestion: 'Out of lives. One more for an ad?',
  noThanks: 'No, finish',
  tutorialTitle: 'Find the word',
  tutorialBody: 'One word is missing',
  tutorialDone: 'Start',
  tutorialTip: 'A hint costs 20 coins',
  theme: 'Theme',
  themeSystem: 'System',
  themeLight: 'Light',
  themeDark: 'Dark',
  sound: 'Sound',
  haptics: 'Haptics',
  aboutSource: 'Original demo sentences',
  aboutVersion: 'Version',
  aboutLicenseNote: 'Demo content',
  difficulty: 'Difficulty',
  notEnoughCoins: 'Not enough coins',
  loadError: 'Save not read',
  rewardAd: '15 coins for an ad',
  tierNames: ['Easy', 'Medium', 'Hard', 'Literary'],
  number: _plain,
);
String _plain(int n) => '$n';

const themes = QuizThemes(
  light: QuizTheme(
    background: 0xFFFFFFFF,
    ink: 0xFF111111,
    soft: 0xFF888888,
    surface: 0xFFEEEEEE,
    accent: 0xFF1F6F6B,
    onAccent: 0xFFFFFFFF,
    correct: 0xFF2E7D32,
    wrong: 0xFFC62828,
  ),
  dark: QuizTheme(
    background: 0xFF101010,
    ink: 0xFFEEEEEE,
    soft: 0xFF999999,
    surface: 0xFF222222,
    accent: 0xFF6FC2BC,
    onAccent: 0xFF101010,
    correct: 0xFF66BB6A,
    wrong: 0xFFEF5350,
    isDark: true,
  ),
);
```

## ۳. اجرا و بررسی

```bash
flutter pub get
flutter analyze
flutter run
```

بخش آموزش (Tutorial) را کامل کنید، فصل را باز کنید، یک مرحلهٔ کوتاه را بازی کنید و به منو برگردید. اپلیکیشن را مجدداً راه‌اندازی کنید و مطمئن شوید که پیشرفت ذخیره شده است. این دمو تبلیغات، اشتراک‌گذاری، صدا یا قلاب‌های بازخورد لمسی (Haptic) را متصل نمی‌کند. همچنین از یک بانک بسیار کوچک برای بررسی یکپارچه‌سازی استفاده می‌کند، نه برای آزمون معنادار تعادل بازی. پیش از تکیه بر نشست‌های طولانی بی‌پایان (Endless) یا مسابقه‌ای (Race)، بانک را گسترش دهید.

تست ویجت شمارندهٔ پیش‌فرض تولیدشده توسط Flutter پس از جایگزینی نقطهٔ ورود اپلیکیشن دیگر کاربردی ندارد؛ به‌جای نگه‌داشتن ادعاهای (Assertions) شمارندهٔ اولیه، آن را با یک تست مخصوص بازی جایگزین کنید.

## ۴. درک مسئولیت‌ها

| لایه | مسئولیت |
|---|---|
| `QuizBank`، `QuestionFactory`، `QuizRound` | محتوای قابل حمل و قوانین قطعی |
| `QuizSession` | اجرای فعلی، بازخورد، امتیاز، پاداش‌ها و پیشرفت |
| `QuizKit` | نشست، کارخانهٔ محتوا، رشته‌ها، تم‌ها، تنظیمات و قلاب‌های اختیاری |
| `QuizScreen` و زیرکلاس‌ها | صفحه‌ها و گذارهای رسم‌شده توسط موتور |
| `Game`، `runGame` | چرخهٔ حیات Flutter، رندرینگ، نمای دید (Viewport) و مدیریت صحنه |
| `PreferencesKeyValueStore` | ذخیره‌سازی پایدار مبتنی بر پلتفرم؛ برای تست‌ها از `MemoryKeyValueStore` استفاده کنید |

برای یک بازی واقعی مبتنی بر دارایی (Asset-backed)، فایل‌های بانک و ایست‌واژه‌ها (Stop-words) را زیر `flutter.assets` تعریف کنید و به‌جای تعبیهٔ مستقیم بانک، `QuizContentRepository.load(bankAsset: ..., stopWordsAsset: ...)` را فراخوانی کنید. `factory` آن را به کیت بدهید. از `QuizStrings` و `QuizThemes` مخصوص بازی خود استفاده کنید و در صورت نیاز `rtl: true` و فونتی با نویسه‌های مناسب انتخاب کنید.

## راستی‌آزمایی

همین دمو به‌طور دقیق توسط یک تست دود (Smoke test) در سطح بسته نیز بررسی می‌شود (ببینید: [tutorial_app_docs_test.dart](../../../packages/zarvan_gameplay/test/tutorial_app_docs_test.dart)). این تست کیت را با یک مخزن درون‌حافظه‌ای می‌سازد و یک مرحلهٔ کوتاه را آغاز می‌کند، بدون آنکه دستگاهی را راه‌اندازی کند یا ذخیره‌سازی پایدار پلتفرم را بیازماید. دستور `flutter test test/tutorial_app_docs_test.dart` را از مسیر `packages/zarvan_gameplay` اجرا کنید.

مرتبط: [بستهٔ آزمون](../packages/zarvan_gameplay.md)، [قوانین آزمون](../concepts/quiz-games.md)، [عملیات عامل](../reference/operations.md#quiz).
