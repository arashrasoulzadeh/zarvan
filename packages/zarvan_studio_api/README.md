# zarvan_studio_api

The stable Flutter API for Studio extensions. `zarvan_studio` and companion
packages such as `zarvan_ads_studio` share this package so feature packages can
own their Studio pages without depending on the full Studio application.

It exports `StudioPlugin`, package-owned project pages, component schema and
field-editor hooks, graph node extensions, runtime Preview setup, and
`PreviewInputControl` for game-specific on-screen actions. Project pages can
report dirty state so Studio can confirm before navigation or project exit, and
listen to `saveRequests` so their own forms handle the user's configured Save
shortcut. Listen to `projectManifestChanges` when page setup depends on
`pubspec.yaml`; Studio increments it after internal saves and external edits.
Import
`package:zarvan_studio/zarvan_studio.dart` for both the app and extension API,
or import `package:zarvan_studio_api/zarvan_studio_api.dart` when building a
companion extension. A page may set `ownerPackage` when its registering plugin
has a different name from the pub package that owns the page; Studio uses that
package name for Engine shortcuts and navigation grouping. Use `isAvailable` to
add project-specific availability rules. Set `showWhenDependencyMissing: true`
for setup pages that should appear before the owner package is installed. A page
that is already open stays mounted while its dependency is removed, so its dirty
state remains reachable. Studio also watches `pubspec.yaml` for external edits
and refreshes package-page availability and Engine dependency status without a
project reopen. Use `titleBuilder` and
`descriptionBuilder` to localize package-owned navigation metadata while
keeping static labels as fallbacks. Project page IDs must be non-empty and
unique within their plugin; registration rejects duplicate IDs before replacing
an existing plugin registration.

## Links

- [Studio package guide](../../docs/packages/zarvan_studio.md)
- [Package-owned Ads page](../../docs/packages/zarvan_ads_studio.md)
