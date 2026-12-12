#!/usr/bin/env bash
set -euo pipefail
root="$(git rev-parse --show-toplevel)"
previous="$(git -C "$root" config --get core.hooksPath || true)"
case "${1:-}" in
  --restore)
    [[ $# == 2 ]] || exit 2
    if [[ -z "$2" ]]; then git -C "$root" config --local --unset core.hooksPath || true
    else git -C "$root" config --local core.hooksPath "$2"; fi
    exit 0 ;;
  ""|--replace) [[ $# -le 1 ]] || exit 2 ;;
  *) echo "Usage: $0 [--replace | --restore <previous-path>]" >&2; exit 2 ;;
esac
if [[ -n "$previous" && "$previous" != ".githooks" && "${1:-}" != "--replace" ]]; then
  printf 'Existing core.hooksPath: %s\nUse --replace explicitly.\n' "$previous" >&2
  exit 1
fi
printf 'Restore with: bash tool/install_hooks.sh --restore %q\n' "$previous"
chmod +x "$root/.githooks/pre-push"
git -C "$root" config --local core.hooksPath .githooks
echo 'Installed ZARVAN Git hooks.'
