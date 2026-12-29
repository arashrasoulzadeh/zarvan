import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  test('ReleaseManifest, Signer & Verifier round-trip, rejections & checksums', () async {
    final payload = [1, 2, 3, 4, 5];
    final hash = sha256.convert(payload).toString();
    final manifest = ReleaseManifest(
      studioVersion: '1.2.3',
      items: [
        ManifestItem(
          name: 'template.zip',
          url: 'https://cdn.example.com/template.zip',
          size: payload.length,
          sha256: hash,
        ),
      ],
    );
    final roundTripped = ReleaseManifest.fromJson(manifest.toJson());
    expect(roundTripped.studioVersion, '1.2.3');
    expect(roundTripped.items.single.name, 'template.zip');
    expect(roundTripped.signedBytes, equals(manifest.signedBytes));

    final keyPair = await ReleaseManifestSigner.generateKeyPair();
    final seed = await ReleaseManifestSigner.seedBytes(keyPair);
    expect(seed.length, 32);
    await expectLater(
      () => ReleaseManifestSigner.keyPairFromSeed([1, 2, 3]),
      throwsArgumentError,
    );
    final restored = await ReleaseManifestSigner.keyPairFromSeed(seed);
    final pubBytes = await ReleaseManifestSigner.publicKeyBytes(restored);
    final verifier = ReleaseManifestVerifier.fromPublicKeyBytes(pubBytes);

    final sig = await ReleaseManifestSigner.sign(manifest, restored);
    expect((await verifier.verify(manifest, sig)).ok, isTrue);
    expect(
      (await verifier.verify(manifest, null)).rejection,
      ManifestRejection.unsigned,
    );
    expect(
      (await verifier.verify(manifest, const [])).rejection,
      ManifestRejection.unsigned,
    );
    expect(
      (await verifier.verify(manifest, [9, 8, 7])).rejection,
      ManifestRejection.invalidSignature,
    );
    final forged = List<int>.from(sig)..[0] ^= 0xFF;
    expect(
      (await verifier.verify(manifest, forged)).rejection,
      ManifestRejection.invalidSignature,
    );

    expect(
      ReleaseManifestVerifier.verifyChecksum(manifest.items.single, payload).ok,
      isTrue,
    );
    expect(
      ReleaseManifestVerifier.verifyChecksum(manifest.items.single, [0, 0])
          .rejection,
      ManifestRejection.checksumMismatch,
    );
  });

  test('Collider convenience constructors and JSON round-trips', () {
    final shapes = [
      Collider(12, blocksLight: true, pushable: false),
      Collider.aabb(10, 20, collisionGroup: 2, collisionMask: 3),
      Collider.obb(8, 12, angle: 0.5),
      Collider.capsule(6, 15, angle: 0.2),
      Collider.polygon(const [(0, -10), (10, 10), (-10, 10)]),
      Collider.segment(const [(0, 0), (20, 0)], thickness: 3),
      Collider.compound([Collider(5), Collider.aabb(4, 4)]),
    ];
    for (final s in shapes) {
      final json = s.toJson();
      final decoded = Collider.fromJson(json);
      expect(decoded.shape, s.shape);
      expect(decoded.boundingRadius, closeTo(s.boundingRadius, 1e-6));
    }
  });

  test('WorldView queries: component, entitiesWithAll, nearest, radius, LOS', () {
    final world = World(width: 400, height: 300);
    registerCoreComponents(world);

    final a = world.spawn();
    world.componentsOf<Position>().set(a, Position(10, 10));
    world.componentsOf<Velocity>().set(a, Velocity(1, 2));

    final b = world.spawn();
    world.componentsOf<Position>().set(b, Position(100, 100));

    final view = WorldView(
      world,
      lineOfSight: (w, fx, fy, tx, ty, {required blockOneWay}) =>
          !blockOneWay,
    );
    expect(view.width, 400);
    expect(view.height, 300);
    expect(view.tick, 0);
    expect(view.hasComponent<Velocity>(a), isTrue);
    expect(view.component<Velocity>(b), isNull);
    expect(view.entitiesWith<Position>().length, 2);
    expect(view.entitiesWithAll<Position, Velocity>().toList(), [a]);
    expect(view.entitiesWithAll<Velocity, Position>().toList(), [a]);
    expect(view.nearestWithPosition(0, 0), a);
    expect(view.nearestWithPosition(0, 0, exclude: a), b);
    expect(view.nearestWithPosition(0, 0, maxDistance: 5), isNull);
    expect(view.entitiesWithinRadius(10, 10, 20).toList(), [a]);
    expect(view.entitiesWithinRadius(10, 10, 20, exclude: a).toList(), isEmpty);
    expect(view.hasLineOfSight(0, 0, 10, 10, blockOneWay: false), isTrue);
    expect(view.hasLineOfSight(0, 0, 10, 10, blockOneWay: true), isFalse);
    expect(WorldView(world).hasLineOfSight(0, 0, 10, 10), isTrue);
  });

  test('CinematicStep subclasses: Wait, Callback, Tween, MoveCamera, skip', () {
    final world = World(width: 400, height: 300);
    registerCoreComponents(world);

    final wait = WaitStep(0.5);
    expect(wait.update(world, 0.2), isFalse);
    expect(wait.update(world, 0.4), isTrue);
    wait.skip(world);

    var called = 0;
    final cb = CallbackStep((_) => called++);
    cb.start(world);
    expect(called, 1);
    expect(cb.update(world, 0.1), isTrue);

    double lastT = -1;
    final tw = TweenStep(
      duration: 1.0,
      onUpdate: (_, t) => lastT = t,
    );
    expect(tw.update(world, 0.5), isFalse);
    expect(lastT, closeTo(0.5, 1e-6));
    tw.skip(world);
    expect(lastT, closeTo(1.0, 1e-6));

    final cam = world.spawn();
    world.componentsOf<Position>().set(cam, Position(0, 0));
    final target = world.spawn();
    world.componentsOf<Position>().set(target, Position(100, 50));

    final move = MoveCameraStep(
      duration: 1.0,
      cameraEntity: cam,
      followEntity: target,
    );
    move.start(world);
    move.update(world, 0.5);
    expect(world.componentsOf<Position>().get(cam)!.x, greaterThan(0));
    move.skip(world);

    final moveFixed = MoveCameraStep(
      duration: 0.5,
      cameraEntity: cam,
      targetX: 200,
      targetY: 80,
    );
    moveFixed.start(world);
    moveFixed.update(world, 0.5);
    moveFixed.skip(world);
  });
}
