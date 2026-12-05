# zarvan_studio_api

**Runtime:** Flutter · **Audience:** Studio hosts and companion packages · **Depends on:** `zarvan_core`, `zarvan_flutter`, `zarvan_schema`

The public extension contract shared by the ZARVAN Studio application and
packages that contribute their own editor UI. Keeping the contract separate
lets a companion package depend on the Studio APIs without creating a cycle on
the full Studio app.

The API supports custom component schemas, field editors, graph node kinds,
project-specific page builders, and staged Preview configuration. Preview
extensions can set `inputControls` with the same logical action ids their game
systems read; this replaces the default Left/Jump/Right buttons, and an empty
list hides the on-screen controls. Project pages should call the context's
`onDirtyChanged` callback when their form has unsaved edits; Studio protects
page switches and project exit. Listen to `saveRequests` to handle the user's
configured Save shortcut with the page's own save workflow. `StudioPlugin`
pages can also listen to `projectManifestChanges` to refresh controls that
depend on `pubspec.yaml`; Studio increments it after internal saves and external
manifest edits. `StudioPlugin`
registration is per Flutter engine; a desktop host should register its
companion packages from the app entry point so each project window receives the
same registrations. Each `StudioProjectPage` can set `ownerPackage` to the pub
package that contributes it; Studio uses that name to group the page and match
its Engine shortcut to a declared dependency. Set
`showWhenDependencyMissing: true` for setup pages that help users add a missing
dependency. Use `isAvailable` when the page also depends on project
configuration. If `ownerPackage` is omitted, the
registering plugin's name is used, which suits a one-plugin-per-package setup.
Studio watches `pubspec.yaml` for external edits and refreshes package-page
availability and Engine dependency status without requiring a project reopen.
Keep `isAvailable` synchronous and side-effect free. If it throws, Studio reports
the extension error and hides that page instead of interrupting the project
workspace.
Custom field editors receive both the schema-derived `value` and
`hasStoredValue`. For optional fields, use both to distinguish a missing JSON
key from an explicit `null`; edits still go through the provided `set` callback.
Packages can provide `titleBuilder` and `descriptionBuilder` callbacks to
localize their navigation labels from the host `BuildContext`; static `title`
and `description` remain the fallback.
Page IDs must be non-empty and unique within a plugin. Registration validates
them before replacing an existing registration, so invalid IDs cannot silently
remove a previously working plugin.

```dart
import 'package:zarvan_ads_studio/zarvan_ads_studio.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

void main() {
  registerZarvanAdsStudio();
  runApp(const ZarvanStudioApp());
}
```

The Ads companion implements its settings page and opts into showing the page
before `zarvan_ads` is installed so it can guide project setup. The standalone
ZARVAN Studio registers that companion by default; other hosts opt in from
their own entry point.

See the [Studio guide](zarvan_studio.md#extension-points) and the
[`zarvan_studio_api` README](../../packages/zarvan_studio_api/README.md).
