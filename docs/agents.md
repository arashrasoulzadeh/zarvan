---
title: Agent hub
description: Entry points, permission boundaries and verified control loops for agents working with ZARVAN.
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">AGENT-NATIVE INFRASTRUCTURE · 123 OPERATIONS · 19 GROUPS</p>

# Agent hub

Choose the role before choosing an API. A repository coding agent, a game-content operator, and a runtime NPC have distinct permissions, discovery endpoints, and control loops.
</div>

<div class="zv-pillars" markdown>
<div markdown>**01 / Observe**Compact `WorldView`, JSON snapshots, or project file trees without mutating authority.</div>
<div markdown>**02 / Validate**Check mutations with `dryRun: true`, `level.validate`, and diff previews before writes.</div>
<div markdown>**03 / Act**Execute 115+ typed operations identically via MCP, HTTP REST, JSON-RPC, or CLI.</div>
<div markdown>**04 / Replay**Record commands and seeded RNG to replay deterministically in CI.</div>
</div>

| Role | Start here | Contract |
|---|---|---|
| Coding agent modifying the engine | [Repository AGENTS.md](../AGENTS.md) | Public Dart exports, source, tests and package manifests |
| Project author/operator | [Tutorial 6](tutorials/06-agent-api.md) | Operation registry over MCP, REST, JSON-RPC or CLI |
| External strategy player | [Tutorial 3](tutorials/03-agent-driven-game.md) | Filtered observations and validated orders |
| Trusted runtime behavior | [Runtime agent API](concepts/agent-api.md) | `Behavior.decide(WorldView, EntityId)` returns an `Action` |

Repository coding agents must follow [AGENTS.md](../AGENTS.md). Use
[FOR_AGENTS.MD](https://github.com/arashrasoulzadeh/zarvan/blob/main/FOR_AGENTS.MD) for task navigation,
[ENGINE_SYSTEMS.md](https://github.com/arashrasoulzadeh/zarvan/blob/main/ENGINE_SYSTEMS.md) for mechanics, systems, docs and tests, and the
[complete tracked-file inventory](https://github.com/arashrasoulzadeh/zarvan/blob/main/agent-index/README.md) for exact paths across all packages.
Keep these references current in the same repository change. This inventory
measures path coverage, not runtime test success; operator and NPC agents
must still discover their live API.

## Discover the contract

Before invoking a tool, call `engine.capabilities` to discover restrictions and registry version, `engine.operations` to enumerate available operations, and `engine.operation` with `{"name":"level.list"}` (or the operation you need) to obtain its input schema, errors and examples. Use `engine.docs` for available Markdown documentation.

```bash
zarvan engine capabilities --json
zarvan engine operations --json
zarvan engine operation level.list --json
```

See [operations](reference/operations.md), [components](reference/components.md), [events](reference/events.md), and [transports](reference/transports.md). Published discovery resources: [llms.txt](https://meetarash.ir/zarvan/llms.txt) (index) and [llms-full.txt](https://meetarash.ir/zarvan/llms-full.txt) (complete technical Markdown). See [API reference](api-reference.md) for public Dart libraries.

## Build games through the engine

Use `game.build` through the live operation registry for game compilation.
Preview the operation, then set `apply: true` to execute. For signed store
outputs use `release.build`. These operations delegate to the ZARVAN CLI and
return pipeline events, the run ID and the exit code. The returned event list
is bounded. Full events are persisted in `.zarvan/build/runs.jsonl`.

For CLI access use `zarvan build web --release --json` or
`zarvan build-release --android --json`. Inspect `--plan` or `--preflight`
on a platform build before execution when needed. Use
`zarvan build --history --json` to inspect prior runs. Do not run Flutter
build, pub get or install directly. Custom project steps should use
`zarvan.flutter` to capture their output in the same run. See the
[build pipeline](tools/build.md).

## Retrieve only the context you need

The site publishes [agent-docs/manifest.json](https://meetarash.ir/zarvan/agent-docs/manifest.json), a versioned JSON index with source paths, canonical page URLs, Markdown URLs, language and SHA-256 hashes. The hashes identify content, not engine compatibility. The [world operation group](https://meetarash.ir/zarvan/agent-docs/operations/world.md) and other per-group Markdown references carry the common permission contract; discover their URLs in the manifest.

Prefer a single relevant Markdown page or group over the full corpus. For exact parameters and permissions of the installed engine, still query the live registry. Relative links in raw Markdown refer to the original source paths.

## Author and edit project files

Use the structured `level.*`, `graph.*`, `animation.*`, `i18n.*`, and other
domain operations when they fit the file type. For custom Dart code, app
configuration, and other UTF-8 project files, `project.read_file`,
`project.write_file`, `project.patch_file`, and `project.delete_file` provide a
reviewable fallback across MCP and CLI. `project.write_binary` creates or
replaces base64 encoded image, audio, and other binary assets. Writes and deletes show a diff and
require the confirmation token returned by the preview. Use `project.write_binary`
for base64 encoded assets up to 16 MiB; deletes support those assets too. Level
JSON still goes through level validation; API credentials, signing keys,
repository metadata, and symbolic-link targets are excluded. Use
`project.read_file` and `project.tree` before editing, then run the project's
appropriate analyzer, tests, or content validator.

## Observe, validate, act, observe again

1. Inspect project or world state before editing.
2. Validate content with `level.validate`, `level.lint` or `project.problems`; inspect the returned result, not only the transport status.
3. Preview project writes where supported; destructive operations require confirmation. For `world.patch`, pass `dryRun: true` to validate and `strict: true` when applying.
4. Inspect the resulting diff, warnings and state. Undo journalled file edits if necessary; in-memory world operations are not file undo entries.

In trusted Dart code, use the actual behavior signature:

```dart
import 'package:zarvan_core/zarvan_core.dart';

class IdleBehavior implements Behavior {
  @override
  Action decide(WorldView view, EntityId self) {
    return const NoOpAction();
  }
}
```

Register the behavior in a `BehaviorRegistry`, attach `AIState` to an entity and install `AISystem`. The system calls `decide` and applies each action immediately. See the [custom behavior recipe](examples/custom-behavior.md).

## Permission and safety boundaries

- `--read-only` protects against operations classified as file writes or destructive operations; some operations classified as reads change session or sandbox-world state. Use an explicit server allowlist when observation must not change that state. Legacy CLI commands do not all use the registry policy; do not treat the CLI flag as a filesystem sandbox.
- `WorldView` is a cooperative interface, not a security sandbox: it exposes the underlying world and may return mutable component objects. Never execute arbitrary untrusted Dart as an NPC.
- Filter observations for external strategy agents before sending them. Fog-aware order validation does not make a full world snapshot private.
- The API can perform file edits; use least privilege, previews, validation and confirmation. Never expose the bearer token to an untrusted agent.
- Use public exports, fixed simulation steps and seeded randomness. Verify changes with tests.

For a linear workflow, see [For AI agents](guides/for-ai-agents.md).

### Extending a build

Query `zarvan build --capabilities` for the installed handler types, then inspect
`zarvan build --dry-run --build-profile ci --json` against the project config.
Use `pipeline.plugins` for versioned aliases, `pipeline.hooks` for lifecycle
steps, `when` for structured conditions and `matrix` for bounded expansion.
Use `--build-profile` to select overlays. Skipped steps report `outputs.skipped`.
Require owner approval before enabling `ZARVAN_ALLOW_DEPLOY=1`; use declared
secret aliases and never put secret values in YAML or command arguments. See the
[build guide](tools/build.md#profiles-plugins-and-lifecycle-hooks) for the schema
and delivery restrictions.

### Build operations

Use `zarvan build --doctor` before a locked build and
`zarvan build --profile-report --run-id RUN_ID` to inspect recorded timing.
`zarvan build-ops` provides lock, reproduce, provenance, SBOM, cache service
and release operations. Discover installed handlers with
`zarvan build --capabilities`. Read the [build guide](tools/build.md#build-operations-and-release-infrastructure)
before configuring trusted plugins, workers, signing or deployment.
