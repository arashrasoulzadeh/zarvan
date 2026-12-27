import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_gameplay/factory_puzzle.dart';

World _world() {
  final world = World(width: 320, height: 640);
  registerCoreComponents(world);
  registerFactoryPuzzleComponents(world);
  return world;
}

EntityId _node(
  World world,
  String id,
  FactoryNodeKind kind, {
  List<String> next = const [],
  double travelSeconds = 1,
  double x = 0,
}) {
  final entity = world.spawn();
  world.componentsOf<FactoryTrackNode>().set(
    entity,
    FactoryTrackNode(
      nodeId: id,
      kind: kind,
      outgoingNodeIds: next,
      travelSeconds: travelSeconds,
    ),
  );
  world.componentsOf<Position>().set(entity, Position(x, 0));
  return entity;
}

void main() {
  group('factory glitches', () {
    test('director obeys cooldown and concurrent limit', () {
      final world = _world();
      final target = _node(world, 'belt_1', FactoryNodeKind.belt);
      final directorEntity = world.spawn();
      world.componentsOf<FactoryGlitchDirector>().set(
        directorEntity,
        FactoryGlitchDirector(
          eligibleNodeIds: const ['belt_1'],
          maxConcurrent: 1,
          cooldownSeconds: 1,
          glitchDurationSeconds: 4,
        ),
      );
      final spawned = <FactoryGlitchSpawnedEvent>[];
      world.events.on<FactoryGlitchSpawnedEvent>(spawned.add);
      const system = FactoryGlitchSystem();

      system.update(world, 0.5);
      expect(world.componentsOf<FactoryGlitch>().has(target), isFalse);
      system.update(world, 0.5);
      expect(world.componentsOf<FactoryGlitch>().get(target), isNotNull);
      world.events.flush();
      expect(spawned.single.entity, target);
      system.update(world, 1);
      world.events.flush();
      expect(spawned, hasLength(1));
    });

    test('repair restores efficiency and expiry removes fault with event', () {
      final world = _world();
      final waveEntity = world.spawn();
      final wave = FactoryWaveState(botQuota: 2, efficiency: 50);
      world.componentsOf<FactoryWaveState>().set(waveEntity, wave);
      final repairedNode = _node(world, 'repair', FactoryNodeKind.belt);
      final expiredNode = _node(world, 'expire', FactoryNodeKind.belt);
      world.componentsOf<FactoryGlitch>().set(
        repairedNode,
        FactoryGlitch(
          kind: FactoryGlitchKind.sparkingWire,
          remainingSeconds: 4,
          efficiencyDrainPerSecond: 2,
        ),
      );
      world.componentsOf<FactoryGlitch>().set(
        expiredNode,
        FactoryGlitch(
          kind: FactoryGlitchKind.jammedRoller,
          remainingSeconds: 0.5,
          efficiencyDrainPerSecond: 10,
        ),
      );
      final resolved = <FactoryGlitchResolvedEvent>[];
      final expired = <FactoryGlitchExpiredEvent>[];
      world.events.on<FactoryGlitchResolvedEvent>(resolved.add);
      world.events.on<FactoryGlitchExpiredEvent>(expired.add);

      expect(resolveFactoryGlitch(world, repairedNode), isTrue);
      expect(resolveFactoryGlitch(world, repairedNode), isFalse);
      world.events.flush();
      expect(wave.efficiency, 56);
      const FactoryGlitchSystem().update(world, 1);
      world.events.flush();

      expect(world.componentsOf<FactoryGlitch>().has(expiredNode), isFalse);
      expect(
        wave.efficiency,
        51,
        reason: 'only the remaining half-second drains',
      );
      expect(resolved.single.entity, repairedNode);
      expect(expired.single.entity, expiredNode);
    });

    test('jammed rollers pause parts until repaired', () {
      final world = _world();
      final belt = _node(
        world,
        'belt',
        FactoryNodeKind.belt,
        next: const ['exit'],
      );
      _node(world, 'exit', FactoryNodeKind.reject, x: 10);
      world.componentsOf<FactoryGlitch>().set(
        belt,
        FactoryGlitch(
          kind: FactoryGlitchKind.jammedRoller,
          remainingSeconds: 3,
        ),
      );
      final part = world.spawn();
      world.componentsOf<Position>().set(part, Position(0, 0));
      final state = FactoryPart(partKind: 'gear', currentNodeId: 'belt');
      world.componentsOf<FactoryPart>().set(part, state);

      const routing = FactoryPartRoutingSystem();
      routing.update(world, 0.5);
      expect(state.edgeProgressSeconds, 0);
      resolveFactoryGlitch(world, belt);
      routing.update(world, 0.5);
      expect(state.edgeProgressSeconds, 0.5);
    });

    test(
      'an unresolved fault that drains efficiency to zero fails the wave',
      () {
        final world = _world();
        final waveEntity = world.spawn();
        final wave = FactoryWaveState(botQuota: 1, efficiency: 1);
        world.componentsOf<FactoryWaveState>().set(waveEntity, wave);
        final node = _node(world, 'wire', FactoryNodeKind.belt);
        world.componentsOf<FactoryGlitch>().set(
          node,
          FactoryGlitch(
            kind: FactoryGlitchKind.sparkingWire,
            remainingSeconds: 2,
            efficiencyDrainPerSecond: 2,
          ),
        );
        final results = <FactoryWaveEndedEvent>[];
        world.events.on<FactoryWaveEndedEvent>(results.add);

        const FactoryGlitchSystem().update(world, 1);
        world.events.flush();

        expect(wave.efficiency, 0);
        expect(wave.ended, isTrue);
        expect(results.single.cleared, isFalse);
      },
    );
  });

  test('surges speed belts and add scrap while active, then expire', () {
    final world = _world();
    final start = _node(
      world,
      'start',
      FactoryNodeKind.belt,
      next: const ['end'],
      travelSeconds: 1,
    );
    _node(world, 'end', FactoryNodeKind.reject, x: 10);
    final part = world.spawn();
    world.componentsOf<Position>().set(part, Position(0, 0));
    final partState = FactoryPart(partKind: 'gear', currentNodeId: 'start');
    world.componentsOf<FactoryPart>().set(part, partState);
    final waveEntity = world.spawn();
    final wave = FactoryWaveState(botQuota: 2);
    world.componentsOf<FactoryWaveState>().set(waveEntity, wave);
    final progressionEntity = world.spawn();
    final progression = FactoryUpgradeProgression(levels: {'surgeBonus': 1});
    world.componentsOf<FactoryUpgradeProgression>().set(
      progressionEntity,
      progression,
    );
    final stationEntity = world.spawn();
    final station = RobotAssemblyStation(
      robotKind: 'gearling',
      recipe: const {'gear': 1},
      inventory: {'gear': 1},
      assemblySeconds: 0.1,
      scrapPerBot: 10,
    );
    world.componentsOf<RobotAssemblyStation>().set(stationEntity, station);
    final surgeEntity = world.spawn();
    final surge = FactorySurgeDirector(
      intervalSeconds: 1,
      durationSeconds: 1,
      speedMultiplier: 2,
      scrapBonusPerBot: 5,
    );
    world.componentsOf<FactorySurgeDirector>().set(surgeEntity, surge);
    final transitions = <FactorySurgeEvent>[];
    world.events.on<FactorySurgeEvent>(transitions.add);
    const surgeSystem = FactorySurgeSystem();

    surgeSystem.update(world, 1);
    expect(surge.isSurging, isTrue);
    world.events.flush();
    const FactoryPartRoutingSystem().update(world, 0.5);
    expect(world.componentsOf<FactoryPart>().get(part)!.currentNodeId, 'end');
    const RobotAssemblySystem().update(world, 0.1);
    expect(wave.scrap, 20);
    expect(progression.scrapBalance, 20);

    surgeSystem.update(world, 1);
    expect(surge.isSurging, isFalse);
    world.events.flush();
    expect(transitions.map((event) => event.started), [true, false]);
    expect(world.componentsOf<FactoryTrackNode>().has(start), isTrue);
  });

  test('upgrades cost escalating scrap and apply only between waves', () {
    final world = _world();
    final progressionEntity = world.spawn();
    final progression = FactoryUpgradeProgression(scrapBalance: 500);
    world.componentsOf<FactoryUpgradeProgression>().set(
      progressionEntity,
      progression,
    );
    final waveEntity = world.spawn();
    final wave = FactoryWaveState(botQuota: 3, ended: true);
    world.componentsOf<FactoryWaveState>().set(waveEntity, wave);
    final stationNode = _node(world, 'station', FactoryNodeKind.station);
    final directorEntity = world.spawn();
    final director = FactoryGlitchDirector(
      eligibleNodeIds: const ['station'],
      cooldownSeconds: 0,
      glitchDurationSeconds: 8,
    );
    world.componentsOf<FactoryGlitchDirector>().set(directorEntity, director);
    final switchEntity = world.spawn();
    final routeSwitch = FactoryRouteSwitch(lockSeconds: 0.2);
    world.componentsOf<FactoryRouteSwitch>().set(switchEntity, routeSwitch);
    world.componentsOf<FactoryTrackNode>().set(
      switchEntity,
      FactoryTrackNode(
        nodeId: 'switch',
        kind: FactoryNodeKind.routeSwitch,
        outgoingNodeIds: const ['left', 'right'],
      ),
    );
    final surgeEntity = world.spawn();
    final surge = FactorySurgeDirector(scrapBonusPerBot: 5);
    world.componentsOf<FactorySurgeDirector>().set(surgeEntity, surge);

    expect(factoryUpgradeCost(FactoryUpgradeKind.glitchTolerance, 0), 30);
    expect(factoryUpgradeCost(FactoryUpgradeKind.glitchTolerance, 1), 60);
    expect(
      purchaseFactoryUpgrade(
        world,
        progressionEntity,
        FactoryUpgradeKind.glitchTolerance,
      ),
      isTrue,
    );
    expect(director.glitchDurationSeconds, 8);
    expect(
      purchaseFactoryUpgrade(
        world,
        progressionEntity,
        FactoryUpgradeKind.glitchTolerance,
      ),
      isTrue,
    );
    expect(director.glitchDurationSeconds, 8);
    expect(
      purchaseFactoryUpgrade(
        world,
        progressionEntity,
        FactoryUpgradeKind.switchSnapSpeed,
      ),
      isTrue,
    );
    expect(flipFactoryRouteSwitch(world, switchEntity), isTrue);
    expect(routeSwitch.lockRemainingSeconds, closeTo(0.16, 0.001));
    expect(
      purchaseFactoryUpgrade(
        world,
        progressionEntity,
        FactoryUpgradeKind.surgeBonus,
      ),
      isTrue,
    );
    expect(surge.scrapBonusPerBot, 5);

    wave.ended = false;
    const FactoryGlitchSystem().update(world, 0);
    final activeGlitch = world.componentsOf<FactoryGlitch>().get(stationNode);
    expect(activeGlitch, isNotNull);
    expect(activeGlitch!.remainingSeconds, closeTo(10.4, 0.001));

    wave.ended = false;
    final balanceBeforeBlockedPurchase = progression.scrapBalance;
    expect(
      purchaseFactoryUpgrade(
        world,
        progressionEntity,
        FactoryUpgradeKind.switchSnapSpeed,
      ),
      isFalse,
    );
    expect(progression.scrapBalance, balanceBeforeBlockedPurchase);
    wave.ended = true;
    routeSwitch.lockRemainingSeconds = 0;
    expect(
      purchaseFactoryUpgrade(
        world,
        progressionEntity,
        FactoryUpgradeKind.switchSnapSpeed,
      ),
      isTrue,
    );
    expect(flipFactoryRouteSwitch(world, switchEntity), isTrue);
    expect(routeSwitch.lockRemainingSeconds, closeTo(0.128, 0.001));
  });

  test('new components round-trip through registered world JSON', () {
    final world = _world();
    final entity = world.spawn();
    world.componentsOf<FactoryGlitch>().set(
      entity,
      FactoryGlitch(
        kind: FactoryGlitchKind.overheatedBot,
        remainingSeconds: 3,
        efficiencyDrainPerSecond: 1,
      ),
    );
    world.componentsOf<FactoryGlitchDirector>().set(
      entity,
      FactoryGlitchDirector(eligibleNodeIds: const ['station']),
    );
    world.componentsOf<FactorySurgeDirector>().set(
      entity,
      FactorySurgeDirector(remainingSeconds: 2),
    );
    world.componentsOf<FactoryUpgradeProgression>().set(
      entity,
      FactoryUpgradeProgression(scrapBalance: 14, levels: {'surgeBonus': 1}),
    );

    expect(world.checkPatch(world.toJson()), isEmpty);
    expect(
      world.toJson()['entities'].single['components'].keys,
      containsAll([
        'factoryGlitch',
        'factoryGlitchDirector',
        'factorySurgeDirector',
        'factoryUpgradeProgression',
      ]),
    );
  });
}
