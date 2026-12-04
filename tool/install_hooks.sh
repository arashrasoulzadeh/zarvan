#!/usr/bin/env bash
# Enable versioned ZARVAN git hooks (pre-push bilingual website & style check).
set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel)"
chmod +x "$REPO_ROOT/.githooks/pre-push"
git -C "$REPO_ROOT" config core.hooksPath .githooks
echo "Installed ZARVAN git hooks from .githooks/ (core.hooksPath=.githooks)."
