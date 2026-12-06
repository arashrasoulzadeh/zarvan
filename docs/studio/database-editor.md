---
title: "ZARVAN Database Editor"
description: "Desktop GUI and CLI workflow for ZARVAN JSON database snapshots, quiz content files, encrypted project databases, and atomic backup-protected saves."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">ZARVAN_STUDIO · ZARVAN_DATABASE · SNAPSHOTS · ATOMIC SAVE</p>

# ZARVAN Database Editor

ZARVAN DB Editor is the desktop GUI inside ZARVAN Studio for browsing,
filtering, and editing the JSON document snapshots used by
[`zarvan_core/database.dart`](../core/database.md), as well as unencrypted quiz
content JSON files (`schemaVersion`, `categories`, and `questions`).
</div>

## Supported JSON formats

Database Editor opens and saves **two plaintext JSON formats** and preserves the
loaded file's original structure when saving:

### 1. Generic ZARVAN database snapshot (`formatVersion: 1`)

This is the snapshot shape serialized by `Database` in `zarvan_core/database.dart` when
unencrypted:

```json
{
  "formatVersion": 1,
  "schemaVersion": 1,
  "collections": {
    "items": [
      {
        "_id": "potion.small",
        "name": { "en": "Small Potion", "fa": "معجون کوچک" },
        "heal": 25,
        "stackable": true
      }
    ],
    "quests": [
      {
        "_id": "quest.intro",
        "title": "First Steps",
        "rewardCoins": 50
      }
    ]
  }
}
```

Every document in a collection must be a JSON object with a non-empty unique
string `_id`.

### 2. Quiz content JSON (`schemaVersion`, `categories`, `questions`)

When Database Editor opens a quiz bank JSON file (`schemaVersion` as an integer
plus `categories` and `questions` arrays), it maps each item's `id` to `_id` in
memory for uniform browsing and editing, then restores `id` and strips
`formatVersion`/`collections` when saving back to disk.

!!! note "Not an SQL editor — and encrypted snapshots stay protected"
    Database Editor is **not** an SQLite or SQL tool. Encrypted snapshots
    protected with `AesGcmDatabaseCipher` (such as `.zarvan/databases/*.json`
    managed by `zarvan db`) must be exported or decrypted before opening them in
    the GUI.

## Features

- Open a database snapshot with the native file picker (`.json`, `.db`), type a path directly, or create a new snapshot (`formatVersion: 1`, `schemaVersion: 1`).
- Browse collections sorted alphabetically and inspect document counts.
- Filter documents by substring match across their JSON or by exact field value (`field == value`).
- Create, edit, validate, and delete documents in the JSON editor, enforcing unique non-empty string `_id` (or `id` for quiz files).
- Add or delete collections and save updates back in the source file's format.
- Guard against discarding applied or unapplied draft edits when switching documents, creating collections, opening another file, or closing the screen.

## Backup-protected save behavior

Saving in `DatabaseEditorScreen` protects against concurrent edits and partial
writes:

1. **Unapplied draft check:** if the active document JSON has unapplied edits, Studio asks you to apply them before saving the file.
2. **External change detection:** Studio compares the source file's modification timestamp and byte size against what was loaded; if another tool modified the file on disk, saving is blocked so newer external changes are not overwritten.
3. **Overwrite confirmation:** when saving to a different destination path that already exists, Studio prompts before replacing it.
4. **Atomic write with backup restoration:**
   - Writes and flushes the full JSON to `<target>.studio-<timestamp>.tmp`.
   - Renames any existing `<target>` to `<target>.studio-<timestamp>.bak`.
   - Renames `.tmp` into `<target>`, and **restores `.bak` back to `<target>` if the final rename fails**.
   - Deletes temporary and backup files once the new file is safely committed.

## CLI (`zarvan db`) + Studio workflow

Use `zarvan db` (from [`zarvan_tools`](../packages/zarvan_tools.md) and the shared
operation registry) for encrypted project databases under `.zarvan/databases/`
and scripted/agent workflows, and ZARVAN Studio DB Editor for visual editing of
unencrypted JSON snapshots and quiz banks:

| Task | Studio DB Editor | CLI (`zarvan db`) / MCP |
|---|---|---|
| Initialize project AES-256 key | — | `zarvan db keygen` (writes `ZARVAN_DB_KEY` to `.env`, mode `0600`, adds `.env` to `.gitignore`) |
| Check key status | — | `zarvan db key-status` (`db.key_status`) |
| Create a database | **New database** (plaintext JSON snapshot) | `zarvan db create [--database game]` (`db.create`, AES-256-GCM under `.zarvan/databases/`) |
| List collections / documents | Collections sidebar + paginated list | `zarvan db collection-names`, `zarvan db list --collection <name>` |
| Read or query by field | Search filter & exact field query bar | `zarvan db get --collection <name> <id>`, `zarvan db find --collection <name> --field <k> --value <v>` |
| Insert / update / delete | JSON editor + **Apply** + **Save** | `zarvan db insert`, `zarvan db upsert`, `zarvan db delete` (requires confirmation token) |
| Bulk import / plaintext export | Open & Save JSON snapshot directly | `zarvan db import` / `zarvan db export --collection <name>` |

!!! warning "Never bundle development `.env` keys"
    `zarvan db keygen` stores `ZARVAN_DB_KEY` in your local `.env` for CLI and
    MCP tools. Shipped mobile/desktop builds must retrieve encryption keys from
    the OS secure keystore rather than bundling `.env`.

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
device ID (`linux` or `windows`). Open **Database Editor** from the Studio home
screen.

## Build a binary

Build a release macOS app bundle:

```sh
cd packages/zarvan_studio
zarvan build-flutter macos --project-dir . --release
```

The Studio app bundle is created at
`build/macos/Build/Products/Release/zarvan_studio.app`; open Database Editor from
its home screen. For a development build, use `zarvan build-flutter macos --project-dir . --debug`; the
output is under `build/macos/Build/Products/Debug/`.

To build a Windows executable or Linux bundle, run the matching build on that
operating system:

```sh
zarvan build-flutter windows --project-dir packages/zarvan_studio --release
zarvan build-flutter linux --project-dir packages/zarvan_studio --release
```

Flutter does not cross-compile desktop binaries: run each command on its target
platform after enabling desktop support for that platform.

## Next steps

- [`zarvan_core/database.dart` package guide](../core/database.md)
- [Quiz games concept](../concepts/quiz-games.md)
- [Studio user guide](user-guide.md)
- [Desktop apps overview](../desktop-apps.md)
