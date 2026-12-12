# Contributing

Start with [README.md](README.md) for the project overview,
[ARCHITECTURE.md](ARCHITECTURE.md) for package boundaries, and
[CLAUDE.md](CLAUDE.md) for the established engineering conventions.

## Local setup

Use a Flutter SDK that includes Dart compatible with the affected package manifests. Core and CLI require Dart `^3.9.0`; Studio requires Dart `^3.13.0`
and Flutter `>=3.47.0` because it uses standalone `material_ui` widgets.
There is no root `pubspec.yaml`; resolve dependencies and run tools inside
each package.

From the repository root:

```bash
# Pure Dart packages
for pkg in zarvan_core zarvan_physics zarvan_tools zarvan_analytics; do
  (cd packages/$pkg && dart pub get) || exit 1
done
# Flutter packages
for pkg in zarvan_rendering zarvan_flutter zarvan_gameplay zarvan_ads zarvan_studio; do
  (cd packages/$pkg && flutter pub get) || exit 1
done
```

The checked-in `pubspec_overrides.yaml` files make engine packages,
including Studio, use sibling packages during local development.
Preserve the Git dependencies in `pubspec.yaml`: consumers need consistent repository refs.
Local overrides do not validate external Git dependency resolution.

Inspect each manifest before testing a generated game against a particular ref. Internal Git dependencies and the generated project's engine ref must agree.

With GNU Make and Flutter on your `PATH`, build or launch Studio from the
repository root:

```sh
make build  # Build Studio in release mode.
make run    # Launch Studio in debug mode with hot reload.
```

The Makefile selects your desktop platform automatically. Set `STUDIO_PLATFORM`
to `macos`, `linux`, or `windows` to select it explicitly, and run on the
matching host. Set `FLUTTER` to use a specific Flutter executable.

## Validation

Run these from the repository root for the packages affected by a change,
including downstream packages when a shared API changes:

```bash
# Run only affected packages and their downstream dependents, or all:
for pkg in zarvan_core zarvan_physics zarvan_tools zarvan_analytics; do
  (cd packages/$pkg && dart analyze --fatal-infos && dart test) || exit 1
done
for pkg in zarvan_rendering zarvan_flutter zarvan_gameplay zarvan_ads zarvan_studio; do
  (cd packages/$pkg && flutter analyze --fatal-infos && flutter test) || exit 1
done
# Documentation
python -m pip install -r tool/site_requirements.txt
python -m unittest discover -s tool -p 'test_build_site.py'
python -m unittest discover -s tool -p 'test_build_api_docs.py'
python tool/build_site.py --strict --check
```

For API documentation, use Flutter 3.38.9 for the legacy-compatible group
(`zarvan_core`, `zarvan_physics`, `zarvan_rendering`, `zarvan_flutter`,
`zarvan_tools`, `zarvan_ads`, `zarvan_analytics`) and Flutter 3.50.3 for
`zarvan_gameplay` and `zarvan_studio`, matching the Pages workflow. Run
`python tool/build_api_docs.py <package> ...` with each SDK selected, then
`python tool/build_api_docs.py --verify` after building all nine packages.
The script rejects Dartdoc warnings, command failures, and missing indexes.
Use `python tool/build_site.py --strict --out site` before generating API docs
if you want the complete local website; the `--check` command does not write `site/`.

For Studio-only changes, use the same analysis and test commands as the
Studio CI workflow, without resolving or analyzing every package separately:

```bash
cd packages/zarvan_studio
flutter pub get
flutter analyze --fatal-infos
flutter test
```

Return to the repository root before running other root-relative commands.
Use `flutter run -d macos` (or `linux` / `windows`) from the Studio package
for manual desktop verification. A native desktop build is also checked by CI.

Format changed Dart files with `dart format`. Add regression tests for bug
fixes and behavioral tests for new features. For documentation-only edits,
check local links, examples against source, and `git diff --check`.
The workflows in [.github/workflows](.github/workflows) define the package
CI checks and their path filters.

For hot-path changes, also run the relevant benchmarks under
`packages/zarvan_core/benchmark/` and `packages/zarvan_gameplay/benchmark/`.
For CLI or dependency changes, verify a generated game resolves dependencies
and builds against the intended published Git ref; local package tests alone
do not cover that integration. Publishing or pushing requires authorization.

## Trying the engine

Run the local CLI from its package directory:

```bash
cd packages/zarvan_tools
dart run bin/zarvan.dart --help
```

See [the CLI guide](packages/zarvan_tools/README.md) for `create`, `upgrade`,
`lint`, and `pack-assets`. Generated games are separate Flutter projects.
The ignored `test_game/` directory may exist in a developer checkout but
is not supplied by a fresh clone. Keep local sample games out of commits.

## Submitting changes

Keep changes focused, document public API changes in the relevant package
README, and update [CHANGELOG.md](CHANGELOG.md) for completed work.
Use [TODO.md](TODO.md) for remaining tasks and
[TODO.md](TODO.md)'s "Parked decisions" for parked rendering discussions.
Describe the problem, resulting behavior, and checks performed in a pull
request. Explain why a fix works and identify any unverified device behavior.
