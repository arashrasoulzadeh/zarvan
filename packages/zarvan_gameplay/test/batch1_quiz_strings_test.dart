import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_gameplay/quiz.dart';

void main() {
  test('QuizStrings.tierName and all map expose every field', () {
    final s = QuizStrings(
      appName: 'App',
      coins: 'coins',
      settings: 'Settings',
      about: 'About',
      dailyChallenge: 'Daily',
      dailyDone: 'Done',
      dailyTodayPlay: 'Play',
      chapters: 'Chapters',
      wallTitle: 'Wall',
      chaptersDone: 'complete',
      outOf: 'of',
      continueGame: 'Continue',
      endless: 'Endless',
      race: 'Race',
      stageLockedHint: 'Locked',
      stars: 'stars',
      stage: 'Stage',
      next: 'Next',
      hint: 'Hint',
      lives: 'Lives',
      clock: 'Clock',
      score: 'Score',
      streak: 'Streak',
      result: 'Result',
      stageResultPassed: 'Passed',
      stageResultFailed: 'Failed',
      newRecord: 'Record',
      coinsEarned: 'Earned',
      backToMenu: 'Menu',
      playAgain: 'Again',
      share: 'Share',
      copied: 'Copied',
      shareFailed: 'Failed',
      continueWithAd: 'Ad',
      continueQuestion: 'Continue?',
      noThanks: 'No',
      rewardAd: 'Reward',
      tutorialTitle: 'Tut',
      tutorialBody: 'Body',
      tutorialDone: 'Start',
      tutorialTip: 'Tip',
      theme: 'Theme',
      themeSystem: 'System',
      themeLight: 'Light',
      themeDark: 'Dark',
      sound: 'Sound',
      haptics: 'Haptics',
      aboutSource: 'Source',
      aboutVersion: 'Version',
      aboutLicenseNote: 'License',
      difficulty: 'Difficulty',
      notEnoughCoins: 'Not enough',
      loadError: 'Error',
      tierNames: const ['Easy', 'Medium', 'Hard', 'Literary'],
      number: (v) => '$v',
    );
    expect(s.tierName(0), 'Easy');
    expect(s.tierName(1), 'Easy');
    expect(s.tierName(4), 'Literary');
    expect(s.tierName(9), 'Literary');
    expect(s.number(7), '7');
    expect(s.tutorialTip, 'Tip');
    expect(s.all.length, 52);
    expect(s.all['appName'], 'App');
    expect(s.all['loadError'], 'Error');
  });
}
