# zarvan_rendering

`zarvan_rendering` owns ZARVAN’s Flutter-backed 2D renderer: cameras, sprites, animation, text and shape drawing, lighting, shaders, visual effects, render-facing ECS components, and their systems. It reads shared world data from `zarvan_core` and uses `zarvan_physics` for spatial queries such as tile shadow raycasts. It does not own game/scene lifecycle, input, audio, or gameplay rules.

```dart
import 'package:zarvan_rendering/zarvan_rendering.dart';
```

Register and install the renderer’s ECS types and systems explicitly:

```dart
registerCoreComponents(world);
registerPhysicsComponents(world);
registerRenderingComponents(world);
installPhysicsSystems(world);
installRenderingSystems(world);
```

`zarvan_flutter` composes the renderer with game and scene lifecycle. Its public barrel re-exports the rendering API for compatibility.
