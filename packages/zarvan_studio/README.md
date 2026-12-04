# ZARVAN Studio

ZARVAN Studio is the Flutter desktop workspace for authoring games built with
the ZARVAN engine. It includes the game project editor, Database Editor, and
`.zarvanasset` Asset Viewer. The desktop tools share the `zarvan_ui` component
system.

## Run

From this repository, resolve the local package overrides and launch for the
current desktop platform:

```sh
cd packages/zarvan_studio
flutter pub get
flutter run -d macos
```

Use `linux` or `windows` for the corresponding desktop target. Open a project or
choose a tool from the Studio home screen. macOS registers `.zarvanasset` files
to open in Studio. The standalone app keeps Home in the main window and opens
each project in a separate native window at about two-thirds of the available
screen; the project's Home button brings the main window forward while leaving
the project open.

Applications that assemble Studio can import
`package:zarvan_studio/zarvan_studio.dart`, register their `StudioPlugin`s, and
launch `ZarvanStudioApp`. The same entry point is used by Studio's desktop
runner. See the [Studio package guide](../../docs/packages/zarvan_studio.md) for
component and per-field schemas, graph nodes, inspector controls, package-owned
project pages, staged Preview setup, and runtime camera, viewport, and per-tick
hooks. Feature packages can keep their page UI in a companion package and
register it from a Studio host. The standalone Studio includes the Ads companion
by default; see [`zarvan_ads_studio`](../zarvan_ads_studio/README.md).

Desktop release scripts bundle the compiled ZARVAN CLI and its templates so the
standalone Create Project wizard works without a separate global CLI install.
