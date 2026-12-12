#!/usr/bin/env bash
set -euo pipefail
artifact="$1"
[[ -s "$artifact" && -s "$artifact.sha256" ]]
[[ "$(shasum -a 256 "$artifact" | awk '{print $1}')" == "$(cat "$artifact.sha256")" ]] || { echo "Checksum mismatch: $artifact" >&2; exit 1; }
case "$artifact" in
  *.zip) unzip -tq "$artifact";;
  *.tar.gz) tar -tzf "$artifact" >/dev/null;;
  *.dmg) hdiutil verify "$artifact" >/dev/null;;
  *) echo "Unsupported archive: $artifact" >&2; exit 2;;
esac
