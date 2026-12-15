import 'package:flutter/material.dart' hide Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  Future<void> mount(WidgetTester tester, _RecordingWorld world) async {
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    registerRenderingComponents(world);
    await tester.pumpWidget(
      MaterialApp(
        home: EngineView(
          world: world,
          atlasRegistry: AtlasRegistry(),
          camera: Camera(),
          fixedTimestepSeconds: 0.02,
        ),
      ),
    );
    // Establish the ticker baseline without reaching one fixed step.
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(world.tick, 0);
  }

  Map<EntityId, Position> previousPositions(WidgetTester tester) {
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(EngineView),
        matching: find.byWidgetPredicate(
          (widget) => widget is CustomPaint && widget.painter != null,
        ),
      ),
    );
    // The painter is private; inspect its existing snapshot rather than
    // introducing a public testing API in the engine.
    final dynamic painter = paint.painter;
    // ignore: avoid_dynamic_calls
    return painter.previousPositions as Map<EntityId, Position>;
  }

  for (final (label, elapsed, steps) in [
    ('single step', 25, 1),
    ('ordinary catch-up', 65, 3),
    ('capped catch-up', 200, 5),
  ]) {
    testWidgets('captures only the final pre-step state: $label', (tester) async {
      final world = _RecordingWorld();
      await mount(tester, world);
      final entity = world.spawn();
      final position = Position(10, 20);
      world.componentsOf<Position>().set(entity, position);
      world.movingPosition = position;
      world.positionLookups = 0;

      await tester.pump(Duration(milliseconds: elapsed));

      expect(world.tick, steps);
      expect(world.lookupsAtStep, [for (var i = 1; i < steps; i++) 0, 1]);
      expect(position.x, 10 + steps);
      expect(position.y, 20 + steps * 2);
      final previous = previousPositions(tester)[entity]!;
      expect(previous.x, 10 + steps - 1);
      expect(previous.y, 20 + (steps - 1) * 2);
      expect(identical(previous, position), isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      world.dispose();
    });
  }

  testWidgets('no fixed step preserves the previous snapshot', (tester) async {
    final world = _RecordingWorld();
    await mount(tester, world);
    final entity = world.spawn();
    world.componentsOf<Position>().set(entity, Position(10, 20));
    await tester.pump(const Duration(milliseconds: 25));
    expect(world.tick, 1);
    final previous = previousPositions(tester);

    await tester.pump(const Duration(milliseconds: 1));
    expect(world.tick, 1);
    expect(identical(previousPositions(tester), previous), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    world.dispose();
  });

  testWidgets('empty fixed-step snapshots reuse the empty map', (tester) async {
    final world = _RecordingWorld();
    await mount(tester, world);
    await tester.pump(const Duration(milliseconds: 25));
    expect(world.tick, 1);
    final previous = previousPositions(tester);
    expect(previous, isEmpty);

    await tester.pump(const Duration(milliseconds: 20));
    expect(world.tick, 2);
    expect(identical(previousPositions(tester), previous), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    world.dispose();
  });
}

class _RecordingWorld extends World {
  _RecordingWorld() : super(width: 400, height: 300);

  int positionLookups = 0;
  final lookupsAtStep = <int>[];
  Position? movingPosition;

  @override
  ComponentStore<T> componentsOf<T>() {
    if (T == Position) positionLookups++;
    return super.componentsOf<T>();
  }

  @override
  void step(double dt) {
    lookupsAtStep.add(positionLookups);
    positionLookups = 0;
    super.step(dt);
    final position = movingPosition;
    if (position != null) {
      position.x += 1;
      position.y += 2;
    }
  }
}
