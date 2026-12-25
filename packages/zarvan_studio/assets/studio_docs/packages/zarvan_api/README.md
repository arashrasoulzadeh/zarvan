# zarvan_tools

An MCP server and an HTTP / JSON-RPC API for the engine. Every operation (every studio command, engine function and project
function) is declared once in a registry in `zarvan_core`. Operations are available via CLI, MCP, REST and JSON-RPC. The three Flutter-dependent operations are delegated by the API to the configured `zarvan` CLI child process. The full specification is [original MCP design (historical)](https://github.com/arashrasoulzadeh/zarvan/blob/1b2489c33ea78fbf5c0859a3ff6d639efc4734d0/engine_mcp.md).

## Run it

MCP over stdio (what Claude Desktop, Claude Code and other MCP clients launch):

```bash
dart run bin/zarvan_tools.dart --project /path/to/game
```

REST, JSON-RPC and MCP over HTTP on one localhost port:

```bash
dart run bin/zarvan_tools.dart --http --project /path/to/game   # token in <project>/.studio/api-token
curl -H "Authorization: Bearer $(cat /path/to/game/.studio/api-token)" -X POST localhost:7421/v1/level/list
```

| Surface | Where |
|---|---|
| MCP tools | stdio, or `POST /mcp` |
| REST | `POST /v1/<group>/<verb>` (body = parameters), `GET /v1/engine/operations`, `GET /v1/openapi.json` |
| JSON-RPC | `POST /rpc` (method = operation name, batches in order, `rpc.discover`) |
| Health | `GET /v1/health` (no token) |

Flags: `--read-only`, `--allow <glob>`, `--deny <glob>`, `--underscore-tool-names`, `--log`, `--max-result-bytes`,
`--requests-per-minute`, `--port`, `--bind` (beyond localhost needs `--allow-remote`), `--token`, `--rotate-token`,
`--print-token`, `--cli-executable`.

## How operations behave

- Read-classified operations do not write project content, but may change session or sandbox-world state; `--read-only` does not block `world.patch` or `world.step`. Use a server allowlist for stricter access.
- Journalled file writes are validated and undoable with `undo.undo` (last 100 in `.studio/undo/`). Destructive writes answer with a preview and confirmation token; send the token back to apply.
- Results are one envelope: `{ok, data, warnings, diff?, undoId?, durationMs}` or `{ok:false, error:{code, message, hint?}}`.
  Operation failures are `isError` MCP results; the `error.code` is stable (`not_found`, `validation_failed`, `read_only`, ...).
- Operations that need the Flutter SDK (`release.build`, `project.create`, `project.upgrade`) run through the installed
  `zarvan` CLI child process. The API server defaults to `zarvan` on `PATH`; configure another executable with
  `--cli-executable /path/to/zarvan` or `cliExecutable` in `zarvan_tools.yaml`.
- These process operations return a command preview unless called with `apply:true`. Applied commands return their
  exit code and captured output; their file changes are outside the API undo journal. Release signing passwords are
  passed to the child process through `ZARVAN_KEYSTORE_PASSWORD` and `ZARVAN_KEY_PASSWORD` environment variables.
- Every call is logged to `.studio/api-requests.jsonl` (no arguments or results).

## Security

Loopback only by default, bearer token (constant-time compare, file mode 0600), Host-header check against DNS rebinding, request
size, result size and rate limits. TLS is not terminated here; put a reverse proxy in front for remote use.

```bash
dart test
```
