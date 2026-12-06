# Tools API

**Runtime:** pure Dart · **Audience:** agents, operators · **Depends on:** `zarvan_core`, `zarvan_physics`

An MCP server and an HTTP / JSON-RPC API over the operation registry in
`zarvan_core`. Every operation is declared once and available on CLI, MCP, REST and JSON-RPC. The Flutter-dependent operations (`project.create`, `project.upgrade`, `release.build`) are delegated by the API to the configured `zarvan` CLI child process.

Project source and UTF-8 text files can be created, patched, or deleted through
the shared project operations with diff previews and confirmation. Base64
binary assets can be created or replaced with `project.write_binary` and
removed with `project.delete_file`.

## Surfaces

| Surface | Where |
|---|---|
| MCP tools | stdio, or `POST /mcp` |
| REST | `POST /v1/<group>/<verb>`, `GET /v1/engine/operations`, `GET /v1/openapi.json` |
| JSON-RPC | `POST /rpc` (batches run in order; `rpc.discover`) |
| Health | `GET /v1/health` (no token) |

## Run it

```bash
dart run bin/zarvan_tools.dart --project /path/to/game          # MCP over stdio
dart run bin/zarvan_tools.dart --http --project /path/to/game   # REST + JSON-RPC + MCP
```

Flags: `--read-only`, `--allow <glob>`, `--deny <glob>`, `--log`, `--port`, `--cli-executable`,
`--bind`, `--token`, `--rotate-token`, `--max-result-bytes`, `--requests-per-minute`.

## Behavior

- Read-classified operations do not write project content, but `world.build`, `world.step`, `world.patch` and `world.discard` change in-memory state. `--read-only` does not block them. Use a server allowlist for stricter observation-only access.
- Journalled file writes are validated and undoable with `undo.undo`.
- Flutter-dependent operations return a command preview until `apply:true`; executed process writes are outside the undo journal. Configure the child CLI with `--cli-executable`.
- Destructive writes return a preview and a confirmation token.
- One result envelope: `{ok, data, warnings, diff?, undoId?, durationMs}` or `{ok:false, error:{code, message, hint?}}`.
- Loopback only by default, bearer token, Host-header check, size and rate limits.

See [Operations](../reference/operations.md), [Transports](../reference/transports.md)
and [tutorial 6](../tutorials/06-agent-api.md).

## Install

Not on pub.dev yet (pre-1.0). Depend on it through git, the same way `zarvan create` wires generated projects:

```yaml
dependencies:
  zarvan_tools:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_tools
      ref: main
```

## Links

- [Source and README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_tools)
- [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_tools/CHANGELOG.md)
- [Generated API reference](https://meetarash.ir/zarvan/api/zarvan_tools/)
- [All packages](../packages.md)
