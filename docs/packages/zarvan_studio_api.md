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
page switches and project exit. `StudioPlugin`
registration is per Flutter engine; a desktop host should register its
companion packages from the app entry point so each project window receives the
same registrations.

```dart
import 'package:zarvan_ads_studio/zarvan_ads_studio.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

void main() {
  registerZarvanAdsStudio();
  runApp(const ZarvanStudioApp());
}
```

The Ads companion implements its settings page and appears only for projects
that directly depend on `zarvan_ads`. The standalone ZARVAN Studio registers
that companion by default; other hosts opt in from their own entry point.

See the [Studio guide](zarvan_studio.md#extension-points) and the
[`zarvan_studio_api` README](../../packages/zarvan_studio_api/README.md).
