# zarvan_ui

`zarvan_ui` provides theme-neutral component contracts and the first concrete
renderer for ZARVAN desktop apps. Game rules and engine simulation do not depend
on this Flutter package.

## Layers

- `zarvan_ui_base.dart` exports semantic component types, the renderer contract,
  and `ZarvanUiScope`. It does not choose colors or a visual theme.
- `zarvan_ui_desktop.dart` exports the desktop renderer, ZARVAN's light and dark
  palettes, and `ZarvanDesktopApp`.
- `zarvan_ui.dart` exports both layers for apps that want the default desktop
  implementation.

The renderer contract covers actions, icon actions, text inputs, selectors,
checkbox toggles, compact switches, segmented controls, status badges, surfaces,
navigation rows, metadata, preview cards, catalog cards, empty states, section
headers, breadcrumbs, progress indicators, and dividers. Apps can provide another
`ZarvanUiComponents` implementation to keep the same component API while
changing platform or visual treatment.
Text and icon actions share `compact`, `regular`, and `large` size semantics so
toolbars and forms can keep consistent dimensions across renderers. Icon actions
also expose selected state and optional count badges; segmented options can
carry icons, tooltips, and availability, and controls can support a deliberate
empty selection or disabled state without bypassing the shared renderer.

Text fields accept either an existing `TextEditingController` or an
`initialValue`; the desktop renderer preserves labels, helper text, keyboard
type, validation error text, enabled state, and submit callbacks for both
forms.
Selectors can be disabled as a whole while a form is saving; individual options
can also be marked unavailable. They accept stable keys for host forms and
accessibility tooling.
Desktop tooltips use a high-contrast inverse surface and bold 14 px text in
both light and dark themes. Their width and display timing are shared across
icon actions and other tooltip users.

## Desktop app

```dart
import 'package:flutter/material.dart';
import 'package:zarvan_ui/zarvan_ui.dart';

void main() => runApp(
  const ZarvanDesktopApp(
    title: 'My ZARVAN Tool',
    home: MyHomePage(),
    themeMode: ThemeMode.system,
  ),
);
```

`ThemeMode.system` is the default, with the ZARVAN dark theme used when the OS
is dark and the companion light palette when it is light. Set `themeMode` to
`ThemeMode.dark` or `ThemeMode.light` to pin an appearance, or provide different
`theme` and `lightTheme` values using `ZarvanDesktopThemeData`.

## Use components

`ZarvanDesktopApp` installs the desktop renderer in a `ZarvanUiScope`.
Descendants can build actions and controls through the color-free contract:

```dart
context.zarvanUi.button(
  variant: ZarvanActionVariant.primary,
  icon: Icons.folder_open,
  onPressed: openFile,
  child: const Text('Open'),
);

context.zarvanUi.catalogCard(
  icon: Icons.widgets_outlined,
  title: 'Assets',
  description: 'Browse image, audio and font resources.',
  category: 'Content',
  statusLabel: 'Setup',
  onPressed: openAssets,
);
```

Use a controller for long-lived editable values, or `initialValue` for compact
schema-driven forms. Inputs can also receive a `FocusNode` for keyboard-driven
search and navigation bars:

```dart
context.zarvanUi.textField(
  initialValue: fieldValue,
  hintText: '',
  labelText: 'Display name',
  onSubmitted: saveField,
);

context.zarvanUi.textField(
  controller: queryController,
  focusNode: queryFocus,
  hintText: 'Find in project',
);
```

For apps that supply their own root, install a renderer that implements the
base contract. Keep `ZarvanDesktopApp` when using the desktop renderer so its
theme and components are installed together:

```dart
ZarvanUiScope(
  components: const MyUiComponents(),
  child: const MyHomePage(),
);
```

Desktop widgets use semantic palette roles from `ZarvanDesktopPalette`, not
app-specific color literals. Add a `ZarvanDesktopThemeData` to the app to tune
those roles consistently.
