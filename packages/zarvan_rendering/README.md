# zarvan_rendering

The Flutter-backed rendering package for ZARVAN. It owns the world renderer,
cameras, sprites, animation, text and shape drawing, lighting, shaders, visual
effects, render-facing ECS components, and their systems. It reads shared game
state from `zarvan_core`; it does not own scene lifecycle, input, audio, or
gameplay rules.

```dart
import 'package:zarvan_rendering/zarvan_rendering.dart';
```

`zarvan_flutter` composes this package into the game and scene lifecycle.
