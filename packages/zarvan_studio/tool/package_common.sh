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
  # Positional arguments are lossless; legacy environment strings use shlex
  # instead of eval or Bash word splitting.
  if [[ $# -eq 0 && -n "${FLUTTER_ARGS:-}" ]]; then
    local parser parsed arg
    parser="$(command -v python3 || command -v python)" || package_die "Python required for FLUTTER_ARGS; use positional arguments instead"
    parsed="$(mktemp)"
    if ! "$parser" -c 'import os, shlex, sys; sys.stdout.buffer.write(b"".join(x.encode("utf-8")+b"\0" for x in shlex.split(os.environ["FLUTTER_ARGS"])))' >"$parsed"; then
      rm -f "$parsed"
      package_die "Invalid quoted FLUTTER_ARGS"
    fi
    while IFS= read -r -d '' arg; do set -- "$@" "$arg"; done <"$parsed"
    rm -f "$parsed"
  fi
  for arg in "$@"; do
    if [[ "$arg" == "--no-pub" ]]; then cli_args+=(--no-pub)
    else cli_args+=("--flutter-arg=$arg"); fi
  done
}
package_arch() {
  # Both architecture values are consumed by the sourcing platform packagers.
  case "$(uname -m)" in
    # shellcheck disable=SC2034
    x86_64|amd64|AMD64) product_arch=x64; image_arch=x86_64 ;;
    # shellcheck disable=SC2034
    aarch64|arm64|ARM64) product_arch=arm64; image_arch=aarch64 ;;
    *) package_die "Unsupported desktop architecture: $(uname -m)" ;;
  esac
}

package_checksum() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}
