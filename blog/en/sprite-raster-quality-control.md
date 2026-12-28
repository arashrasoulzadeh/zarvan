---
title: "Tune sprite raster cost without changing gameplay"
description: "An opt-in sprite render scale reduces GPU pixel coverage on constrained devices while preserving gameplay positions and simulation."
date: "2026-12-19"
---
Large sprites can make a 2D game GPU-bound even when simulation and draw submission are inexpensive. ZARVAN now exposes `EngineView.spriteRenderScale` so a game can trade some sprite detail for lower raster work on constrained devices.

The setting scales rendered sprite width and height while preserving world positions, anchor offsets, camera behavior, collisions, and simulation. The default `1.0` keeps existing visuals. A value of `0.75` draws each sprite at three quarters of its width and height, covering roughly 56% of its former pixel area; `0.5` covers roughly 25%. The setting also applies to normal-mapped sprites and animation crossfades.

```dart
EngineView(
  // ...
  spriteRenderScale: 0.75,
)
```

This is an opt-in quality control, not a universal performance promise. Measure raster time and inspect image quality on the devices your game targets before choosing a value. See the [rendering guide](../../docs/concepts/rendering.md#lower-sprite-raster-cost) for details.

The engine also provides the opt-in `autoSpriteLod: true` flag. It limits the projected longest side of world-space sprites to `spriteLodMaxDimensionPx` (128 logical pixels by default), while leaving screen-space HUD sprites and sprites that already span the viewport on both axes unchanged. It defaults to `false` because it may alter the intended appearance of large characters or artwork.

## SM S731B experiment

| Setting | Sprites | Raster median / P95 | Estimated pixel coverage | Draw calls |
|---|---:|---:|---:|---:|
| `spriteRenderScale: 1.0` (control) | 20,000 | `10.123 / 13.556 ms` | `48.33×` viewport | 1 |
| `spriteRenderScale: 0.75` | 20,000 | `3.446 / 11.143 ms` | `27.21×` viewport | 1 |
| `autoSpriteLod: true` (`32 px` cap, single run) | 20,000 | `8.196 / 12.154 ms` | — | 1 |

We ran the same 5-second profile-mode Bunnymark workload at 20,000 sprites on the physical SM S731B, with 30 warmup frames and Vulkan/Impeller. At `0.75`, median raster time fell about 66%, while P95 fell about 18%. Estimated sprite pixel coverage fell from `48.33×` to `27.21×` the viewport, and both runs kept one sprite draw call.

We also tested the automatic flag in the same game with a deliberately low 32 logical-pixel threshold, since the Bunnymark sprite is only 37 pixels high and the default 128-pixel threshold would leave it unchanged. This is a single run, and the control ran earlier; treat it as directional evidence. The [experiment summary](../../docs/data/sprite-lod-android-sm-s731b-2026-12-19.json) keeps these numbers separate from the official cross-engine benchmark.
