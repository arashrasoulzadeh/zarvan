---
title: "Build history, live logs, and verified artifacts with ZARVAN's trusted build service"
description: "Run configured ZARVAN build pipelines in isolated run directories, stream progress into Studio, cancel jobs cleanly, and download SHA-256 verified artifacts."
date: "2026-12-26"
---

# Build history, live logs, and verified artifacts with ZARVAN's trusted build service

Once a project grows beyond a single developer machine, running ad-hoc builds inside a shared working directory gets messy fast. Half-finished outputs collide with local edits, logs disappear when a terminal closes, and nobody is sure which artifact matches which run.

ZARVAN's **trusted build service** (`zarvan build-server`) solves this by executing a project's configured pipeline in a separate directory per run, recording structured history, streaming events live into Studio, and verifying downloaded artifacts with SHA-256 checksums.

## Starting the service securely

The server requires a bearer token of **at least 32 characters**. Generate one fresh rather than reusing a weak passphrase:

```bash
export ZARVAN_BUILD_TOKEN="$(openssl rand -hex 32)"
zarvan build-server --project-dir my_game --state-dir ../build-state
```

Keep `--state-dir` outside the game repository so build history and retained artifacts never pollute Git status or accidentally ship inside an asset bundle.

## Connecting from ZARVAN Studio

In Studio, open **Project tools → Build service** and provide:

- The service's loopback origin (for example `http://127.0.0.1:<port>`)
- The exact `ZARVAN_BUILD_TOKEN` configured on the server

From there you can inspect past runs, watch live step logs as they arrive, cancel an in-flight build cleanly (terminating the full process tree), and retrieve retained artifacts with automatic **SHA-256 verification** before use.

## Security model and deployment limits

Treat `zarvan build-server` as a **trusted execution host**, not a sandbox:

- It runs configured project code and build steps with the OS account's permissions.
- Always use a dedicated low-privilege user account or isolated machine when running builds automatically.
- For any connection beyond localhost/loopback, place it behind an **HTTPS reverse proxy** so the token and artifacts are never exposed in plaintext.
- Protect `--state-dir` permissions carefully, since build logs and retained outputs live there.

For API endpoints, retention limits, and cancellation semantics, see the [trusted build service section](../../docs/tools/build.md#trusted-build-service) in the build guide.

## Operational checklist

- Generate a unique `ZARVAN_BUILD_TOKEN` (`≥ 32` characters) per service instance and never commit it to Git.
- Store `--state-dir` outside the repository and restrict its filesystem permissions to the service account.
- Terminate TLS at a reverse proxy whenever the service is reachable outside `127.0.0.1`.
