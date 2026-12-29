---
title: "Adaptive offscreen shader resolution for steady 60 FPS"
description: "AdaptiveResolutionScaler and opt-in GameConfig fields keep heavy full-screen fragment shaders responsive on constrained devices without softening sprites or HUD."
date: "2026-12-30"
---
Full-screen post-processing and atmospheric fragment shaders can turn an otherwise light 2D game into a GPU bottleneck on mid-range phones or browser CanvasKit sessions. Dropping the entire viewport resolution hurts text, crisp pixel art, and HUD legibility. ZARVAN now ships **`AdaptiveResolutionScaler`** in `zarvan_core` alongside opt-in configuration fields in **`GameConfig`** so a game can dynamically trade only its *offscreen shader buffer* resolution to protect frame pacing.

## What was added

1. **Pure Dart `AdaptiveResolutionScaler` (`zarvan_core`)** — lives in `packages/zarvan_core/lib/src/rendering/adaptive_resolution_scaler.dart` and is exported from `package:zarvan_core/zarvan_core.dart`. Because it has zero Flutter dependencies, it works identically across engine packages, custom renderers, and headless unit tests.
2. **Declarative `GameConfig` fields (`zarvan_flutter`)**:
   - `adaptiveShaderResolution` (`bool`, default `false`) — preserves exact legacy fixed resolution until opted in.
   - `adaptiveShaderMinScale` (`double`, default `0.65`, asserted `0 < minScale <= 1.0`) — sets the lowest allowed resolution multiplier.

Both fields round-trip through `GameConfig.toJson()` and `GameConfig.fromJson()`, so teams (and tooling) can toggle adaptive scaling purely through `game_config.json`:

```json
{
  "title": "Atash Mehr",
  "worldWidth": 26880,
  "worldHeight": 1152,
  "adaptiveShaderResolution": true,
  "adaptiveShaderMinScale": 0.65
}
```

## How the scaler behaves

Rather than reacting violently to a single slow frame or a debugger pause, `AdaptiveResolutionScaler` tracks an exponential moving average (`emaFrameMs`) of measured frame durations:

- **Spike & pause guard:** Samples `<= 0` or `> maxSampleMs` (`100.0 ms` by default) are ignored completely so tab switches and breakpoints never trigger false downscaling.
- **Step down under sustained load:** When `emaFrameMs` rises above `lowFpsThresholdMs` (`19.2 ms`, roughly `52 FPS`), `scale` steps down gradually by `stepDown` (`0.03`), clamped to `minScale`.
- **Gentle recovery:** When `emaFrameMs` stays below `highFpsThresholdMs` (`14.5 ms`, roughly `69 FPS`), `scale` climbs back up by `stepUp` (`0.01`) toward `maxScale` (`1.0`).
- **Hysteresis band:** The gap between `14.5 ms` and `19.2 ms` keeps the shader buffer from oscillating back and forth every few frames.

```dart
final scaler = AdaptiveResolutionScaler(
  minScale: game.config.adaptiveShaderMinScale,
);

// Inside your offscreen capture or post-FX pass:
if (game.config.adaptiveShaderResolution) {
  scaler.recordFrameMs(elapsedMs.toDouble());
}
final capturePixelRatio = dpr * (game.config.adaptiveShaderResolution ? scaler.scale : 1.0);
```

## Keeping foreground art sharp

The scaler is designed specifically for **offscreen capture / post-FX buffers** (such as full-screen frost, bloom, or heat-haze passes). Your primary character sprites, tile layers, and screen-space HUD continue to render at full native device resolution.

## Verification

- `zarvan_core`: unit tests in `packages/zarvan_core/test/adaptive_resolution_scaler_test.dart` verify default state, invalid/pause sample ignoring, clamped downscaling on sustained `28 ms` frames, recovery on `12 ms` frames, and `reset()`.
- `zarvan_flutter`: unit tests in `packages/zarvan_flutter/test/adaptive_shader_config_test.dart` verify defaults, JSON round-tripping, and backward compatibility with legacy configs missing the new fields.
- Production usage: enabled in *Atash Mehr* via `game_config.json` to scale its `frozen_glass.frag` offscreen capture dynamically while keeping the hero and HUD crisp.

See the [rendering documentation](../../docs/concepts/rendering.md) and [CHANGELOG](../../CHANGELOG.md) for package references.
