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
to open in Studio.
