---
title: "Core · Asset archives and runtime packs"
description: "Pure-Dart package for ZARVAN's indexed .zarvanasset container format, deterministic asset-pack builder, and chunk-hashed remote manifests."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">PURE DART · ZERO FLUTTER · INDEXED ASSET ARCHIVES</p>

# Asset archives and runtime packs

the Core asset module is the pure-Dart package for ZARVAN's versioned `.zarvanasset` container format and project asset-pack builder. It handles archive encoding/decoding, `zarvan.assets.yaml` manifest parsing, deterministic shared, per-scene, and lazy group pack outputs, chunk-hashed remote manifests, and integrity-checked byte-range fetching with pluggable caches. Flutter runtime integration is provided by [`zarvan_flutter`](../packages/zarvan_flutter.md).

**Runtime:** Pure Dart (`sdk: ^3.9.0`) · **Audience:** game makers, build tools · **Internal dependencies:** none (`archive`, `crypto`, `path`, `yaml` only)
</div>

## Install and import

Not published on pub.dev yet (pre-1.0). Depend on it via Git in `pubspec.yaml`:

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
```

```dart
import 'package:zarvan_core/assets.dart';
```

## Quick start: pack, inspect, and verify an archive

```dart
import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/assets.dart';

Future<void> main() async {
  // 1. Encode bytes deterministically into a .zarvanasset container.
  final archiveBytes = ZarvanAssetArchive.encode({
    'assets/i18n/en.json': utf8.encode('{"title":"Zarvan"}'),
    'assets/levels/main.level.json': utf8.encode('{"entities":[]}'),
  });

  // 2. Open and inspect index metadata without decompressing payloads.
  final archive = ZarvanAssetArchive.open(archiveBytes);
  final levelEntry = archive.entries['assets/levels/main.level.json']!;
  print('Compression: ${levelEntry.compression}, SHA-256: ${levelEntry.sha256}');

  // 3. Read and integrity-check a single entry.
  final levelBytes = archive.read('assets/levels/main.level.json');
  print(utf8.decode(levelBytes));

  // 4. Or build all project packs from zarvan.assets.yaml.
  final outputs = await const ZarvanAssetPackBuilder().build(
    projectRoot: Directory.current.path,
    manifestPath: 'zarvan.assets.yaml',
    outputDirectory: 'assets/packs',
  );
  print('Built outputs: $outputs');
}
```

## Project manifest (`zarvan.assets.yaml`)

Every source file in `zarvan.assets.yaml` has a single owner. `shared` assets load across all scenes, `scenes` keys map to stable scene IDs, and `groups` keys create lazy packs that open only when code requests one of their mapped paths:

```yaml
version: 1
shared:
  - assets/i18n/en.json
scenes:
  main:
    - assets/levels/main.level.json
    - assets/images/player.png
  cave:
    - assets/levels/cave.level.json
    - assets/images/cave-background.png
groups:
  world-atlas:
    - assets/packed/world-atlas.webp
```

Running `ZarvanAssetPackBuilder.build` produces:

- `assets/packs/shared.zarvanasset`
- `assets/packs/scenes/<sceneId>.zarvanasset` for each scene
- `assets/packs/groups/<groupId>.zarvanasset` for each lazy group
- `assets/packs/catalog.json` mapping pack paths, SHA-256 digests, and asset owners

!!! note "Automatic atlas sidecar embedding"
    When a listed image (`.png`, `.jpg`, `.jpeg`, `.bmp`, `.gif`, `.webp`) has a same-name `.json` sidecar with a top-level `regions` map (such as `assets/packed/world-atlas.json`), the builder embeds that crop manifest in the same pack automatically. The JSON entry is separately compressed, SHA-256 verified, and added to the runtime catalog.

!!! warning "Manifest rules and determinism"
    - IDs in `scenes` and `groups` must match `^[A-Za-z0-9][A-Za-z0-9._-]*$`, and scene IDs cannot be `shared`.
    - Duplicate ownership across `shared`, `scenes`, and `groups` is rejected with a `FormatException`.
    - Generated `assets/packs/` paths are rejected as source inputs.
    - Builds are deterministic: identical inputs produce byte-for-byte identical archives and preserve existing pack modification times.

## Key exported APIs

| Symbol | Role | Key members |
|---|---|---|
| `ZarvanAssetArchive` | Indexed `.zarvanasset` binary reader and writer | `formatVersion` (`1`), `alignment` (`16`), `entries`, `byteLength`, `encode(files)`, `open(bytes)`, `read(name)`, `storedBytes(name)`, `decodeEntry(entry, stored)` |
| `ZarvanAssetEntry` | Metadata for one packed file | `name`, `offset`, `size`, `uncompressedSize`, `compression` (`'none'` or `'zlib'`), `sha256` |
| `ZarvanAssetArchiveFile` | `dart:io` convenience helper for archive files | `open(path)`, `write(path, files)` |
| `ZarvanAssetManifest` | Parser and validator for `zarvan.assets.yaml` | `shared`, `scenes`, `groups`, `fromYaml(source)`, `fromJson(source)`, `toJson()`, `resolveFiles(projectRoot)` |
| `ZarvanAssetPackBuilder` | Deterministic project pack & catalog builder | `build(projectRoot:, manifestPath:, outputDirectory:, incremental:, onPack:)` |
| `ZarvanRemoteAssetManifest` | Content-addressed remote pack & chunk catalog | `version`, `formatVersion`, `packs`, `assets`, `fromJson(source)`, `toJson()` |
| `ZarvanRemotePackDescriptor` | Remote pack URL, size, full hash, and chunks | `url`, `size`, `sha256`, `chunks`, `fromMap(map)`, `toJson()` |
| `ZarvanRemotePackChunk` | Contiguous byte-range chunk with SHA-256 | `offset`, `length`, `sha256`, `fromMap(map)`, `toJson()` |
| `ZarvanRemoteAssetManifestBuilder` | Generates `remote_manifest.json` from `catalog.json` | `build(projectRoot:, baseUri:, catalogPath:, outputPath:, chunkSize:)` |
| `ZarvanRemotePackClient` | Parallel byte-range downloader with hash checks | `loadPack(packId)`, `maxParallelChunks`, `onChunkProgress` |
| `ZarvanAssetPackCache` | Content-addressed chunk cache interface | `read(contentSha256)`, `write(contentSha256, bytes)`, `remove(contentSha256)` |
| `MemoryZarvanAssetPackCache` | In-memory `ZarvanAssetPackCache` for tests and web | Implements `ZarvanAssetPackCache` |
| `DirectoryZarvanAssetPackCache` | Disk chunk cache (`dart:io`; throws `UnsupportedError` on web) | `DirectoryZarvanAssetPackCache(directory)` |

## Remote manifests and chunked delivery

Generate a chunked CDN manifest from the local `assets/packs/catalog.json` using `ZarvanRemoteAssetManifestBuilder` (or the `zarvan.assets.remote-manifest` pipeline step in [`zarvan_tools`](../packages/zarvan_tools.md)):

```dart
final manifestPath = await const ZarvanRemoteAssetManifestBuilder().build(
  projectRoot: '.',
  baseUri: Uri.parse('https://cdn.example/game/assets/packs/'),
  catalogPath: 'assets/packs/catalog.json',
  outputPath: 'assets/packs/remote_manifest.json',
  chunkSize: 1024 * 1024, // 1 MiB chunks
);
```

Example generated `remote_manifest.json` snippet:

```json
{
  "version": 1,
  "formatVersion": 1,
  "packs": {
    "shared": {
      "url": "https://cdn.example/game/assets/packs/shared.zarvanasset",
      "size": 4096,
      "sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
      "chunks": [
        {
          "offset": 0,
          "length": 4096,
          "sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        }
      ]
    }
  },
  "assets": {
    "assets/i18n/en.json": "shared"
  }
}
```

At runtime (or in a pure-Dart test/tool), `ZarvanRemotePackClient` fetches chunks up to `maxParallelChunks`, caches each chunk by its SHA-256 via `ZarvanAssetPackCache`, verifies the assembled pack hash, and returns an opened `ZarvanAssetArchive`:

```dart
final client = ZarvanRemotePackClient(
  manifest: remoteManifest,
  manifestUri: Uri.parse('https://cdn.example/game/assets/packs/remote_manifest.json'),
  fetchRange: myHttpRangeFetcher,
  cache: DirectoryZarvanAssetPackCache('.zarvan/cache/remote-packs'),
  maxParallelChunks: 4,
);
final sharedPack = await client.loadPack('shared');
```

## Binary format layout (v1)

| Offset / Section | Size | Description |
|---|---|---|
| Magic header | 8 bytes | ASCII `ZARVANAS` (`0x5a 41 52 56 41 4e 41 53`) |
| Format version | 4 bytes | Little-endian `uint32` (`1`) |
| Index byte length | 8 bytes | Little-endian `uint64` length of the UTF-8 JSON index |
| JSON index | Variable | `{"version": 1, "entries": {path: {offset, size, uncompressedSize, compression, sha256}}}` |
| Padding | 0–15 bytes | Zero padding to a 16-byte alignment boundary |
| Payloads | Variable | Each entry starts on a 16-byte aligned offset (`zlib` when smaller, otherwise `none`) |

## Next steps

- [ZARVAN asset packs](../concepts/zarvan-assets.md) — runtime scene loading, `GameRunner` catalog discovery, and remote prefetching
- [Asset migration prompt](../guides/zarvan-assets-migration-prompt.md) — migrating a loose-asset project to `zarvan.assets.yaml`
- [`zarvan_tools`](../packages/zarvan_tools.md) — running `zarvan.assets.validate`, `zarvan.assets.pack`, and `zarvan.assets.remote-manifest` from the CLI or build pipelines
- [Package README and source](../../packages/zarvan_core/README.md#core-modules) — source entry point in the repository

## Incremental packing

`ZarvanAssetPackBuilder.build` fingerprints each pack's source files and
verifies the existing archive before reusing it. The local stamps live under
`.zarvan/cache/asset-packs`. A changed or damaged pack is rebuilt. Pass
`incremental: false` to disable reuse. The optional `onPack` callback receives
the output path and whether the pack was reused.
