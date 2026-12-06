# zarvan_tools

CLI for scaffolding and updating Flutter games built on `zarvan_core`.

## Install

```bash
dart pub global activate --source git https://github.com/arashrasoulzadeh/zarvan.git --git-path packages/zarvan_tools
```

## Create a new game

```bash
zarvan create my_game
cd my_game
flutter run
```

Choose a starter with `--template default_game` (platformer, the default) or `--template topdown_game` (top-down movement and pickups, no genre package) or `--template strategy_game` (turn-based skirmish against an AI, using `zarvan_gameplay`) or `--template idle_game` (an idle/incremental game defined by one JSON file, using `zarvan_gameplay`).

Options: `--template`, `--org com.yourcompany`, `--output-dir path/to/parent`, `--ref <branch-or-tag>` to pin `zarvan_core` to something other than `main`.

## Run a configured build pipeline

`zarvan build` reads `zarvan.build.yaml` from the game project root. The first
runner supports dependency-aware command steps and built-in asset validation,
packing, and remote-manifest steps (`zarvan.assets.validate`,
`zarvan.assets.pack`, and `zarvan.assets.remote-manifest`). See the [pipeline reference](https://meetarash.ir/zarvan/reference/cli/#build)
for the versioned YAML schema and examples.

Interactive terminals show overall progress and the active step. Pass `--json`
to stream structured JSONL events for an agent or build panel. Declared step
inputs and outputs enable local caching; run events are also kept in
`.zarvan/build/runs.jsonl`.

For asset packs, declare ownership in `zarvan.assets.yaml`; configure the pack
step in this pipeline and include the generated `assets/packs/` directory in
the game's Flutter assets. Run `zarvan assets migrate` for a read-only
inventory/proposal, or pass `--write` to save the proposed manifest (all
inventoried files start in `shared` and should be reviewed for scene ownership).

## Update an existing game's engine version

Run from inside a project created by `zarvan create`:

```bash
zarvan upgrade --ref main
```

## Lint a level/content file

Validates a JSON file against the content DSL (`Level.validate` in
`zarvan_core`) without running the game — useful in CI or for an
agent to check a level file it just authored:

```bash
zarvan lint assets/level1.json
```

Exits 0 with a summary on success, or 1 with the specific error (e.g.
`entities[2].components["position"] must be an object`) on failure.

Add `--render <path.png>` to also rasterize the level's `TileMap` (solid/
one-way/slope tiles color-coded, entities marked as dots) so a human or
an agent can see the level's shape without running the game.

Add `--playable` to flood-fill the level's non-solid tiles from its
spawn entity (a positioned entity named with "player" or "spawn" in
it) and report any other entity that isn't reachable — catches a
level authoring mistake like an item or exit accidentally sealed off
behind solid tiles. This is tile connectivity, not physics: it can't
tell a gap too wide to jump from one that's crossable, so it's not a
substitute for actual playtesting.

## Work with the game database

Each project gets its own random AES-256 key. Run this once from the game
project (or pass `--project <folder>`):

```bash
zarvan db keygen
zarvan db key-status --json
zarvan db create
zarvan db insert --collection questions --args '{"document":{"_id":"space.earth","categoryId":"space","answer":"Earth"}}'
zarvan db find --collection questions --field categoryId --value space
zarvan db export --collection questions
```

`keygen` stores the key in the project's ignored `.env` with owner-only file
permissions on macOS/Linux; it never prints the key. The MCP server reads the
selected project's `ZARVAN_DB_KEY` from `.env` on each operation, falling back
to the process environment only if the project has no key. Database writes use
the same preview, undo, and safety pipeline as the other engine operations. The key is for local
CLI/MCP tools; a shipped game must use the platform's secure key storage.

## Pack sprite sheets

Packs every image under a directory into one sprite sheet + region
manifest (`GameConfig.packedAtlasId`'s expected input), using a
MaxRects bin-packing algorithm:

```bash
zarvan pack-assets --input art/sprites --output-image assets/packed/atlas.png
```

- `--input`/`-i` — directory to scan recursively for `.png`/`.jpg`/`.jpeg`/`.bmp`/`.gif` images.
- `--output-image`/`-o` — where to write the packed PNG (default `assets/packed/atlas.png`).
- `--output-manifest`/`-m` — where to write the region JSON (defaults to `--output-image` with a `.json` extension).
- `--padding` — transparent pixels between packed regions, to avoid texture-filtering bleed (default `2`).
- `--max-width` — starting width hint for the packer; it grows the sheet if needed, this isn't a hard cap (default `2048`).
- `--max-atlas-size` — optional hard square limit. With grouped packing, automatic builds default to `2048`; each page retains source resolution and gets its own indexed image and manifest. A source image larger than the limit fails with its path instead of being resized.
- `--scales` — comma-separated resolution tiers, e.g. `"1.0,0.5,0.25"`, each packed to its own sheet+manifest pair with an `@<scale>x` suffix (e.g. `atlas@0.5x.png`) for a mobile game to load a smaller sheet at lower screen density instead of always paying full source-resolution texture memory. Picking which tier to load at runtime is the consuming game's decision, not this command's.

For category or room assets, pack each directory that directly contains
images into bounded atlas pages and generate a catalog. Catalog v2 records
which page owns each image, so `SpriteAtlasCatalog.groupForAsset` selects one
page and `loadGroup` loads only that page:

```bash
zarvan pack-assets --input assets/images \
  --group-by-directory \
  --group-depth 1 --group-id-prefix collections \
  --output-directory assets/packed/images \
  --catalog assets/packed/images/catalog.json \
  --source-prefix assets/images --output-prefix assets/packed/images \
  --format webp --scales 1.0 --max-atlas-size 2048
```

`--exclude <directory>` can be repeated to leave out groups such as `home` or
`logo`. `--format webp` creates compact lossy WebP sheets; the default is PNG.
`--quality 1..100` sets WebP quality (default 85).
`--group-by-directory` records relative image paths as region names so equal
filenames in different folders do not collide. `--group-depth` selects group
folders at a fixed depth and recursively packs their contents; omit it to pack
each image-containing directory separately. Use `--group-id-prefix` and
`--append-catalog` to merge multiple source roots into one catalog. Add the
generated output folder to Flutter assets.

Builds can run this automatically when `assets/game_config.json` contains:

```json
{
  "autoPackAssets": true,
  "packedAtlasGroups": [
    {"source": "assets/images/collections", "depth": 1, "idPrefix": "collections"},
    {"source": "assets/images/football/world-top-10", "depth": 1, "idPrefix": "football/world-top-10"}
  ],
  "packedAtlasGroupsDirectory": "assets/packed/images",
  "packedAtlasGroupsCatalog": "assets/packed/images/catalog.json",
  "packedAtlasGroupsCacheDirectory": ".zarvan/cache/atlas-packs",
  "packedAtlasGroupsQuality": 95,
  "packedAtlasGroupsMaxSize": 2048,
  "packedAtlasGroupsScales": "1.0",
  "packedAtlasGroupsFormat": "webp",
  "packedAtlasGroupsExclude": ["home", "logo"]
}
```

`zarvan build-release` packs these groups before building. The generated atlases
are fingerprinted with MD5 source hashes and build options; unchanged groups
are restored from the cache directory without running the packer again. For
other Flutter targets, run `zarvan pack-configured-assets` before the Flutter
build. The ordinary `flutter run` command does not invoke Zarvan's build step.


Full command reference (including `build-release` and `studio`): <https://meetarash.ir/zarvan/reference/cli/>.
