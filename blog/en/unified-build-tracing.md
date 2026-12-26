---
title: "Trace every game build in one pipeline"
description: "Flutter dependency resolution, compilation, installation and signed releases now share ZARVAN build events."
date: "2026-12-26"
---

# Trace every game build in one pipeline

A build is easier to diagnose when its preparation and compilation share a
run ID. ZARVAN now records Flutter dependency resolution, build output and
optional installation alongside project pipeline steps.

```bash
zarvan build web --project-dir my_game --release --json
zarvan build-release --project-dir my_game --android --json
zarvan build --project-dir my_game --history --json
```

Each JSON Lines event identifies the run and its step. Flutter stdout and
stderr appear as `stepLog` events. Full history is stored in
`.zarvan/build/runs.jsonl`, even when the API returns only a bounded event list.

Agents can discover `game.build` and `release.build` in the operation
registry. Preview the operation, then use `apply: true` to execute. For custom
pipeline steps, use `zarvan.flutter` with an argument list such as
`[build, web, --release, --no-pub]`. Platform builds already add compilation
automatically. Keep secrets out of subprocess output, since logs are persisted.

See the [build guide](../../docs/tools/build.md) and
[agent hub](../../docs/agents.md) for the full workflow.
