import 'dart:ui' show Color, Offset, Size;
import 'package:flutter/widgets.dart'
    show Directionality, SizedBox, TextDirection;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' as zf;
import 'package:zarvan_cegame_arrow_escape/arrow_puzzle.dart';
import 'package:zarvan_cegame_arrow_escape/main.dart';

void main() {
  test(
    'tutorial supports all four directions, blocking, motion, and completion',
    () {
      final game = ArrowPuzzle();
      expect(game.level.id, 'tutorial');
      expect(game.arrows.length, greaterThanOrEqualTo(3));
      expect(
        game.arrows.map((a) => a.definition.direction).toSet(),
        containsAll(ArrowDirection.values),
      );
      final blocked = game.arrows.firstWhere(
        (a) => a.definition.id == 'blocked',
      );
      game.tapAt(blocked.x, blocked.y);
      expect(game.feedback, 'BLOCKED');
      expect(game.remaining, 6);
      expect(blocked.moving, isFalse);

      for (final id in [
        'east',
        'south',
        'west',
        'north',
        'stopper',
        'blocked',
      ]) {
        final arrow = game.arrows.firstWhere((a) => a.definition.id == id);
        game.tapAt(arrow.x, arrow.y);
        expect(
          arrow.moving,
          isTrue,
          reason: '$id starts only after its path is clear',
        );
        for (var i = 0; i < 12 && !arrow.removed; i++) {
          game.update(.12);
        }
        expect(
          arrow.removed,
          isTrue,
          reason: '$id exits the board through normal motion',
        );
      }
      expect(game.phase, ArrowPhase.won);
      expect(game.remaining, 0);
    },
  );

  test(
    'hint is free, while Hearts penalize blocked attempts and allow free exits',
    () {
      final game = ArrowPuzzle()..nextLevel();
      expect(game.level.id, 'modes_and_hint');
      expect(game.remaining, 3);
      game.tapAt(1064, 650);
      expect(game.remaining, 3);
      expect(game.hintedId, isNotNull);
      final blocked = game.arrows.firstWhere(
        (a) => a.definition.id == 'blocked',
      );
      game.tapAt(blocked.x, blocked.y);
      expect(game.feedback, 'BLOCKED');
      expect(game.remaining, 2);
      final key = game.arrows.firstWhere(
        (a) => a.definition.id == 'and_key_left',
      );
      game.tapAt(key.x, key.y);
      expect(game.remaining, 2);
      for (var i = 0; i < 10 && !key.removed; i++) {
        game.update(.12);
      }
      expect(key.removed, isTrue);
      final lock = game.arrows.firstWhere((a) => a.definition.id == 'and_lock');
      expect(game.isUnlocked(lock), isFalse);
      final secondKey = game.arrows.firstWhere(
        (a) => a.definition.id == 'and_key_right',
      );
      game.tapAt(secondKey.x, secondKey.y);
      for (var i = 0; i < 10 && !secondKey.removed; i++) {
        game.update(.12);
      }
      expect(game.isUnlocked(lock), isTrue);
    },
  );

  test('three-step prerequisite chain unlocks only after full exits', () {
    final game = ArrowPuzzle()
      ..nextLevel()
      ..nextLevel();
    expect(game.level.id, 'prerequisite_chain');
    final key = game.arrows.firstWhere((a) => a.definition.id == 'key_a');
    final lockB = game.arrows.firstWhere((a) => a.definition.id == 'lock_b');
    final lockC = game.arrows.firstWhere((a) => a.definition.id == 'lock_c');
    expect(game.isUnlocked(key), isTrue);
    expect(game.isUnlocked(lockB), isFalse);
    expect(game.isUnlocked(lockC), isFalse);

    game.tapAt(lockB.x, lockB.y);
    expect(lockB.moving, isFalse);
    expect(game.feedback, 'LOCKED');
    expect(game.remaining, 2);

    game.restart();
    final restartedKey = game.arrows.firstWhere(
      (a) => a.definition.id == 'key_a',
    );
    final restartedLockB = game.arrows.firstWhere(
      (a) => a.definition.id == 'lock_b',
    );
    game.tapAt(restartedKey.x, restartedKey.y);
    expect(game.isUnlocked(restartedLockB), isFalse);
    for (var i = 0; i < 10 && !restartedKey.removed; i++) {
      game.update(.12);
    }
    expect(game.isUnlocked(restartedLockB), isTrue);
  });

  test(
    'loss freezes gameplay and repeated blocked attempts charge once each',
    () {
      final game = ArrowPuzzle();
      final blocked = game.arrows.firstWhere(
        (a) => a.definition.id == 'blocked',
      );
      final initialX = blocked.x;
      final initialY = blocked.y;
      for (var i = 0; i < 7; i++) {
        game.tapAt(blocked.x, blocked.y);
        game.update(.8);
      }
      expect(game.remaining, 0);
      expect(game.phase, ArrowPhase.lost);
      expect(blocked.x, initialX);
      expect(blocked.y, initialY);
      game.tapAt(blocked.x, blocked.y);
      expect(game.remaining, 0);
      expect(game.phase, ArrowPhase.lost);
    },
  );

  test('restart cancels in-flight motion and restores the authored state', () {
    final game = ArrowPuzzle();
    final north = game.arrows.firstWhere((a) => a.definition.id == 'north');
    game.tapAt(north.x, north.y);
    game.update(.05);
    expect(north.moving, isTrue);
    expect(north.y, lessThan(307));
    game.tapAt(1184, 650);
    expect(game.phase, ArrowPhase.playing);
    expect(game.remaining, 7);
    final restartedNorth = game.arrows.firstWhere(
      (a) => a.definition.id == 'north',
    );
    expect(restartedNorth.moving, isFalse);
    expect(restartedNorth.y, 307);
    game.update(5);
    expect(game.phase, ArrowPhase.playing);
    expect(restartedNorth.removed, isFalse);
  });

  test(
    'input boundaries ignore blank, moving, removed, and terminal targets',
    () {
      final game = ArrowPuzzle();
      game.tapAt(800, 600); // Empty board space.
      expect(game.remaining, 7);

      final north = game.arrows.firstWhere((a) => a.definition.id == 'north');
      game.tapAt(north.x, north.y);
      expect(game.remaining, 6);
      expect(north.moving, isTrue);
      game.tapAt(north.x, north.y); // Moving arrows cannot be selected twice.
      expect(game.remaining, 6);

      for (var i = 0; i < 10 && !north.removed; i++) game.update(.12);
      expect(north.removed, isTrue);
      game.tapAt(north.x, north.y); // Removed arrow.
      expect(game.remaining, 6);

      final blocked = game.arrows.firstWhere(
        (a) => a.definition.id == 'blocked',
      );
      for (var i = 0; i < 6; i++) {
        game.tapAt(blocked.x, blocked.y);
        game.update(.4);
      }
      expect(game.phase, ArrowPhase.lost);
      final before = game.snapshot();
      game.tapAt(352, 487); // Gameplay input after terminal loss.
      expect(game.snapshot(), before);
    },
  );

  test('AND prerequisites work in the other order and complete normally', () {
    final game = ArrowPuzzle()..nextLevel();
    final rightKey = game.arrows.firstWhere(
      (a) => a.definition.id == 'and_key_right',
    );
    final leftKey = game.arrows.firstWhere(
      (a) => a.definition.id == 'and_key_left',
    );
    final lock = game.arrows.firstWhere((a) => a.definition.id == 'and_lock');

    game.tapAt(rightKey.x, rightKey.y);
    for (var i = 0; i < 10 && !rightKey.removed; i++) game.update(.12);
    expect(game.isUnlocked(lock), isFalse);
    game.tapAt(leftKey.x, leftKey.y);
    for (var i = 0; i < 10 && !leftKey.removed; i++) game.update(.12);
    expect(game.isUnlocked(lock), isTrue);

    final blocker = game.arrows.firstWhere((a) => a.definition.id == 'blocker');
    final blocked = game.arrows.firstWhere((a) => a.definition.id == 'blocked');
    game.tapAt(blocker.x, blocker.y);
    for (var i = 0; i < 10 && !blocker.removed; i++) game.update(.12);
    game.tapAt(blocked.x, blocked.y);
    for (var i = 0; i < 10 && !blocked.removed; i++) game.update(.12);
    game.tapAt(lock.x, lock.y);
    for (var i = 0; i < 10 && !lock.removed; i++) game.update(.12);
    expect(game.phase, ArrowPhase.won);
  });

  test(
    'hint remains free and updates to another legal arrow after removal',
    () {
      final game = ArrowPuzzle()..nextLevel();
      game.requestHint();
      final first = game.hintedId;
      expect(first, isNotNull);
      final target = game.arrows.firstWhere((a) => a.definition.id == first);
      game.tapAt(target.x, target.y);
      for (var i = 0; i < 10 && !target.removed; i++) game.update(.12);
      game.requestHint();
      expect(game.hintedId, isNotNull);
      expect(game.hintedId, isNot(first));
      expect(game.remaining, 3);
    },
  );

  testWidgets(
    'ZARVAN EngineView routes player clicks into the benchmark game',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final game = ArrowEscapeGame(
        const zf.GameConfig(
          title: 'Arrow Escape',
          worldWidth: 1280,
          worldHeight: 720,
          backgroundColor: const Color(0xFF0A1020),
        ),
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: zf.GameRunner(game: game),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(zf.EngineView), findsOneWidget);
      expect(game.scene.puzzle.level.id, 'tutorial');

      await tester.tapAt(const Offset(352, 487));
      await tester.pump(const Duration(milliseconds: 80));
      expect(game.scene.puzzle.feedback, 'BLOCKED');
      expect(game.scene.puzzle.remaining, 6);

      await tester.tapAt(const Offset(1184, 650));
      await tester.pump(const Duration(milliseconds: 80));
      expect(game.scene.puzzle.remaining, 7);
      expect(game.scene.puzzle.phase, ArrowPhase.playing);

      await tester.tapAt(const Offset(1124, 588));
      await tester.pump(const Duration(milliseconds: 80));
      expect(game.scene.puzzle.level.id, 'modes_and_hint');
      expect(game.scene.puzzle.remaining, 3);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.idle();
      await tester.pump(const Duration(milliseconds: 20));
    },
  );
}
