---
title: Packages
description: The 9 ZARVAN Dart and Flutter packages and their directed dependency graph.
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">MODULAR ECOSYSTEM · 9 PACKAGES · ONE-WAY DAG</p>

# Packages

ZARVAN groups its engine around nine dependency boundaries. Feature libraries keep platformer, strategy, idle, quiz, factory-puzzle, and achievement APIs easy to discover inside one gameplay package. Physics and rendering remain separate packages.
</div>

## Packages

| Package | Purpose | Runtime |
|---|---|---|
| [`zarvan_core`](packages/zarvan_core.md) | ECS, world state, schemas, storage, content, and asset formats. | Pure Dart |
| [`zarvan_physics`](packages/zarvan_physics.md) | Generic deterministic movement, collision, navigation, and spatial queries. | Pure Dart |
| [`zarvan_rendering`](packages/zarvan_rendering.md) | Shared renderer, cameras, render systems, effects, lighting, and shaders. | Flutter |
| [`zarvan_flutter`](packages/zarvan_flutter.md) | Scene lifecycle, input, audio, persistence, and platform services. | Flutter |
| [`zarvan_gameplay`](packages/zarvan_gameplay.md) | Platformer, strategy, idle, quiz, match-3, factory-puzzle, and achievements feature libraries. Includes genre-specific systems, screens, and adapters. | Flutter |
| [`zarvan_tools`](packages/zarvan_tools.md) | `zarvan` CLI, MCP/HTTP API, shared operations, and build pipelines. | Pure Dart |
| [`zarvan_studio`](packages/zarvan_studio.md) | Desktop editor, UI, extensions, and project authoring. | Flutter desktop |
| [`zarvan_ads`](packages/zarvan_ads.md) | Optional ads providers, consent, and pacing. | Flutter |
| [`zarvan_analytics`](packages/zarvan_analytics.md) | Optional analytics collector client and offline queue. | Pure Dart |

## Dependency graph

An arrow points from a dependency to the package that uses it. Package-internal feature libraries do not add package edges.

```mermaid
flowchart TD
  core[zarvan_core] --> physics[zarvan_physics]
  core --> rendering[zarvan_rendering]
  physics --> rendering
  core --> flutter[zarvan_flutter]
  physics --> flutter
  rendering --> flutter
  core --> gameplay[zarvan_gameplay]
  physics --> gameplay
  rendering --> gameplay
  flutter --> gameplay
  core --> tools[zarvan_tools]
  physics --> tools
  core --> studio[zarvan_studio]
  flutter --> studio
  gameplay --> studio
  ads[zarvan_ads]
  analytics[zarvan_analytics]
```

The graph has 15 direct package edges and no cycles. Ads and Analytics stay optional; neither is required by the engine, gameplay, tools, or Studio.

## Which package do I need?

| I need… | Use |
|---|---|
| Engine entities, systems, world state, or content data | `zarvan_core` |
| General collision, movement, or pathfinding | `zarvan_physics` |
| The shared 2D rendering implementation | `zarvan_rendering` |
| App lifecycle, input, audio, or platform integration | `zarvan_flutter` |
| Platformer, strategy, idle, quiz, match-3, factory-puzzle, or achievement features | `zarvan_gameplay` and its focused feature library |
| CLI, MCP/HTTP API, operation handlers, or build pipeline | `zarvan_tools` |
| Desktop authoring or extension UI | `zarvan_studio` |
| Ads or analytics integrations | `zarvan_ads` or `zarvan_analytics` |

Feature imports stay explicit:

```dart
import 'package:zarvan_gameplay/platformer.dart';
import 'package:zarvan_gameplay/quiz.dart';
```

See the [API reference](api-reference.md), [architecture](concepts/architecture.md), and [developer guide](guides/for-developers.md).
