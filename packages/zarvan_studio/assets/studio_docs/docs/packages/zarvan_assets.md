# zarvan_assets

`zarvan_assets` is the pure-Dart package for ZARVAN's indexed `.zarvanasset`
container format and project asset-pack builder. It defines archive read/write,
manifest parsing, shared and per-scene pack outputs, chunk-hashed remote
manifests, and integrity-checked range loading with pluggable caches. Flutter
integration is provided by `zarvan_flutter`.

See [ZARVAN asset packs](../concepts/zarvan-assets.md) for the format, pipeline
configuration, runtime behavior, and migration workflow. The package source
README is the concise package entry point.

When a listed image has a same-name `.json` sidecar with a top-level `regions`
map, the builder embeds that crop manifest in the same pack automatically.
The JSON entry is separately compressed, integrity-checked, and added to the
runtime catalog.
