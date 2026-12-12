#!/usr/bin/env bash
# Builds the studio for macOS and packs it into a .dmg.
#
#   tool/package_macos.sh [output-dir]      (default: build/dist)
#
# Produces <output-dir>/EngineStudio-<version>.dmg and a .sha256 next to it, the checksum the
# release manifest lists for the download. The app is NOT code-signed or notarized here: do that
# before publishing (codesign + notarytool), or Gatekeeper will refuse to open it.
#
# Packing only (no flutter build) — used to verify the .dmg step with a stand-in .app:
#   SKIP_FLUTTER_BUILD=1 APP_BUNDLE=/path/to/Dummy.app tool/package_macos.sh /tmp/dist
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=package_common.sh
source tool/package_common.sh
package_init "${1:-build/dist}"
if [[ $# -gt 0 ]]; then shift; fi
if [[ "${1:-}" == "--" ]]; then shift; fi
if [[ "${SKIP_FLUTTER_BUILD:-}" != "1" ]]; then
  package_flutter_args "$@"
  (
    cd ../zarvan_tools
    dart pub get
    dart run bin/zarvan.dart build-flutter macos \
      --project-dir ../zarvan_studio --release ${cli_args[@]+"${cli_args[@]}"}
  )

  products="build/macos/Build/Products/Release"
  app="$products/zarvan_studio.app"
  [ -n "$app" ] && [ -d "$app" ] || { echo "No .app found under $products" >&2; exit 1; }
else
  app="${APP_BUNDLE:?APP_BUNDLE must point at a .app when SKIP_FLUTTER_BUILD=1}"
  [ -d "$app" ] || { echo "APP_BUNDLE is not a directory: $app" >&2; exit 1; }
fi
app="$(cd "$(dirname "$app")" && pwd)/$(basename "$app")"
if [[ "${SKIP_FLUTTER_BUILD:-}" != "1" ]]; then
  tool/bundle_zarvan_cli.sh "$app/Contents/Resources/zarvan" zarvan
fi

mkdir -p "$out"
dmg="$out/EngineStudio-$version.dmg"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
cp -R "$app" "$staging/"
ln -s /Applications "$staging/Applications"   # drag-to-install target

rm -f "$dmg"
# Prefer diskutil (hdiutil create is deprecated on recent macOS). Fall back when
# `diskutil image create` is missing (older hosts / non-mac CI sandboxes).
if diskutil image create from --help >/dev/null 2>&1; then
  diskutil image create from \
    --format UDZO \
    --volumeName "Engine Studio" \
    "$staging" \
    "$dmg" >/dev/null
else
  hdiutil create -volname "Engine Studio" -srcfolder "$staging" -ov -format UDZO "$dmg" >/dev/null
fi
package_checksum "$dmg" > "$dmg.sha256"
echo "Wrote $dmg"
echo "sha256 $(cat "$dmg.sha256")"
