# zarvan_studio

**Runtime:** Flutter desktop · **Audience:** game makers · **Depends on:** engine packages, desktop Flutter plugins

The ZARVAN Studio desktop workspace for editing levels and content. Its home
screen opens the game project editor, Database Editor, and `.zarvanasset`
Asset Viewer. In the standalone desktop runner the Home screen stays in the main
window while every project opens in its own native window; the project Home
action focuses the still-open main window. The standalone app registers its
built-in Ads settings page in each window, so every project gets setup
guidance when `zarvan_ads` is not installed. Hosts can
also add the package as a Flutter dependency and launch the public
`ZarvanStudioApp`; Studio's desktop
executable uses that same root widget. Multi-window support uses
`desktop_multi_window`. The app exports its UI library and extension API;
archive reading uses `zarvan_core/assets.dart`. The macOS, Windows, and Linux release scripts bundle a
self-contained ZARVAN CLI and its starter templates. Studio discovers that copy
for the project wizard and adds it to the project terminal's path.

Studio uses Flutter's standalone `material_ui` widgets and requires Flutter 3.47 or newer with Dart 3.13 or newer. Hosts that combine Studio with older Flutter Material widgets should follow Flutter's `MaterialUiCompatibilityBridge` migration guidance.

## What's inside (`lib/src/`)

| Area | What it does |
|---|---|
| `level`, `palette`, `inspector` | Level editor, entity palette and property inspector. |
| `graph` | Node-graph editing for behavior trees and dialogue. |
| `animation`, `textures`, `assets` | Animation and asset tooling. |
| `preview`, `playtest` | Embedded preview and the separate-process play-test ([ADR 0003](../adr/0003-play-test-as-separate-process.md), [ADR 0005](../adr/0005-embedded-preview.md)). |
| `validation`, `diff`, `code`, `lsp` | Validation against `zarvan_core/schemas.dart`, diffs, code view and language-server support. |
| `project`, `prefs`, `plugins`, `bootstrap` | Project handling, preferences and plugins. |
| `tools` | Integrated Asset Viewer and Database Editor desktop screens. |

## Shared Studio UI

The reusable UI contracts, default desktop components, and light/dark theme are
part of this package. Import `package:zarvan_studio/studio_ui.dart` for UI types
or `package:zarvan_studio/zarvan_studio.dart` for the Studio app, UI, and
extension API together.

Studio edits through the same undoable command model as the API
([ADR 0002](../adr/0002-command-model-in-engine-core.md)), so what you do by
hand and what an agent does produce identical diffs.

## Extension points

Applications that assemble Studio can import `ZarvanStudioApp` and the supported
extension API from `package:zarvan_studio/zarvan_studio.dart`. The extension
contract is part of the Studio package, alongside the app and UI library.
Register a `StudioPlugin` before opening editor screens
to add component schemas, graph node kinds, inspector
controls, package-owned project pages, or Preview setup. A plugin can override
one field schema using `'<component>.<field>'` without copying the component's
full schema; later plugins win. Package pages appear when their owner package
is declared by the project and their optional `isAvailable` callback accepts
that project. A setup page can opt into appearing before its dependency is
installed. Its builder receives the package name, project root, and
callbacks to open a project document, stage a terminal command, or show project
problems. The page owns its layout and can provide its own navigation and
settings; Studio hosts it in the document workspace. Opening a document from a
package page switches the workspace to that document; the package page remains
available from the **Packages** view.

### Package-owned project pages

For example, a game package can give a trigger payload a concrete shape while
leaving the rest of the engine's `triggerZone` schema intact:

```dart
import 'package:zarvan_core/schemas.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

StudioPlugins.register(
  StudioPlugin(
    name: 'my_game',
    fieldSchemas: {
      'triggerZone.data': FieldSchema(
        'data',
        FieldType.object,
        properties: [
          FieldSchema('checkpointId', FieldType.string, required: true),
          FieldSchema('spawnPoint', FieldType.string),
        ],
      ),
    },
  ),
);
```

The override flows into the regular inspector, entity palette templates, and
Studio's project-level validation. Its key must name an existing top-level
component field, and the replacement schema's name must match that field.

A preview callback can register runtime components before loading a level and
add systems before or after the standard platformer system pack. Schemas
describe editor fields; the callback must still register the actual runtime
component types and systems. At the post-system stage, callbacks can also
configure `PreviewSetupContext.runtime`: the scene camera, follow target/rig,
viewport, background, ambient lighting, a `DayNightCycle` for time/weather
lighting, debug rendering, per-tick updates, and world-space tap/pointer/drag
handlers. It can also take the game's `InputController` and camera-shake
intensity; its action state is attached to the selected input entity (the
`player` by default), so systems read the same action names and bindings.
Set `runtime.postFx = game.postFx` to pass the game's live `ShaderPostFx`
settings through the same `ShaderPostProcessed` renderer.
Assign the same `DayNightCycle` state
the game supplies from its active `Scene` to match runtime ambient brightness
and tint.
The preview automatically reads render pacing and world bounds from
`assets/game_config.json`. **Run game** remains the project's runtime path and
includes its own scene setup and code.

```dart
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:zarvan_rendering/zarvan_rendering.dart' show DayNightCycle;
import 'package:zarvan_flutter/zarvan_flutter.dart'
    show Camera, InputController;
import 'package:zarvan_studio/zarvan_studio.dart';

final gameEditorPlugin = StudioPlugin(
  name: 'my_game',
  previewSetup: (setup) {
    switch (setup.stage) {
      case PreviewSetupStage.beforeLevelLoad:
        registerGameComponents(setup.world); // game-owned registration
      case PreviewSetupStage.beforePlatformerSystems:
        setup.world.addSystem(GameInputSystem());
      case PreviewSetupStage.afterPlatformerSystems:
        setup.world.addSystem(GameEncounterSystem());
        final runtime = setup.runtime;
        if (runtime != null) {
          runtime.camera = Camera(
            x: setup.world.width / 2,
            y: setup.world.height / 2,
          );
          runtime.cameraFollowEntity = setup.namedEntities['hero'];
          runtime.dayNightCycle = DayNightCycle();
          final input = InputController();
          input.bind(LogicalKeyboardKey.keyE, 'interact');
          runtime.inputController = input;
          runtime.inputControls = const [
            PreviewInputControl(action: 'left', label: 'Left'),
            PreviewInputControl(action: 'jump', label: 'Jump'),
            PreviewInputControl(action: 'right', label: 'Right'),
            PreviewInputControl(action: 'interact', label: 'Interact'),
          ];
          runtime.inputEntity = setup.namedEntities['hero'];
          runtime.screenShakeIntensity = 0.6;
          runtime.onWorldTap = (position) =>
              handlePreviewTap(setup.world, position);
          runtime.onPostTick = updateSceneState;
        }
    }
  },
);
StudioPlugins.register(gameEditorPlugin);
```

`registerGameComponents`, `GameInputSystem`, `GameEncounterSystem`,
`updateSceneState`, and `handlePreviewTap` are supplied by the host game.
Register the plugin before launching Studio. The preview calls the setup once
at each stage for each new preview world. Keep these settings aligned with the
active game's `Scene.createCamera`, `dayNightCycle`, `handleTap`, and tick logic.

```dart
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

void main() {
  registerZarvanAdsStudio();
  runApp(const ZarvanStudioApp());
}
```

Studio owns the Ads setup page and registers it by default. It edits the game's
`.env` settings, guides developers through adding `zarvan_ads` when it is
missing, and does not depend on the Ads runtime package. The registration API
is exported from `package:zarvan_studio/zarvan_studio.dart` for other Studio
hosts.

Inside its page, a package can open project files through
`project.openDocument`, and can use `project.openTerminalCommand` and
`project.openProblems` for shared Studio actions. The context also exposes
`saveRequests`, which lets a page handle Studio's configured Save shortcut with
its own save workflow. Plugins are trusted in-process
code, not a sandbox.

## Ads project settings

The built-in Ads page edits AdMob and Tapsell `.env` settings, preserves
unrelated keys and comments, detects external edits, and reports unsaved state
to Studio. See the [`zarvan_ads` guide](zarvan_ads.md) for the runtime service
and platform setup.

See the [Studio user guide](../studio/user-guide.md) and
[Build your first level](../studio/first-level.md).

## Links

- [Source and README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_studio)
- [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_studio/CHANGELOG.md)

- [All packages](../packages.md)


## Dart debugging

The code editor hosts an inline Dart SDK debug adapter. Project editors
share a persistent breakpoint store. Launch and attach use the Dart SDK
located by Studio's SDK locator. The debugger supports stepping, stack
frames, source navigation, read-only variable inspection and output.
See the [Studio user guide](../studio/user-guide.md#dart-debugger) for
session controls and process ownership.


## Dart debugging

The code editor hosts an inline Dart SDK debug adapter. Project editors
share a persistent breakpoint store. Launch and attach use the Dart SDK
located by Studio's SDK locator. The debugger supports stepping, stack
frames, source navigation, read-only variable inspection and output.
See the [Studio user guide](../studio/user-guide.md#dart-debugger) for
session controls and process ownership.
