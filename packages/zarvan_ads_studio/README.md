# zarvan_ads_studio

The ZARVAN Studio companion for [`zarvan_ads`](../zarvan_ads/README.md). It
owns an Ads project page for editing AdMob unit IDs and Tapsell zone settings in
the game's root `.env` file. It depends on the public `zarvan_studio_api` and
Ads runtime packages; the Studio app registers it as a built-in project page.

## Add it to a Studio host

```yaml
dependencies:
  zarvan_studio:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_studio
      ref: main
  zarvan_ads_studio:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_ads_studio
      ref: main
```

Register the page before launching Studio:

```dart
import 'package:flutter/material.dart';
import 'package:zarvan_ads_studio/zarvan_ads_studio.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

void main() {
  registerZarvanAdsStudio();
  runApp(const ZarvanStudioApp());
}
```

Only the host's registration call is host-owned; the Ads page, settings form,
test-ID helpers, and `.env` update behavior live in this package. The page is
available in every open project. If `zarvan_ads` is missing from the game's
`pubspec.yaml`, it shows setup guidance and still lets you prepare `.env`.
Its install action opens `flutter pub add zarvan_ads` in the project terminal
for review before it is run.
The game must list `.env` under `flutter: assets:` to load the configuration
with `AdUnitIds.load()` or `TapsellIds.load()`. Unsaved fields are reported to
Studio, which confirms before the developer leaves the Ads page or project. If
`.env` changes outside Studio, the page asks you to reload before saving; saves
replace it through a temporary file with a recoverable backup.

## Links

- [Package guide](../../docs/packages/zarvan_ads_studio.md)
- [Studio package guide](../../docs/packages/zarvan_studio.md)
