# zarvan_studio_api

The stable Flutter API for Studio extensions. `zarvan_studio` and companion
packages such as `zarvan_ads_studio` share this package so feature packages can
own their Studio pages without depending on the full Studio application.

It exports `StudioPlugin`, package-owned project pages, component schema and
field-editor hooks, graph node extensions, and runtime Preview setup. Import
`package:zarvan_studio/zarvan_studio.dart` for both the app and extension API,
or import `package:zarvan_studio_api/zarvan_studio_api.dart` when building a
companion extension.
Package pages can opt into appearing before their dependency is installed for
setup flows, and Studio refreshes their availability when `pubspec.yaml` is
edited outside the app. Page builders can listen to `projectManifestChanges` to
refresh their own dependency-specific controls.

## Links

- [Studio package guide](../../docs/packages/zarvan_studio.md)
- [Package-owned Ads page](../../docs/packages/zarvan_ads_studio.md)
