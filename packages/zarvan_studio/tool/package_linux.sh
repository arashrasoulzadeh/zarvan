#!/usr/bin/env bash
# Builds the studio for Linux and packs a portable AppDir archive.
#
#   tool/package_linux.sh [output-dir]      (default: build/dist)
#
# Always writes:
#   EngineStudio-<version>.AppDir.tar.gz (+ .sha256)
#
# If `appimagetool` is on PATH, also writes:
#   EngineStudio-<version>.AppImage (+ .sha256)
#
# Packing only (no flutter build) — used by verify_appimage_pack.sh:
#   SKIP_FLUTTER_BUILD=1 APP_DIR=/path/to/AppDir tool/package_linux.sh /tmp/dist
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
    dart run bin/zarvan.dart build-flutter linux \
      --project-dir ../zarvan_studio --release ${cli_args[@]+"${cli_args[@]}"}
  )

  package_arch
  products="build/linux/$product_arch/release/bundle"
  [ -d "$products" ] || { echo "No Linux release bundle under $products" >&2; exit 1; }

  staging="$(mktemp -d)"
  trap 'rm -rf "$staging"' EXIT
  appdir="$staging/EngineStudio.AppDir"
  mkdir -p "$appdir/usr/bin" "$appdir/usr/share/applications" "$appdir/usr/share/icons/hicolor/256x256/apps"
  cp -R "$products"/* "$appdir/usr/bin/"
  bin_name=zarvan_studio
  [[ -f "$appdir/usr/bin/$bin_name" && -x "$appdir/usr/bin/$bin_name" ]] || package_die "Missing executable: $bin_name"
  cat >"$appdir/AppRun" <<EOF
#!/bin/sh
HERE="\$(dirname "\$(readlink -f "\$0")")"
exec "\$HERE/usr/bin/$bin_name" "\$@"
EOF
  chmod +x "$appdir/AppRun"
  cat >"$appdir/engine-studio.desktop" <<EOF
[Desktop Entry]
Name=Engine Studio
Exec=$bin_name
Icon=engine-studio
Type=Application
Categories=Development;
EOF
  cp "$appdir/engine-studio.desktop" "$appdir/usr/share/applications/"
  cp macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png "$appdir/engine-studio.png"
  cp "$appdir/engine-studio.png" "$appdir/usr/share/icons/hicolor/256x256/apps/"
else
  appdir="${APP_DIR:?APP_DIR must point at an AppDir when SKIP_FLUTTER_BUILD=1}"
  [ -d "$appdir" ] || { echo "APP_DIR is not a directory: $appdir" >&2; exit 1; }
fi
appdir="$(cd "$appdir" && pwd)"
if [[ "${SKIP_FLUTTER_BUILD:-}" != "1" ]]; then
  tool/bundle_zarvan_cli.sh "$appdir/usr/bin/zarvan" zarvan
fi

mkdir -p "$out"
archive="$out/EngineStudio-$version.AppDir.tar.gz"
tar -C "$(dirname "$appdir")" -czf "$archive" "$(basename "$appdir")"
package_checksum "$archive" >"$archive.sha256"
echo "Wrote $archive"
echo "sha256 $(cat "$archive.sha256")"

if command -v appimagetool >/dev/null 2>&1; then
  img="$out/EngineStudio-$version.AppImage"
  package_arch
  ARCH="$image_arch" appimagetool "$appdir" "$img"
  package_checksum "$img" >"$img.sha256"
  echo "Wrote $img"
  echo "sha256 $(cat "$img.sha256")"
elif [[ "${REQUIRE_APPIMAGE:-}" == "1" ]]; then
  package_die "appimagetool is required but missing"
else
  echo "appimagetool not on PATH — skipped .AppImage (portable AppDir archive is enough for CI)."
fi
