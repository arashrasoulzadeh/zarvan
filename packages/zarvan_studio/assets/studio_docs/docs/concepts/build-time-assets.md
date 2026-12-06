# Build-time asset optimisation

Image conversion and atlas packing happen **during the build**. Nobody runs
them by hand, and your source art is never modified.

## PNG to lossless WebP

`zarvan_tools` is a Flutter [asset transformer](https://docs.flutter.dev/ui/assets/asset-transformation).
Add it to the assets you want shrunk:

```yaml
dev_dependencies:
  zarvan_tools: ...        # same dependency as the CLI

flutter:
  assets:
    - path: assets/art/
      transformers:
        - package: zarvan_tools
```

Every `.png` in that entry is re-encoded as lossless WebP while Flutter bundles
the app. The asset keeps its `.png` name: Flutter detects the image format from
the bytes, so no code or manifest changes. A file is left as-is when it is not a
PNG, when `cwebp` is not installed, or when WebP would not be smaller, so the
step never fails a build or makes it bigger. Install the encoder with
`brew install webp` or `apt install webp`.

Every conversion is checked before it is kept: the WebP is decoded and compared
with the PNG pixel by pixel, and if anything visible differs the original PNG is
used instead. 8-bit PNGs must match exactly (the hidden colour of fully
transparent pixels aside); 16-bit PNGs are compared at 8 bits, which is what
Flutter decodes them to and all WebP can hold. Encoding uses cwebp's maximum
lossless effort (`-z 9`).

Projects made with `zarvan create` already have the transformer on
`assets/images/`; drop PNGs there.

Measured on mobarez: 124 PNG assets became WebP and the release APK went from
24.4 MB to 21.3 MB, with identical rendering on a phone.

## Sprite atlas packing

Add the source folder to `assets/game_config.json`:

```json
{
  "packedAtlasId": "art",
  "packedAtlasSource": "art",
  "packedAtlasImage": "assets/packed/atlas.png",
  "packedAtlasManifest": "assets/packed/atlas.json"
}
```

`zarvan build-release` then runs `zarvan pack-assets` on `art/` before building
(`--dry-run` only reports it). `packedAtlasSource` is ignored at runtime.
Plain `flutter run` does not pack; use `zarvan pack-assets` or `build-release`
when the art changes.

For larger games, use directory groups instead of a single atlas:

```json
{
  "autoPackAssets": true,
  "packedAtlasGroupsDirectory": "assets/packed/images",
  "packedAtlasGroupsCatalog": "assets/packed/images/catalog.json",
  "packedAtlasGroupsCacheDirectory": ".zarvan/cache/atlas-packs",
  "packedAtlasGroupsQuality": 85,
  "packedAtlasGroups": [
    {"source": "assets/images/collections", "depth": 1, "idPrefix": "collections"},
    {"source": "assets/images/football/world-top-10", "depth": 1, "idPrefix": "football/world-top-10"}
  ],
  "packedAtlasGroupsScales": "1.0",
  "packedAtlasGroupsFormat": "webp",
  "packedAtlasGroupsExclude": ["home", "logo"]
}
```

`zarvan build-release` packs the configured group roots and writes a catalog.
Set each job's `depth` to select category folders and recursively include their
images. For a local Flutter run, pack first with `zarvan pack-assets
--group-by-directory`. Add the output directory to
`flutter.assets` and remove source images from that bundle only after confirming
that all runtime references are resolved through the catalog. In game code,
`SpriteAtlasCatalog.loadFromAssets` reads the catalog without decoding texture
images, `loadGroup` decodes one tier on demand, and `unloadGroup` releases its
image. Both atlas loaders accept `targetPixelSize`; the manifest records source
dimensions so region rectangles scale with a downsampled decode.

`zarvan build-release` runs the configured jobs automatically. For other
Flutter build targets, `zarvan pack-configured-assets` runs the same build step.
It stores generated group files and metadata in the configured cache folder,
hashes source image contents with MD5, and skips repacking when source content
and packing options including WebP quality are unchanged.
