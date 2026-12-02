# zarvan_assets

Pure-Dart format and builder for versioned `.zarvanasset` containers. Archives
have an indexed JSON table, 16-byte-aligned payloads, per-entry zlib compression
when smaller, and SHA-256 integrity checks. The package also parses project
asset manifests and produces a shared pack, one pack per stable scene ID, and a
runtime catalog. It has no Flutter dependency.

```yaml
version: 1
shared:
  - assets/i18n/en.json
scenes:
  main:
    - assets/levels/main.level.json
    - assets/images/player.png
```

Builds are deterministic. Re-running the builder with identical files does not
rewrite existing packs. Generated `assets/packs/` paths are rejected as source
inputs. The package can also build chunk-hashed remote manifests and fetch
range chunks through an injected transport/cache interface. See
`docs/concepts/zarvan-assets.md` for pipeline and runtime setup.
