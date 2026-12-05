---
title: "zarvan_ui"
description: "Reusable Flutter UI component contracts and default desktop renderer/themes for ZARVAN desktop tools and Studio."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · UI PACKAGE · NO ENGINE DEPENDENCIES</p>

# zarvan_ui

**Runtime:** Flutter · **Audience:** desktop app & Studio developers · **Depends on:** `flutter` only

Reusable presentation layer for ZARVAN's desktop tools and Studio extensions. It cleanly separates **theme-neutral semantic component contracts** (`zarvan_ui_base.dart`) from their **desktop Material renderer and light/dark palettes** (`zarvan_ui_desktop.dart`). It contains no game simulation or engine rules.

</div>

## Entry points and layers

| Library | Exports | Purpose |
|---|---|---|
| `package:zarvan_ui/zarvan_ui_base.dart` | `ZarvanUiComponents`, `ZarvanUiScope`, `ZarvanUiBuildContext` (`context.zarvanUi`), semantic enums & data classes | Theme-neutral component contracts without colors or platform assumptions. |
| `package:zarvan_ui/zarvan_ui_desktop.dart` | `ZarvanDesktopApp`, `ZarvanDesktopComponents`, `ZarvanDesktopThemeData`, `ZarvanDesktopPalette` | Concrete desktop renderer, `ThemeMode.system` support, and dark/light palettes. |
| `package:zarvan_ui/zarvan_ui.dart` | Both base and desktop libraries | Convenience barrel for apps using ZARVAN's default desktop appearance. |

## What's inside

| Export | Kind | What it gives you |
|---|---|---|
| `ZarvanDesktopApp` | Root widget | Wraps `MaterialApp` with `ZarvanDesktopThemeData.dark` / `.light` (`ThemeMode.system` default) and installs `ZarvanDesktopComponents` in `ZarvanUiScope`. |
| `ZarvanUiScope` / `context.zarvanUi` | Scope & extension | Provides the nearest `ZarvanUiComponents` renderer to descendant widgets (`ZarvanUiScope.of(context)` or `context.zarvanUi`). |
| `ZarvanUiComponents` | Renderer contract | Methods for `button`, `iconButton`, `textField`, `select`, `toggle`, `switchControl`, `segmented`, `badge`, `surface`, `navigationItem`, `metadataRow`, `listRow`, `previewCard`, `catalogCard`, `emptyState`, `sectionHeader`, `breadcrumbs`, `progressIndicator`, and `divider`. |
| `ZarvanActionVariant`, `ZarvanActionSize`, `ZarvanStatusTone` | Semantic enums | Variants (`primary`, `secondary`, `quiet`, `destructive`), sizes (`compact`, `regular`, `large`), and tones (`neutral`, `success`, `warning`, `danger`, `info`). |
| `ZarvanOption<T>`, `ZarvanNavigationItem`, `ZarvanMetadataItem`, `ZarvanBreadcrumbItem` | Data classes | Value-carrying option descriptors (with optional `icon`, `tooltip`, `enabled`), navigation destinations, selectable inspector rows, and breadcrumbs. |
| `ZarvanDesktopPalette`, `ZarvanDesktopThemeData` | Theme extension | Semantic colors (`canvas`, `panel`, `elevated`, `border`, `accent`, `accentHover`, `info`, `success`, `warning`, `danger`) resolved via `ZarvanDesktopPalette.of(context)`. |

Selected `navigationItem` and `listRow` indicators use directional borders, so
their accent rail follows the active left-to-right or right-to-left layout.

## Quick example

```dart
import 'package:flutter/material.dart';
import 'package:zarvan_ui/zarvan_ui.dart';

void main() => runApp(
  const ZarvanDesktopApp(
    title: 'ZARVAN Tool',
    home: ToolHome(),
    themeMode: ThemeMode.system,
  ),
);

class ToolHome extends StatelessWidget {
  const ToolHome({super.key});

  @override
  Widget build(BuildContext context) {
    final ui = context.zarvanUi;
    final palette = ZarvanDesktopPalette.of(context);

    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ui.surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ui.sectionHeader(
                title: 'Project status',
                trailing: ui.badge(
                  label: 'Loaded',
                  tone: ZarvanStatusTone.success,
                  icon: Icons.verified,
                ),
              ),
              const SizedBox(height: 12),
              ui.textField(
                initialValue: 'Main Scene',
                hintText: 'Scene title',
                labelText: 'Display name',
                onSubmitted: (value) {},
              ),
              const SizedBox(height: 12),
              Divider(color: palette.border),
              ui.button(
                variant: ZarvanActionVariant.primary,
                size: ZarvanActionSize.regular,
                icon: Icons.folder_open,
                onPressed: () {},
                child: const Text('Open Project'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

## Caveats and best practices

!!! warning "Pass `controller` OR `initialValue` to `textField`, never both"
    `ZarvanUiComponents.textField` accepts either a `TextEditingController` (for long-lived search bars or editors) or `initialValue` (for compact schema-driven form fields), sharing `labelText`, `helperText`, `errorText`, `keyboardType`, `enabled`, and `onSubmitted`. Supplying both triggers standard Flutter form-field assertions.

!!! tip "Use `ZarvanDesktopPalette.of(context)` instead of hardcoded colors"
    Desktop components derive all surfaces, borders, and status tones from `ZarvanDesktopPalette` attached as a Material `ThemeExtension`. Default workspace surfaces use an 8-pixel corner radius. Pass custom `ZarvanDesktopThemeData` values to `ZarvanDesktopApp(theme: ..., lightTheme: ...)` to rebrand an entire tool in one place.

!!! note "Custom renderers via `ZarvanUiScope`"
    If you supply your own app root instead of `ZarvanDesktopApp`, wrap your subtree with `ZarvanUiScope(components: ..., child: ...)` implementing `ZarvanUiComponents`. When using `segmented`, pass `emptySelectionAllowed: true` if `value` starts as `null`.

## Install

Not on pub.dev yet (pre-1.0). Depend on it through git:

```yaml
dependencies:
  zarvan_ui:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_ui
      ref: main
```

## Next steps

- See how Studio and its companion tools build on `zarvan_ui` in [Desktop apps & ZARVAN Studio](../desktop-apps.md).
- Explore [`zarvan_studio`](zarvan_studio.md) and [`zarvan_studio_api`](zarvan_studio_api.md).
- See [Source and README](../../packages/zarvan_ui/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_ui/README.md)) and [All packages](../packages.md).
