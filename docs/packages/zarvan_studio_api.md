---
title: "zarvan_studio_api"
description: "Public Flutter extension contract for ZARVAN Studio hosts and companion packages contributing schemas, field editors, graph nodes, project pages, and Preview setup."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · STUDIO EXTENSION API · DEPENDS ON zarvan_core, zarvan_flutter, zarvan_schema</p>

# zarvan_studio_api

**Runtime:** Flutter (Dart `^3.10.8`) · **Audience:** Studio hosts and companion packages · **Depends on:** `zarvan_core`, `zarvan_flutter`, `zarvan_schema`

The public extension contract shared between ZARVAN Studio (`zarvan_studio`) and companion packages (such as `zarvan_ads_studio`) that contribute custom editor UI. Keeping this contract separate lets feature packages own their Studio pages, component schemas, and preview behavior without creating a dependency cycle on the full Studio application.

</div>

## What's inside

| Export | Kind | What it does |
|---|---|---|
| `StudioPlugin` | Plugin descriptor | Bundles `name`, `componentSchemas`, `fieldSchemas`, `nodeKinds`, `fieldEditors`, `projectPages`, and `previewSetup`. |
| `StudioPlugins` | Static registry | `register`, `unregister`, `clear`, `all`, `projectPages`, `schemas`, `nodeKindsFor`, `fieldEditorFor`, and `configurePreview`. |
| `StudioProjectPage` | Project page contract | Adds an optional page (`id`, `title`, `icon`, `builder`, `ownerPackage`, `description`, `titleBuilder`, `descriptionBuilder`, `isAvailable`, `showWhenDependencyMissing`) to Studio's open-project workspace. |
| `StudioProjectPageContext` | Page host context | Supplies `packageName`, `pageId`, `projectRoot`, shared project actions, `saveRequests` and `projectManifestChanges` listenables, and `onDirtyChanged`. |
| `FieldEditorContext`, `FieldEditorBuilder` | Inspector hook | Custom inspector widgets keyed by `'<component>.<field>'`; `value` preserves stored nulls and `hasStoredValue` distinguishes an omitted key from explicit `null`. Edits use Studio's undoable, schema-checked `set` callback. |
| `PreviewSetupStage`, `PreviewSetupContext`, `PreviewSetup` | Preview lifecycle | Staged hooks (`beforeLevelLoad`, `beforePlatformerSystems`, `afterPlatformerSystems`) giving access to `world`, `namedEntities`, and `runtime`. |
| `PreviewRuntimeSettings`, `PreviewInputControl` | Preview controls | Configures camera, rig, viewport, lighting, post-FX, pointer callbacks, `inputController`, and custom on-screen `inputControls`. |

## Quick example

Registering a companion plugin with a `StudioProjectPage` and staged `PreviewSetup` in a Studio host entry point:

```dart
import 'package:flutter/material.dart';
import 'package:zarvan_studio/zarvan_studio.dart';
import 'package:zarvan_studio_api/zarvan_studio_api.dart';

void registerMyCompanionPlugin() {
  StudioPlugins.register(
    StudioPlugin(
      name: 'my_game_plugin',
      projectPages: [
        StudioProjectPage(
          id: 'balance',
          title: 'Balance',
          titleBuilder: (context) => Directionality.of(context) == TextDirection.rtl
              ? 'تنظیم تعادل'
              : 'Balance',
          icon: Icons.tune,
          ownerPackage: 'my_game_pkg',
          isAvailable: (projectRoot) => projectRoot.isNotEmpty,
          builder: (context, project) {
            return Center(
              child: ElevatedButton(
                onPressed: () {
                  project.onDirtyChanged(true);
                  project.openDocument('assets/balance.json');
                },
                child: Text('Editing ${project.packageName}'),
              ),
            );
          },
        ),
      ],
      previewSetup: (context) {
        if (context.stage == PreviewSetupStage.afterPlatformerSystems) {
          context.runtime?.inputControls = const [
            PreviewInputControl(action: 'attack', label: 'Attack', icon: Icons.flash_on),
          ];
        }
      },
    ),
  );
}

void main() {
  registerMyCompanionPlugin();
  runApp(const ZarvanStudioApp());
}
```

## Caveats and best practices

!!! warning "`StudioProjectPage` contract: unique IDs, `ownerPackage`, and `onDirtyChanged`"
    - `StudioProjectPage.id` must be non-empty and unique within its `StudioPlugin`; `StudioPlugins.register` validates all page IDs **before** replacing any previously registered plugin of the same name so invalid registrations cannot silently drop a working plugin.
    - Set `ownerPackage` to the pub package that owns the page when it differs from `plugin.name`; Studio uses `ownerPackage` to group pages and match its Engine shortcut to a declared dependency. Set `showWhenDependencyMissing: true` for a setup page that must guide installation before the dependency exists.
    - Studio watches `pubspec.yaml` for external edits and refreshes page availability and Engine dependency status without requiring a project reopen.
    - Listen to `project.projectManifestChanges` when the page has setup controls that depend on the manifest; Studio increments it after internal saves and external file changes.
    - Keep `isAvailable` synchronous and side-effect free. If it throws, Studio reports the extension error and hides that page instead of interrupting the project workspace.
    - Use `titleBuilder` and `descriptionBuilder` when the package needs localized navigation labels; static `title` and `description` remain the fallback for hosts that do not provide localized builders.
    - Always invoke `project.onDirtyChanged(true/false)` when a custom page has unsaved edits so Studio can protect page switches and project exit.
    - Listen to `project.saveRequests` to handle the user's configured Save shortcut with the page's own save workflow. Do not rely on the file-editor Save handler for package-owned forms.

!!! note "Per-engine registration and field schema overrides"
    `StudioPlugins` registration lives per Flutter engine: desktop hosts must register companion plugins in `main()` before `runApp` so every project window sees the same plugins. When using `fieldSchemas`, keys must have the form `'<component>.<field>'`, the component schema must already exist, and `replacement.name` must match the field name.

!!! tip "Controlling Studio Preview input and systems"
    Use `PreviewSetupStage.beforeLevelLoad` to register custom components before JSON deserialization, and `beforePlatformerSystems` / `afterPlatformerSystems` for system ordering. Setting `runtime.inputControls` replaces the default Left/Jump/Right overlay buttons with your logical action IDs; passing an empty list hides the on-screen controls completely.

## Install

Not on pub.dev yet (pre-1.0). Depend on it through git (requires Dart SDK `^3.10.8`):

```yaml
dependencies:
  zarvan_studio_api:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_studio_api
      ref: main
```

## Next steps

- Read [ZARVAN Studio (`zarvan_studio`)](zarvan_studio.md#extension-points) for full host integration details.
- Inspect the reference companion package [`zarvan_ads_studio`](zarvan_ads_studio.md).
- See [Source and README](../../packages/zarvan_studio_api/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_studio_api)) and [All packages](../packages.md).
