import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core_idle.dart';
import 'package:zarvan_core/zarvan_core.dart';

class _CounterExtension implements SnapshotExtension {
  _CounterExtension(this.value);
  int value;

  @override
  String get key => 'counter';

  @override
  Map<String, dynamic> capture() => {'v': value};

  @override
  void restore(Map<String, dynamic> data) => value = data['v'] as int;
}

void main() {
  group('GoldenEvents & GoldenEventSystem & claimGolden', () {
    test('round-trip JSON, schedule, offer, expire and claim boost/payout', () {
      final world = World(width: 100, height: 100);
      registerCoreComponents(world);
      registerIdleComponents(world);
      final wallet = BigTreasury()
        ..incomePerSecond['coins'] = BigNumber.from(10);

      expect(claimGolden(world, wallet), isNull);

      final rBoost = GoldenReward(
        kind: 'boost',
        multiplier: BigNumber.from(3),
        seconds: 30,
        weight: 2,
      );
      final rPayout = GoldenReward(kind: 'payout', seconds: 10, weight: 1);
      final ge = GoldenEvents(
        meanInterval: 10,
        lifetime: 5,
        rewards: [rBoost, rPayout],
      );
      final back = GoldenEvents.fromJson(ge.toJson());
      expect(back.meanInterval, 10);
      expect(back.rewards.length, 2);

      final e = world.spawn();
      world.componentsOf<GoldenEvents>().set(e, ge);
      final statsE = world.spawn();
      world.componentsOf<IdleStats>().set(statsE, IdleStats());
      final modsE = world.spawn();
      world.componentsOf<IdleModifiers>().set(modsE, IdleModifiers());

      expect(claimGolden(world, wallet), isNull);

      final offered = <GoldenOfferedEvent>[];
      world.events.on<GoldenOfferedEvent>(offered.add);
      final sys = GoldenEventSystem(DeterministicRandom(42));
      expect(sys.name, 'golden-events');

      sys.update(world, 0); // dt <= 0 noop
      sys.update(world, 20); // triggers offer
      world.events.flush();
      expect(ge.offered, isNotNull);
      expect(offered.length, 1);

      // Let offer expire
      sys.update(world, 10);
      expect(ge.offered, isNull);

      // Claim boost
      ge.offered = 0;
      ge.offerRemaining = 5;
      final claimed1 = claimGolden(world, wallet);
      expect(claimed1?.kind, 'boost');
      expect(ge.offered, isNull);

      // Claim payout
      wallet.incomePerSecond['coins'] = BigNumber.from(10);
      ge.offered = 1;
      ge.offerRemaining = 5;
      final claimed2 = claimGolden(world, wallet);
      expect(claimed2?.kind, 'payout');
      expect(wallet.of('coins'), BigNumber.from(100));
    });
  });

  group('RollbackSession', () {
    test('advance, predict, addInput, reconcile, correctState and extensions', () {
      final world = World(width: 100, height: 100);
      registerCoreComponents(world);
      final e = world.spawn();
      world.componentsOf<Position>().set(e, Position(0, 0));

      final ext = _CounterExtension(0);
      final session = RollbackSession(
        world: world,
        maxRollbackTicks: 8,
        extensions: [ext],
        applyInputs: (w, inputs) {
          final dx = (inputs[1]?['dx'] as num?)?.toDouble() ?? 0;
          w.componentsOf<Position>().get(e)!.x += dx;
        },
      );
      session.addExtension(ext);
      expect(session.needsReconcile, isFalse);

      // Tick 0: confirmed input for player 1
      expect(session.addInput(1, 0, {'dx': 2}), isTrue);
      session.advance([1]);
      expect(session.tick, 1);
      expect(world.componentsOf<Position>().get(e)!.x, 2);

      // Tick 1: predicted from tick 0
      session.advance([1]);
      expect(world.componentsOf<Position>().get(e)!.x, 4);

      // Capture authoritative snapshot at tick 2
      final auth = WorldSnapshot.capture(world, extensions: [ext]);

      // Late differing input for tick 1 triggers rollback
      expect(session.addInput(1, 1, {'dx': 10, 'nested': {'b': 2, 'a': 1}}), isTrue);
      expect(session.needsReconcile, isTrue);
      expect(session.reconcile([1]), 1);
      expect(session.resimulatedTicks, 1);
      expect(world.componentsOf<Position>().get(e)!.x, 12);

      // Nothing to reconcile
      expect(session.reconcile([1]), 0);

      // Advance past maxRollbackTicks so tick 0 becomes too old
      for (var i = 0; i < 10; i++) {
        session.advance([1]);
      }
      expect(session.addInput(1, 0, {'dx': 99}), isFalse);
      expect(session.lateInputs, 1);

      // correctState when authoritative is older than maxRollbackTicks (restores directly)
      expect(session.correctState(auth, [1]), 0);
      expect(session.tick, auth.tick);

      // Advance 2 ticks and correctState within window (replays forward)
      session.advance([1]);
      session.advance([1]);
      expect(session.correctState(auth, [1]), 2);

      session.removeExtension('counter');
      expect(session.extensions, isEmpty);
    });
  });

  group('Challenges', () {
    test('start, rules blocking, abandon and complete with reward', () {
      final world = World(width: 100, height: 100);
      registerCoreComponents(world);
      registerIdleComponents(world);
      final wallet = BigTreasury();

      final statsE = world.spawn();
      final stats = IdleStats();
      world.componentsOf<IdleStats>().set(statsE, stats);
      final modsE = world.spawn();
      final mods = IdleModifiers();
      world.componentsOf<IdleModifiers>().set(modsE, mods);

      final c = Challenge(
        id: 'no_up',
        name: 'No Upgrades',
        rules: const ['noUpgrades', 'noGenerator:g1', 'incomeMultiplier:0.5'],
        goalStat: 'run:coins',
        goalAtLeast: BigNumber.from(100),
        reward: BigNumber.from(3),
      );
      final back = Challenge.fromJson(c.toJson());
      expect(back.id, 'no_up');
      expect(back.rules.length, 3);

      final ce = world.spawn();
      world.componentsOf<Challenge>().set(ce, c);

      final ruleE = world.spawn();
      world.componentsOf<PrestigeRule>().set(
        ruleE,
        PrestigeRule(
          id: 'p1',
          currency: 'gems',
          basedOn: 'coins',
          divisor: BigNumber.from(100),
          startingAmounts: {'coins': BigNumber.from(5)},
        ),
      );
      wallet.add('gems', BigNumber.from(2));

      expect(activeChallenge(world), isNull);
      expect(challengeBlocks(world, isUpgrade: true), isFalse);
      expect(abandonChallenge(world, wallet), isFalse);
      expect(startChallenge(world, wallet, 'missing'), isFalse);

      expect(startChallenge(world, wallet, 'no_up'), isTrue);
      expect(wallet.of('gems'), BigNumber.from(2));
      expect(wallet.of('coins'), BigNumber.from(5));
      expect(challengeBlocks(world, isUpgrade: true), isTrue);
      expect(challengeBlocks(world, isUpgrade: false, generatorId: 'g1'), isTrue);
      expect(challengeBlocks(world, isUpgrade: false, generatorId: 'g2'), isFalse);
      expect(checkChallenges(world, wallet), isNull);

      // Abandon and restart
      expect(abandonChallenge(world, wallet), isTrue);
      expect(activeChallenge(world), isNull);
      expect(startChallenge(world, wallet, 'no_up'), isTrue);

      // Complete challenge
      final events = <ChallengeCompletedEvent>[];
      world.events.on<ChallengeCompletedEvent>(events.add);
      stats.runEarned['coins'] = BigNumber.from(150);
      expect(checkChallenges(world, wallet), 'no_up');
      world.events.flush();
      expect(c.completed, isTrue);
      expect(c.active, isFalse);
      expect(events.single.id, 'no_up');
      expect(mods.stack.sources, contains('challenge:no_up'));
      expect(startChallenge(world, wallet, 'no_up'), isFalse);
    });
  });
}
