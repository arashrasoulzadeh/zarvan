# zarvan_tools

Pure-Dart package for ZARVAN's command-line interface, MCP/HTTP API, operation handlers, and build pipeline.

Use focused public libraries:

- `package:zarvan_tools/api.dart` for MCP, HTTP, JSON-RPC, and API operations.
- `package:zarvan_tools/cli.dart` for CLI command APIs.
- `package:zarvan_tools/build.dart` for the configurable build pipeline.
- `package:zarvan_tools/zarvan_tools.dart` for the combined surface.

The `zarvan` and `zarvan_tools` executables are available from this package. Templates remain under `templates/`.

Use the `zarvan build` command for project pipelines, and the CLI's Flutter
commands for package and game builds:

```bash
# Resolve dependencies, run the configured asset/build pipeline, and build.
dart run bin/zarvan.dart build-flutter web --project-dir ../my_game --release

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
