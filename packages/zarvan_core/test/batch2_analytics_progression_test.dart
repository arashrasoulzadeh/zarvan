import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/zarvan_core_idle.dart';

void main() {
  group('IdleStats & PrestigeRule & performPrestige', () {
    test('IdleStats credit and JSON round-trip', () {
      final stats = IdleStats(taps: 3, secondsPlayed: 12.5);
      stats.credit({'coins': BigNumber.from(50)});
      stats.eventCounts['boss'] = 2;
      final back = IdleStats.fromJson(stats.toJson());
      expect(back.taps, 3);
      expect(back.secondsPlayed, 12.5);
      expect(back.runEarned['coins'], BigNumber.from(50));
      expect(back.lifetimeEarned['coins'], BigNumber.from(50));
      expect(back.eventCounts['boss'], 2);
    });

    test('PrestigeRule JSON round-trip, gainFor, prestigeGainNow and performPrestige', () {
      final world = World(width: 100, height: 100);
      registerCoreComponents(world);
      registerIdleComponents(world);
      final wallet = BigTreasury();

      expect(prestigeRuleOf(world), isNull);
      expect(prestigeGainNow(world), BigNumber.zero);
      expect(performPrestige(world, wallet), isNull);

      final rule = PrestigeRule(
        id: 'prestige',
        currency: 'gems',
        basedOn: 'coins',
        divisor: BigNumber.from(100),
        exponent: 0.5,
        bonusPerUnit: 0.2,
        startingAmounts: {'coins': BigNumber.from(10)},
        keepGenerators: const ['kept_gen'],
      );
      final ruleBack = PrestigeRule.fromJson(rule.toJson());
      expect(ruleBack.currency, 'gems');
      expect(ruleBack.keepGenerators, ['kept_gen']);
      expect(rule.gainFor(BigNumber.zero), BigNumber.zero);
      expect(rule.gainFor(BigNumber.from(400)), BigNumber.from(2));

      final e = world.spawn();
      world.componentsOf<PrestigeRule>().set(e, rule);
      final stats = IdleStats();
      world.componentsOf<IdleStats>().set(world.spawn(), stats);
      final mods = IdleModifiers();
      world.componentsOf<IdleModifiers>().set(world.spawn(), mods);

      final g1 = Generator(
        id: 'kept_gen',
        output: {'coins': BigNumber.one},
        cost: GeometricCost(base: BigNumber.one, growth: 1.15),
        owned: 5,
      );
      final g2 = Generator(
        id: 'reset_gen',
        output: {'coins': BigNumber.one},
        cost: GeometricCost(base: BigNumber.one, growth: 1.15),
        owned: 3,
      );
      world.componentsOf<Generator>().set(world.spawn(), g1);
      world.componentsOf<Generator>().set(world.spawn(), g2);

      // Too low to prestige
      expect(performPrestige(world, wallet), isNull);

      stats.credit({'coins': BigNumber.from(400)});
      expect(prestigeGainNow(world), BigNumber.from(2));
      final gained = performPrestige(world, wallet);
      expect(gained, BigNumber.from(2));
      expect(wallet.of('gems'), BigNumber.from(2));
      expect(wallet.of('coins'), BigNumber.from(10));
      expect(g1.owned, 5);
      expect(g2.owned, 0);
      expect(stats.prestigeCount, 1);
      expect(mods.stack.sources, contains(prestigeSource));
    });
  });

  group('AnalyticsProvider implementations', () {
    test('NoOpAnalyticsProvider and ConsoleAnalyticsProvider lifecycle', () async {
      final ev = AnalyticsEvent(
        name: 'level_start',
        payload: {'level': 1},
        userId: 'u1',
        sessionId: 's1',
      );
      expect(ev.toJson()['name'], 'level_start');
      expect(ev.toString(), contains('level_start'));

      final noop = NoOpAnalyticsProvider();
      await noop.initialize(userId: 'u1', userProperties: {'tier': 'free'});
      await noop.logEvent(ev);
      await noop.setUserId('u2');
      await noop.setUserProperties({'tier': 'pro'});
      await noop.logScreenView('home', screenClass: 'HomeScene');
      await noop.flush();
      await noop.onPause();
      await noop.onResume();
      await noop.close();

      final silent = ConsoleAnalyticsProvider(verbose: false);
      await silent.initialize(userId: 'u1');
      await silent.logEvent(ev);
      await silent.setUserId('u2');
      await silent.setUserProperties({'a': 1});
      await silent.logScreenView('menu');
      await silent.flush();
      await silent.onPause();
      await silent.onResume();
      await silent.close();
    });
  });
}
