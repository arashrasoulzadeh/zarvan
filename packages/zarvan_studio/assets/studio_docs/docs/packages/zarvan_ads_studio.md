# zarvan_ads_studio

**Runtime:** Flutter desktop tooling · **Audience:** Studio hosts using `zarvan_ads` · **Depends on:** `zarvan_studio_api`, `zarvan_ui`, `zarvan_ads`

This companion package contributes the Ads project page to ZARVAN Studio through
the public `zarvan_studio_api` extension contract.
The page implementation and `.env` editing behavior live here, beside the Ads
integration, so the host only opts into the package and does not own its UI.

## Add it to a Studio host

```yaml
dependencies:
  zarvan_studio:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_studio
      ref: main
  zarvan_studio_api:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_studio_api
      ref: main
  zarvan_ads_studio:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_ads_studio
      ref: main
```

Register the package before the Studio app builds its first screen:

```dart
import 'package:flutter/material.dart';
import 'package:zarvan_ads_studio/zarvan_ads_studio.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

void main() {
  registerZarvanAdsStudio();
  runApp(const ZarvanStudioApp());
}
```

The Ads page is available in every open project. If `zarvan_ads` is not listed
in the project's `pubspec.yaml`, the page shows setup guidance and still lets
the developer prepare `.env`. Its install action opens `flutter pub add zarvan_ads`
in the project terminal for review before it is run. After adding the dependency,
use Refresh to update the page status. The standalone Studio registers the Ads
companion in each Studio window. Other hosts can register the same package
themselves. Studio
does not execute plugin code found in a game's pubspec at runtime.

## Configure Ads

The page edits `.env` at the game project's root. It groups the Android and iOS
AdMob banner, interstitial, and rewarded unit IDs with the Tapsell app key and
zone IDs. Existing comments and unrelated environment keys are preserved.
Google's published test IDs can be inserted per platform. Empty AdMob values
continue to use the `zarvan_ads` sample IDs; empty Tapsell values leave Tapsell
unconfigured.

For the game to load the file with `AdUnitIds.load()` or `TapsellIds.load()`,
declare `.env` under `flutter: assets:` in the game's `pubspec.yaml`. The page
checks this and links to the manifest when it is missing. A changed bundled
asset needs the game to rebuild or restart before its runtime configuration
updates. Editing the form marks the package page unsaved; Studio asks before
discarding those edits when leaving the Ads page or project. The configured
Studio Save shortcut runs the page's `.env` save action too. Saving detects if
`.env` changed outside Studio and asks you to reload it before saving, so another
tool's updates are not silently overwritten. Writes use a temporary file and a
recoverable backup.

## Links

- [Studio package guide](zarvan_studio.md#package-owned-project-pages)
- [zarvan_ads runtime package](zarvan_ads.md)
- [All packages](../packages.md)
