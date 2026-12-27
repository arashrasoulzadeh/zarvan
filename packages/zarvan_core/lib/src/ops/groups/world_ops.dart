import '../../../zarvan_core.dart';
import '../context.dart';
import '../operation.dart';
import '../param.dart';
import '../result.dart';
import 'level_ops.dart';

/// Systems a sandbox world may run: the ones that need nothing but the world itself and behave the same each run.
final Map<String, System Function()> _systems = {'tween': TweenSystem.new};

World _world(OpContext ctx, Map<String, Object?> a) =>
    ctx.sandbox.get(a['worldId']! as String, ctx.clock()) ??
    (throw OpError(
      ErrorCode.notFound,
      'No world "${a['worldId']}" (it may have expired).',
      hint: 'world.build makes one.',
    ));

const _worldId = Param(
  'worldId',
  ParamType.string,
  required: true,
  positional: true,
  description: 'ID returned by world.build in the same server process.',
);

VariableStore _variables(OpContext ctx, Map<String, Object?> args) =>
    _world(ctx, args).variables ??
    (throw OpError(
      ErrorCode.notFound,
      'This world has no variable store.',
      hint: 'Pass variables to world.build.',
    ));

OpOutcome _variableResult(OpOutcome Function() run) {
  try {
    return run();
  } on VariableError catch (error) {
    throw OpError(
      error.code == 'forbidden'
          ? ErrorCode.forbidden
          : ErrorCode.validationFailed,
      error.toString(),
      details: error.toJson(),
    );
  }
}

const _address = Param(
  'id',
  ParamType.string,
  required: true,
  description: 'Stable variable definition ID.',
);
const _entity = Param(
  'entity',
  ParamType.integer,
  description: 'Entity ID for an entity scoped variable.',
);
VariableAddress _variableAddress(Map<String, Object?> a) =>
    VariableAddress(a['id']! as String, entity: a['entity'] as int?);

List<Operation> _variableOperations() => [
  for (final preview in [true, false])
    Operation(
      name: preview ? 'variable.preview_batch' : 'variable.write_batch',
      summary: preview
          ? 'Preview a batch of variable writes.'
          : 'Apply an atomic batch of variable writes.',
      description:
          'Each write contains id, optional entity, and value. '
          'Preview checks access and constraints without executing hooks.',
      kind: OperationKind.read,
      scope: OperationScope.pure,
      params: const [
        _worldId,
        Param(
          'writes',
          ParamType.json,
          required: true,
          description: 'List of variable writes.',
        ),
      ],
      handler: (ctx, a) => _variableResult(() {
        final store = _variables(ctx, a);
        final rows = a['writes'];
        if (rows is! List || rows.length > 1000) {
          throw OpError(
            ErrorCode.invalidParams,
            'Expected at most 1000 writes.',
          );
        }
        final writes = <VariableWrite>[];
        final seen = <VariableAddress>{};
        for (final row in rows) {
          if (row is! Map ||
              row['id'] is! String ||
              row['value'] == null ||
              (row['entity'] != null && row['entity'] is! int)) {
            throw OpError(ErrorCode.invalidParams, 'Invalid variable write.');
          }
          final address = VariableAddress(
            row['id'] as String,
            entity: row['entity'] as int?,
          );
          if (!seen.add(address)) {
            throw VariableError(
              'duplicate',
              'Duplicate batch target.',
              id: address.id,
            );
          }
          writes.add(
            VariableWrite(address, row['value'] as Object, source: ctx.actor),
          );
        }
        if (preview) {
          return OpOutcome.data({
            'writes': [
              for (final write in writes)
                store.preview(write.address, write.value, source: write.source),
            ],
          });
        }
        store.writeBatch(writes);
        return OpOutcome.data({
          'writes': [
            for (final write in writes)
              {...write.address.toJson(), 'value': store.read(write.address)},
          ],
        });
      }),
    ),
  Operation(
    name: 'variable.list',
    summary: 'List definitions and values in a sandbox world.',
    description:
        'Returns the predefined variable registry and all bound values.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    params: const [_worldId],
    handler: (ctx, a) => _variableResult(() {
      final store = _variables(ctx, a);
      return OpOutcome.data({
        'definitions': [for (final d in store.definitions) d.toJson()],
        'values': store.snapshot(VariableScope.values.toSet()),
        'hooks': [
          for (final schema in _world(ctx, a).variableHookRegistry.schemas)
            schema.toJson(),
        ],
      });
    }),
  ),
  Operation(
    name: 'variable.read',
    summary: 'Read one scoped variable in a sandbox world.',
    description:
        'Use the stable definition ID and an entity ID for entity scope.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    idempotent: true,
    params: const [_worldId, _address, _entity],
    handler: (ctx, a) => _variableResult(
      () => OpOutcome.data({
        'value': _variables(ctx, a).read(_variableAddress(a)),
      }),
    ),
  ),
  Operation(
    name: 'variable.preview',
    summary: 'Preview a variable write without changing the world.',
    description:
        'Checks permissions and constraints. Custom before hooks are not run; '
        'requiresHooks indicates when the final value cannot be predicted.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    params: const [
      _worldId,
      _address,
      _entity,
      Param(
        'value',
        ParamType.json,
        required: true,
        description: 'Proposed primitive value.',
      ),
    ],
    handler: (ctx, a) => _variableResult(() {
      final value = a['value'];
      if (value == null)
        throw OpError(ErrorCode.invalidParams, 'Value cannot be null.');
      return OpOutcome.data(
        _variables(
          ctx,
          a,
        ).preview(_variableAddress(a), value, source: ctx.actor),
      );
    }),
  ),
  Operation(
    name: 'variable.write',
    summary: 'Write a variable in a sandbox world.',
    description:
        'Applies type checks, permissions and hooks. Only changes the in-memory world. '
        'The operation context actor is the writer identity.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    params: const [
      _worldId,
      _address,
      _entity,
      Param(
        'value',
        ParamType.json,
        required: true,
        description: 'New primitive value.',
      ),
    ],
    handler: (ctx, a) => _variableResult(() {
      final store = _variables(ctx, a);
      final address = _variableAddress(a);
      final value = a['value'];
      if (value == null)
        throw OpError(ErrorCode.invalidParams, 'Value cannot be null.');
      store.write(address, value, source: ctx.actor);
      return OpOutcome.data({'value': store.read(address)});
    }),
  ),
  Operation(
    name: 'variable.bind',
    summary: 'Bind an entity to a variable template in a sandbox world.',
    description:
        'Initializes independent values for a live entity. Changes only the in-memory world.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    params: const [
      _worldId,
      Param(
        'entity',
        ParamType.integer,
        required: true,
        description: 'Live entity ID.',
      ),
      Param(
        'template',
        ParamType.string,
        required: true,
        description: 'Entity template name.',
      ),
    ],
    handler: (ctx, a) => _variableResult(() {
      final world = _world(ctx, a);
      final entity = a['entity']! as int;
      if (!world.entities.isAlive(entity)) {
        throw OpError(ErrorCode.notFound, 'Entity $entity is not alive.');
      }
      _variables(ctx, a).bindEntity(entity, a['template']! as String);
      return const OpOutcome.data({'bound': true});
    }),
  ),
];

/// `world.*`: headless worlds held in memory. Kind `read` on purpose: they never touch files, so a read-only server
/// still allows them.
List<Operation> worldOperations() => [
  ..._variableOperations(),
  Operation(
    name: 'world.build',
    summary: 'Load a level into a headless in-memory world and return its id.',
    description:
        'Give `path` (a project level) or inline `json`. `systems` chooses what runs on each step '
        '(${_systems.keys.join(', ')}); physics systems are installed by `zarvan_physics`. At most 4 worlds exist at once and an unused one '
        'expires after 10 minutes. Nothing is written.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    params: [
      const Param(
        'path',
        ParamType.path,
        positional: true,
        description: 'Project-relative level file; alternatively provide json.',
      ),
      const Param(
        'json',
        ParamType.json,
        cliFlag: 'inline-json',
        description: 'Inline level JSON instead of path.',
      ),
      const Param(
        'variables',
        ParamType.json,
        description:
            'Optional array of variable definitions for this sandbox world.',
      ),
      Param(
        'systems',
        ParamType.array,
        items: const Param.string(),
        description: 'Subset of: ${_systems.keys.join(', ')}.',
      ),
    ],
    errors: {
      ErrorCode.rateLimited: 'Too many worlds are open; discard one.',
      ErrorCode.validationFailed: 'The level does not load.',
    },
    handler: (ctx, a) {
      final names = (a['systems'] as List?)?.cast<String>() ?? const <String>[];
      for (final n in names) {
        if (!_systems.containsKey(n)) {
          throw OpError(
            ErrorCode.invalidParams,
            'Unknown system "$n".',
            hint: 'Choose from: ${_systems.keys.join(', ')}.',
          );
        }
      }
      final doc = parseLevel(levelText(ctx, a));
      VariableStore? variables;
      if (a['variables'] case final List<dynamic> definitions) {
        try {
          variables = VariableStore([
            for (final d in definitions)
              VariableDefinition.fromJson((d as Map).cast<String, dynamic>()),
          ]);
        } on Object catch (error) {
          throw OpError(
            ErrorCode.validationFailed,
            'Invalid variable definitions: $error',
          );
        }
      } else if (a['variables'] != null) {
        throw OpError(ErrorCode.invalidParams, 'variables must be an array.');
      }
      final world = World(width: 1000, height: 1000, variables: variables);
      registerCoreComponents(world);
      final Map<String, int> named;
      try {
        named = Level.loadInto(world, doc.toJson());
      } on Object catch (e) {
        throw OpError(
          ErrorCode.validationFailed,
          'The level does not load ($e).',
        );
      }
      for (final n in names) {
        world.addSystem(_systems[n]!());
      }
      final id = ctx.sandbox.add(world, ctx.clock());
      if (id == null) {
        throw OpError(
          ErrorCode.rateLimited,
          'Already ${ctx.sandbox.maxWorlds} worlds are open.',
          hint: 'Call world.discard on one you no longer need.',
        );
      }
      return OpOutcome.data({
        'worldId': id,
        'entities': world.entities.count,
        'systems': names,
        'named': named,
      });
    },
  ),
  Operation(
    name: 'world.step',
    summary: 'Advance a world by a number of fixed steps.',
    description:
        'Each step is `dt` seconds (default 1/60). Returns the new tick and per-component entity counts.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    params: const [
      _worldId,
      Param(
        'ticks',
        ParamType.integer,
        min: 1,
        max: 100000,
        defaultValue: 1,
        description: 'Number of fixed simulation steps to run.',
      ),
      Param(
        'dt',
        ParamType.number,
        min: 0.0001,
        max: 1,
        defaultValue: 1 / 60,
        description: 'Seconds per simulation step.',
      ),
    ],
    handler: (ctx, a) {
      final world = _world(ctx, a);
      final dt = (a['dt']! as num).toDouble();
      final ticks = a['ticks']! as int;
      for (var i = 0; i < ticks; i++) {
        ctx.cancellation?.throwIfCancelled();
        if (i == 0 || i == ticks - 1 || i % 60 == 0) {
          ctx.reportProgress(
            progress: i,
            total: ticks,
            message: 'world.step tick $i/$ticks',
          );
        }
        world.step(dt);
      }
      return OpOutcome.data({
        'tick': world.tick,
        'entities': world.entities.count,
        'components': world.componentCounts(),
      });
    },
  ),
  Operation(
    name: 'world.describe',
    summary:
        'What is in the world: counts, components with their fields, systems, warnings.',
    description:
        'The data form of the world summary: tick, seed, size, entity count, each component in use with its count and schema fields, the system order (with enabled flags), queued commands, order problems and debug warnings. Cheaper than a snapshot when you only need to know what exists.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    idempotent: true,
    params: [_worldId],
    handler: (ctx, a) => OpOutcome.data(_world(ctx, a).describe()),
  ),
  Operation(
    name: 'world.snapshot',
    summary: 'The world as plain JSON (tick, entities and their components).',
    description:
        '`entities` limits the output to those entity ids. Optional `components` '
        'and `region` select an entity-only projection marked partial. '
        'Region bounds are inclusive world coordinates.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    idempotent: true,
    params: [
      _worldId,
      const Param(
        'entities',
        ParamType.array,
        items: Param('', ParamType.integer),
        description: 'Optional entity IDs to include in the snapshot.',
      ),
      const Param(
        'components',
        ParamType.array,
        items: Param.string(),
        description: 'Optional registered component names to include.',
      ),
      const Param(
        'region',
        ParamType.object,
        description: 'Optional world rectangle with x, y, width and height.',
      ),
    ],
    handler: (ctx, a) {
      final world = _world(ctx, a);
      if (a.containsKey('components') || a.containsKey('region')) {
        try {
          final raw = a['region'] as Map?;
          ObservationRegion? region;
          if (raw != null) {
            const keys = {'x', 'y', 'width', 'height'};
            if (raw.keys.any((key) => !keys.contains(key))) {
              throw ArgumentError(
                'region accepts only x, y, width and height.',
              );
            }
            double coordinate(String key) {
              final value = raw[key];
              if (value is! num)
                throw ArgumentError('region.$key must be a number.');
              return value.toDouble();
            }

            region = ObservationRegion(
              coordinate('x'),
              coordinate('y'),
              coordinate('width'),
              coordinate('height'),
            );
          }
          return OpOutcome.data(
            WorldObservation.snapshot(
              world,
              entities: (a['entities'] as List?)?.cast<int>(),
              components: (a['components'] as List?)?.cast<String>().toSet(),
              region: region,
            ),
          );
        } on ArgumentError catch (error) {
          throw OpError(ErrorCode.validationFailed, error.toString());
        }
      }
      final only = (a['entities'] as List?)?.cast<int>();
      if (only != null) {
        final active = world.components.activeRegistrations();
        final selected = world.entities.selectAlive(only);
        final json = <String, Object?>{
          'tick': world.tick,
          'width': world.width,
          'height': world.height,
          'entities': [
            for (final id in selected)
              {
                'id': id,
                'components': world.components.serializeEntityWith(id, active),
              },
          ],
        };
        return OpOutcome.data(json);
      }
      return OpOutcome.data(world.toJson());
    },
  ),
  Operation(
    name: 'world.patch',
    summary: 'Change entities in a world with a snapshot-shaped patch.',
    description:
        'The same patch `World.applyPatch` takes: `{entities: [{id, components: {name: json}}]}`. Affects only the '
        'in-memory world. By default dead entities and unknown component names are skipped silently; `strict` makes '
        'any problem an error (nothing is applied), and `dryRun` only reports the problems with their paths and '
        'applies nothing.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    params: const [
      _worldId,
      Param(
        'patch',
        ParamType.json,
        required: true,
        description:
            'Snapshot-shaped JSON with an entities list and component maps.',
      ),
      Param(
        'strict',
        ParamType.boolean,
        defaultValue: false,
        description: 'Reject invalid patches before applying any changes.',
      ),
      Param(
        'dryRun',
        ParamType.boolean,
        defaultValue: false,
        description:
            'Validate without applying; inspect data.ok and data.problems.',
      ),
    ],
    handler: (ctx, a) {
      final world = _world(ctx, a);
      final patch = (a['patch']! as Map).cast<String, dynamic>();
      if (a['dryRun'] == true) {
        final problems = world.checkPatch(patch);
        return OpOutcome.data({
          'applied': false,
          'dryRun': true,
          'ok': problems.isEmpty,
          'problems': [for (final p in problems) p.toJson()],
        });
      }
      try {
        world.applyPatch(patch, strict: a['strict'] == true);
      } on EngineError catch (e) {
        throw OpError(
          ErrorCode.validationFailed,
          e.toString(),
          details: e.toJson(),
        );
      }
      return OpOutcome.data({
        'applied': true,
        'entities': world.entities.count,
      });
    },
  ),
  Operation(
    name: 'world.query',
    summary:
        'Entities that have a component, optionally matching field values.',
    description:
        '`where` is `{field: value}` compared for equality against the component JSON.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    idempotent: true,
    params: const [
      _worldId,
      Param(
        'component',
        ParamType.string,
        required: true,
        description: 'Registered component name, e.g. position.',
      ),
      Param(
        'where',
        ParamType.object,
        description: 'Optional component field/value equality filters.',
      ),
    ],
    handler: (ctx, a) {
      final world = _world(ctx, a);
      final name = a['component']! as String;
      final where = (a['where'] as Map?) ?? const {};
      final reg = world.components.registrationByName(name);
      if (reg == null || reg.store.length == 0) {
        return OpOutcome.data(const <Map<String, Object?>>[]);
      }
      final out = <Map<String, Object?>>[];
      for (final id in world.entities.all) {
        final c = reg.serialize(id);
        if (c == null) continue;
        final ok = where.entries.every((e) => (c as Map)[e.key] == e.value);
        if (ok) out.add({'id': id, 'component': c});
      }
      return OpOutcome.data(out);
    },
  ),
  Operation(
    name: 'world.discard',
    summary: 'Drop a world from memory.',
    description: 'Frees a slot; unknown ids are `not_found`.',
    kind: OperationKind.read,
    scope: OperationScope.pure,
    params: const [_worldId],
    handler: (ctx, a) {
      if (!ctx.sandbox.discard(a['worldId']! as String)) {
        throw OpError(ErrorCode.notFound, 'No world "${a['worldId']}".');
      }
      return const OpOutcome.data({'discarded': true});
    },
  ),
];
