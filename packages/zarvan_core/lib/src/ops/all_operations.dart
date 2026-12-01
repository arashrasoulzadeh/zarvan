import 'groups/animation_ops.dart';
import 'groups/asset_ops.dart';
import 'groups/engine_ops.dart';
import 'groups/database_ops.dart';
import 'groups/graph_ops.dart';
import 'groups/i18n_ops.dart';
import 'groups/idle_ops.dart';
import 'groups/level_lint_ops.dart';
import 'groups/level_ops.dart';
import 'groups/level_write_ops.dart';
import 'groups/prefab_ops.dart';
import 'groups/problems_ops.dart';
import 'groups/project_ops.dart';
import 'groups/quiz_ops.dart';
import 'groups/release_ops.dart';
import 'groups/save_ops.dart';
import 'groups/schema_ops.dart';
import 'groups/strategy_ops.dart';
import 'groups/tmx_ops.dart';
import 'groups/world_ops.dart';
import 'groups/undo_ops.dart';
import 'operation.dart';
import 'registry.dart';
import 'safety.dart';

/// Builds the registry with every operation of this version. Later phases append their groups here.
OperationRegistry buildRegistry({
  ProposalFinisher? finisher,
  Map<String, OpHandler> replacements = const {},
  Set<String> exposeFlutter = const {},
}) {
  late final OperationRegistry registry;
  final baseOps = <Operation>[
    ...engineOperations(() => registry),
    ...databaseOperations(),
    ...projectOperations(),
    ...levelReadOperations(),
    ...assetOperations(),
    ...animationOperations(),
    ...graphOperations(),
    ...problemOperations(),
    ...levelLintOperations(),
    ...levelWriteOperations(),
    ...prefabOperations(),
    ...tmxOperations(),
    ...worldOperations(),
    ...saveOperations(),
    ...schemaOperations(),
    ...idleOperations(),
    ...quizOperations(),
    ...i18nOperations(),
    ...strategyOperations(),
    ...releaseOperations(),
    ...undoOperations(),
  ];
  final ops = [
    for (final op in baseOps)
      if (replacements.containsKey(op.name))
        op.copyWith(
          handler: replacements[op.name],
          requiresFlutter: exposeFlutter.contains(op.name) ? false : null,
        )
      else
        op,
  ];
  registry = OperationRegistry(
    ops,
    finisher: finisher ?? SafetyPipeline().finish,
  );
  return registry;
}
