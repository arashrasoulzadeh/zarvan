---
title: "Trace every game build and signed release in one unified ZARVAN pipeline"
description: "Unify Flutter pub get, compilation, device install, and custom pipeline steps under one run ID with JSON Lines events, persistent history, and agent-callable operations."
date: "2026-12-26"
---

# Trace every game build and signed release in one unified ZARVAN pipeline

Debugging a failed release gets painful when asset preparation runs in one tool, `flutter pub get` in a second, and compilation in a third. When a step breaks on CI or inside an agent workflow, you end up piecing together three unrelated log streams with no shared timeline.

ZARVAN now records **Flutter dependency resolution, compilation, optional installation, and custom pipeline steps** under a single run ID and event schema.

## Running traceable builds from the CLI

```bash
zarvan build web --project-dir my_game --release --json
zarvan build-release --project-dir my_game --android --json
zarvan build --project-dir my_game --history --json
```

Every line emitted under `--json` is a self-contained JSON Lines event tagged with its run ID and step name. Flutter's stdout and stderr appear directly as `stepLog` events alongside your own asset validation or transformation steps.

Full run history is appended to:

```text
.zarvan/build/runs.jsonl
```

Even when an API client requests a bounded window of recent events, the complete history remains on disk for inspection and post-mortem debugging.

## Using custom Flutter steps safely

If your project needs an extra Flutter command inside its pipeline, declare it with `uses: zarvan.flutter` and pass an explicit argument list such as:

```yaml
- uses: zarvan.flutter
  with:
    args: [build, web, --release, --no-pub]
```

Platform builds already include compilation automatically, so reserve custom `zarvan.flutter` steps for specialized tasks. Avoid printing tokens, passwords, or signing keys to stdout or stderr, because `stepLog` output is persisted in `.zarvan/build/runs.jsonl`.

## Discovering builds from agents

External agents using MCP, HTTP, or JSON-RPC should invoke **`game.build`** or **`release.build`** rather than shelling out to `flutter` directly. Preview the operation first to inspect planned steps, then pass `apply: true` when ready to execute.

Read the [build guide](../../docs/tools/build.md) and [agent hub](../../docs/agents.md) for the full schema and troubleshooting flow.

## Quick reference: where run data lives

- **Live events:** streamed as JSON Lines to stdout when `--json` is enabled.
- **Persistent history:** appended to `.zarvan/build/runs.jsonl` inside the project directory.
- **Agent operations:** `game.build` (standard builds) and `release.build` (signed releases), with preview-before-apply support.
