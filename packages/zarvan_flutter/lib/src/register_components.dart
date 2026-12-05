import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';
import 'package:zarvan_schema/zarvan_schema.dart';

import 'input/input.dart';
import 'logic/scene_transition.dart';
import 'ui/grid_selection.dart';

/// Registers the Flutter shell's component types and delegates rendering
/// components to `zarvan_rendering`. `GameRunner` calls this automatically.
void registerFlutterComponents(World world) {
  registerRenderingComponents(world);
  world.components.register<InputState>(
    'inputState',
    (value) => value.toJson(),
    InputState.fromJson,
    schema: inputStateSchema,
  );
  world.components.register<SelectionMarker>(
    'selectionMarker',
    (value) => value.toJson(),
    SelectionMarker.fromJson,
    schema: selectionMarkerSchema,
  );
  world.components.register<PlayerOptions>(
    'playerOptions',
    (value) => value.toJson(),
    PlayerOptions.fromJson,
    schema: playerOptionsSchema,
  );
  world.components.register<SceneTransition>(
    'sceneTransition',
    (value) => value.toJson(),
    SceneTransition.fromJson,
    schema: sceneTransitionSchema,
  );
}
