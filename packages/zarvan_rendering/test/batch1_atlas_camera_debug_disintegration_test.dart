import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Action, Text, Velocity;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

Future<ui.Image> _makeSolidImage(int w, int h, ui.Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = color,
  );
  final picture = recorder.endRecording();
  final img = await picture.toImage(w, h);
  picture.dispose();
  return img;
}

Future<Uint8List> _makePngBytes(int w, int h, ui.Color color) async {
  final img = await _makeSolidImage(w, h, color);
  final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
  img.dispose();
  return bytes.buffer.asUint8List();
}

class _MemoryBundle extends CachingAssetBundle {
  _MemoryBundle({this.strings = const {}, this.binaries = const {}});
  final Map<String, String> strings;
  final Map<String, Uint8List> binaries;

  @override
  Future<ByteData> load(String key) async {
    final data = binaries[key];
    if (data != null) return ByteData.sublistView(data);
    final str = strings[key];
    if (str != null) {
      return ByteData.sublistView(Uint8List.fromList(utf8.encode(str)));
    }
    throw FlutterError('Missing asset: $key');
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final s = strings[key];
    if (s == null) throw FlutterError('Missing string asset: $key');
    return s;
  }
}

class _FakeInputSource implements RenderingInputSource {
  @override
  final Set<String> pressedActions = {};

  final Map<String, String> aliases = {'jump': 'Jump'};

  @override
  String labelFor(String action) => aliases[action] ?? action;

  @override
  void press(String action) => pressedActions.add(action);

  @override
  void release(String action) => pressedActions.remove(action);

  @override
  bool isPressed(String action) => pressedActions.contains(action);

  @override
  bool justPressed(String action) => false;

  @override
  bool justReleased(String action) => false;

  @override
  void clearEdges() {}

  @override
  void clearAll() => pressedActions.clear();

  @override
  void registerAlias(String action, String label) => aliases[action] = label;

  @override
  void setAxis(String name, double value) {}

  @override
  double axis(String name) => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SpriteAtlas & AtlasRegistry & SpriteAtlasCatalog', () {
    test('fromManifest, fromStrip, fromFullImage and regionFor', () async {
      final img = await _makeSolidImage(64, 32, const ui.Color(0xFFFF0000));
      final atlas = SpriteAtlas.fromManifest(img, {
        'width': 32,
        'height': 16,
        'regions': {
          'hero': {'x': 0, 'y': 0, 'w': 16, 'h': 16},
        },
      });
      expect(atlas.regionFor('hero'), const ui.Rect.fromLTWH(0, 0, 32, 32));
      expect(() => atlas.regionFor('missing'), throwsArgumentError);

      final strip = SpriteAtlas.fromStrip(img, cell: 16, frames: 3, gap: 2);
      expect(strip.regionFor('0'), const ui.Rect.fromLTWH(2, 0, 16, 16));
      expect(strip.regionFor('2'), const ui.Rect.fromLTWH(38, 0, 16, 16));

      final full = SpriteAtlas.fromFullImage(img, region: 'bg');
      expect(full.regionFor('bg'), const ui.Rect.fromLTWH(0, 0, 64, 32));
      img.dispose();
    });

    test('loadFromAssets, loadStripFromAssets, loadFullImageFromAssets', () async {
      final png = await _makePngBytes(32, 32, const ui.Color(0xFF00FF00));
      final bundle = _MemoryBundle(
        strings: {
          'sheet.json': jsonEncode({
            'width': 32,
            'height': 32,
            'regions': {
              'a': {'x': 0, 'y': 0, 'w': 16, 'h': 16},
            },
          }),
          'nodims.json': jsonEncode({
            'regions': {
              'a': {'x': 0, 'y': 0, 'w': 16, 'h': 16},
            },
          }),
        },
        binaries: {'sheet.png': png},
      );

      final atlas = await SpriteAtlas.loadFromAssets(
        imageAssetPath: 'sheet.png',
        manifestAssetPath: 'sheet.json',
        targetPixelSize: const ui.Size(16, 16),
        bundle: bundle,
      );
      expect(atlas.image.width, 16);
      expect(atlas.regionFor('a'), const ui.Rect.fromLTWH(0, 0, 8, 8));
      atlas.image.dispose();

      await expectLater(
        SpriteAtlas.loadFromAssets(
          imageAssetPath: 'sheet.png',
          manifestAssetPath: 'sheet.json',
          targetPixelSize: const ui.Size(0, 10),
          bundle: bundle,
        ),
        throwsArgumentError,
      );

      await expectLater(
        SpriteAtlas.loadFromAssets(
          imageAssetPath: 'sheet.png',
          manifestAssetPath: 'nodims.json',
          targetPixelSize: const ui.Size(16, 16),
          bundle: bundle,
        ),
        throwsArgumentError,
      );

      final strip = await SpriteAtlas.loadStripFromAssets(
        imageAssetPath: 'sheet.png',
        cell: 8,
        frames: 2,
        bundle: bundle,
      );
      expect(strip.regions.length, 2);
      strip.image.dispose();

      final full = await SpriteAtlas.loadFullImageFromAssets(
        'sheet.png',
        targetPixelSize: const ui.Size(16, 16),
        bundle: bundle,
      );
      expect(full.regionFor('full').width, 16);
      full.image.dispose();
    });

    test('AtlasRegistry register, resolve, concurrent load, image card, unregister', () async {
      final registry = AtlasRegistry();
      expect(registry.has('x'), isFalse);
      expect(registry.tryResolve('x'), isNull);
      expect(() => registry.resolve('x'), throwsArgumentError);
      expect(registry.unregister('x'), isFalse);

      final png = await _makePngBytes(16, 16, const ui.Color(0xFF0000FF));
      final bundle = _MemoryBundle(
        strings: {
          'm.json': jsonEncode({
            'width': 16,
            'height': 16,
            'regions': {
              'r': {'x': 0, 'y': 0, 'w': 16, 'h': 16},
            },
          }),
        },
        binaries: {'i.png': png},
      );

      final f1 = registry.loadFromAssets(
        'sheet',
        imageAssetPath: 'i.png',
        manifestAssetPath: 'm.json',
        bundle: bundle,
      );
      final f2 = registry.loadFromAssets(
        'sheet',
        imageAssetPath: 'i.png',
        manifestAssetPath: 'm.json',
        bundle: bundle,
      );
      final (a1, a2) = (await f1, await f2);
      expect(identical(a1, a2), isTrue);
      expect(registry.has('sheet'), isTrue);
      expect(registry.resolve('sheet'), same(a1));

      // cached fast path
      final a3 = await registry.loadFromAssets(
        'sheet',
        imageAssetPath: 'i.png',
        manifestAssetPath: 'm.json',
        bundle: bundle,
      );
      expect(identical(a1, a3), isTrue);

      final src = await _makeSolidImage(16, 16, const ui.Color(0xFF123456));
      final card = await registry.loadImageCardArtwork(
        'card',
        source: src,
        size: const ui.Size(24, 24),
      );
      expect(card.image.width, 24);
      src.dispose();

      expect(registry.unregister('card'), isTrue);
      expect(registry.unregister('sheet'), isTrue);
      expect(registry.has('sheet'), isFalse);
    });

    test('SpriteAtlasCatalog loads groups, resolves regions, unloads cleanly', () async {
      final png = await _makePngBytes(32, 32, const ui.Color(0xFFABCDEF));
      final bundle = _MemoryBundle(
        strings: {
          'bad.json': jsonEncode({'version': 99, 'groups': {}}),
          'cat.json': jsonEncode({
            'version': 2,
            'groups': {
              'ui': {
                'source': 'assets/ui',
                'members': ['btn', 'icon'],
                'tiers': {
                  '1': {'image': 'ui_1.png', 'manifest': 'ui_1.json'},
                  '2': {'image': 'ui_2.png', 'manifest': 'ui_2.json'},
                },
              },
              'world': {
                'source': 'assets/world',
                'tiers': {
                  '1': {'image': 'ui_1.png', 'manifest': 'ui_1.json'},
                },
              },
              'empty': {
                'source': 'assets/empty',
                'tiers': {},
              },
            },
          }),
          'ui_1.json': jsonEncode({
            'width': 32,
            'height': 32,
            'regions': {
              'btn': {'x': 0, 'y': 0, 'w': 16, 'h': 16},
            },
          }),
          'ui_2.json': jsonEncode({
            'width': 32,
            'height': 32,
            'regions': {
              'btn': {'x': 0, 'y': 0, 'w': 32, 'h': 32},
            },
          }),
        },
        binaries: {'ui_1.png': png, 'ui_2.png': png},
      );

      final registry = AtlasRegistry();
      await expectLater(
        SpriteAtlasCatalog.loadFromAssets(
          catalogAssetPath: 'bad.json',
          registry: registry,
          bundle: bundle,
        ),
        throwsFormatException,
      );

      final catalog = await SpriteAtlasCatalog.loadFromAssets(
        catalogAssetPath: 'cat.json',
        registry: registry,
        bundle: bundle,
      );
      expect(catalog.groups, containsAll(['ui', 'world', 'empty']));
      expect(catalog.groupForAsset('assets/ui/btn.png'), 'ui');
      expect(catalog.groupForAsset('assets/ui/other.png'), isNull);
      expect(catalog.groupForAsset('assets/world/tree.png'), 'world');
      expect(catalog.groupForAsset('assets/nope/x.png'), isNull);

      expect(catalog.regionNameForAsset('ui', 'assets/ui/btn.png'), 'btn');
      expect(catalog.regionNameForAsset('world', 'assets/world/raw'), 'raw');
      expect(
        () => catalog.regionNameForAsset('missing', 'assets/ui/btn.png'),
        throwsArgumentError,
      );
      expect(
        () => catalog.regionNameForAsset('ui', 'assets/world/btn.png'),
        throwsArgumentError,
      );

      await expectLater(catalog.loadGroup('missing'), throwsArgumentError);
      await expectLater(
        catalog.loadGroup('ui', scale: 0),
        throwsArgumentError,
      );
      await expectLater(catalog.loadGroup('empty'), throwsFormatException);

      await catalog.loadGroup('ui', scale: 1.5);
      await catalog.loadGroup('ui', scale: 2);
      expect(
        catalog.regionForAsset('ui', 'assets/ui/btn.png'),
        const ui.Rect.fromLTWH(0, 0, 16, 16),
      );
      expect(catalog.unloadGroup('missing'), isFalse);
      expect(catalog.unloadGroup('ui'), isTrue); // decrements ref count
      expect(registry.has('packed-group:ui'), isTrue);
      expect(catalog.unloadGroup('ui'), isTrue); // disposes
      expect(registry.has('packed-group:ui'), isFalse);

      await catalog.loadGroup('world', scale: 0.5);
      catalog.unloadAll();
      expect(registry.has('packed-group:world'), isFalse);
    });
  });

  group('Camera', () {
    test('follow, followSmooth, clampTo, visibleWorldBounds, transforms & rotation', () {
      final cam = Camera(x: 0, y: 0, zoom: 2, random: Random(42));
      const vp = Size(400, 200);

      cam.follow(10, 20, viewportSize: vp, worldWidth: 1000, worldHeight: 1000);
      expect(cam.x, 100); // clamped to halfW=100
      expect(cam.y, 50); // clamped to halfH=50

      // World smaller than viewport centers camera
      cam.follow(0, 0, viewportSize: vp, worldWidth: 100, worldHeight: 60);
      expect(cam.x, 50);
      expect(cam.y, 30);

      cam.followSmooth(200, 100, 0.15, halfLife: 0.15);
      expect(cam.x, closeTo(125, 0.01));
      cam.followSmooth(200, 100, 0.1, halfLife: 0);
      expect(cam.x, 200);

      cam.clampTo(const Rect.fromLTWH(0, 0, 1000, 1000), vp);
      expect(cam.x, 200);
      cam.clampTo(const Rect.fromLTWH(0, 0, 50, 50), vp);
      expect(cam.x, 25);

      cam.rotation = pi / 4;
      final bounds = cam.visibleWorldBounds(vp);
      expect(bounds.width, greaterThan(200));

      final screen = cam.worldToScreen(cam.x + 10, cam.y + 5, vp);
      final back = cam.screenToWorld(screen, vp);
      expect(back.dx, closeTo(cam.x + 10, 0.001));
      expect(back.dy, closeTo(cam.y + 5, 0.001));
    });

    test('shakes: random, oscillating, impulse, axis, stack, shakeIntensity, shakeFreeFromZ', () {
      final cam = Camera(random: Random(1));
      cam.shake(magnitude: 10, duration: 0.5, axis: ShakeAxis.x);
      cam.update(0.1);
      expect(cam.shakeOffset.dy, 0);
      expect(cam.shakeOffset.dx, isNot(0));

      cam.shake(
        magnitude: 8,
        duration: 0.5,
        frequency: 5,
        impulse: true,
        axis: ShakeAxis.y,
        stack: true,
      );
      cam.update(0.1);
      expect(cam.shakeOffset.dy, isNot(0));

      cam.shake(magnitude: 5, duration: 0.2, frequency: 4, axis: ShakeAxis.both);
      cam.shakeIntensity = 0;
      cam.update(0.05);
      expect(cam.shakeOffset, Offset.zero);

      cam.shakeIntensity = 1;
      cam.shake(magnitude: 10, duration: 0.5, axis: ShakeAxis.x);
      cam.update(0.1);
      cam.shakeFreeFromZ = 100;
      const vp = Size(200, 200);
      final shaken = cam.worldToScreen(0, 0, vp, zIndex: 0);
      final still = cam.worldToScreen(0, 0, vp, zIndex: 100);
      expect(still, const Offset(100, 100));
      expect(shaken.dx, isNot(100));

      // Drain remaining shake
      cam.update(1.0);
      cam.update(0.1);
      expect(cam.shakeOffset, Offset.zero);
    });
  });

  group('DisintegrationSystem', () {
    test('prepare, start, update, move grains, negative scale, guard paths', () async {
      final img = await _makeSolidImage(8, 8, const ui.Color(0xFFFF8800));
      final atlas = SpriteAtlas.fromFullImage(img, region: 'body');
      final world = World(width: 800, height: 600);
      registerRenderingComponents(world);
      world.components.register<Position>(
        'position',
        (c) => c.toJson(),
        Position.fromJson,
      );
      world.components.register<Velocity>(
        'velocity',
        (c) => c.toJson(),
        Velocity.fromJson,
      );
      final sys = DisintegrationSystem(
        style: const DisintegrationStyle(
          sweepSeconds: 0.2,
          dustLifeMin: 0.1,
          dustLifeMax: 0.2,
          maxDust: 10,
        ),
        random: Random(5),
      );
      expect(sys.name, 'disintegration');

      final e = world.spawn();
      world.componentsOf<Position>().set(e, Position(10, 20));
      world.componentsOf<Sprite>().set(
        e,
        Sprite('a', 'body', scaleX: -1, zIndex: 5),
      );
      world.componentsOf<HitFlash>().set(e, HitFlash(remaining: 0.1));

      // Unprepared atlas returns false
      expect(DisintegrationSystem.isPrepared(atlas), isFalse);
      expect(sys.start(world, e, atlas), isFalse);

      await DisintegrationSystem.prepare(atlas);
      await DisintegrationSystem.prepare(atlas); // cached path
      expect(DisintegrationSystem.isPrepared(atlas), isTrue);

      final emptyEntity = world.spawn();
      expect(sys.start(world, emptyEntity, atlas), isFalse);

      expect(sys.start(world, e, atlas), isTrue);
      expect(world.componentsOf<HitFlash>().get(e), isNull);
      expect(sys.activeCount, 1);
      expect(sys.isBusy, isTrue);

      sys.update(world, 0.15);
      // Move body so grains shift with it
      world.componentsOf<Position>().get(e)!.x += 5;
      sys.update(world, 0.3);
      expect(sys.activeCount, 0);

      // Remove sprite to exercise cleanup branch
      world.componentsOf<Sprite>().remove(e);
      sys.update(world, 0.1);
      // Destroy particles
      final pStore = world.componentsOf<Particle>();
      for (var i = pStore.length - 1; i >= 0; i--) {
        pStore.remove(pStore.entityAt(i));
      }
      sys.update(world, 0.1);
      expect(sys.isBusy, isFalse);

      img.dispose();
    });
  });

  group('DebugOverlay & friends', () {
    testWidgets('DebugGraph, EntityInspector, ProfilerPanel, DebugOverlay', (
      tester,
    ) async {
      final world = World(width: 800, height: 600);
      world.profiler = WorldProfiler();
      world.components.register<Position>(
        'position',
        (c) => c.toJson(),
        (j) => Position.fromJson(j),
      );
      final e1 = world.spawn();
      final e2 = world.spawn();
      world.componentsOf<Position>().set(e1, Position(1, 2));
      world.step(1 / 60);

      expect(EntityInspector.describeEntity(world, 9999), contains('not alive'));
      expect(
        EntityInspector.describeEntity(world, e2),
        contains('no registered components'),
      );
      expect(EntityInspector.describeEntity(world, e1), contains('"x"'));

      final stats = FrameStats()
        ..frameMs = 12
        ..stepMs = 4
        ..entities = 2
        ..sprites = 1
        ..particles = 3
        ..recordHistory()
        ..frameMs = 25
        ..stepMs = 8
        ..recordHistory();
      final timings = FrameTimingMonitor()..jankThresholdMs = 16.7;
      final input = _FakeInputSource();
      expect(DebugOverlay.pressedLabel(input), 'input: -');
      input.press('jump');
      expect(DebugOverlay.pressedLabel(input), 'input: Jump');
      expect(DebugOverlay.census(world), contains('position'));

      // Painter directly
      final painter = DebugGraphPainter(values: [5, 20], budget: 16.7);
      expect(painter.scaleMax, greaterThan(0));
      expect(painter.shouldRepaint(painter), isTrue);
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Size(180, 44));
      recorder.endRecording().dispose();

      final emptyPainter = DebugGraphPainter(values: const []);
      expect(emptyPainter.scaleMax, 1);
      final recorder2 = ui.PictureRecorder();
      emptyPainter.paint(Canvas(recorder2), const Size(180, 44));
      recorder2.endRecording().dispose();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DebugOverlay(
              world: world,
              frameStats: stats,
              timings: timings,
              input: input,
              panels: {...DebugOverlay.defaultPanels, DebugPanel.worldSummary},
              refresh: const Duration(milliseconds: 50),
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('debug-overlay')), findsOneWidget);
      expect(find.byKey(const Key('debug-input')), findsOneWidget);
      expect(find.byKey(const Key('debug-census')), findsOneWidget);
      expect(find.byKey(const Key('debug-jank')), findsOneWidget);
      expect(find.byKey(const Key('debug-world-summary')), findsOneWidget);

      await tester.tap(find.byKey(const Key('inspector-next')));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byKey(const Key('inspector-body')), findsOneWidget);

      await tester.tap(find.byKey(const Key('inspector-prev')));
      await tester.pump();

      // Profiler off branch
      final noProfWorld = World(width: 800, height: 600);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ProfilerPanel(world: noProfWorld)),
        ),
      );
      expect(find.textContaining('profiler off'), findsOneWidget);
    });
  });
}
