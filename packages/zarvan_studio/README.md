# ZARVAN Studio

ZARVAN Studio is the Flutter desktop workspace for authoring games built with
the ZARVAN engine. It includes the game project editor, Database Editor, and
`.zarvanasset` Asset Viewer. The package includes its reusable desktop UI,
extension API, and built-in Ads setup page.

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
component and per-field schemas, graph nodes, inspector controls, project pages,
staged Preview setup, runtime camera, viewport, and per-tick hooks. The same
package exports its UI library through `studio_ui.dart` and includes the Ads
settings page; ad delivery remains in [`zarvan_ads`](../zarvan_ads/README.md).

Desktop release scripts bundle the compiled ZARVAN CLI and its templates so the
standalone Create Project wizard works without a separate global CLI install.

### Verify editor reliability

Run `flutter analyze --fatal-infos` and `flutter test` from this package.
The language-server and debugger protocol regression suites
(`test/lsp_client_test.dart` and `test/dap_session_test.dart`) cover
fragmented messages, disconnected transports, concurrent requests, and late
responses. Failed connections reject pending requests and release their input
subscriptions; an unanswered LSP request times out after 60 seconds by default.
Debug attach also waits for SDK adapters to discover existing threads and
reapplies configured breakpoints once those threads are available.

### Build service

Open **Project tools → Build service** to connect to a trusted build service.
The panel displays run history and live events, requests cancellation and
saves verified file artifacts. The service must already be running. See the
[build service guide](../../docs/tools/build.md#trusted-build-service) for setup
and security requirements.

### macOS build phase

The Xcode `Flutter Assemble` shell phase intentionally runs on every native
build: Flutter owns the incremental dependency graph, and its generated input
and output file lists and tripwire are retained. The Xcode phase explicitly
sets `alwaysOutOfDate` rather than relying on an empty generated output list
(which causes an ambiguous Xcode warning). This does not disable Flutter's
incremental compilation or promise that the native build phase will be skipped.

### Release packaging

Run `bash tool/package_linux.sh build/dist -- --dart-define="NAME=two words"`
(or the corresponding Windows/macOS script). Each argument after the output
directory is forwarded separately; legacy FLUTTER_ARGS accepts shell-style quoting via Python shlex (no eval).
Windows requires ZIP; providing WIX_SOURCE requires WiX. Linux always writes
an AppDir archive; REQUIRE_APPIMAGE=1 additionally requires appimagetool.
The native release CI verifies unsigned packages and launches the app; signing,
notarization and installer credentials are separate distribution prerequisites.
