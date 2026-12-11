# ZARVAN asset packs

ZARVAN projects can keep using loose Flutter assets. Projects that opt into
packs add `zarvan.assets.yaml`, run the `zarvan.assets.pack` pipeline step, and
declare `assets/packs/` under `flutter.assets` in `pubspec.yaml`.

## Manifest

Every source file has one owner. `shared` is available to all scenes; each key
under `scenes` is a stable scene ID; each key under `groups` is a lazy pack ID.
A file cannot be assigned more than once. IDs contain letters, digits, dots,
underscores, or hyphens. Scene IDs cannot be `shared`.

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
  birds-atlas:
    - assets/packed/birds.webp
```

Scene packs open while entering their scene. Group packs open only when a scene
requests an asset assigned to that group. This keeps large collections of atlas
pages lazy instead of loading every page when the category browser starts.
The Flutter runtime keeps the four most recently used group archives in memory.
Local pack views share the same retention policy, including explicit preload-all.
Each local scene view owns its scene archive until `releaseScene()` is called.
GameRunner releases its locally created views on permanent scene exit, failed
preparation, or runner disposal. Suspended scenes and overlays retain ownership;
views for the same scene ID share the archive until the last owner exits.
Preload-all intentionally keeps archives resident. Custom asset bundle lifetimes
remain the application's responsibility unless explicitly transferred to
GameRunner by a fresh remote scene view.
Failed archive opens are retryable. `ZarvanPackAssetBundle.releasePack(packId)`
removes a compressed archive from that shared cache; existing consumers can
reopen it if needed. This does not dispose decoded images or other cached
assets. Local scene preparation and preload-all accept a `GameLoadingCancellation`
and stop cooperatively between reads; they do not abort shared reads already
in progress.

## Prepare remote packs before a scene switch

The current scene's shared and scene packs are fetched when its remote bundle
is opened. A scene can also ask the loading pipeline to fetch another scene's
pack while its own preparation steps run. `preloadStep` uses the same verified
chunk cache and archive client as the remote bundle; a later `forScene` call
reuses the prepared pack.

```dart
@override
List<GameLoadStep> get loadingSteps => [
  remotePacks.preloadStep(
    id: 'prefetch-cave',
    packIds: const ['scene:cave'],
  ),
];
```

Use this for likely next destinations, such as the room behind an open door.
Prefetching is optional and consumes bandwidth and cache space; do not list
every scene unless the game intends to download all of them. The pipeline
reports progress and can run this step alongside independent work. A pack
download already in the cache is reused.

If a listed image has a same-name `.json` sidecar with a top-level `regions`
map, the asset builder embeds that crop manifest beside the image automatically.
The JSON is a normal independently compressed and hash-verified archive entry,
so runtime code and the [Asset Viewer](../desktop-apps.md#asset-viewer)
can read the same region data. Other JSON assets must be listed explicitly as
usual.

After `zarvan pack-assets` writes this pair:

```text
assets/packed/atlas.png
assets/packed/atlas.json
```

list only the image in the asset manifest; the asset-pack builder discovers and
embeds its matching region JSON automatically.

The builder writes `assets/packs/shared.zarvanasset`, one file under
`assets/packs/scenes/` for every scene, one file under `assets/packs/groups/`
for every lazy group, and `assets/packs/catalog.json`. Pack outputs are
deterministic, and an unchanged output keeps its modification time. Generated
pack paths are excluded from manifest inputs and rejected as source
declarations.

## Pipeline

```yaml
version: 1
pipeline:
  maxParallel: 4
  onFailure: stop
  steps:
    validate-assets:
      uses: zarvan.assets.validate
      with:
        manifest: zarvan.assets.yaml
    pack-assets:
      uses: zarvan.assets.pack
      needs: [validate-assets]
      inputs:
        - zarvan.assets.yaml
        - assets/i18n/en.json
        - assets/levels/main.level.json
        - assets/images/player.png
        - assets/levels/cave.level.json
        - assets/images/cave-background.png
      with:
        manifest: zarvan.assets.yaml
        outputDirectory: assets/packs
      outputs:
        - assets/packs
    remote-manifest:
      uses: zarvan.assets.remote-manifest
      needs: [pack-assets]
      with:
        baseUrl: https://cdn.example/game/assets/packs/
        chunkSize: 1048576
      outputs:
        - assets/packs/remote_manifest.json
```

Run `zarvan build`. Use the directory output in the pipeline declaration so
the build cache and run log can report and restore pack artifacts. The packer
reads only manifest-listed files, validates that they exist, and never reads
existing `assets/packs/` output as input. Keep `inputs` aligned with the
manifest's source paths; do not declare the whole `assets/` directory as an
input because it contains generated `assets/packs/` outputs.

For automatically embedded atlas JSON, keep both the atlas image and sidecar
JSON in the build step's `inputs` so a crop-manifest edit invalidates the cached
pack.

Add this directory after the first pack build:

```yaml
flutter:
  assets:
    - assets/packs/
    - assets/packs/scenes/
    - assets/packs/groups/
```

The directory declaration lets Flutter bundle the catalog and generated pack
files. Other source assets can remain declared normally while migration is in
progress; keeping them preserves fallback behavior.

## Runtime

`GameRunner` checks `assets/packs/catalog.json` before populating scenes that
set `Scene.assetPackSceneId`, loads the shared pack, and loads the scene pack
selected by that stable ID. A missing catalog keeps the legacy loose-asset
path, and scenes that leave the ID unset do not probe the catalog. Give scenes
an ID even when they use shared assets only; their manifest can assign that ID
an empty list.
`LevelScene` reads its level JSON from the selected pack automatically. Other
scene code can pass `scene.assetBundle` to `loadJsonAsset`,
`SpriteAtlas.loadFromAssets`, `AtlasRegistry.loadFromAssets`, or
`SpriteAtlasCatalog.loadFromAssets`.

Assets assigned to a `groups` entry are resolved through the same bundle and
their pack is opened on demand. Large atlases can therefore be split by
collection or atlas page without keeping the loose atlas files in the Flutter
asset manifest.

Bootstrap files read before a `GameRunner` starts, such as the game's config
file, must remain loose assets for now; the archive loader is attached during
the scene lifecycle.

The reader loads the container index first and decompresses/verifies only the
requested entry. Flutter's `AssetBundle` API supplies the whole packed file as
bytes, so the archive is cached in memory after first access; individual
payloads remain compressed until read. `AudioManager` accepts an
`AssetBundle` through `bindAssetBundle` and reads packed audio entries as bytes
for its existing player pool. It caches each requested audio payload after the
first read. Keep bootstrap audio loose only when it must play before a scene
has supplied its bundle.

## Remote delivery and updates

`zarvan.assets.remote-manifest` reads the local catalog and packs, verifies each
pack hash, then writes a manifest containing absolute URLs, pack sizes, full
SHA-256 hashes, and independently hashed byte ranges. Upload each referenced
`.zarvanasset` file to the corresponding URL and publish the generated
`remote_manifest.json`. The server should support HTTP `Range` requests; if it
returns a full `200` response instead, the runtime can use that response too.
The full response is retained only while pack reads are active; subsequent
reads use the verified chunk cache rather than an extra copy of the archive.

For runtime downloads, `ZarvanRemoteAssetBundle.fromUri` fetches the latest
manifest and `forScene` selects shared plus scene packs. Override
`Scene.createAssetBundle` to provide it; `GameRunner` then passes the bundle to
`populate`, `loadAssets`, levels, and atlas loaders. Example:

```dart
class RoomScene extends Scene {
  static ZarvanRemoteAssetBundle? _remote;

  @override
  String get assetPackSceneId => 'room';

  @override
  Future<AssetBundle?> createAssetBundle(AssetBundle fallback) async {
    _remote ??= await ZarvanRemoteAssetBundle.fromUri(
      manifestUri: Uri.parse('https://cdn.example/game/remote_manifest.json'),
      baseBundle: fallback,
      cache: await SharedPreferencesZarvanAssetPackCache.create(),
      client: network.getClient(),
      loadingController: loadingController,
      // Load the previously stored manifest string here for offline startup.
      fallbackManifestJson: cachedManifestJson,
    );
    return _remote!.forScene(
      assetPackSceneId,
      cancellation: loadingCancellation,
      releaseOnSceneExit: true,
    );
  }
}
```

`Scene.network` is the game's shared HTTP service. Its `getClient()` returns a
normal `package:http` client for SDKs and remote services, and all scenes use
the same transport. Requests do not show the loading overlay by default; use
`network.getClient(loadingLabel: 'Downloading')` when the HTTP response itself
should hold it, or `network.withLoading('Signing in', sdk.signIn)` when an SDK
operation includes additional work after its requests complete. Closing a client
view does not close the game's shared transport.

Pass a persistent `ZarvanAssetPackCache` to retain verified chunks across
launches. `SharedPreferencesZarvanAssetPackCache` works across Flutter targets;
`DirectoryZarvanAssetPackCache` is available for larger native/server caches,
and web games can supply an IndexedDB-backed implementation. The default
in-memory cache is web-safe but lasts only for the current process. Chunk cache keys are
content hashes, so publishing an updated manifest reuses unchanged chunks and
downloads only changed ones. The remote pack client coalesces in-flight chunk
reads without retaining completed chunk futures. Call
`ZarvanRemotePackClient.releasePack(packId)` on a client you own to drop its
retained archive while preserving the configured chunk cache. Existing archive
references remain valid, and an in-flight download is not canceled by release.
The cache implementation still determines how long verified chunks stay in
memory or on disk. Bad cached or downloaded chunks are discarded;
the complete pack hash and then each selected entry's hash are verified before
use. If a new manifest cannot be fetched, `fallbackManifestJson` can hold the
last known good manifest so already cached packs remain usable offline.
Persist `_remote!.manifest.toJson()` after a successful fetch in the app's
chosen settings store, then pass that stored JSON as `cachedManifestJson` on
the next launch.

Scene switches show a blurred loading overlay only after 100 ms. A scene can
track later work with `withLoading`, or call `loadingController.begin(...)` to
report progress and finish the task explicitly. Native Flutter targets use a
Dart isolate for archive verification and entry decompression. The worker
interface is platform-neutral. Explicit verification and entry-decoding
operations can be implemented by a transport that cannot transfer Dart
callbacks; callback-based workers remain supported. Web uses short-lived
browser workers for SHA-256 verification and entry decompression, with up to
two active workers per instance. The worker bounds decoded output by the
entry metadata and validates its size and digest. Browsers without the
required Web Crypto or DecompressionStream APIs, or with a policy that blocks
blob workers, fall back to inline execution; invalid asset data does not
trigger fallback. Arbitrary Dart callbacks remain inline on web. Archive index
parsing and byte assembly remain on the caller's thread.

Remote `forScene` accepts a cancellation token and a completed-pack progress
callback. Concurrent scene preparations track their own progress, including
already-cached archives. Cancellation is cooperative between pack reads and
does not interrupt HTTP requests shared with other consumers. Call
`ZarvanRemoteAssetBundle.releasePack(packId)` to drop its retained compressed
archive without deleting verified chunks or decoded assets.
Each remote scene view owns its scene archive until `releaseScene()`; the
last owner drops the archive, preserving the shared pack and verified chunks.
Failed or cancelled scene preparation releases its acquired ownership. Set
`releaseOnSceneExit: true` when returning a fresh view from
`Scene.createAssetBundle` to let GameRunner release it on exit or disposal.
The default is false for application-owned views; release them explicitly.
Do not reuse an opted-in view across multiple scene loads.

The manifest is fetched again when a remote bundle is created. Applications
choose when to recreate it (for example at launch or after a user-requested
refresh); the engine does not restart a running scene automatically after a
remote update.

Version 1 starts with the eight bytes `ZARVANAS`, followed by a little-endian
32-bit format version and a little-endian 64-bit index byte length. The index
is UTF-8 JSON. Each payload starts at a 16-byte-aligned absolute offset. Its
index entry records stored and original sizes, `none` or `zlib` compression,
and SHA-256 of the original bytes.

## Migration inventory

`zarvan assets migrate --project-dir <game>` prints a dry-run proposal. It
places all files under `assets/` in `shared`, since the CLI cannot infer which
scene owns a path from arbitrary game code. Review and edit scene ownership,
then use `--write` to save `zarvan.assets.yaml`. Original files stay in place.
For an agent-ready migration task, use the [migration prompt](../guides/zarvan-assets-migration-prompt.md).
