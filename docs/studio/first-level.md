---
title: "Build your first level"
description: "Step-by-step walkthrough to create, inspect, validate, and preview your first ZARVAN level in ZARVAN Studio and with the zarvan CLI."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_STUDIO · ZARVAN_CLI · WALKTHROUGH · LEVEL JSON</p>

# Build your first level

A level is a JSON file of entities, each with components. In this walkthrough
you make a small one: a ground made of tiles, one step to jump onto, and a
player standing on it. You do it twice, once in the studio and once with the
command line; both produce the same file, and every CLI command below is
verified by `packages/zarvan_cli/test/first_level_tutorial_test.dart`.
</div>

## Prerequisites

- A ZARVAN game project created with `zarvan create my_game` (or opened in ZARVAN Studio), containing `pubspec.yaml` and `assets/levels/`.
- Either ZARVAN Studio (`cd packages/zarvan_studio && flutter run -d macos`) or the `zarvan` CLI installed on your `PATH`.

## 1. Make the file

In your game project, create `assets/levels/level1.json` containing:

```json
{ "entities": [] }
```

In Studio, refresh **Project Explorer** (or create the level from the project
explorer) and click `assets/levels/level1.json` to open it in the Level Editor.

## 2. The ground

**Studio:** open the level, search the palette for `tileMap`, pick it and click
the canvas. Rename the entity to `ground`. In the inspector set `cols` `8`,
`rows` `3`, `tileWidth` `16`, `tileHeight` `16`, and add `1` to `solidTileIds`.

**Command line:**

```bash
zarvan studio add-entity assets/levels/level1.json --name ground --component position --component tileMap
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field cols --value 8
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field rows --value 3
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field tileWidth --value 16
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field tileHeight --value 16
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field solidTileIds --value '[1]'
zarvan studio set-field assets/levels/level1.json --entity ground --component tileMap --field tiles \
  --value '[0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 1,1,1,1,1,1,1,1]'
```

`tiles` is the grid read row by row; `1` is a solid tile and `0` is empty. Here
the bottom row (`row = 2`) is floor.

## 3. A step

**Studio:** choose the brush tool (`Paint`), pick tile `1` and click the square
above the floor, fourth from the left (`col = 3`, `row = 1`).

**Command line:**

```bash
zarvan studio paint-tile assets/levels/level1.json --entity ground --col 3 --row 1 --tile-id 1
```

## 4. The player

**Studio:** pick `position` in the palette, click the canvas near the left,
rename the entity to `player`, and set `x` `24` and `y` `16` in the inspector.

**Command line:**

```bash
zarvan studio add-entity assets/levels/level1.json --name player --component position
zarvan studio set-field assets/levels/level1.json --entity player --component position --field x --value 24
zarvan studio set-field assets/levels/level1.json --entity player --component position --field y --value 16
```

!!! tip "Why naming the entity `player` matters"
    Studio's live **Preview** (`PreviewWorld`) looks up `named['player']`,
    attaches `InputState` to it, and sets `cameraFollowEntity` to it
    automatically. `zarvan lint --playable` also looks for an entity whose name
    contains `player` or `spawn`.

## Resulting level JSON

After the four steps above, `assets/levels/level1.json` has this minimal valid
structure:

```json
{
  "entities": [
    {
      "name": "ground",
      "components": {
        "position": { "x": 0, "y": 0 },
        "tileMap": {
          "cols": 8,
          "rows": 3,
          "tileWidth": 16,
          "tileHeight": 16,
          "solidTileIds": [1],
          "tiles": [
            0, 0, 0, 0, 0, 0, 0, 0,
            0, 0, 0, 1, 0, 0, 0, 0,
            1, 1, 1, 1, 1, 1, 1, 1
          ]
        }
      }
    },
    {
      "name": "player",
      "components": {
        "position": { "x": 24, "y": 16 }
      }
    }
  ]
}
```

## 5. Check it (`validate` and `zarvan lint`)

Run project-wide schema validation with `zarvan studio validate`:

```bash
zarvan studio validate .
```

Expected output when valid (exit code `0`):

```text
assets/levels/level1.json: OK (2 entities)
1 level(s): 0 error(s), 0 warning(s).
```

Pass `--strict` to also fail on warnings. You can also inspect a single level
file directly with `zarvan lint`, check reachability from the spawn entity, and
rasterize a structural PNG preview:

```bash
zarvan lint assets/levels/level1.json
zarvan lint assets/levels/level1.json --playable --render preview.png
```

| Command | Checks / Outputs | Exit code |
|---|---|---|
| `zarvan studio validate .` | Validates all `assets/levels/*.json` files against `zarvan_schema` component schemas. | `0` if 0 errors (or `--strict` with 0 warnings) |
| `zarvan lint <file>` | Checks JSON syntax, component schemas, and loadability (`Level.validate`). | `0` when loadable and valid |
| `zarvan lint <file> --playable` | Adds a conservative walk/fall/jump reachability check from the `player`/`spawn` entity over the `TileMap`. | `1` if any positioned entity is unreachable |
| `zarvan lint <file> --render <png>` | Rasterizes the `TileMap` and entity markers to a PNG image without running Flutter. | `0` on valid render |

In Studio, the **Problems** panel runs the same schema checks live as you edit
and highlights the entity, component, and field when you click an issue.

## 6. Live Preview tips

When validation passes, press the **Preview** (Play) button in the level toolbar
or lower dock to run the level inside Studio's embedded `EngineView`:

- **No save required:** `PreviewWorld` builds directly from the in-memory document, so unsaved edits run immediately.
- **Controls:** use **Arrow keys** or **A**/**D** to move, **Space**, **W**, or **Up** to jump, or hold the on-screen **Left**, **Jump**, and **Right** buttons.
- **Fit width:** scales the entire `TileMap` width (`cols * tileWidth`) into the preview viewport so small or wide levels stay framed without manual camera tuning.
- **Textures:** toggles declared sprite sheets from `assets/studio_atlases.json` on and off (disabled when no atlases are declared).
- **Profiler:** displays live `WorldProfiler` step timings, entity counts, and `FrameStats` FPS overlays in the corner of the preview.
- **Run game (rocket icon):** launches your project's own Flutter binary in a separate process with `--dart-define=PLAYTEST_LEVEL=...` when you want to test full game-specific scenes and audio outside the platformer preview.

## Next steps

- [Studio user guide](user-guide.md) — tools, shortcuts, brushes, prefabs, and advisory locks
- [Component reference](../reference/components.md) — every serializable component and field schema
- [Tutorial 1: A tiny platformer](../tutorials/01-hello-world.md)
- [Content as data](../concepts/content-as-data.md)
