#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
packages=("$@")
if [ "${#packages[@]}" -eq 0 ]; then
  packages=(zarvan_core zarvan_tools zarvan_flutter zarvan_gameplay)
fi

for package in "${packages[@]}"; do
  case "$package" in
    zarvan_core|zarvan_tools|zarvan_flutter|zarvan_gameplay) ;;
    *) printf 'Unknown package: %s\n' "$package" >&2; exit 2 ;;
  esac
  (
    cd "$repo_dir/packages/$package"
    case "$package" in
      zarvan_core|zarvan_tools)
        dart analyze --fatal-infos
        dart pub global run coverage:test_with_coverage
        python3 "$repo_dir/tool/check_coverage.py" .
        ;;
      zarvan_flutter)
        flutter analyze --fatal-infos
        flutter test --coverage --reporter expanded
        ENGINE_TEST_SHADER_ASSET=missing flutter test \
          test_support/gpu_light_shader_unavailable_test.dart \
          --coverage --coverage-path coverage/missing_shader.info --reporter expanded
        python3 "$repo_dir/tool/check_coverage.py" . \
          coverage/lcov.info coverage/missing_shader.info
        ;;
      zarvan_gameplay)
        flutter analyze --fatal-infos
        flutter test --coverage --reporter expanded
        python3 "$repo_dir/tool/check_coverage.py" .
        ;;
    esac
  )
done
