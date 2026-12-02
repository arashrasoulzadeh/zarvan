# zarvan_assets

Pure-Dart format and builder for versioned `.zarvanasset` containers. Archives
have an indexed JSON table, 16-byte-aligned payloads, per-entry zlib compression
when smaller, and SHA-256 integrity checks. The package also parses project
asset manifests and produces shared, per-scene, and lazy group packs plus a
runtime catalog. It has no Flutter dependency.

```yaml
version: 1
shared:
  - assets/i18n/en.json
scenes:
  main:
    - assets/levels/main.level.json
    - assets/images/player.png
groups:
  world-atlas:
    - assets/packed/world-atlas.webp
```

Scene packs open with their scene. Group packs open only when code first loads
one of their mapped asset paths, which is useful for large sprite atlases that
should remain lazy. The runtime keeps a small recent-pack cache.

When a listed image has a same-name `.json` sidecar with a top-level `regions`
map, the builder embeds that crop manifest in the same pack automatically. For
example, listing `assets/packed/atlas.png` also packs
`assets/packed/atlas.json` when that file contains the atlas region rectangles.
The sidecar appears as its own verified entry in the archive and runtime
catalog. JSON files without this atlas shape are still packed when explicitly
listed in the manifest.

Builds are deterministic. Re-running the builder with identical files does not
rewrite existing packs. Generated `assets/packs/` paths are rejected as source
inputs. The package can also build chunk-hashed remote manifests and fetch
range chunks through an injected transport/cache interface. See
`docs/concepts/zarvan-assets.md` for pipeline and runtime setup.
