import 'dart:convert';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/zarvan_core_idle.dart' show registerIdleComponents;
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_gameplay/factory_puzzle.dart'
    show registerFactoryPuzzleComponents;
import 'package:zarvan_gameplay/idle.dart' show registerWaveCombatComponents;
import 'package:zarvan_gameplay/platformer.dart';
import 'package:zarvan_physics/zarvan_physics.dart'
    show registerPhysicsComponents, installTriggerZones;

import '../plugins/studio_plugins.dart';
import 'live_document_patch.dart';

/// A live engine `World` built from an in-memory level, with the platformer
/// systems installed, so the preview runs the same simulation a game would.
///
/// Built from the document as it is right now, edits included, so the preview
/// shows what the designer is looking at without a save or a separate process.
class PreviewWorld {
  final World world;

  /// Entities by the names the level gave them, as [Level.loadInto] returns them.
  final Map<String, EntityId> named;

  /// The player's input, which the keyboard and the on-screen buttons drive. Null
  /// when the level has no player.
  final InputState? input;
  final PreviewRuntimeSettings runtime;

  Map<String, dynamic> _source;

  PreviewWorld._(this.world, this.named, this.input, this.runtime, this._source);

  /// Whether the editor document differs from the last applied source.
  bool matchesDocument(LevelDocument document) =>
      jsonEncode(_source) == jsonEncode(document.toJson());

  /// Applies compatible component edits without resetting simulation state.
  /// Returns false when the caller must rebuild the preview.
  bool tryApplyDocument(LevelDocument document) {
    final next = jsonDecode(jsonEncode(document.toJson())) as Map<String, dynamic>;
    final patch = liveDocumentPatch(_source, next, named);
    if (patch == null) return false;
    try {
      world.applyPatch(patch, strict: true);
      _source = next;
      return true;
    } on Object {
      return false;
    }
  }

  /// Loads [document], running registered plugin setup at the documented stages.
  /// Throws [LevelLoadException] when the level is structurally invalid; plugin
  /// component types must be registered in the `beforeLevelLoad` stage.
  factory PreviewWorld.of(
    LevelDocument document, {
    required double width,
    required double height,
  }) {
    final world = World(
      width: width,
      height: height,
      variableHookRegistry: StudioPlugins.createVariableHookRegistry(),
    )..profiler = WorldProfiler();
    final runtime = PreviewRuntimeSettings();
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    registerIdleComponents(world);
    registerFlutterComponents(world);
    registerPlatformerComponents(world);
    registerWaveCombatComponents(world);
    registerFactoryPuzzleComponents(world);
    StudioPlugins.configurePreview(
      PreviewSetupContext(
        world: world,
        stage: PreviewSetupStage.beforeLevelLoad,
        namedEntities: const {},
        runtime: runtime,
      ),
    );
    final named = Level.loadInto(world, document.toJson());
    if (world.hasVariableSignals) installTriggerZones(world);
    final player = named['player'];
    runtime.cameraFollowEntity = player;
    InputState? input;
    if (player != null) {
      input = InputState();
      world.components.storeOf<InputState>().set(player, input);
    }
    StudioPlugins.configurePreview(
      PreviewSetupContext(
        world: world,
        stage: PreviewSetupStage.beforePlatformerSystems,
        namedEntities: Map.unmodifiable(named),
        runtime: runtime,
      ),
    );
    if (runtime.installDefaultPlatformerSystems) {
      installPlatformerSystems(world, player: player, includeAnimation: true);
    }
    StudioPlugins.configurePreview(
      PreviewSetupContext(
        world: world,
        stage: PreviewSetupStage.afterPlatformerSystems,
        namedEntities: Map.unmodifiable(named),
        runtime: runtime,
      ),
    );
    final inputController = runtime.inputController;
    final inputEntity = runtime.inputEntity ?? player;
    if (inputEntity != null && inputController != null) {
      final state = inputController.state;
      input = state;
      world.components.storeOf<InputState>().set(inputEntity, state);
    }
    return PreviewWorld._(world, named, input, runtime,
      jsonDecode(jsonEncode(document.toJson())) as Map<String, dynamic>);
  }

  /// Advances the simulation by [dt] seconds.
  void step(double dt) => world.step(dt);

  /// Where each entity with a position is now, with its sprite when it has one, for
  /// drawing.
  Iterable<(Position, Sprite?)> get drawables sync* {
    final positions = world.components.storeOf<Position>();
    final sprites = world.components.storeOf<Sprite>();
    for (var i = 0; i < positions.length; i++) {
      final id = positions.entityAt(i);
      yield (positions.get(id)!, sprites.get(id));
    }
  }

  /// Sets which actions the player is holding: `left`, `right`, `jump`, or `dash`.
  /// The platformer input system reads these each step.
  void pressActions(Set<String> actions) {
    final input = this.input;
    if (input == null) return;
    input.pressedActions
      ..clear()
      ..addAll(actions);
  }
}
