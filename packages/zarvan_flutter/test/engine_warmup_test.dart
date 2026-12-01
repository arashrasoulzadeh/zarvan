import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:flutter_test/flutter_test.dart';

World _world() {
  final world = World(width: 100, height: 100);
  registerCoreComponents(world);
  registerFlutterComponents(world);
  return world;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('neededShaders', () {
    test('a world with no lights or normal maps needs nothing', () {
      final world = _world();
      final e = world.spawn();
      world.componentsOf<Position>().set(e, Position(0, 0));
      world.componentsOf<Sprite>().set(e, Sprite('a', 'r'));
      expect(EngineWarmup.neededShaders(world), isEmpty);
    });

    test('a CPU light needs only the ambient lighting shader', () {
      final world = _world();
      world.componentsOf<Light2D>().set(world.spawn(), Light2D());
      expect(EngineWarmup.neededShaders(world), {'ambient'});
    });

    test('a shadow-casting GPU light adds the shadow shader', () {
      final world = _world();
      world.componentsOf<Light2D>().set(
        world.spawn(),
        Light2D(useGpuShadows: true, castsShadows: true),
      );
      expect(EngineWarmup.neededShaders(world), {'ambient', 'gpuShadow'});
    });

    test('a normal-mapped sprite needs the normal map shaders', () {
      final world = _world();
      world.componentsOf<Sprite>().set(
        world.spawn(),
        Sprite('a', 'r')..normalAtlasId = 'n',
      );
      expect(EngineWarmup.neededShaders(world), {'normalMap'});
    });
  });

  group('blur', () {
    test('warmBlur adds a blur step; without it there is none', () async {
      final labels = <String>[];
      await EngineWarmup.run(_world(), report: (f, l) => labels.add(l));
      expect(labels, isNot(contains('Warming up blur')));
      labels.clear();
      await EngineWarmup.run(
        _world(),
        report: (f, l) => labels.add(l),
        warmBlur: true,
      );
      expect(labels, contains('Warming up blur'));
      expect(labels.last, 'Warming up');
    });
  });

  group('post-processing', () {
    test('warmPostFx adds a post-fx step; without it there is none', () async {
      final labels = <String>[];
      await EngineWarmup.run(_world(), report: (f, l) => labels.add(l));
      expect(labels, isNot(contains('Warming up effects')));
      labels.clear();
      await EngineWarmup.run(
        _world(),
        report: (f, l) => labels.add(l),
        warmPostFx: true,
      ).timeout(const Duration(seconds: 10));
      expect(labels, contains('Warming up effects'));
      expect(labels.last, 'Warming up');
    });
  });

  group('shader effects', () {
    test('each distinct effect kind in the world is warmed, once', () {
      final world = _world();
      final effects = world.componentsOf<ShaderEffect>();
      effects.set(
        world.spawn(),
        ShaderEffect(kind: ShaderEffect.portal, width: 1, height: 1),
      );
      effects.set(
        world.spawn(),
        ShaderEffect(kind: ShaderEffect.portal, width: 1, height: 1),
      );
      effects.set(
        world.spawn(),
        ShaderEffect(kind: ShaderEffect.ink, width: 1, height: 1),
      );
      expect(EngineWarmup.neededShaders(world), {
        'effect:portal',
        'effect:ink',
      });
    });

    test('a game-owned shader asset is included in warmup', () {
      final world = _world();
      world.componentsOf<ShaderEffect>().set(
        world.spawn(),
        ShaderEffect(
          shaderAsset: 'shaders/quiz_home.frag',
          width: 1,
          height: 1,
        ),
      );
      expect(EngineWarmup.neededShaders(world), {
        'effect-asset:shaders/quiz_home.frag',
      });
      expect(
        EffectShader.forAsset('shaders/quiz_home.frag'),
        same(EffectShader.forAsset('shaders/quiz_home.frag')),
      );
    });

    test('an unknown kind draws nothing, so nothing is warmed', () {
      final world = _world();
      world.componentsOf<ShaderEffect>().set(
        world.spawn(),
        ShaderEffect(kind: 'nonsense', width: 1, height: 1),
      );
      expect(EngineWarmup.neededShaders(world), isEmpty);
    });

    test('forAnyKind covers every kind the renderer draws', () {
      for (final kind in [
        ShaderEffect.portal,
        ShaderEffect.orb,
        ShaderEffect.glow,
        ShaderEffect.shine,
        ShaderEffect.aurora,
        ShaderEffect.ornate,
        ShaderEffect.veil,
        ShaderEffect.ink,
        ShaderEffect.kashi,
        ShaderEffect.curtain,
        ShaderEffect.portrait,
        ShaderEffect.seal,
        ShaderEffect.dust,
        ShaderEffect.mark,
        ShaderEffect.disc,
        ShaderEffect.emblem,
        ShaderEffect.cartouche,
        ShaderEffect.cloud,
        ShaderEffect.blossom,
        ShaderEffect.lapis,
      ]) {
        expect(EffectShader.forAnyKind(kind), isNotNull, reason: kind);
      }
      expect(EffectShader.forAnyKind('nonsense'), isNull);
    });
  });

  testWidgets('run reports only for needed shaders and never throws', (
    tester,
  ) async {
    final empty = _world();
    final seen = <String>[];
    await tester.runAsync(
      () => EngineWarmup.run(empty, report: (f, l) => seen.add(l)),
    );
    expect(seen, ['Warming up']); // nothing to warm: just the final report

    final lit = _world();
    lit.componentsOf<Light2D>().set(lit.spawn(), Light2D());
    final litSeen = <String>[];
    await tester.runAsync(
      () => EngineWarmup.run(lit, report: (f, l) => litSeen.add(l)),
    );
    expect(litSeen.first, 'Warming up lighting');
    expect(litSeen.last, 'Warming up');
  });
}
