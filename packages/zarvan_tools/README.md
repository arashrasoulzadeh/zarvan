# zarvan_tools

Pure-Dart package for ZARVAN's command-line interface, MCP/HTTP API, operation handlers, and build pipeline.

Use focused public libraries:

- `package:zarvan_tools/api.dart` for MCP, HTTP, JSON-RPC, and API operations.
- `package:zarvan_tools/cli.dart` for CLI command APIs.
- `package:zarvan_tools/build.dart` for the configurable build pipeline.
- `package:zarvan_tools/zarvan_tools.dart` for the combined surface.

The `zarvan` and `zarvan_tools` executables are available from this package. Templates remain under `templates/`.

Use `zarvan build <platform>` for game builds or `zarvan build` for a
configured pipeline. The Flutter commands also support installing builds:

```bash
# Resolve dependencies, run the configured asset/build pipeline, and build.
dart run bin/zarvan.dart build web --project-dir ../my_game --release

# Build a release APK and install it on the connected phone.
dart run bin/zarvan.dart build-install apk --project-dir ../my_game --release
```

Flutter resolves dependencies first. If the project contains
`zarvan.build.yaml`, its pipeline then runs automatically before Flutter
compiles the target. Flutter includes package shaders declared by the resolved
packages. For one connected
device, install selects it automatically; pass `--device-id` when choosing
among several devices. Use `--no-pub` only when the current Flutter package
resolution is already up to date. Flutter output is streamed with stage timings.


Platform builds, installation and signed releases use the same pipeline event
stream. Use `--json` for JSON Lines and inspect
`.zarvan/build/runs.jsonl` or `zarvan build --history --json` for history.
Custom Flutter steps use `zarvan.flutter`. Agents can invoke `game.build` and
`release.build` through the operation registry.

The default build console uses interactive progress on capable terminals and
key/value event records in pipes and CI. Select `--console=plain` for stable
line output, `--no-color` or `--ascii` for display preferences, and `--json`
for the versioned event stream.

## Trusted build service

Set `ZARVAN_BUILD_TOKEN` to a secret of at least 32 characters and run
`zarvan build-server --project-dir my_game --state-dir ../build-state`.
The service executes host-owned configuration on loopback. Studio can connect
to view runs, cancel work and download verified file artifacts. Remote access
requires an authenticated TLS reverse proxy. See the [build guide](../../docs/tools/build.md#trusted-build-service)
for security and retention details.
