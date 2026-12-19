import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
// Keep the legacy SDK import for Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Scene extends Scene {
  _Scene(this.name, this.log);
  final String name;
  final List<String> log;
  late SceneController scenes;
  final taps = <Offset>[];

  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {
    this.scenes = scenes;
  }

  @override
  void handleTap(World world, SceneController scenes, Offset p) => taps.add(p);
  @override
  void onEnter(World world) => log.add('enter $name');
  @override
  void onExit(World world) => log.add('exit $name');
}

class _PackedScene extends _Scene {
  _PackedScene(super.name, super.log, this.id);
  final String id;

  @override
  String get assetPackSceneId => id;
}

class _RemoteScene extends _Scene {
  _RemoteScene(super.name, super.log, this.bundle, {this.managed = true});
  final ZarvanRemoteAssetBundle bundle;
  final bool managed;

  @override
  Future<AssetBundle?> createAssetBundle(AssetBundle fallback) =>
      bundle.forScene(
        'room',
        cancellation: loadingCancellation,
        releaseOnSceneExit: managed,
      );
}

class _Game extends Game {
  _Game(this.scene);
  final Scene scene;
  @override
  GameConfig get config => const GameConfig(
    worldWidth: 800,
    worldHeight: 600,
    onScreenControls: OnScreenControlsMode.off,
  );
  @override
  Scene createInitialScene() => scene;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

void main() {
  sceneStackPushPopTests();
  scenePackOwnershipTests();
  remoteScenePackOwnershipTests();
  testWidgets('overlays stack: taps go to the top, pop reveals the one below', (
    tester,
  ) async {
    final log = <String>[];
    final base = _Scene('base', log);
    await tester.pumpWidget(MaterialApp(home: GameRunner(game: _Game(base))));
    await _settle(tester);

    final pause = _Scene('pause', log), confirm = _Scene('confirm', log);
    base.scenes.pushOverlay(pause);
    await _settle(tester);
    base.scenes.pushOverlay(confirm);
    await _settle(tester);

    await tester.tapAt(const Offset(100, 100));
    expect(confirm.taps, hasLength(1));
    expect(pause.taps, isEmpty);

    confirm.scenes.popOverlay();
    await _settle(tester);
    await tester.tapAt(const Offset(120, 120));
    expect(pause.taps, hasLength(1));
    expect(base.taps, isEmpty, reason: 'base stays frozen under the pause');

    pause.scenes.popOverlay();
    await _settle(tester);
    await tester.tapAt(const Offset(130, 130));
    expect(base.taps, hasLength(1));
  });

  testWidgets('onEnter/onExit fire once each, in order, including drops', (
    tester,
  ) async {
    final log = <String>[];
    final base = _Scene('base', log);
    await tester.pumpWidget(MaterialApp(home: GameRunner(game: _Game(base))));
    await _settle(tester);
    expect(log, ['enter base']);

    final pause = _Scene('pause', log), next = _Scene('next', log);
    base.scenes.pushOverlay(pause);
    await _settle(tester);
    expect(log, ['enter base', 'enter pause']);

    pause.scenes.popOverlay();
    await _settle(tester);
    expect(log.last, 'exit pause');

    base.scenes.pushOverlay(pause);
    await _settle(tester);
    log.clear();
    base.scenes.loadScene(next);
    await _settle(tester);
    expect(log, containsAll(['exit pause', 'exit base', 'enter next']));
    expect(log.where((e) => e == 'exit base'), hasLength(1));
  });
}

class _Counter extends _Scene {
  _Counter(super.name, super.log);
  late World world;
  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {
    await super.populate(world, scenes, state);
    this.world = world;
    registerCoreComponents(world);
    world.spawnAt(1, 2);
  }
}

void sceneStackPushPopTests() {
  testWidgets('pushScene keeps the old world alive and popScene restores it', (
    tester,
  ) async {
    final log = <String>[];
    final base = _Counter('base', log);
    await tester.pumpWidget(MaterialApp(home: GameRunner(game: _Game(base))));
    await _settle(tester);
    final baseWorld = base.world;
    baseWorld.spawnAt(9, 9);

    final shop = _Counter('shop', log);
    base.scenes.pushScene(shop);
    await _settle(tester);
    expect(log, ['enter base', 'enter shop'], reason: 'no exit on suspend');
    expect(identical(shop.world, baseWorld), isFalse);

    shop.scenes.popScene();
    await _settle(tester);
    expect(log.last, 'exit shop');
    expect(
      baseWorld.componentsOf<Position>().length,
      2,
      reason: 'the suspended world kept its entities',
    );

    await tester.tapAt(const Offset(50, 50));
    expect(base.taps, hasLength(1));
    base.scenes.popScene();
    await _settle(tester);
    expect(
      base.taps,
      hasLength(1),
      reason: 'popping with nothing suspended is a no-op',
    );
  });

  testWidgets('a suspended scene gets its overlays back', (tester) async {
    final log = <String>[];
    final base = _Scene('base', log);
    await tester.pumpWidget(MaterialApp(home: GameRunner(game: _Game(base))));
    await _settle(tester);
    final pause = _Scene('pause', log);
    base.scenes.pushOverlay(pause);
    await _settle(tester);
    final map = _Scene('map', log);
    base.scenes.pushScene(map);
    await _settle(tester);
    map.scenes.popScene();
    await _settle(tester);
    await tester.tapAt(const Offset(60, 60));
    expect(pause.taps, hasLength(1));
    expect(base.taps, isEmpty);
  });
}

void scenePackOwnershipTests() {
  testWidgets('runner releases only discarded local scene packs', (
    tester,
  ) async {
    const catalog = 'assets/packs/catalog.json';
    const shared = 'assets/packs/shared.zarvanasset';
    const room = 'assets/packs/room.zarvanasset';
    const shop = 'assets/packs/shop.zarvanasset';
    const asset = 'assets/room.json';
    final files = <String, List<int>>{
      catalog: utf8.encode(
        jsonEncode({
          'version': 1,
          'packs': {'shared': shared, 'scene:room': room, 'scene:shop': shop},
          'assets': {asset: 'scene:room'},
        }),
      ),
      shared: ZarvanAssetArchive.encode({}),
      room: ZarvanAssetArchive.encode({asset: [1]}),
      shop: ZarvanAssetArchive.encode({}),
    };
    final reads = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final path = const StringCodec().decodeMessage(message);
      final bytes = files[path];
      if (bytes == null) return null;
      reads.add(path!);
      return ByteData.sublistView(Uint8List.fromList(bytes));
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    final log = <String>[];
    final base = _PackedScene('base', log, 'room');
    await tester.pumpWidget(MaterialApp(home: GameRunner(game: _Game(base))));
    await _settle(tester);
    expect(log, ['enter base']);
    final overlay = _PackedScene('overlay', log, 'room');
    base.scenes.pushOverlay(overlay);
    await _settle(tester);
    base.scenes.popOverlay();
    await _settle(tester);

    final firstShop = _PackedScene('shop', log, 'shop');
    base.scenes.pushScene(firstShop);
    await _settle(tester);
    base.scenes.popScene();
    await _settle(tester);

    final secondShop = _PackedScene('shop again', log, 'shop');
    base.scenes.pushScene(secondShop);
    await _settle(tester);
    base.scenes.popScene();
    await _settle(tester);
    expect(reads.where((path) => path == room).length, 1);
    expect(reads.where((path) => path == shop).length, 2);

    base.scenes.loadScene(_PackedScene('new shop', log, 'shop'));
    await _settle(tester);
    final revisited = _PackedScene('revisited', log, 'room');
    base.scenes.loadScene(revisited);
    await _settle(tester);
    expect(log.last, 'enter revisited');
    expect(reads.where((path) => path == room).length, 2);
    expect(reads.where((path) => path == shared).length, 1);

    final bundle = revisited.assetBundle;
    await tester.pumpWidget(const SizedBox.shrink());
    await expectLater(bundle.load(asset), throwsStateError);
  });
}

void remoteScenePackOwnershipTests() {
  testWidgets('runner releases opted-in remote scene views, not shared views', (
    tester,
  ) async {
    final shared = ZarvanAssetArchive.encode({});
    final room = ZarvanAssetArchive.encode({'assets/room.txt': [7]});
    ZarvanRemotePackDescriptor descriptor(String id, List<int> bytes) {
      final hash = sha256.convert(bytes).toString();
      return ZarvanRemotePackDescriptor(
        url: 'https://cdn.example/$id.zarvanasset',
        size: bytes.length,
        sha256: hash,
        chunks: [
          ZarvanRemotePackChunk(offset: 0, length: bytes.length, sha256: hash),
        ],
      );
    }

    final manifest = ZarvanRemoteAssetManifest(
      packs: {
        'shared': descriptor('shared', shared),
        'scene:room': descriptor('room', room),
      },
      assets: {'assets/room.txt': 'scene:room'},
    );
    final http = MockClient((request) async {
      final file = request.url.pathSegments.last;
      if (file == 'manifest.json') return Response(manifest.toJson(), 200);
      return Response.bytes(file == 'room.zarvanasset' ? room : shared, 206);
    });
    addTearDown(http.close);
    final root = await ZarvanRemoteAssetBundle.fromUri(
      manifestUri: Uri.parse('https://cdn.example/manifest.json'),
      baseBundle: rootBundle,
      client: http,
      worker: const InlineZarvanAssetWorker(),
    );

    final log = <String>[];
    final base = _RemoteScene('base', log, root);
    await tester.pumpWidget(MaterialApp(home: GameRunner(game: _Game(base))));
    await _settle(tester);
    expect(log, ['enter base']);
    final overlay = _RemoteScene('overlay', log, root);
    base.scenes.pushOverlay(overlay);
    await _settle(tester);
    base.scenes.popOverlay();
    await _settle(tester);
    await expectLater(overlay.assetBundle.load('assets/room.txt'), throwsStateError);
    expect((await base.assetBundle.load('assets/room.txt')).getUint8(0), 7);

    final sharedView = _RemoteScene('shared', log, root, managed: false);
    base.scenes.pushScene(sharedView);
    await _settle(tester);
    base.scenes.popScene();
    await _settle(tester);
    expect((await sharedView.assetBundle.load('assets/room.txt')).getUint8(0), 7);
    expect((await base.assetBundle.load('assets/room.txt')).getUint8(0), 7);

    await tester.pumpWidget(const SizedBox.shrink());
    await expectLater(base.assetBundle.load('assets/room.txt'), throwsStateError);
    expect((await sharedView.assetBundle.load('assets/room.txt')).getUint8(0), 7);
    (sharedView.assetBundle as ZarvanRemoteAssetBundle).releaseScene();
  });
}
