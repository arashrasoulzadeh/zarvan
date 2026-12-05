# zarvan_ui

`zarvan_ui` is the reusable UI package for ZARVAN's current desktop apps. It
separates component contracts from their desktop rendering and default theme.
It is a Flutter presentation package and does not contain engine or game rules.

## Layers

- `zarvan_ui_base.dart`: theme-neutral component contract, semantic variants,
  component data, and `ZarvanUiScope`.
- `zarvan_ui_desktop.dart`: desktop component renderer, the default ZARVAN
  palettes, and `ZarvanDesktopApp`.
- `zarvan_ui.dart`: convenience export for both layers.

The base layer describes semantic components without setting color or
appearance. An implementation of `ZarvanUiComponents` renders these components.
The desktop implementation is the initial renderer and includes action buttons,
icon buttons, fields, selectors, checkbox toggles, compact switches, segmented
controls, badges, surfaces,
navigation and list rows, metadata rows, preview cards, catalog cards, empty
states, section headers, breadcrumbs, progress indicators, and dividers.
Catalog cards can show an optional warning badge for setup or dependency status.

Text fields can use a controller for long-lived values or an `initialValue` for
schema-driven form fields. Labels, helper text, keyboard type, enabled state,
validation error text, and submit callbacks are shared across both paths.
Selectors can be disabled during a save, and individual options can be disabled
when they do not apply. They also accept stable keys for host forms.
Segmented controls can be disabled or intentionally start with no selected
option, as in a set of install decisions that have not been made yet.

Selected `navigationItem` and `listRow` indicators use directional borders, so
their accent rail follows the active left-to-right or right-to-left layout.

## Desktop theme

`ZarvanDesktopApp` installs the desktop renderer and follows system appearance
by default; both light and dark palettes are provided. Set `themeMode` to pin
an appearance. Apps can pass separate `ZarvanDesktopThemeData` values to adjust
semantic color roles in one place. Default workspace surfaces use an 8-pixel
corner radius.

```dart
const ZarvanDesktopApp(
  title: 'ZARVAN Tool',
  home: ToolHome(),
  themeMode: ThemeMode.system,
)
```

Within that app, `BuildContext.zarvanUi` exposes components by semantic role:

```dart
context.zarvanUi.badge(
  label: 'Loaded',
  tone: ZarvanStatusTone.success,
  icon: Icons.verified,
);
```

See the [package README](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_ui/README.md) for setup and
additional examples.
