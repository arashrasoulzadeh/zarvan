---
title: "Releasing the engine"
description: "Checklist and runnable verification commands for cutting a unified ZARVAN engine release across all 19 packages, templates, and docs."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">MAINTAINERS · MONOREPO RELEASE · UNIFIED VERSIONING</p>

# Releasing the engine

(Releasing a *game* to the stores is a different guide: [Releasing to the stores](releasing.md).)

The engine ships as one unit. Every package under `packages/` carries the same `version`, and every one keeps `publish_to: none` until the pub.dev plan in `TODO.md` is carried out; `release_consistency_test.dart` in `zarvan_core` enforces both, so adding a package (like `zarvan_idle`) without them fails CI.
</div>

## Release checklist

1. Confirm every package workflow and local verification check is green on `main` (pure-Dart packages, Flutter packages, Studio, CLI, and docs).
2. Bump `version:` in **every** `packages/*/pubspec.yaml` to the same value, and move the `[Unreleased]` entries in `CHANGELOG.md` under the new version.
3. Run `release_consistency_test.dart` to verify every package shares one `version`, sets `publish_to: none`, and ships `LICENSE`, `README.md`, and `CHANGELOG.md` (except `zarvan_studio`, which is an app).
4. Run the end-to-end check from [CLAUDE.md](../CLAUDE.md): `zarvan create` for each template (`default_game`, `topdown_game`, `strategy_game`, `idle_game`) against the pushed repo, then analyze and test each generated project.
5. Tag `vX.Y.Z` and push the tag. Generated projects pin `ref: main` unless created with `--ref`; if the release should pin a tag, update every self-referencing `ref:` to it **in the same commit** (see the known limitation in [CLAUDE.md](../CLAUDE.md)).
6. When publishing to pub.dev starts: remove `publish_to: none` per package, publish in dependency order (`zarvan_schema`, `zarvan_core`, `zarvan_flutter`, then `zarvan_platformer`, `zarvan_strategy`, `zarvan_idle`, `zarvan_cli`, `zarvan_api`, and remaining companion/leaf packages), and replace the git dependencies with version constraints.

!!! warning
    Do not commit, tag, or push a release without explicit authorization. Always verify generated templates against the pushed ref rather than relying solely on local `pubspec_overrides.yaml` overrides.

## Runnable verification commands

Run all commands below from the repository root.

### 1. Release consistency check

Verifies version unity, `publish_to: none`, and package metadata across `packages/*`:

```bash
(cd packages/zarvan_core && dart test test/release_consistency_test.dart)
```

### 2. Pure-Dart test & analyze loop

Covers all 9 pure-Dart packages (Dart `^3.9.0`):

```bash
for pkg in zarvan_schema zarvan_database zarvan_core zarvan_assets zarvan_achievements zarvan_eye zarvan_api zarvan_build zarvan_cli; do
  echo "=== $pkg ==="
  (cd packages/$pkg && dart pub get && dart analyze --fatal-infos && dart test) || exit 1
done
```

### 3. Flutter test & analyze loop

Covers the 7 Flutter packages that have `test/` suites plus the 3 analyze-only UI/companion packages (`zarvan_ui`, `zarvan_studio_api`, `zarvan_ads_studio`):

```bash
for pkg in zarvan_flutter zarvan_platformer zarvan_strategy zarvan_idle zarvan_quiz zarvan_ads zarvan_studio; do
  echo "=== $pkg ==="
  (cd packages/$pkg && flutter pub get && flutter analyze --fatal-infos && flutter test) || exit 1
done

for pkg in zarvan_ui zarvan_studio_api zarvan_ads_studio; do
  echo "=== $pkg (analyze only) ==="
  (cd packages/$pkg && flutter pub get && flutter analyze --fatal-infos) || exit 1
done
```

!!! note
    `zarvan_studio_api`, `zarvan_studio`, and `zarvan_ads_studio` require Dart `^3.10.8`.

### 4. `zarvan create` smoke check (all 4 templates)

Tests scaffolding against the pushed Git ref (replace `--ref main` if verifying a release tag) and cleans up in `/tmp`:

```bash
SMOKE_DIR=$(mktemp -d /tmp/zarvan_smoke.XXXXXX)
for tpl in default_game topdown_game strategy_game idle_game; do
  echo "=== Smoke: $tpl ==="
  dart run packages/zarvan_cli/bin/zarvan.dart create "smoke_$tpl" \
    --template "$tpl" \
    --output-dir "$SMOKE_DIR" \
    --ref main || exit 1
  (cd "$SMOKE_DIR/smoke_$tpl" && flutter analyze --fatal-infos && flutter test) || exit 1
done
rm -rf "$SMOKE_DIR"
```

### 5. Docs strict check & generated reference freshness

Verifies MkDocs hooks, strict link/asset checking, `llms.txt` / `agent-docs/` generation, and up-to-date component/operation references:

```bash
python -m unittest discover -s hooks -p 'test_*.py'
mkdocs build --strict
test -s site/llms.txt && test -s site/llms-full.txt
test -s site/agent-docs/manifest.json

# Generated reference & bundled docs checks
(cd packages/zarvan_api && dart test test/docs_test.dart)
(cd packages/zarvan_core && dart test test/ops/engine_docs_test.dart)
```

## Publishing readiness (checked)

`dart pub publish --dry-run` on `zarvan_schema` (with `publish_to: none` removed in a scratch copy) reports **0 warnings**: it has a `LICENSE`, `README.md`, `CHANGELOG.md`, and valid metadata. The other packages cannot dry-run yet only because their dependency on `zarvan_schema`/`zarvan_core` is a git dependency; once those two are on pub.dev, replace the git blocks with `^0.1.0` constraints and re-run the dry run in dependency order.

## Next steps

- Review local setup and dependency overrides in [CONTRIBUTING.md](../CONTRIBUTING.md).
- For game store builds (Android AAB / iOS IPA), see [Releasing to the stores](releasing.md).
- Check generated docs regeneration rules in [Working on the docs](contributing-docs.md).
