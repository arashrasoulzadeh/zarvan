# Desktop apps

ZARVAN Studio is the desktop application package. Its home screen brings the
project editor and the shared desktop tools together. Build it on its target
operating system; Flutter does not cross-compile desktop releases.

## ZARVAN Studio

The visual authoring environment for ZARVAN games. It edits levels, graphs,
animations, and project assets, validates content, and supports play-testing.

- Package: [`zarvan_studio`](packages/zarvan_studio.md)
- User guide: [Studio user guide](studio/user-guide.md)
- Targets: macOS, Windows, and Linux (build on the matching OS).
- Source command: `cd packages/zarvan_studio && flutter run -d macos`

### Desktop apps inside Studio

Each tool opens from the Studio workspace and uses the shared desktop shell and
`zarvan_ui` component system.

#### Game project editor

Open or create a game project to edit levels, graphs, animations, and project
assets, validate content, and run play-tests.

#### Database Editor

Browse collections, filter documents, edit JSON fields, and save ZARVAN database
snapshots or quiz content JSON. The editor can create a new snapshot and manage
collections and documents. See the [database editor guide](studio/database-editor.md).

#### Asset Viewer

Open `.zarvanasset` packs to inspect archive entries, image previews, atlas crop
regions, JSON and text, binary previews, sizes, and integrity details. Finder can
open registered `.zarvanasset` files directly in Studio. See [ZARVAN asset packs](concepts/zarvan-assets.md).

See the [package map](packages.md) for runtime packages and the engine's
dependency graph.
