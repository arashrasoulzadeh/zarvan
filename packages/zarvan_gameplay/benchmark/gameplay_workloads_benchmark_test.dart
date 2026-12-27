import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/benchmark.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_gameplay/factory_puzzle.dart';
import 'package:zarvan_gameplay/idle_logic.dart';
import 'package:zarvan_gameplay/platformer.dart';
import 'package:zarvan_gameplay/strategy.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

/// P0-D Real-World Headless Simulation Workloads across all 6 ZARVAN genres:
/// 1. Platformer (tilemap + gravity + tile collision + AI + animation + combat)
/// 2. Top-down action (movement + spatial collision + raycasts)
/// 3. Real-time strategy (32x32 grid + flow fields + fog + AI + orders)
/// 4. Idle game (1,000 generators + income recompute + 30d offline catch-up)
/// 5. Factory simulation (conveyor network + spawners + routing + assembly)
/// 6. Large agent-controlled simulation (AISystem + BehaviorRegistry + JSON export)

class _SetVelAction implements Action {
  final EntityId entity;
  final double vx;
  final double vy;
  const _SetVelAction(this.entity, this.vx, this.vy);

  @override
  void apply(World world) {
    final vel = world.componentsOf<Velocity>().get(entity);
    if (vel != null) {
      vel.x = vx;
      vel.y = vy;
    }
  }
}

class _AgentWanderBehavior extends Behavior {
  @override
  Action decide(WorldView view, EntityId self) {
    final pos = view.component<Position>(self);
    if (pos == null) return const NoOpAction();
    final vx = math.cos(pos.x * 0.01 + self) * 60.0;
    final vy = math.sin(pos.y * 0.01 + self) * 60.0;
    return _SetVelAction(self, vx, vy);
  }
}

BenchmarkEnvironment _env() {
  String cpu = 'unknown';
  int mem = 0;
  String? commit;
  if (Platform.isMacOS) {
    cpu = _run('sysctl', ['-n', 'machdep.cpu.brand_string']) ?? cpu;
    mem = int.tryParse(_run('sysctl', ['-n', 'hw.memsize']) ?? '') ?? 0;
  }
  commit = _run('git', ['rev-parse', '--short', 'HEAD']);
  return BenchmarkEnvironment(
    platform: Platform.operatingSystem,
    osVersion: Platform.operatingSystemVersion,
    cpuModel: cpu,
    cpuCores: Platform.numberOfProcessors,
    memoryBytes: mem,
    dartVersion: Platform.version.split(' ').first,
    compilationMode: 'flutter_test_jit',
    rendererBackend: 'headless',
    gitCommit: commit,
    timestampUtc: DateTime.now().toUtc().toIso8601String(),
  );
}

String? _run(String exe, List<String> args) {
  try {
    final r = Process.runSync(exe, args);
    if (r.exitCode == 0) {
      final s = (r.stdout as String).trim();
      if (s.isNotEmpty) return s;
    }
  } catch (_) {}
  return null;
}

void main() {
  final isSmoke = Platform.environment['ZARVAN_BENCH_MODE'] == 'smoke';
  final jsonOut = Platform.environment['ZARVAN_BENCH_JSON_OUT'];
  const seed = 42;
  final results = <BenchmarkCaseResult>[];

  tearDownAll(() {
    if (results.isEmpty) return;
    final report = BenchmarkReport(
      suite: 'gameplay',
      mode: isSmoke ? 'smoke' : 'full',
      environment: _env(),
      results: results,
    );
    if (jsonOut != null && jsonOut.isNotEmpty) {
      final f = File(jsonOut)..parent.createSync(recursive: true);
      f.writeAsStringSync('${report.toPrettyJson()}\n');
    }
    // ignore: avoid_print
    print(report.toMarkdown());
  });

  // 1. Platformer workload
  for (final enemies in isSmoke ? const [100] : const [100, 500]) {
    test('platformer full pipeline ($enemies enemies)', () {
      late World w;
      final res = runBenchmarkCase(
        id: 'gameplay.platformer.enemies$enemies',
        suite: 'gameplay',
        name: 'Platformer full pipeline (250x20 map, $enemies enemies)',
        entityCount: enemies + 2,
        seed: seed,
        warmupIterations: isSmoke ? 3 : 8,
        measuredIterations: isSmoke ? 8 : 25,
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        rssBytesProvider: () => ProcessInfo.currentRss,
        setup: () {
          w = World(width: 4000, height: 320, seed: seed);
          registerCoreComponents(w);
          registerPhysicsComponents(w);
          registerFlutterComponents(w);
          registerPlatformerComponents(w);

          final tiles = List<int>.filled(250 * 20, 0);
          for (var c = 0; c < 250; c++) {
            tiles[18 * 250 + c] = 1;
            tiles[19 * 250 + c] = 1;
          }
          final mapEntity = w.spawn();
          w.setComponent(mapEntity, Position(0, 0));
          w.setComponent(
            mapEntity,
            TileMap(
              cols: 250,
              rows: 20,
              tileWidth: 16,
              tileHeight: 16,
              tiles: tiles,
              solidTileIds: const {1},
            ),
          );

          final player = spawnPlayer(
            w,
            x: 64,
            y: 240,
            input: InputState(),
            maxHealth: 100,
          );
          final behaviors = BehaviorRegistry()
            ..register('patrol', PatrolBehavior(minX: 16, maxX: 3900, speed: 45));
          installPlatformerSystems(w, player: player, behaviors: behaviors);

          for (var i = 0; i < enemies; i++) {
            spawnEnemy(
              w,
              x: 48.0 + (i * 19.0) % 3800,
              y: 240,
              behaviorId: 'patrol',
              maxHealth: 20,
            );
          }
        },
        body: () => w.step(1 / 60),
        teardown: () => w.dispose(),
      );
      results.add(res);
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }

  // 2. Top-down action workload
  for (final n in isSmoke ? const [1000] : const [1000, 5000]) {
    test('top-down action (n=$n)', () {
      late World w;
      final res = runBenchmarkCase(
        id: 'gameplay.topdown.n$n',
        suite: 'gameplay',
        name: 'Top-down action (movement + collision + 10 raycasts, n=$n)',
        entityCount: n,
        seed: seed,
        warmupIterations: isSmoke ? 3 : 8,
        measuredIterations: isSmoke ? 8 : 20,
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () {
          final cols = math.sqrt(n).ceil();
          final span = cols * 22.0 + 64.0;
          w = World(width: span, height: span, seed: seed);
          registerCoreComponents(w);
          registerPhysicsComponents(w);
          w.addSystem(MovementSystem());
          w.addSystem(CollisionSystem());
          final pos = w.componentsOf<Position>();
          final vel = w.componentsOf<Velocity>();
          final col = w.componentsOf<Collider>();
          final rng = WorldRandom(seed);
          for (var i = 0; i < n; i++) {
            final e = w.spawn();
            pos.set(e, Position(32.0 + (i % cols) * 22.0, 32.0 + (i ~/ cols) * 22.0));
            vel.set(e, Velocity((rng.nextDouble() - 0.5) * 90, (rng.nextDouble() - 0.5) * 90));
            col.set(e, Collider(6.0));
          }
        },
        body: () {
          w.step(1 / 60);
          for (var r = 0; r < 10; r++) {
            final a = r * (math.pi * 2 / 10);
            raycastEntities(
              w,
              fromX: w.width / 2,
              fromY: w.height / 2,
              toX: w.width / 2 + math.cos(a) * 300,
              toY: w.height / 2 + math.sin(a) * 300,
            );
          }
        },
        teardown: () => w.dispose(),
      );
      results.add(res);
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }

  // 3. Real-Time Strategy workload
  for (final units in isSmoke ? const [40] : const [40, 160]) {
    test('RTS simulation ($units units)', () {
      late World w;
      final res = runBenchmarkCase(
        id: 'gameplay.strategy_rts.units$units',
        suite: 'gameplay',
        name: 'RTS simulation (32x32 grid, $units units, fog + AI)',
        entityCount: units,
        seed: seed,
        warmupIterations: isSmoke ? 2 : 5,
        measuredIterations: isSmoke ? 6 : 15,
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () {
          w = World(width: 32 * 32.0, height: 32 * 32.0, seed: seed);
          registerCoreComponents(w);
          registerPhysicsComponents(w);
          registerFlutterComponents(w);
          final nav = GridNavigator(
            cols: 32,
            rows: 32,
            terrainCost: (c, r) => 1,
          );
          installRealtimeStrategySystems(
            w,
            navigator: nav,
            cellSize: 32,
            aiTeams: {'blue': AggressiveAI(), 'red': AggressiveAI()},
            aiInterval: 0.25,
            fog: true,
          );
          for (var i = 0; i < units; i++) {
            final team = i.isEven ? 'blue' : 'red';
            final col = team == 'blue' ? (i % 8) : 24 + (i % 8);
            final row = (i ~/ 8) % 32;
            spawnStrategyUnit(
              w,
              team: team,
              col: col,
              row: row,
              cellSize: 32,
              maxHp: 50,
              attack: 8,
              visionRange: 5,
              realtime: RealtimeStats(speed: 3.0, attackInterval: 0.8),
            );
          }
        },
        body: () => w.step(1 / 20),
        teardown: () => w.dispose(),
      );
      results.add(res);
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }

  // 4. Idle game workload
  test('idle economy (1,000 generators)', () {
    const genCount = 1000;
    late World w;
    late BigTreasury wallet;
    final res = runBenchmarkCase(
      id: 'gameplay.idle.1000_generators',
      suite: 'gameplay',
      name: 'Idle economy (1,000 generators income + 30d offline catch-up)',
      entityCount: genCount,
      seed: seed,
      warmupIterations: 3,
      measuredIterations: isSmoke ? 8 : 20,
      opsPerSample: genCount,
      unit: 'ms/cycle',
      evaluateFrameBudget: true,
      setup: () {
        w = World(width: 100, height: 100, seed: seed);
        registerCoreComponents(w);
        registerIdleComponents(w);
        wallet = BigTreasury(amounts: {'coins': BigNumber.parse('1e30')});
        w.componentsOf<BigTreasury>().set(w.spawn(), wallet);
        w.componentsOf<IdleModifiers>().set(w.spawn(), IdleModifiers());
        w.componentsOf<IdleStats>().set(w.spawn(), IdleStats());
        final genStore = w.componentsOf<Generator>();
        for (var i = 0; i < genCount; i++) {
          genStore.set(
            w.spawn(),
            Generator(
              id: 'g$i',
              owned: 10 + (i % 50),
              cost: GeometricCost(
                base: BigNumber.parse('${10 * (i + 1)}'),
                growth: 1.15,
              ),
              output: {'coins': BigNumber.parse('${1 + i * 0.5}')},
              milestones: [Milestone(25, BigNumber.parse('2'))],
            ),
          );
        }
      },
      body: () {
        recomputeIncome(w, wallet);
        final t0 = DateTime.utc(2026);
        OfflineProgress.catchUp(
          wallet,
          lastActiveAt: t0,
          now: t0.add(const Duration(days: 30)),
          config: const OfflineConfig(cap: Duration(days: 365)),
        );
        formatBigNumber(wallet.amounts['coins'] ?? BigNumber.zero);
      },
      teardown: () => w.dispose(),
    );
    results.add(res);
    expect(res.stats.medianMs, greaterThanOrEqualTo(0));
  });

  // 5. Factory simulation workload
  for (final parts in isSmoke ? const [200] : const [200, 1000]) {
    test('factory simulation ($parts parts)', () {
      late World w;
      final res = runBenchmarkCase(
        id: 'gameplay.factory.parts$parts',
        suite: 'gameplay',
        name: 'Factory simulation (60 nodes, $parts active parts)',
        entityCount: parts + 60,
        seed: seed,
        warmupIterations: isSmoke ? 3 : 8,
        measuredIterations: isSmoke ? 8 : 25,
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () {
          w = World(width: 2000, height: 1000, seed: seed);
          registerCoreComponents(w);
          registerFactoryPuzzleComponents(w);
          w.addSystem(FactorySwitchSystem());
          w.addSystem(FactoryGlitchSystem());
          w.addSystem(FactorySurgeSystem());
          w.addSystem(FactoryPartSpawnerSystem());
          w.addSystem(FactoryPartRoutingSystem());
          w.addSystem(RobotAssemblySystem());

          for (var i = 0; i < 60; i++) {
            final e = w.spawn();
            w.setComponent(e, Position(i * 32.0, 200));
            w.setComponent(
              e,
              FactoryTrackNode(
                nodeId: 'n$i',
                kind: FactoryNodeKind.belt,
                outgoingNodeIds: ['n${(i + 1) % 60}'],
              ),
            );
          }
          for (var i = 0; i < parts; i++) {
            final p = w.spawn();
            w.setComponent(p, Position((i % 60) * 32.0, 200));
            w.setComponent(
              p,
              FactoryPart(
                partKind: i.isEven ? 'chassis' : 'core',
                currentNodeId: 'n${i % 60}',
                selectedNextNodeId: 'n${(i + 1) % 60}',
                edgeProgressSeconds: (i % 10) / 20.0,
                speedMultiplier: 1.5,
              ),
            );
          }
        },
        body: () => w.step(1 / 60),
        teardown: () => w.dispose(),
      );
      results.add(res);
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }

  // 6. Large agent-controlled simulation
  for (final agents in isSmoke ? const [500] : const [500, 2000]) {
    test('agent-controlled simulation ($agents agents)', () {
      late World w;
      var stepIndex = 0;
      var lastJsonBytes = 0;
      final res = runBenchmarkCase(
        id: 'gameplay.agent_sim.agents$agents',
        suite: 'gameplay',
        name: 'Agent-controlled sim ($agents AI agents + Movement + JSON/10 ticks)',
        entityCount: agents,
        seed: seed,
        warmupIterations: isSmoke ? 3 : 8,
        measuredIterations: isSmoke ? 10 : 20,
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () {
          w = World(width: 4000, height: 4000, seed: seed);
          registerCoreComponents(w);
          registerPhysicsComponents(w);
          final behaviors = BehaviorRegistry()
            ..register('wander', _AgentWanderBehavior());
          w.addSystem(AISystem(behaviors));
          w.addSystem(MovementSystem());
          final pos = w.componentsOf<Position>();
          final vel = w.componentsOf<Velocity>();
          final ai = w.componentsOf<AIState>();
          final rng = WorldRandom(seed);
          for (var i = 0; i < agents; i++) {
            final e = w.spawn();
            pos.set(e, Position(rng.nextDouble() * 4000, rng.nextDouble() * 4000));
            vel.set(e, Velocity(0, 0));
            ai.set(e, AIState('wander'));
          }
        },
        body: () {
          w.step(1 / 60);
          stepIndex++;
          if (stepIndex % 10 == 0) {
            lastJsonBytes = jsonEncode(w.toJson()).length;
          }
        },
        teardown: () => w.dispose(),
        extraMetricsProvider: () => {'lastJsonBytes': lastJsonBytes},
      );
      results.add(res);
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });

    test('agent-controlled simulation delta export ($agents agents)', () {
      late World w;
      late WorldDeltaExporter exporter;
      late List<EntityId> dirtyIds;
      var stepIndex = 0;
      var lastJsonBytes = 0;
      final res = runBenchmarkCase(
        id: 'gameplay.agent_sim_delta.n$agents',
        suite: 'gameplay',
        name:
            'Agent-controlled sim ($agents AI agents + Movement + DeltaJSON/10 ticks)',
        entityCount: agents,
        seed: seed,
        warmupIterations: 5,
        measuredIterations: isSmoke ? 12 : 30,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () {
          w = World(width: 4000, height: 4000, seed: seed);
          registerCoreComponents(w);
          registerPhysicsComponents(w);
          final behaviors = BehaviorRegistry()
            ..register('wander', _AgentWanderBehavior());
          w.addSystem(AISystem(behaviors));
          w.addSystem(MovementSystem());
          final pos = w.componentsOf<Position>();
          final vel = w.componentsOf<Velocity>();
          final ai = w.componentsOf<AIState>();
          final rng = WorldRandom(seed);
          for (var i = 0; i < agents; i++) {
            final e = w.spawn();
            pos.set(e, Position(rng.nextDouble() * 4000, rng.nextDouble() * 4000));
            vel.set(e, Velocity(0, 0));
            ai.set(e, AIState('wander'));
          }
          exporter = WorldDeltaExporter();
          exporter.export(w); // baseline snapshot
          // Movement updates every agent, so every ID must be exported.
          dirtyIds = w.entities.all.toList();
        },
        body: () {
          w.step(1 / 60);
          stepIndex++;
          if (stepIndex % 10 == 0) {
            lastJsonBytes = jsonEncode(
              exporter.export(
                w,
                dirtyEntities: dirtyIds,
                compareValues: false,
              ),
            ).length;
          }
        },
        teardown: () => w.dispose(),
        extraMetricsProvider: () => {'lastJsonBytes': lastJsonBytes},
      );
      results.add(res);
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }
}
