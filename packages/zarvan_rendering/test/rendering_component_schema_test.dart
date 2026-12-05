import 'dart:convert';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';
import 'package:test/test.dart';

void main() {
  late World world;

  setUp(() {
    world = World(width: 320, height: 180);
    registerCoreComponents(world);
    registerRenderingComponents(world);
  });

  test(
    'rendering particle components are registered with matching schemas',
    () {
      final samples = <String, Map<String, dynamic>>{
        'particle': Particle(lifetime: 1).toJson(),
        'particleEmitter': ParticleEmitter(rate: 10).toJson(),
        'particleForces': ParticleForces(radius: 100, strength: 50).toJson(),
      };

      final entity = world.spawn();
      for (final entry in samples.entries) {
        final value =
            jsonDecode(jsonEncode(entry.value)) as Map<String, dynamic>;
        final schema = world.components.schemaFor(entry.key);
        expect(schema, isNotNull, reason: entry.key);
        expect(schema!.validate(value), isEmpty, reason: entry.key);
        world.components.applyToEntity(entity, {entry.key: value});
        final serialized =
            world.components.serializeEntity(entity)[entry.key]
                as Map<String, dynamic>;
        expect(
          serialized.keys.toSet(),
          schema.fieldNames.toSet(),
          reason: '${entry.key} drifted from its schema',
        );
      }
    },
  );
}
