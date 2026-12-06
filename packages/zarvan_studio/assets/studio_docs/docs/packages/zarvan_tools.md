---
title: "zarvan_tools"
description: "Pure-Dart developer and agent tools: CLI, MCP/HTTP API, operation registry, and build pipelines."
---

# zarvan_tools

`zarvan_tools` combines the developer and agent entry points in one pure-Dart package. It keeps the CLI, API transports, shared operation handlers, and build pipeline in focused libraries.

| Need | Import / command | Guide |
|---|---|---|
| MCP, HTTP, JSON-RPC, API operations | `package:zarvan_tools/api.dart` | [Tools API](../tools/api.md) |
| CLI commands and the `zarvan` executable | `package:zarvan_tools/cli.dart` / `zarvan` | [Command line tools](../tools/cli.md) |
| Configurable project build pipelines | `package:zarvan_tools/build.dart` | [Build pipeline](../tools/build.md) |

The package also provides `package:zarvan_tools/zarvan_tools.dart` as a combined import. The CLI and API use the same operation registry and handlers.

See [Operations](../reference/operations.md), [Transports](../reference/transports.md), and [all packages](../packages.md).
