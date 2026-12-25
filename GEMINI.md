# GEMINI.md

Entrypoint for Gemini (Gemini CLI and Antigravity) working on the ZARVAN engine repository. Keep this file concise and pointer-first — `AGENTS.md` is already auto-loaded alongside this file in Antigravity, so do not duplicate repository rules here.

## Canonical guidance

Read these before making changes (when prose conflicts with code, current `pubspec.yaml` manifests, public `lib/<package>.dart` exports, and tests take precedence):

- [AGENTS.md](AGENTS.md) — mandatory repository rules, non-negotiable architectural boundaries, and workflow.
- [FOR_AGENTS.MD](FOR_AGENTS.MD) — task-based package and documentation map.
- [ENGINE_SYSTEMS.md](ENGINE_SYSTEMS.md) — detailed mechanics, systems, source ownership, docs and test navigation.
- [agent-index/README.md](agent-index/README.md) — 100% tracked-path inventory, with per-package source, test, benchmark and documentation shards.
- [CLAUDE.md](CLAUDE.md) — engineering conventions, SOLID/DRY bar, self-referencing Git dependency rules, and ECS extension pitfalls.
- [CONTRIBUTING.md](CONTRIBUTING.md) — local setup, package validation commands, and contribution expectations.
- [docs/contributing-docs.md](docs/contributing-docs.md) — MkDocs conventions and generated-reference regeneration commands.

## Gemini-specific notes

- **Single backlog:** [TODO.md](TODO.md) is the only active task list. Remove completed items after acceptance; record shipped work in CHANGELOG.md and do not create competing backlog files.

- **Git and attribution:** Do not copy the `Co-Authored-By: Claude ...` trailer from `CLAUDE.md`. Do not commit or push without explicit user authorization. Preserve unrelated local edits in the working tree.
- **Mandatory 100% agent-reference coverage:** follow [AGENTS.md](AGENTS.md#mandatory-100-agent-reference-coverage). Before editing use the systems map and relevant inventory shard. Review/update semantic navigation, docs and tests for changed capabilities; stage path changes, regenerate with `python3 tool/update_agent_index.py`, stage `agent-index/`, and always run `python3 tool/update_agent_index.py --check`. This does not substitute for actual test coverage.
- **Keep docs and generated files in sync** (matching the reminders configured for other agents):
  - After changing public APIs under `packages/*/lib/*.dart`, check whether that package's `README.md` or `FOR_AGENTS.MD` needs updating.
  - After changing component schemas or engine operations, regenerate `docs/reference/components.md`, `docs/reference/operations.md`, `docs/reference/transports.md`, and `packages/zarvan_core/lib/src/ops/bundled_docs.g.dart` per [docs/contributing-docs.md](docs/contributing-docs.md).
  - When updating `docs/` pages or package READMEs that are bundled into Studio, check whether their copies under `packages/zarvan_studio/assets/studio_docs/` need updating too.
- **Local workspace hygiene:** Keep gitignored sample/consumer game directories (`test_game/`, `examples/`, `zahaak/`, `adad_bazi/`, `circles/`, `dishwasher/`, `mobarez/`, `gravity/`) out of commits. There is no root `pubspec.yaml`; always run Dart/Flutter tools inside each affected package directory.

## Package validation quick reference

Run checks inside each affected package and its downstream dependents (check `pubspec.yaml` for exact edges; some older tables in `CLAUDE.md`/`CONTRIBUTING.md` omit newer packages):

- **Pure Dart** (`dart analyze --fatal-infos && dart test`, Dart `^3.9.0`):
  `zarvan_core`, `zarvan_physics`, `zarvan_tools`, `zarvan_analytics`
- **Flutter** (`flutter analyze --fatal-infos && flutter test`):
  - Dart `^3.9.0`: `zarvan_rendering`, `zarvan_ads`
  - Dart `^3.10.0` / Flutter `>=3.38.1`: `zarvan_flutter`
  - Dart `^3.13.0` / Flutter `>=3.47.0`: `zarvan_gameplay`, `zarvan_studio`. Read manifests for exact constraints and check Studio's ads registration test.
- **Docs & Website** (when touching `docs/`, `landing/`, `tool/build_site.py`, `tool/site_nav.yaml`, or `tool/site_assets/`):
  Keep English (`docs/`) and Persian (`docs/fa/`) in 100% 1:1 parity with the unified ZARVAN style, and run `python3 -m unittest discover -s tool -p 'test_build_site.py'` and `python3 tool/build_site.py --strict --check` (auto-checked by `.githooks/pre-push`; install via `bash tool/install_hooks.sh`).
