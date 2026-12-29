import 'dart:async';

import 'package:flutter/material.dart' hide Action, Velocity;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/zarvan_core_idle.dart';
import 'package:zarvan_core/zarvan_core_quiz.dart';
import 'package:zarvan_gameplay/idle.dart';
import 'package:zarvan_gameplay/platformer.dart';
import 'package:zarvan_gameplay/quiz.dart';
import 'package:zarvan_gameplay/src/idle/platformer/fx/hit_components.dart';
import 'package:zarvan_gameplay/src/platformer/ai/enemy_combat.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

import 'quiz/support.dart';

class _MemStore implements KeyValueStore {
  final Map<String, String> data = {};
  @override
  Future<String?> getString(String key) async => data[key];
  @override
  Future<void> setString(String key, String value) async => data[key] = value;
  @override
  Future<void> remove(String key) async => data.remove(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('HitRecoil, ScreenFlash, WindupTint JSON round-trip', () {
    final recoil = HitRecoil.fromJson(
      HitRecoil(direction: -1, amplitude: 8, life: 0.2).toJson(),
    );
    expect(recoil.direction, -1);
    expect(recoil.amplitude, 8);
    expect(recoil.life, 0.2);

    final flash = ScreenFlash.fromJson(
      ScreenFlash(rgb: 0xFF0000, peak: 0.5, life: 0.3).toJson(),
    );
    expect(flash.rgb, 0xFF0000);
    expect(flash.peak, 0.5);

    final tint = WindupTint.fromJson(
      WindupTint(remaining: 0.4, tintArgb: 0xFFFFAA00).toJson(),
    );
    expect(tint.remaining, 0.4);
    expect(tint.tintArgb, 0xFFFFAA00);
  });

  test('EnemyCombat JSON round-trip & EnemyCombatBehavior all states', () {
    final ec = EnemyCombat(
      state: EnemyCombatState.patrol,
      stateTimer: 0.5,
      target: 1,
      patrolMinX: 10,
      patrolMaxX: 100,
    );
    final roundTripped = EnemyCombat.fromJson(ec.toJson());
    expect(roundTripped.state, EnemyCombatState.patrol);
    expect(roundTripped.patrolMinX, 10);
    expect(roundTripped.patrolMaxX, 100);

    final world = World(width: 800, height: 600);
    registerCoreComponents(world);
    registerIdleComponents(world);
    registerPhysicsComponents(world);
    registerPlatformerComponents(world);
    world.componentsOf<EnemyCombat>();

    final player = world.spawn();
    world.componentsOf<Position>().set(player, Position(100, 100));

    final enemy = world.spawn();
    world.componentsOf<Position>().set(enemy, Position(120, 100));
    world.componentsOf<Velocity>().set(enemy, Velocity(0, 0));
    world.componentsOf<AIState>().set(enemy, AIState('enemy_combat'));
    world.componentsOf<Health>().set(enemy, Health(current: 100, max: 100));
    world.componentsOf<PlatformerController>().set(enemy, PlatformerController());
    world.componentsOf<Weapon>().set(enemy, Weapon(damage: 10));

    final combat = EnemyCombat(
      state: EnemyCombatState.idle,
      target: player,
      detectionRange: 300,
      engageRange: 200,
      attackRange: 50,
      patrolMinX: 50,
      patrolMaxX: 250,
    );
    world.componentsOf<EnemyCombat>().set(enemy, combat);

    final behavior = EnemyCombatBehavior();
    final view = WorldView(world);

    // Exercise missing-component guard
    final bare = world.spawn();
    expect(behavior.decide(view, bare), isA<NoOpAction>());

    void step() {
      final act = behavior.decide(view, enemy);
      act.apply(world);
    }

    // idle -> alert -> approach -> telegraph -> countdown
    combat.changeState(EnemyCombatState.idle);
    step();
    expect(combat.state, EnemyCombatState.alert);
    step();
    expect(combat.state, EnemyCombatState.approach);
    step();
    expect(combat.state, EnemyCombatState.telegraph);
    expect(combat.stateTimer, greaterThan(0));
    step(); // countdown action

    // attack -> recovery -> reposition
    combat.changeState(EnemyCombatState.attack);
    step();
    expect(combat.state, EnemyCombatState.recovery);
    combat.stateTimer = 0;
    step();
    expect(combat.state, EnemyCombatState.reposition);
    combat.stateTimer = 0;
    step();

    // patrol (no target)
    combat.target = null;
    combat.changeState(EnemyCombatState.patrol);
    world.componentsOf<Position>().get(player)!.x = 700;
    step();

    // guard, stagger, retreat
    combat.target = player;
    world.componentsOf<Position>().get(player)!.x = 100;
    combat.changeState(EnemyCombatState.guard);
    step();
    combat.changeState(EnemyCombatState.stagger);
    step();
    world.componentsOf<Health>().get(enemy)!.current = 10;
    combat.changeState(EnemyCombatState.retreat);
    step();

    // alert without target -> idle
    combat.target = null;
    combat.changeState(EnemyCombatState.alert);
    step();
    combat.changeState(EnemyCombatState.idle);
    step();
    expect(combat.state, EnemyCombatState.patrol);
  });

  test('QuizAnalyticsObserver maps QuizEvent variants & flushes on end', () async {
    final logged = <String>[];
    var flushed = 0;
    final store = _MemStore();
    final session = await QuizSession.open(store);
    final observer = QuizAnalyticsObserver(
      session,
      event: (name, dims) => logged.add(name),
      flush: () async => flushed++,
    );
    final stop = observer.start();

    final bank = makeBank(perTier: 20);
    final round = QuizRound.stage(
      factoryOf(bank),
      const StageMode(),
      author: 'a',
      tier: QuizTier.easy,
    );
    session.progress.rewardedAd();
    session.begin(round);
    session.useHint();
    while (!session.finished && session.question != null) {
      session.answer(session.question!.answerIndex);
      session.next();
    }
    await Future<void>.delayed(Duration.zero);
    stop();

    expect(logged, containsAll(['run_start', 'hint', 'answer', 'run_end']));
    expect(flushed, greaterThanOrEqualTo(1));
  });

  testWidgets('SeasonPassPanel renders empty, tiers (done/ready/locked) and claims', (
    tester,
  ) async {
    final world = World(width: 400, height: 600);
    registerCoreComponents(world);
    registerIdleComponents(world);
    final treasuryE = world.spawn();
    world.componentsOf<BigTreasury>().set(treasuryE, BigTreasury());
    final controller = IdleController(world: world);

    // Empty state
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SeasonPassPanel(controller: controller)),
      ),
    );
    expect(find.byKey(const Key('season-pass-empty')), findsOneWidget);

    // Populated pass with 3 tiers
    final e = world.spawn();
    world.componentsOf<SeasonPass>().set(
      e,
      SeasonPass(
        id: 'sp1',
        name: 'Season 1',
        xpStat: 'xp',
        claimed: 1,
        tiers: [
          SeasonPassTier(
            at: BigNumber.from(1),
            grant: {'coins': BigNumber.from(10)},
          ),
          SeasonPassTier(
            at: BigNumber.from(5),
            grant: {'coins': BigNumber.from(25)},
            multiplier: BigNumber.from(2),
            tech: 'turbo',
          ),
          SeasonPassTier(at: BigNumber.from(100), grant: const {}),
        ],
      ),
    );
    controller.refresh();
    await tester.pump();

    expect(find.byKey(const Key('season-pass')), findsOneWidget);
    expect(find.byKey(const Key('season-tier-0')), findsOneWidget);
    expect(find.byKey(const Key('season-tier-1')), findsOneWidget);
    expect(find.byKey(const Key('season-tier-2')), findsOneWidget);

    await tester.tap(find.byKey(const Key('season-pass-claim')));
    await tester.pump();
  });
}
