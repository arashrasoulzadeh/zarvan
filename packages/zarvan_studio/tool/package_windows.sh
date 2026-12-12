#!/usr/bin/env bash
# Builds the studio for Windows and packs a portable zip.
#
#   tool/package_windows.sh [output-dir]      (default: build/dist)
#
# Always writes:
#   EngineStudio-<version>-windows.zip (+ .sha256)
#
# If WiX (`candle` + `light`) is on PATH and a `.wxs` is provided via
# WIX_SOURCE, also writes EngineStudio-<version>.msi (+ .sha256). Real MSI
# authoring + signing stay release-time; this script is the packing half.
#
# Packing only (no flutter build) — used by verify_windows_pack.sh:
#   SKIP_FLUTTER_BUILD=1 APP_DIR=/path/to/Release tool/package_windows.sh /tmp/dist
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
    dart run bin/zarvan.dart build-flutter windows \
      --project-dir ../zarvan_studio --release ${cli_args[@]+"${cli_args[@]}"}
  )
  package_arch
  products="build/windows/$product_arch/runner/Release"
  [ -d "$products" ] || { echo "No Windows release under $products" >&2; exit 1; }
  appdir="$products"
else
  appdir="${APP_DIR:?APP_DIR must point at a Release folder when SKIP_FLUTTER_BUILD=1}"
  [ -d "$appdir" ] || { echo "APP_DIR is not a directory: $appdir" >&2; exit 1; }
fi
appdir="$(cd "$appdir" && pwd)"
if [[ "${SKIP_FLUTTER_BUILD:-}" != "1" ]]; then
  tool/bundle_zarvan_cli.sh "$appdir/zarvan" zarvan.exe
fi

mkdir -p "$out"
zipfile="$out/EngineStudio-$version-windows.zip"
rm -f "$zipfile"
command -v zip >/dev/null 2>&1 || package_die "zip is required for Windows packaging"
(cd "$appdir" && zip -qr "$zipfile" .)
package_checksum "$zipfile" >"$zipfile.sha256"
echo "Wrote $zipfile"
echo "sha256 $(cat "$zipfile.sha256")"

if [[ -n "${WIX_SOURCE:-}" ]]; then
  [[ -f "$WIX_SOURCE" ]] || package_die "Missing WiX source: $WIX_SOURCE"
  command -v candle >/dev/null 2>&1 && command -v light >/dev/null 2>&1 || package_die "Requested MSI requires candle and light"
  wix_out="$out/wix"
  mkdir -p "$wix_out"
  candle -o "$wix_out/" "$WIX_SOURCE"
  light -o "$out/EngineStudio-$version.msi" "$wix_out"/*.wixobj
  package_checksum "$out/EngineStudio-$version.msi" >"$out/EngineStudio-$version.msi.sha256"
  echo "Wrote $out/EngineStudio-$version.msi"
else
  echo "WiX not configured — skipped .msi (portable zip is enough for CI)."
fi
