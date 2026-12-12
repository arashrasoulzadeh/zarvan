#!/usr/bin/env bash
package_die() { echo "$*" >&2; exit 1; }
package_init() {
  out="$1"
  version="$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml | head -n1)"
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$ ]] || package_die "Invalid or missing pubspec version: $version"
  version="$(printf '%s' "$version" | cut -d+ -f1)"
  mkdir -p "$out"
  out="$(cd "$out" && pwd -P)"
}
package_flutter_args() {
  cli_args=()
  # Pass flags as individual argv entries, including values containing spaces.
  # Legacy FLUTTER_ARGS is retained for simple whitespace-separated flags.
  if [[ $# -eq 0 && -n "${FLUTTER_ARGS:-}" ]]; then
    read -r -a legacy_args <<<"$FLUTTER_ARGS"
    set -- "${legacy_args[@]}"
  fi
  for arg in "$@"; do
    if [[ "$arg" == "--no-pub" ]]; then cli_args+=(--no-pub)
    else cli_args+=("--flutter-arg=$arg"); fi
  done
}
package_arch() {
  case "$(uname -m)" in
    x86_64|amd64|AMD64) product_arch=x64; image_arch=x86_64 ;;
    aarch64|arm64|ARM64) product_arch=arm64; image_arch=aarch64 ;;
    *) package_die "Unsupported desktop architecture: $(uname -m)" ;;
  esac
}
