---
title: "Build history and live progress in Studio"
description: "Connect Studio to a trusted build service to inspect runs and retrieve verified files."
date: "2026-12-26"
---

# Build history and live progress in Studio

The build service runs a project's configured ZARVAN pipeline in a separate
directory for each run. Studio can connect to the service, display events,
cancel work and retrieve retained file artifacts with a SHA-256 check.

Start the service with a secret token of at least 32 characters:

```bash
export ZARVAN_BUILD_TOKEN="$(openssl rand -hex 32)"
zarvan build-server --project-dir my_game --state-dir ../build-state
```

Open **Project tools → Build service** in Studio and enter the loopback origin
and token. Remote connections require an HTTPS reverse proxy. The service
executes trusted project code with its account's permissions. Use a dedicated
account or isolated host and protect the state directory.

See the [build guide](../../docs/tools/build.md#trusted-build-service) for the
API, retention limits and cancellation behavior.
