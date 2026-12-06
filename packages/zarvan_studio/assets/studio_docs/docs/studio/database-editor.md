# ZARVAN Database Editor

ZARVAN DB Editor is a desktop GUI for the JSON document snapshots used by
[`zarvan_core/database.dart`](../core/database.md), including the quiz content
JSON format (`schemaVersion`, `categories`, and `questions`). It is a tool available from the ZARVAN Studio workspace.

## Features

- Open a database snapshot with the native file picker, or create a new one.
- Browse collections and inspect document counts.
- Filter documents by matching text in their JSON.
- Create, edit, and delete documents in the JSON editor.
- Create collections and save the updated snapshot to disk.
- Keep the loaded path visible and accept a typed path when opening a snapshot.
- Warn before replacing a destination or discarding applied or unapplied edits.
- Detect a changed source file before saving and replace files through a flushed
  temporary file with backup restoration if the final rename fails.

The editor edits the generic ZARVAN snapshot format and the unencrypted quiz
content JSON format. It is not an SQLite or SQL editor. Encrypted quiz assets
must be decrypted before opening them. Keep a backup when editing important
data. Changes are applied to the open snapshot in memory and written to disk
when Save is pressed, in the source file's format.

## Requirements

- Flutter SDK with macOS desktop support enabled.
- macOS 12 or later to run the macOS build.
- Windows or Linux desktop support may be built on its respective platform.

## Run from source

From the repository root:

```sh
cd packages/zarvan_studio
flutter pub get
flutter run -d macos
```

On Linux or Windows, replace `macos` with the corresponding Flutter desktop
device ID (`linux` or `windows`).

## Build a binary

Build a release macOS app bundle:

```sh
cd packages/zarvan_studio
zarvan build-flutter macos --project-dir . --release
```

The Studio app bundle is created at
`build/macos/Build/Products/Release/zarvan_studio.app`; open Database Editor from its home screen. For a development
build, use `zarvan build-flutter macos --project-dir . --debug`; the output is under `build/macos/Build/Products/Debug/`.

To build a Windows executable or Linux bundle, run the matching build on that
operating system:

```sh
zarvan build-flutter windows --project-dir packages/zarvan_studio --release
zarvan build-flutter linux --project-dir packages/zarvan_studio --release
```

Flutter does not cross-compile desktop binaries: run each command on its target
platform after enabling desktop support for that platform.
