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

## Rendering performance

`EngineView` preserves depth ordering and skips sorting when collected draw
items are already ordered. Consecutive sprites in the same atlas region share
its source radius calculation for conservative viewport culling. Sprite scale,
camera zoom and render scale still affect the culling radius.

Use `FrameStats` for Dart paint and simulation timings and `FrameTimingMonitor`
for Flutter build and raster timings. See the [render benchmark results](../../docs/benchmarks.md#render-order-and-sprite-culling)
for the measured workloads and their limits.
