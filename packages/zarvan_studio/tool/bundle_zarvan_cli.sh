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

[[ "$executable_name" =~ ^[A-Za-z0-9._-]+$ && "$executable_name" != "." && "$executable_name" != ".." ]] || { echo "Invalid executable name" >&2; exit 2; }
[[ -d "$cli_root/templates/default_game" ]] || { echo "Missing project templates" >&2; exit 1; }
staging="$(mktemp -d "$bundle_root/.bundle.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
mkdir -p "$staging/new/bin"
(
  cd "$cli_root"
  "$dart_bin" pub get
  "$dart_bin" compile exe bin/zarvan.dart \
    -o "$staging/new/bin/$executable_name"
)
cp -R "$cli_root/templates" "$staging/new/"
chmod +x "$staging/new/bin/$executable_name"
[[ -s "$staging/new/bin/$executable_name" && -s "$staging/new/templates/default_game/pubspec.yaml.tmpl" ]] || { echo "Incomplete CLI bundle" >&2; exit 1; }
"$staging/new/bin/$executable_name" --help >/dev/null
mkdir -p "$bundle_root/bin"
had_bin=0
had_templates=0
rollback() {
  rm -f "$bundle_root/bin/$executable_name"
  rm -rf "$bundle_root/templates"
  if [[ "$had_bin" == 1 ]]; then mv "$staging/old-bin" "$bundle_root/bin/$executable_name"; fi
  if [[ "$had_templates" == 1 ]]; then mv "$staging/old-templates" "$bundle_root/templates"; fi
}
if [[ -e "$bundle_root/bin/$executable_name" ]]; then
  mv "$bundle_root/bin/$executable_name" "$staging/old-bin"
  had_bin=1
fi
if [[ -e "$bundle_root/templates" ]]; then
  if ! mv "$bundle_root/templates" "$staging/old-templates"; then
    if [[ "$had_bin" == 1 ]]; then mv "$staging/old-bin" "$bundle_root/bin/$executable_name"; fi
    exit 1
  fi
  had_templates=1
fi
if ! mv "$staging/new/bin/$executable_name" "$bundle_root/bin/$executable_name" ||
   ! mv "$staging/new/templates" "$bundle_root/templates"; then
  rollback
  exit 1
fi
echo "Bundled zarvan CLI and templates in $bundle_root"
