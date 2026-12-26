# TODO — ZARVAN

This is the single active backlog for unfinished and proposed work. Remove an
item once its implementation **and required acceptance checks** are complete;
record shipped changes in [CHANGELOG.md](CHANGELOG.md). Do not recreate
separate TODO, remaining-work, cleanup, or issue-audit lists. Historical
design decisions, benchmark evidence and reusable QA procedures remain in
their respective documentation; the outstanding actions are tracked here.

Do not implement an item, alter public dependencies, publish a release or
start work on a consumer game without the owner's authorization. Use
[ENGINE_SYSTEMS.md](ENGINE_SYSTEMS.md) and the [complete agent inventory](agent-index/README.md)
to find the relevant source, tests and docs. Keep the 100% agent-reference
and executable-line coverage rules in [AGENTS.md](AGENTS.md) and
[CONTRIBUTING.md](CONTRIBUTING.md).

## Engine performance and rendering

- [ ] Profile remaining large-level zone scans in `TeleporterSystem` and
  `ConveyorZoneSystem`; introduce spatial filtering or additional
  allocation/lookup improvements only where the data supports them. Preserve
  deterministic visitation and behavior; compare representative workloads
  against the [P0/P1/P2 benchmark report](docs/performance-baseline.md).
- [ ] Evaluate the direct `ImageFilter.shader` route for Impeller post-FX
  without frame snapshots; measure Android/iOS device frame times and keep
  the existing compatibility path where required. See
  [post-processing limitations](docs/concepts/post-processing.md).
- [ ] Verify remaining real-device GPU/shadow/post-FX behavior, fallback
  correctness and rendering performance on supported platforms, including
  Android and iOS. Capture comparable Windows/Linux desktop baselines where
  missing; use device/profile evidence rather than desktop-only measurements.
- [ ] Evaluate additional post-FX: depth of field, motion blur, and localized
  shockwave/heat-haze distortion (distinct from the shipped CRT curvature).
  Define visual, accessibility and performance requirements before implementing;
  verify supported backends and compatibility fallbacks. See
  [post-processing limitations](docs/concepts/post-processing.md).

## Strategy gameplay

- [ ] Design and, once authorized, implement first-class timed RTS research:
  spend team resources, enforce prerequisites, progress deterministically, and
  grant technologies on completion. Cover rejected/duplicate requests, save and
  rollback, events and unit tests; preserve existing `grantTech` and producer
  contracts. See [RTS tech trees](docs/concepts/realtime-strategy.md#tech-trees).

## Idle polish

- [ ] Run idle gameplay performance and lifecycle checks on actual devices;
  exercise offline progression, return/resume and cloud-save conflict/
  recovery flows end-to-end.
- [ ] Complete or verify a real cloud-save walkthrough and device localization/
  RTL review for the existing idle menus, research and progression screens;
  fix only demonstrated gaps.

## Build pipeline and remote execution

- [ ] Implement a server-side `PipelineRunner` executor and build panel able
  to run the same versioned graph, stream typed events/logs/progress,
  cancel work and report terminal results.
- [ ] Expose authenticated remote run history and retained artifact downloads,
  with isolated build workspaces, authorization, integrity verification and
  retention limits. Reuse the local history/artifact contracts; do not expose
  arbitrary filesystem paths or treat artifact references as access tokens.
- [ ] Extend build cancellation and timeout handling to descendant process
  trees, standalone Flutter compilation/install and the legacy release command.
  Define platform-appropriate process termination and cleanup; test cancellation,
  timeout, terminal events and cache/artifact integrity without orphaned jobs.
  See [build pipeline documentation](docs/tools/build.md).
- [ ] Add further reusable built-in validation, release or packaging step
  types when concrete pipelines require them; keep the versioned registry,
  deterministic cache semantics and existing CLI behavior.
  See [build pipeline documentation](docs/tools/build.md).

## Studio

- [ ] Complete the [variable store PRD](docs/proposals/variable-store-prd.md)
  after the core store and sandbox operations. Add authored actions and
  conditions, Studio definition editing and dependency inspection, a playtest
  timeline, and automatic game and scene lifecycle integration. Verify the
  pickup and door workflow, save migration and agent access before closing.

### Usability and desktop acceptance

- [ ] Run a first-user usability session: create a project, build a level
  containing a tilemap, ten entities and a trigger, and play-test it in
  under ten minutes. Record friction and address verified issues, including
  guided missing-tool/SDK setup, tool-settings retry and error recovery.
- [ ] Run the complete [manual level-editor QA procedure](docs/studio/qa-level-editor.md)
  on macOS, including separate play-test window lifecycle and packaged
  Create Project wizard / bundled CLI setup.
- [ ] Run the same manual procedure on Windows, including packaged installer,
  project creation, native file dialogs and play-test.
- [ ] Run the same manual procedure on Linux, including packaged installer,
  project creation, native file dialogs and play-test.
- [ ] Configure the Studio release server and publish a signed update
  manifest after authorization; verify installation, signing, download,
  integrity checks and update behavior on each desktop target. Keep updates
  disabled unless configured.

### Deferred IDE capability

- [ ] Design a separate Studio Dart debugger phase, then implement only after
  authorization; evaluate integration with standard Dart debugging tools,
  breakpoint/step/inspect workflows, launch/attach and session teardown, and
  platform acceptance. This is separate from the shipped IDE/LSP phase. See
  [Studio status](docs/studio/studio.md) and [design](docs/studio/design.md).

## Repository validation and technical debt

The validation infrastructure is already present. The [historical audit evidence](https://github.com/arashrasoulzadeh/zarvan/blob/1b2489c33ea78fbf5c0859a3ff6d639efc4734d0/be_resolved.md) is retained in Git history, not as a second backlog. The following items track
outstanding evidence, coverage gaps and follow-up review, not work to recreate
the existing workflows. See the [full validation workflow](.github/workflows/full_validation.yml),
[coverage tool](tool/coverage.sh) and [contributor validation guide](CONTRIBUTING.md#full-validation-and-coverage).

- [ ] **TST-001 / TST-006 — Complete full-matrix validation and coverage.**
  Run all nine packages at one revision with minimum-supported and pinned
  current SDKs; record exact SDKs, analyzer/format/test results and per-package
  coverage artifacts. Resolve uncovered lines and platform/SDK failures
  without lowering the existing 100% line target, suppressing analyzer infos,
  silently raising manifest minimums or ignoring missing production sources.
- [ ] **TST-002 — Verify coverage provenance and executable-line completeness.**
  Retain raw VM versus LCOV checks, source hashes and malformed/truncated/
  stale report regressions; establish independent instrumentable-line
  evidence for Flutter and separate evidence for browser/native-only code.
  Do not equate sealed collector records with every executable line.
- [ ] **TST-004 — Finish integration verification.** Run each checked-in
  Flutter, Gameplay, Rendering and Tools integration suite on an appropriate
  supported host/device/browser; preserve machine-readable reports, exact
  paths and real outcomes, including any platform-specific failures.
- [ ] **TST-005 — Finish external-consumer validation.** Generate each of the
  four templates outside the monorepo without local overrides; verify
  published Git lockfile refs, analyze/test/build, actual upgrade behavior
  and WebP/asset transformation end-to-end.
- [ ] **TST-008 — Audit conditional, skipped and flaky tests.** Collect complete
  machine-readable reports for all packages and platforms. Map every skip,
  restriction, retry, quarantine and unexplained result to its test, reason
  and replacement coverage; resolve or explicitly justify it.
- [ ] **TST-009 — Audit scripts and native tooling.** Map each command, input,
  output, side effect, cleanup and error path to a test. Confirm Python,
  JavaScript/browser, Bash/ShellCheck, Dart and native packaging checks in
  isolated fixtures and real installer runs as appropriate.
- [ ] **TST-010 — Complete the source/behavior audit.** Inspect every package's
  public contracts, implementation, tests, benchmarks, Showcase and platform
  code for untested behavior, errors, determinism, lifecycle, persistence and
  concurrency. Run representative benchmarks and investigate branch/mutation
  coverage and device-only behavior; record concrete findings and reproducing
  regressions rather than claiming success from the file inventory.
- [ ] Verify analytics durable-store ordering, crash/restart recovery, and
  server event-ID deduplication / retry semantics with actual failure cases.
- [ ] Audit dependency usage and public/API ownership using real call sites:
  Core authoring versus runtime operations, generic Flutter helpers, and
  idle wave-combat versus general platformer logic. Verify direct dependencies,
  acyclic ownership, consumer imports, external template compatibility and
  docs/test registration. Preserve the current nine-package structure; only
  consider further extraction when an independent consumer and actual
  boundary defect justify it and the owner authorizes it.

## Engine publication (requires authorization)

- [ ] Prepare and verify pub.dev release readiness for all nine packages:
  validate metadata, dry-run publication in dependency order, plan consistent
  version dependencies and self-referencing Git ref migration, and validate
  generated external consumers. Do not remove `publish_to: none`, publish,
  tag or push a release until explicitly authorized. Follow the
  [engine release checklist](docs/engine-releasing.md).

## Shaer consumer-game QA (separate project)

These issues belong to the Shaer game, not automatically to the ZARVAN engine.
Verify against that consumer project and its target devices before touching
engine code. Their completion is not established by this repository.

- [ ] Visually review the Endless and Race game screens, lives, and the
  continue-with-ad offer.
- [ ] Investigate the 120 Hz device running at 115–120 fps despite
  `maxFps: 60`; confirm battery-friendly 60 fps behavior on-device.
- [ ] Fix long four-line poems overlapping the lower-left blossom when
  reproduced.
- [ ] Re-measure first-open and back-navigation lag in the poet dialog.
- [ ] Verify the armed-hint gold glow and author-label guard on-device.
- [ ] Review accessibility: larger poem-text option and contrast of
  cream-on-lapis labels.
- [ ] Check Persian digits and RTL layout on every screen.
