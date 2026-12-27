import 'dart:ui' as ui;

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_flutter/zarvan_flutter.dart'
    as engine
    show Text, TextAlignment;
import 'package:flutter/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

World buildWorld() {
  final world = World(width: 100, height: 100);
  registerCoreComponents(world);
  registerFlutterComponents(world);
  return world;
}

Future<ui.Image> render(
  WidgetTester tester,
  World world,
  AtlasRegistry atlas,
) async {
  final key = UniqueKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 100,
          height: 100,
          child: RepaintBoundary(
            key: key,
            child: EngineView(
              world: world,
              atlasRegistry: atlas,
              camera: Camera(x: 50, y: 50),
            ),
          ),
        ),
      ),
    ),
  );
  return (await tester.runAsync(
    () => tester.renderObject<RenderRepaintBoundary>(find.byKey(key)).toImage(),
  ))!;
}

Future<Color> pixel(ui.Image image, int x, int y) async {
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final index = (y * image.width + x) * 4;
  return Color.fromARGB(
    bytes.getUint8(index + 3),
    bytes.getUint8(index),
    bytes.getUint8(index + 1),
    bytes.getUint8(index + 2),
  );
}

void main() {
  testWidgets('mirrored sprite batches reset between frames', (tester) async {
    final world = buildWorld();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 4, 8),
      Paint()..color = const Color(0xFFF44336),
    );
    canvas.drawRect(
      const Rect.fromLTWH(4, 0, 4, 8),
      Paint()..color = const Color(0xFF2196F3),
    );
    final picture = recorder.endRecording();
    final texture = (await tester.runAsync(() => picture.toImage(8, 8)))!;
    picture.dispose();
    final atlas = AtlasRegistry()
      ..register(
        'a',
        SpriteAtlas(texture, {'r': const Rect.fromLTWH(0, 0, 8, 8)}),
      );
    final id = world.spawn();
    final positions = world.componentsOf<Position>();
    positions.set(id, Position(50, 50));
    world.componentsOf<Sprite>().set(id, Sprite('a', 'r', scaleX: -1));
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 100,
            height: 100,
            child: RepaintBoundary(
              key: key,
              child: EngineView(
                world: world,
                atlasRegistry: atlas,
                camera: Camera(x: 50, y: 50),
              ),
            ),
          ),
        ),
      ),
    );
    Future<ui.Image> capture() async => (await tester.runAsync(
      () => (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(),
    ))!;
    final first = await capture();
    final background = (await tester.runAsync(() => pixel(first, 20, 50)))!;
    expect(
      await tester.runAsync(() => pixel(first, 48, 50)),
      isSameColorAs(const Color(0xFF2196F3)),
    );
    first.dispose();
    positions.get(id)!.x = 70;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    final second = await capture();
    expect(
      await tester.runAsync(() => pixel(second, 48, 50)),
      isSameColorAs(background),
    );
    expect(
      await tester.runAsync(() => pixel(second, 68, 50)),
      isSameColorAs(const Color(0xFF2196F3)),
    );
    second.dispose();
    await tester.pumpWidget(const SizedBox());
    texture.dispose();
    world.dispose();
  });

  testWidgets(
    'vertical parallax tiling covers the viewport beyond the first strip',
    (tester) async {
      final world = buildWorld();
      final recorder = ui.PictureRecorder();
      Canvas(
        recorder,
      ).drawRect(const Rect.fromLTWH(0, 0, 8, 8), Paint()..color = const Color(0xFFF44336));
      final picture = recorder.endRecording();
      final texture = await tester.runAsync(() => picture.toImage(8, 8));
      picture.dispose();
      final atlas = AtlasRegistry()
        ..register(
          'sky',
          SpriteAtlas(texture!, {'strip': const Rect.fromLTWH(0, 0, 8, 8)}),
        );
      final id = world.spawn();
      world.componentsOf<ParallaxLayer>().set(
        id,
        ParallaxLayer('sky', 'strip', tileX: true, tileY: true),
      );
      final image = await render(tester, world, atlas);
      final color = await tester.runAsync(() => pixel(image, 50, 90));
      // const Color(0xFFF44336) is a MaterialColor (a Color subtype); newer Flutter
      // Color equality is runtimeType-sensitive, so a plain Color built
      // from the same pixel never compares == to it even with identical
      // channels. isSameColorAs compares the actual channel values.
      expect(color, isSameColorAs(const Color(0xFFF44336)));
      image.dispose();
      await tester.pumpWidget(const SizedBox());
      texture.dispose();
    },
  );

  testWidgets(
    'untextured background and foreground tiles use their fallback color',
    (tester) async {
      final world = buildWorld();
      final id = world.spawn();
      world.componentsOf<TileMap>().set(
        id,
        TileMap(
          cols: 2,
          rows: 1,
          tileWidth: 50,
          tileHeight: 50,
          tiles: [0, 0],
          backgroundTiles: [1, 0],
          foregroundTiles: [0, 2],
        ),
      );
      final image = await render(tester, world, AtlasRegistry());
      expect(
        await tester.runAsync(() => pixel(image, 25, 25)),
        const Color(0xFF4A4A4A),
      );
      expect(
        await tester.runAsync(() => pixel(image, 75, 25)),
        const Color(0xFF4A4A4A),
      );
      expect(await tester.runAsync(() => pixel(image, 25, 75)), const Color(0xFF000000));
      image.dispose();
      // EngineView runs its own continuous Ticker -- leaving it mounted
      // into the next test (unlike the parallax test above, which
      // explicitly unmounts) lets that ticker keep firing and repainting
      // during the next test's own pumps, which was observed to perturb
      // the right-aligned-text test below when run after this one in the
      // same file (passed in isolation, failed in file order).
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('right-aligned text ends at its authored screen position', (
    tester,
  ) async {
    final world = buildWorld();
    final id = world.spawn();
    world.componentsOf<Position>().set(id, Position(70, 50));
    world.componentsOf<engine.Text>().set(
      id,
      engine.Text(
        'ABC',
        fontSize: 10,
        screenSpace: true,
        align: engine.TextAlignment.right,
      ),
    );
    final image = await render(tester, world, AtlasRegistry());
    final bytes = (await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    ))!;
    final litColumns = <int>{};
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        if (bytes.getUint8((y * image.width + x) * 4) > 20) litColumns.add(x);
      }
    }
    expect(litColumns, isNotEmpty);
    // Allow column 70 itself: the glyph's right edge is authored to end
    // exactly at x=70, so antialiasing can legitimately paint a faint
    // sliver onto that boundary pixel -- observed to flip between runs
    // (present or not) depending on sub-pixel rasterization, unrelated
    // to test order or any real positioning bug. A strict `< 70` here
    // was flaky; `<= 70` still catches the real failure mode this test
    // guards against (text overflowing well past its right edge).
    expect(litColumns.every((x) => x <= 70), isTrue);
    expect(litColumns.any((x) => x > 50), isTrue);
    image.dispose();
  });
}
