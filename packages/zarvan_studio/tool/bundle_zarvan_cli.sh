#!/usr/bin/env bash
# Compiles the sibling zarvan_tools package and copies its project templates into
# a desktop app bundle. The CLI discovers templates beside its own executable.
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "Usage: $0 <bundle-root> [executable-name]" >&2
  exit 2
fi

studio_root="$(cd "$(dirname "$0")/.." && pwd)"
cli_root="$(cd "$studio_root/../zarvan_tools" && pwd)"
bundle_root="$(mkdir -p "$1" && cd "$1" && pwd)"
executable_name="${2:-zarvan}"

dart_bin="${DART_BIN:-}"
if [[ -n "$dart_bin" ]]; then
  if resolved_dart_bin="$(command -v "$dart_bin" 2>/dev/null)"; then
    dart_bin="$resolved_dart_bin"
  elif [[ ! -x "$dart_bin" ]]; then
    dart_bin=""
  fi
else
  dart_bin="$(command -v dart || true)"
fi
if [[ -z "$dart_bin" ]]; then
  flutter_bin="$(command -v flutter || true)"
  if [[ -n "$flutter_bin" ]]; then
    flutter_bin="$(cd "$(dirname "$flutter_bin")" && pwd)"
    for candidate in \
      "$flutter_bin/cache/dart-sdk/bin/dart" \
      "$flutter_bin/cache/dart-sdk/bin/dart.exe"; do
      if [[ -x "$candidate" ]]; then
        dart_bin="$candidate"
        break
      fi
    done
  fi
fi
if [[ -z "$dart_bin" || ! -x "$dart_bin" ]]; then
  echo "Dart SDK executable not found. Put dart on PATH or set DART_BIN." >&2
  exit 1
fi

mkdir -p "$bundle_root/bin"
rm -rf "$bundle_root/templates"
(
  cd "$cli_root"
  "$dart_bin" pub get
  "$dart_bin" compile exe bin/zarvan.dart \
    -o "$bundle_root/bin/$executable_name"
)
cp -R "$cli_root/templates" "$bundle_root/"
chmod +x "$bundle_root/bin/$executable_name"
echo "Bundled zarvan CLI and templates in $bundle_root"
