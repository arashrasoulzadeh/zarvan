#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
packages=(zarvan_core zarvan_physics zarvan_tools zarvan_analytics zarvan_rendering zarvan_flutter zarvan_gameplay zarvan_ads zarvan_studio)
if [[ "${1:-}" == --list ]]; then printf '%s\n' "${packages[@]}"; exit 0; fi
if [[ $# -gt 0 ]]; then packages=("$@"); fi
for package in "${packages[@]}"; do
  case "$package" in
    zarvan_core|zarvan_physics|zarvan_tools|zarvan_analytics|zarvan_rendering|zarvan_flutter|zarvan_gameplay|zarvan_ads|zarvan_studio) ;;
    *) printf 'Unknown package: %s\n' "$package" >&2; exit 2 ;;
  esac
done

# A separate directory per invocation prevents accidentally using an old report.
# Use the SDK group from CONTRIBUTING.md when calling this script locally.
status=0
for package in "${packages[@]}"; do
  set +e
  bash -e -o pipefail -c '
    repo_dir="$1"; package="$2"
    cd "$repo_dir/packages/$package"
    mkdir -p coverage
    work="$(mktemp -d "$PWD/coverage/validation.XXXXXX")"
    echo "Coverage evidence: $work"
    git rev-parse HEAD > "$work/revision.txt"
    dart --version > "$work/sdk.txt" 2>&1
    gate="$repo_dir/tool/check_coverage.py"
    python3 "$gate" . --snapshot-sources "$work/sources.json"
    case "$package" in
      zarvan_core|zarvan_physics|zarvan_tools|zarvan_analytics)
        dart pub get
        dart analyze ${ZARVAN_ANALYZE_FLAGS:---fatal-infos}
        dart test --coverage="$work/raw" --reporter json > "$work/tests.jsonl"
        dart pub global run coverage:format_coverage --lcov --in="$work/raw" --out="$work/lcov.info" --packages=.dart_tool/package_config.json
        ;;
      *)
        flutter --version >> "$work/sdk.txt"
        flutter pub get
        flutter analyze ${ZARVAN_ANALYZE_FLAGS:---fatal-infos}
        flutter test --coverage --coverage-path "$work/lcov.info" --reporter json > "$work/tests.jsonl"
        if [[ "$package" == zarvan_flutter ]]; then
          ENGINE_TEST_SHADER_ASSET=missing flutter test test_support/gpu_light_shader_unavailable_test.dart \
            --coverage --coverage-path "$work/missing_shader.info" --reporter json > "$work/missing_shader.jsonl"
        fi
        ;;
    esac
    reports=("$work/lcov.info")
    if [[ "$package" == zarvan_flutter ]]; then reports+=("$work/missing_shader.info"); fi
    raw_args=()
    if [[ -d "$work/raw" ]]; then raw_args=(--raw-dir "$work/raw"); fi
    python3 "$gate" . "${reports[@]}" --seal "$work/manifest.json" --source-snapshot "$work/sources.json" ${raw_args[@]+"${raw_args[@]}"}
    if [[ "${ZARVAN_COVERAGE_GATE:-enforce}" == report ]]; then
      python3 "$gate" . "${reports[@]}" --manifest "$work/manifest.json" ${raw_args[@]+"${raw_args[@]}"} 2>&1 | tee "$work/gate.txt" || echo "::warning::Coverage below 100% target for $package (report-only mode)"
    else
      python3 "$gate" . "${reports[@]}" --manifest "$work/manifest.json" ${raw_args[@]+"${raw_args[@]}"} 2>&1 | tee "$work/gate.txt"
    fi
  ' coverage-worker "$repo_dir" "$package"
  code=$?
  set -e
  if [[ $code != 0 ]]; then status=1; fi
done
exit "$status"
