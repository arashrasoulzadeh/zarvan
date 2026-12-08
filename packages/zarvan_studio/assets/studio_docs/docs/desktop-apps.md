---
title: "Desktop apps"
description: "ZARVAN Studio desktop workspace — visual level editor, graph editor, Database Editor, .zarvanasset Asset Viewer, and platform build/CLI workflows."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">MACOS · WINDOWS · LINUX · FLUTTER DESKTOP</p>

# Desktop apps &amp; ZARVAN Studio

ZARVAN Studio is the native desktop workspace with a bundled `zarvan` CLI. Its home screen brings the visual project editor, Database Editor, and `.zarvanasset` Asset Viewer into one shell; the Studio package includes its UI toolkit and extension API.
</div>

<div class="zv-window-frame" markdown>
<div class="zv-window-bar"><span class="zv-window-dots"><i></i><i></i><i></i></span><span>ZARVAN Studio — platformer_demo / level1.json</span></div>

![ZARVAN Studio desktop level editor](img/studio-level-editor.png)
</div>

## ZARVAN Studio

The visual authoring environment for ZARVAN games. It edits levels, graphs, animations, and project assets, validates content, and supports live play-testing. In the standalone desktop runner, the Home screen stays in the main window while each project opens in its own native window (`desktop_multi_window`); the built-in Ads setup page is registered by default. Build Studio on its target operating system; Flutter does not cross-compile desktop releases.

- Package: [`zarvan_studio`](packages/zarvan_studio.md)
- Extension API: included in [`zarvan_studio`](packages/zarvan_studio.md#extension-points)
- User guide: [Studio user guide](studio/user-guide.md)
- Targets: macOS, Windows, and Linux (build on the matching OS)
- Source command: `cd packages/zarvan_studio && flutter run -d macos`

## Desktop tools inside Studio

Each tool opens from the Studio workspace and shares the desktop shell and its built-in component system.

<div class="zv-agent-grid" markdown>

<div class="zv-agent-card" markdown>
### Game project editor
Open or create a game project to paint tiles, place entities with atlas sprite &amp; parallax previews, group &amp; lock scene layers, edit dialogue graphs and animation clips, validate content, and run live play-tests.

[User guide →](studio/user-guide.md)
</div>

<div class="zv-agent-card" markdown>
### Database Editor
Browse collections, filter documents, edit JSON fields with backup-protected writes, and save ZARVAN database snapshots or quiz content JSON. Create new snapshots and manage collections cleanly.

[Database Editor guide →](studio/database-editor.md)
</div>

<div class="zv-agent-card" markdown>
### Asset Viewer
Open `.zarvanasset` packs to inspect archive entries, image previews, atlas crop regions, JSON and text, binary previews, sizes, and integrity hashes. macOS Finder can open registered `.zarvanasset` files directly in Studio.

[Asset packs concept →](concepts/zarvan-assets.md)
</div>

</div>

## Run and build on macOS, Windows, and Linux

Run Studio from source on the matching desktop target (`Dart ^3.10.8` in `packages/zarvan_studio`):

```bash
cd packages/zarvan_studio
flutter pub get

# Pick the command matching your host OS:
flutter run -d macos
flutter run -d windows
flutter run -d linux
```

To build a release binary or distributable package (each release script bundles a self-contained `zarvan` CLI and its starter templates via `tool/bundle_zarvan_cli.sh`):

| Target | ZARVAN release command | Packaging script | Output artifacts |
|---|---|---|---|
| macOS (12+) | `zarvan build-flutter macos --project-dir packages/zarvan_studio --release` | `./tool/package_macos.sh` | `build/dist/EngineStudio-<version>.dmg` (+ `.sha256`), `build/macos/Build/Products/Release/zarvan_studio.app` |
| Windows | `zarvan build-flutter windows --project-dir packages/zarvan_studio --release` | `./tool/package_windows.sh` | `build/dist/EngineStudio-<version>-windows.zip` (+ `.sha256`, optional `.msi` with WiX) |
| Linux | `zarvan build-flutter linux --project-dir packages/zarvan_studio --release` | `./tool/package_linux.sh` | `build/dist/EngineStudio-<version>.AppDir.tar.gz` (+ `.sha256`, optional `.AppImage` with `appimagetool`) |

!!! note "Desktop cross-compilation is not supported"
    Flutter requires building each desktop binary on that operating system with its desktop toolchain enabled. Release scripts under `packages/zarvan_studio/tool/` are not code-signed or notarized by default.

## `.zarvanasset` &amp; asset CLI workflows

While Studio's **Asset Viewer** inspects `.zarvanasset` archives visually (entries, image previews, atlas crop rectangles, JSON/text, binary previews, and SHA-256 hashes), `zarvan_tools` handles manifest migration, packing, and atlas inspection from the terminal:

```bash
# 1. Dry-run inventory of loose assets, then write zarvan.assets.yaml
zarvan assets migrate --project-dir .
zarvan assets migrate --project-dir . --write

# 2. Run zarvan.build.yaml pipeline steps (zarvan.assets.validate + zarvan.assets.pack)
#    Produces assets/packs/shared.zarvanasset, scenes/*.zarvanasset, groups/*.zarvanasset, catalog.json
zarvan build

# 3. Inspect project atlases and named crop regions
zarvan asset index
zarvan asset atlas-regions hero

# 4. Pack sprite sheets directly (or run configured groups from assets/game_config.json)
zarvan pack-assets --input art/sprites --output-image assets/packed/atlas.png
zarvan pack-configured-assets
```

## Database CLI workflows

Studio's **Database Editor** edits unencrypted `zarvan_core/database.dart` JSON snapshots and quiz content JSON visually. For encrypted game databases protected with AES-256-GCM under `.zarvan/databases/`, use the matching `zarvan db` CLI commands:

```bash
# Generate a per-project 256-bit ZARVAN_DB_KEY in .env (owner-only, gitignored)
zarvan db keygen
zarvan db key-status --json

# Create the encrypted database and manage collections/documents
zarvan db create
zarvan db insert --collection questions \
  --args '{"document":{"_id":"space.earth","categoryId":"space","answer":"Earth"}}'
zarvan db find --collection questions --field categoryId --value space
zarvan db list --collection questions --limit 20
zarvan db collection-names
zarvan db export --collection questions
```

!!! warning "Encrypted snapshots in the GUI"
    The Database Editor opens plain ZARVAN snapshots and unencrypted quiz content JSON. Encrypted quiz assets or `.zarvan/databases/` snapshots must be decrypted (or exported via `zarvan db export`) before opening them in the GUI editor.

## Next steps

- [Studio user guide](studio/user-guide.md) — level editor tools, inspector, graphs, animation clips, code editor, and play-test
- [Studio status &amp; open work](studio/studio.md) — shipped vs remaining Studio work and how to run `zarvan_studio` tests
- [Database Editor guide](studio/database-editor.md) — backup-protected JSON editing and collection management
- [ZARVAN asset packs](concepts/zarvan-assets.md) — manifest format, lazy group packs, and remote range delivery
- [Package map](packages.md) — runtime packages and the engine's one-way dependency graph
