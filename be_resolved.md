# To be resolved — scripts, warnings and test audit

**Audit date:** 2026-12-12  
**Repository:** arashrasoulzadeh/zarvan  
**Branch:** main  
**Reviewed commit:** 5ce2dbfa6d10527945a466aac7cb6ca7cb3e0493  
**Scope:** documentation-only issue inventory. Do not mark an item resolved until its acceptance checks have passed. No implementation, tests, configuration or CI fixes were made during this audit.

## Evidence and limits

- The recursive tracked Git tree was inventoried (2,423 entries including directories); 757 package library Dart source files and 611 package test files were counted across nine packages. Counts are not test cases or coverage percentages.
- Reviewed all ten workflow definitions, the root Makefile, repository shell/Python tooling, Studio packaging and verification scripts, Dart tool/CLI entrypoints, selected website JavaScript and Python builder sections, and selected test sources. This is a partial static audit of the full codebase, not an exhaustive source-level verification. Benchmark scripts, native build scripts and all engine/test implementations remain to be inspected.
- GitHub Actions results for the reviewed head were read, including the latest Core, Tools, Studio and Docs job logs. No new tests, analyzers, coverage collectors or builds were executed: this environment could not clone the repository (DNS/network unavailable) and has no Dart/Flutter SDK. A green run is not proof of complete tests. Confirmed findings and static risks are labeled separately; verification-required entries are not claims of a proven bug.
- Severity is a proposed triage priority, not an externally validated classification.
- Line numbers refer to the reviewed revision; search the cited symbol if they drift.

## Existing CI baseline (not newly executed)

| Workflow | Result | Evidence |
| --- | --- | --- |
| [Core](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48956189208) | Success | Analysis clean; 1,697 tests passed; undeclared regression tag warning |
| [Tools](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48956188867) | Success | Analysis clean; 263 tests passed, 2 skipped (cwebp missing) |
| [Studio](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48956188899) | Success | Analysis clean; 493 tests passed; dummy packaging smoke checks and macOS debug build passed; Xcode warning |
| [Docs](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48956188906) | Success | Site builder tests and strict build passed; 30 unresolved Dartdoc references and 2 skipped package API builds; deployment succeeded |

Other five package workflows did not run at this head in the inspected run list. No full coverage report was obtained.

## Confirmed CI warnings and skipped checks

- [x] **CI-001 — Publish missing Gameplay API documentation** (High; CI log)
  - **Files / locations:** .github/workflows/docs.yml:74-79,107-116; packages/zarvan_gameplay/pubspec.yaml (environment)
  - **Evidence / impact:** Docs run 48956188906, job 150574638353: Flutter 3.38.9 cannot satisfy Dart ^3.13.0; 'Because zarvan_gameplay requires SDK version ^3.13.0, version solving failed.' The workflow catches the failure and deploys anyway.
  - **Acceptance / reproduction:** Use a compatible documentation SDK for Gameplay without reintroducing the known older-SDK dartdoc workaround regression for other packages. Run flutter pub get and dart doc . in Gameplay; assert site/api/zarvan_gameplay/index.html is nonempty and deployed.

- [x] **CI-002 — Publish missing Studio API documentation** (High; CI log)
  - **Files / locations:** .github/workflows/docs.yml:74-79,107-116; packages/zarvan_studio/pubspec.yaml
  - **Evidence / impact:** Same docs job: 'Because zarvan_studio requires SDK version ^3.13.0, version solving failed.' Studio API pages are skipped on a green workflow.
  - **Acceptance / reproduction:** Run Studio doc generation on its compatible SDK and verify site/api/zarvan_studio/index.html. Add a regression assertion that all nine package API indexes exist before upload.

- [x] **CI-003 — Do not silently publish an incomplete API reference** (High; Static + CI log)
  - **Files / locations:** .github/workflows/docs.yml:107-116,118-120
  - **Evidence / impact:** The per-package loop converts any failed pub get or dart doc into an annotation and exits successfully. CI-001 and CI-002 demonstrate a real incomplete deployment.
  - **Acceptance / reproduction:** Introduce explicit required API build results; inject a failing package command and assert the build job fails or deployment is blocked. Check all expected index files and report any intentional exclusions explicitly.

- [x] **CI-004 — Run the skipped real WebP conversion tests** (High; CI log)
  - **Files / locations:** .github/workflows/zarvan_tools.yml:23-29; packages/zarvan_tools/test/cli/webp_transform_test.dart (samePixels group)
  - **Evidence / impact:** Tools run 48956188867, job 150574638316: 263 passed, 2 skipped because cwebp not installed. Skips: 'a real cwebp round-trip verifies, hidden colour of transparent pixels aside' and 'a 16-bit png is compared at 8 bits per channel'.
  - **Acceptance / reproduction:** Install the appropriate WebP tooling on the CI runner and exercise actual conversion. Confirm both named tests execute and pass, with no silent skip; add a separate missing-tool negative-path test.

- [x] **CI-005 — Register the regression test tag** (Low; CI log)
  - **Files / locations:** packages/zarvan_core/test/component_store_test.dart; packages/zarvan_core/dart_test.yaml (absent in tree)
  - **Evidence / impact:** Core run 48956189208, job 150574638766: 'Warning: A tag was used that wasn't specified in dart_test.yaml.' Tag regression is used by the recycled entity ID/dangling entityToDense mapping test.
  - **Acceptance / reproduction:** Declare the tag in the package test configuration. Run dart test test/component_store_test.dart; assert no undeclared-tag warning and that the regression test still runs.

- [x] **CI-006 — Eliminate or explicitly justify repeated macOS Flutter Assemble work** (Medium; CI log)
  - **Files / locations:** packages/zarvan_studio/macos/Runner.xcodeproj/project.pbxproj:344-362
  - **Evidence / impact:** Studio macOS run 48956188899, job 150574638269: Xcode warns Run Script phase in target Flutter Assemble runs every build because no outputs are specified.
  - **Acceptance / reproduction:** Inspect the generated Xcode input/output lists and tripwire. Measure two successive builds, then verify correct incremental rebuild and no stale assets after a source change. If the phase intentionally runs always, document that choice instead of disabling it blindly.

### Resolution progress

The six CI fixes are implemented in the follow-up change: separate SDK groups with a required nine-package documentation gate; real WebP encoder installation and missing-encoder subprocess coverage; a registered regression tag; and an explicitly always-run Flutter Assemble phase with an Xcode warning regression check. The four Python API-gate regression tests passed locally using isolated fixtures and injected failures. CI-003 is verified: the [Docs workflow](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48963936946/job/150599300015) completed the required API gate regression-test step successfully on commit `15592a4c3d5648a481313ba36592f1ae08d7f91f`. The tested failure paths return nonzero, and the workflow requires the nine-package verification step before artifact upload; deployment depends on the successful build job. CI-005 is verified: [Core CI job 150599300972](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48963936944/job/150599300972) passed analysis, the complete test suite (including the recycled-ID regression test), the undeclared-tag warning gate, and Dartdoc. CI-004 is verified: [Tools CI job 150599299859](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48963936881/job/150599299859) installed cwebp, passed analysis and all 267 tests, including both formerly skipped real encoder tests and the missing-executable subprocess regression. CI-001 and CI-002 are verified: [Docs build job 150599300015](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48963936946/job/150599300015) generated Gameplay (8 public libraries) and Studio (4 public libraries) with the modern SDK, passed the nine-index gate and uploaded the artifact; [Pages deploy job 150601381204](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48963936946/job/150601381204) reported success for the same implementation commit. CI-006 is verified through the explicitly documented always-run alternative: [Studio macOS job 150599299732](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48963936921/job/150599299732) built the debug app, passed the Assemble warning gate with no matching warning in the logs, and passed DMG packing verification. No two-build timing or source-change incremental benchmark was performed; this resolution intentionally preserves Flutter's incremental graph and makes no performance improvement claim. [Studio test job 150599300057](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48963936921/job/150599300057) passed analysis, all 493 tests, and Linux/Windows packaging smoke checks. All eight workflows triggered by `15592a4c3d5648a481313ba36592f1ae08d7f91f` completed successfully. Separate Dartdoc warnings remain, including 13 from Gameplay and 2 from Studio now that they are generated; they are outside these six CI issues and have not been claimed fixed.


## Dartdoc warnings (confirmed in docs job 150574638353)

Resolution complete: corrected the 30 original diagnostics plus the 15 newly exposed Gameplay/Studio diagnostics from docs job 150599300015, updated contributor validation commands, and added a shared zero-warning gate with mocked and real-Dartdoc regression checks. DOC-013 is verified: the [Docs job](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48965497049/job/150604219109) installed `tool/site_requirements.txt`, passed the site-builder and API-gate unit tests, and successfully ran `python tool/build_site.py --strict --check` and the strict site build. DOC-001 through DOC-012 are verified by [Docs build job 150604219109](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48965497049/job/150604219109) on implementation commit `bb340feab5a40e8d378ef03305ed80201b1b7bb3`: all nine actual package builds independently reported 0 warnings and 0 errors, including the 45 previously reported diagnostics. Six API-gate unit tests passed. The isolated real-Dartdoc negative fixture emitted the intentionally unresolved `DefinitelyMissingDocSymbol` warning and was rejected; the clean fixture passed. The nine-index gate and artifact upload passed, and [Pages deploy job 150605491476](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48965497049/job/150605491476) reported successful deployment of that implementation commit. All 13 DOC items are closed. At closure, the other six triggered package workflows (Core, Physics, Rendering, Flutter, Tools, Gameplay) passed; the separate Studio test/build workflow had not yet completed. No runtime behavior or unrelated BLD/TST items were changed.

- [x] **DOC-001 — Resolve ParticleForces Position reference** (Low; CI log)
  - **Files / locations:** packages/zarvan_rendering/lib/src/rendering/particle_forces.dart:5
  - **Evidence / impact:** Unresolved [Position].
  - **Acceptance / reproduction:** Run dart doc . in Rendering; ensure the type resolves or is correctly formatted as literal text.

- [x] **DOC-002 — Resolve EngineView.onWorldDrag parameter references** (Low; CI log)
  - **Files / locations:** packages/zarvan_rendering/lib/src/rendering/engine_view.dart:132
  - **Evidence / impact:** Unresolved [worldStart] and [worldDelta].
  - **Acceptance / reproduction:** Render the callback documentation with accurate parameter names and no unresolved-link warnings.

- [x] **DOC-003 — Resolve physics library documentation links** (Low; CI log)
  - **Files / locations:** packages/zarvan_physics/lib/zarvan_physics.dart:1
  - **Evidence / impact:** Unresolved [Position], [Velocity], [Collider], [TileMap].
  - **Acceptance / reproduction:** Run dart doc . in Physics; all four references must resolve or be intentionally rendered as literal names.

- [x] **DOC-004 — Correct progress range documentation** (Low; CI log)
  - **Files / locations:** packages/zarvan_flutter/lib/src/logic/loading_pipeline.dart:322
  - **Evidence / impact:** Unresolved [0, 1] on GameLoadingStepProgress; this is a range, not a symbol.
  - **Acceptance / reproduction:** Verify generated API text expresses the range accurately and emits no warning.

- [x] **DOC-005 — Correct VirtualButton action reference** (Low; CI log)
  - **Files / locations:** packages/zarvan_flutter/lib/src/input/on_screen_controls.dart:302
  - **Evidence / impact:** Unresolved [spec.action] on VirtualButton.
  - **Acceptance / reproduction:** Check the public API name and regenerate the docs with no warning.

- [x] **DOC-006 — Correct SpawnedMenuButton parameter documentation** (Low; CI log)
  - **Files / locations:** packages/zarvan_flutter/lib/src/ui/menu_button_atlas.dart:123
  - **Evidence / impact:** Nine unresolved references: atlasId, region, width, height, scaleX, scaleY, label, labelColorArgb, labelFontSize; also actionId (ten references total).
  - **Acceptance / reproduction:** Inspect the constructor/member names; ensure the generated docs describe each parameter and no longer warn.

- [x] **DOC-007 — Correct haptic pattern tuple documentation** (Low; CI log)
  - **Files / locations:** packages/zarvan_flutter/lib/src/input/gamepad_controller.dart:153,205; packages/zarvan_flutter/lib/src/input/gamepad_vibration_haptics.dart:49
  - **Evidence / impact:** [Duration, Intensity] is unresolved on GamepadHaptics.playPattern and inherited implementations (three warnings).
  - **Acceptance / reproduction:** Use accurate tuple/type documentation and confirm all three warnings disappear.

- [x] **DOC-008 — Correct loading monitor error link** (Low; CI log)
  - **Files / locations:** packages/zarvan_flutter/lib/src/logic/game.dart:179
  - **Evidence / impact:** Unresolved [loadingMonitor.error] on Game.buildLoadingErrorScreen.
  - **Acceptance / reproduction:** Check the actual member and regenerate without a warning.

- [x] **DOC-009 — Correct DialogueBoxScene links** (Low; CI log)
  - **Files / locations:** packages/zarvan_flutter/lib/src/ui/dialogue_box_scene.dart:14,46
  - **Evidence / impact:** Unresolved [runner.stringTable] and [runner.advance].
  - **Acceptance / reproduction:** Verify the public API docs describe both members correctly without unresolved links.

- [x] **DOC-010 — Correct RPC identifier reference** (Low; CI log)
  - **Files / locations:** packages/zarvan_tools/lib/src/api/mcp/rpc.dart:35
  - **Evidence / impact:** Unresolved [id] in handleRpc.
  - **Acceptance / reproduction:** Regenerate Tools dartdoc and verify no warning for this identifier.

- [x] **DOC-011 — Correct PipelineStepHandler context reference** (Low; CI log)
  - **Files / locations:** packages/zarvan_tools/lib/src/build/pipeline_runner.dart:22; packages/zarvan_tools/lib/src/cli/asset_pipeline_steps.dart:17,47,81
  - **Evidence / impact:** Unresolved [context.step] on base handler and three inherited implementations.
  - **Acceptance / reproduction:** Fix the source comment rather than duplicating changes to inherited docs; verify all four warnings are gone.

- [x] **DOC-012 — Enforce zero dartdoc warnings consistently** (Medium; Static + CI log)
  - **Files / locations:** .github/workflows/docs.yml:97-116; .github/workflows/zarvan_core.yml:28-31
  - **Evidence / impact:** Only Core has an explicit no-warning gate; rendering, physics, Flutter, and Tools docs emitted 3, 4, 18, and 5 unresolved-reference warnings respectively and still passed.
  - **Acceptance / reproduction:** Run the warning gate for each package using the appropriate SDK; inject a deliberately unresolved reference and assert the relevant check fails. Preserve actual dartdoc exit status and log output.

- [x] **DOC-013 — Update obsolete local documentation validation instructions** (Medium; Static)
  - **Files / locations:** CONTRIBUTING.md:59-61; AGENTS.md workflow step 4; FOR_AGENTS.MD unified site section; tool/build_site.py
  - **Evidence / impact:** Contributor instructions still say mkdocs build --strict, but the root tree has no mkdocs.yml and the active docs CI uses the unified Python builder.
  - **Acceptance / reproduction:** Test instructions from a fresh clone using tool/site_requirements.txt and python tool/build_site.py --strict --check; make docs validation agree with CI.


## Build, release, and repository automation

Resolution progress (2026-12-12): initial implementation changes for all 24 items are on main. The following acceptance evidence supports the checked items:

- [Docs build job 150610597111](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48967514121/job/150610597111) passed the expanded root Python tooling suite and Chromium browser suite on `9c93a869e1ff62b4526b9ef61537410d7529a96a`. This includes the isolated Windows default/relative ZIP outputs (BLD-001), Linux staging cleanup on successful/failed builds (BLD-002), deterministic macOS product selection (BLD-005), positional and quoted environment argv fixtures (BLD-006), actual pushed-ref range fixtures (BLD-011), root test discovery (BLD-013), reversible hook installation (BLD-014), safe staged site output (BLD-015), search error/retry and literal DOM rendering (BLD-016), valid/invalid Persian and English digit fixtures (BLD-019), SVG XML and data validation (BLD-020), and valid npm manifest/browser test execution (BLD-024).
- [Flutter job 150609086833](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48967040837/job/150609086833) passed analysis and 830 tests (1 unrelated skip), including all five shader-cost regressions (BLD-018).
- [Gameplay job 150610835649](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48967599200/job/150610835649) passed analysis and 946 tests, including the idle simulator subprocess acceptance cases (BLD-021).
- [Tools job 150608058830](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48966723000/job/150608058830) passed analysis and 268 tests, including real asset-transformer exit status and invalid argument checks (BLD-022).
- [Docs job 150613187688](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48968344125/job/150613187688) passed the complete expanded Python tooling suite, including required ZIP/WiX/AppImage tool failure fixtures (BLD-010) and schema/API/site trigger path fixtures (BLD-012).
- [Core job 150611109942](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48967685985/job/150611109942) passed analysis and 1,698 tests; [Tools job 150611110085](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48967686033/job/150611110085) passed analysis and 269 tests. Both include generated-documentation subprocess tests, missing-input/failure preservation checks and committed reference freshness (BLD-023).
- [Linux native release job 150613057122](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48968302471/job/150613057122) successfully built and packaged the actual AppDir and AppImage with pinned appimagetool, validated PNG signature, ELF architecture, both SHA-256 sidecars, extracted the AppImage, ran bundled CLI help and scaffolded a real project (BLD-003 and BLD-007, together with the previously passing rollback fixtures). The app stayed alive during the startup smoke, but its log contained an unhandled optional open-file plugin exception; this is fixed on `81ac51b7a22cf772f778a528ca0436786ce271e9` and the startup gate now rejects unhandled exceptions. Full native matrix acceptance remains open.
- [Docs job 150613646225](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48968489580/job/150613646225) passed the Chromium regression with delayed iframe readiness, repeated EN/FA navigation, missing optional nodes and nonaccumulating listeners (BLD-017).
- [Native release run 48977723433](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48977723433) passed Linux (job 150642963818) and Windows (job 150642963769) again. macOS [job 150642963591](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48977723433/job/150642963591) failed before packaging at the positive /bin/bash architecture probe, with exit 1 and no diagnostic. Replaced that ambiguous system-binary probe with a freshly compiled single-architecture Mach-O fixture and a shared verifier using lipo -archs, checking both the actual native slice and rejection of the opposite slice. Native rerun required.
- Final acceptance (2026-12-12): [native release run 48983389253](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48983389253) succeeded on all three platforms at `4b22242bcdd49ff6f6e538de00bee0d852f3c795`. [Linux x64 job 150661207833](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48983389253/job/150661207833) built the actual AppDir and AppImage with x86_64 architecture, verified payloads/checksums, executed bundled CLI help/scaffold and passed startup. [Windows x64 job 150661207970](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48983389253/job/150661207970) passed native ZIP, architecture, bundled CLI and startup checks. [macOS ARM64 job 150661207629](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48983389253/job/150661207629) passed the positive/negative native architecture probe, DMG checksum verification and mounting, bundled CLI help/scaffold, and startup; the Studio Mach-O contains x86_64 and arm64 slices, but only ARM64 startup was tested. [Studio test job 150661207880](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48983389229/job/150661207880) passed analysis, tests, AppDir/ZIP extraction and deliberate corrupt ZIP rejection; [Studio macOS job 150661208142](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48983389229/job/150661208142) passed debug build and stand-in DMG checks. BLD-004, BLD-008 and BLD-009 are verified for the tested native matrix. macOS Bash 3 empty-array expansion was fixed in all three packaging scripts on `81ac51b7a22cf772f778a528ca0436786ce271e9`. Windows batch-launcher resolution and Linux GTK monitor fixes are already merged. The native release workflow is intentionally unsigned; signing/notarization are distribution prerequisites, not claimed complete.


- [x] **BLD-001 — Resolve Windows ZIP output path before changing directories** (High; Static defect)
  - **Files / locations:** packages/zarvan_studio/tool/package_windows.sh:17-20,52-62; packages/zarvan_studio/tool/verify_windows_pack.sh:16-17
  - **Evidence / impact:** Default out is relative (build/dist). The ZIP command runs inside appdir, so zip -qr writes to a relative path under the release bundle instead of Studio root, or fails because that directory does not exist. Current smoke uses an absolute temporary output path and masks the defect.
  - **Acceptance / reproduction:** With a temporary stand-in release directory and ZIP installed, run SKIP_FLUTTER_BUILD=1 APP_DIR=/absolute/fixture bash tool/package_windows.sh with default output, then a relative custom output. Both must produce the archive and checksum under the intended Studio output directory, with no archive inside the payload.

- [x] **BLD-002 — Remove leaked Linux packaging staging directories** (Medium; Static defect)
  - **Files / locations:** packages/zarvan_studio/tool/package_linux.sh:43-45,72-92
  - **Evidence / impact:** Normal build creates mktemp -d/EngineStudio.AppDir with no EXIT cleanup; the archive and AppImage are written but copied bundle remains on disk.
  - **Acceptance / reproduction:** Run successful and failing packaging with controlled TMPDIR. No temporary staging directory should remain; caller-owned APP_DIR in skip-build mode must remain untouched.

- [x] **BLD-003 — Use valid Linux desktop icon data** (Medium; Static risk)
  - **Files / locations:** packages/zarvan_studio/tool/package_linux.sh:56-67,84-90
  - **Evidence / impact:** Script explicitly creates a zero-byte engine-studio.png as a placeholder, then tries appimagetool when available. It is not a valid image and may fail validation or desktop integration.
  - **Acceptance / reproduction:** Use an actual icon asset and run AppDir/AppImage packaging with appimagetool; validate the PNG and desktop metadata, and open the packaged app.

- [x] **BLD-004 — Select the intended Linux binary and target architecture** (Medium; Static risk)
  - **Files / locations:** packages/zarvan_studio/tool/package_linux.sh:40,46-54,84-87; packages/zarvan_studio/tool/package_windows.sh:40
  - **Evidence / impact:** Linux selects the first executable from find, and both build paths hardcode x64 (AppImage ARCH=x86_64). A bundle with more than one executable or another architecture can select the wrong program or fail discovery.
  - **Acceptance / reproduction:** Use a fixture with multiple executables and a supported architecture matrix. Require the exact intended launch binary, reject unsupported architectures with a clear error, and validate produced artifact architecture.

- [x] **BLD-005 — Avoid selecting an arbitrary stale macOS app bundle** (Medium; Static risk)
  - **Files / locations:** packages/zarvan_studio/tool/package_macos.sh:38-46
  - **Evidence / impact:** find ... -name '*.app' | head -n1 takes whichever .app is listed first and may package stale/wrong output if several builds exist.
  - **Acceptance / reproduction:** Create a fixture with two app bundles; the packager must select the known product or fail explicitly rather than choosing an arbitrary entry.

- [x] **BLD-006 — Preserve Flutter arguments containing whitespace** (Medium; Static defect)
  - **Files / locations:** packages/zarvan_studio/tool/package_linux.sh:22-31; package_macos.sh:20-29; package_windows.sh:23-32 (same tool directory)
  - **Evidence / impact:** read -r -a splits FLUTTER_ARGS on whitespace; it does not parse quoted shell arguments. A --dart-define containing spaces or a path with spaces is split incorrectly.
  - **Acceptance / reproduction:** Capture the forwarded argument vector with a fake CLI. Test spaces, literal quotes, empty args, and --no-pub; require exact intended argv without eval.

- [x] **BLD-007 — Make CLI bundling failure-safe and validate the bundle** (Medium; Static risk)
  - **Files / locations:** packages/zarvan_studio/tool/bundle_zarvan_cli.sh:11-14,45-54; three package_*.sh scripts
  - **Evidence / impact:** Deletes existing templates before compilation completes and writes executable into destination directly. A compile or copy failure can leave a partly updated bundle; normal bundle path is skipped by all stand-in smoke scripts.
  - **Acceptance / reproduction:** Use fake Dart success/failure, existing bundle, missing templates, custom executable name, and a path containing spaces. Verify staging is atomic and failure leaves prior bundle intact; execute bundled zarvan --help and scaffold a temporary project from bundled templates.

- Native release evidence (2026-12-12, `154a4464ae10f24b0e35caced58950d575474e3b`): [Linux x64](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48975043479/job/150634452108) and [Windows x64](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48975043479/job/150634452368) passed native archive/checksum, architecture, bundled CLI scaffold and startup checks. [macOS arm64](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48975043479/job/150634452456) verified and mounted the DMG but failed because `lipo -verify_arch` consumed the trailing binary path as an architecture. Corrected input-first argument order and added a native positive/negative architecture probe. macOS startup and full matrix still require rerun; no signing or untested architecture claims.

- [x] **BLD-008 — Validate archive contents and SHA-256, not just file size** (High; Static test gap)
  - **Files / locations:** packages/zarvan_studio/tool/verify_appimage_pack.sh:21-28; verify_dmg_pack.sh:15-23; verify_windows_pack.sh:17-24
  - **Evidence / impact:** Each smoke asserts only filename, checksum sidecar existence and minimum size. Corrupt archives and incorrect checksum content can still pass.
  - **Acceptance / reproduction:** Recompute checksum, extract/list ZIP and tar, attach/verify DMG on macOS, and assert expected payload paths, executable permissions and launchers. Deliberately corrupt artifact/checksum and require failure.

- [x] **BLD-009 — Run native release packaging and launch tests for each supported desktop OS** (High; Static CI gap)
  - **Files / locations:** .github/workflows/zarvan_studio.yml:26-65; packages/zarvan_studio/tool/package_{linux,windows,macos}.sh
  - **Evidence / impact:** Ubuntu smoke scripts use dummy directories and skip Flutter builds/CLI bundling. Only a macOS debug build is run; no native Linux/Windows release build or real release package verification is present in this workflow.
  - **Acceptance / reproduction:** Add a native OS matrix with release builds, package validation, bundled CLI/template smoke and a controlled startup test. Record signing/notarization requirements for distribution separately.

- [x] **BLD-010 — Validate package version and optional release artifact formats** (Medium; Static risk)
  - **Files / locations:** packages/zarvan_studio/tool/package_linux.sh:18-19; package_macos.sh:16-17; package_windows.sh:19-20,53-74
  - **Evidence / impact:** All silently fall back to version 0.0.0 on absent/unparseable metadata. Windows silently falls back to tar.gz when zip is missing and skips MSI even if requested WiX tooling is absent.
  - **Acceptance / reproduction:** Test missing/malformed version, prerelease version, unavailable zip/WiX, and checksum naming. Fail when a required release artifact cannot be generated; explicitly label optional outputs.

- [x] **BLD-011 — Make pre-push inspect the actual refs being pushed** (Medium; Static defect)
  - **Files / locations:** .githooks/pre-push:13-19
  - **Evidence / impact:** Hook ignores stdin ref records and uses the currently checked-out upstream or only HEAD's last commit. Pushing a new multi-commit branch or a different ref can miss earlier documentation changes.
  - **Acceptance / reproduction:** In a temporary Git repository, push a new branch whose first commit changes docs and last changes unrelated code, then push another ref while checked out elsewhere. The hook must inspect the full remote-to-local range for every pushed ref.

- [x] **BLD-012 — Update stale schema/API hook paths and site-check triggers** (Medium; Static defect)
  - **Files / locations:** .githooks/pre-push:25-37,54-62; .github/workflows/docs.yml:6-30; FOR_AGENTS.MD source map
  - **Evidence / impact:** Hook checks packages/zarvan_schema/lib and packages/zarvan_api/lib, but neither package exists in the current package tree. Actual schemas and operations live in Core and Tools. Hook also omits showcase_web and site requirement changes.
  - **Acceptance / reproduction:** Exercise path matching for Core schemas, Tools operations, showcase, site requirements and ordinary source edits. Confirm expected site checks and schema regeneration reminders; align hook and CI triggers.

- [x] **BLD-013 — Run all root Python tooling tests in CI** (Medium; Static CI gap)
  - **Files / locations:** .github/workflows/docs.yml:56-57; tool/test_check_coverage.py; tool/test_studio_makefile.py; Makefile:1-17
  - **Evidence / impact:** Docs workflow runs only test_build_site.py; no workflow among the ten reviewed invokes the coverage parser or Makefile tests. Changes to tool/site_requirements.txt, Makefile, coverage tooling or hook are also not covered by the docs path filters.
  - **Acceptance / reproduction:** Run python -m unittest discover -s tool -p 'test_*.py' with site dependencies and make installed. Ensure relevant tooling-only commits trigger the suite.

- [x] **BLD-014 — Avoid silently replacing an unrelated Git hooks configuration** (Low; Static risk)
  - **Files / locations:** tool/install_hooks.sh:5-8
  - **Evidence / impact:** git config core.hooksPath .githooks overwrites any existing local hooks path without warning; the script also changes executable mode.
  - **Acceptance / reproduction:** Test a repo with a pre-existing hooksPath; disclose the previous value and make replacement explicit, idempotent and reversible. Add an isolated Git fixture test.

- [x] **BLD-015 — Guard site builder output against destructive deletion** (Medium; Static defect)
  - **Files / locations:** tool/build_site.py:537-545,568-571,772-783
  - **Evidence / impact:** User-controlled --out is recursively removed unconditionally if it exists. Passing the repository root, docs directory, or other important directory can destroy source or unrelated files before validation.
  - **Acceptance / reproduction:** Use only disposable fixtures to test unsafe destinations (root, source, ancestor, symlink/alias) and assert rejection before deleting anything. Build into staging and replace only an approved output directory after successful validation.

- [x] **BLD-016 — Handle website search load failures and render search data safely** (Medium; Static defect)
  - **Files / locations:** tool/site_assets/site.js:171-177,179-197,200-205
  - **Evidence / impact:** On fetch/JSON failure loadIndex returns [] but leaves indexData null, so renderResults returns without showing an error or empty state. Search metadata is concatenated into innerHTML without escaping.
  - **Acceptance / reproduction:** Browser tests should simulate 404, malformed JSON, offline/retry, and index titles/descriptions with HTML metacharacters. Show an accessible error or empty state, render text literally and validate navigation URLs.

- [x] **BLD-017 — Exercise old embedded docs scripts across navigation** (Low; Static test gap)
  - **Files / locations:** packages/zarvan_studio/assets/studio_docs/docs/javascripts/rtl.js:3-8; showcase.js:3-26,35-44
  - **Evidence / impact:** RTL and demo handlers subscribe to document$ or DOMContentLoaded; showcase installs a window message handler per init and assumes iframe and spinner exist. No browser runtime validation is established by docs build.
  - **Acceptance / reproduction:** Use embedded docs navigation to switch EN/FA and demo pages repeatedly, test missing optional DOM nodes and delayed iframe readiness; assert no exceptions or accumulating handlers.

- [x] **BLD-018 — Make shader cost estimator count realistic GLSL constructs** (Medium; Static defect)
  - **Files / locations:** packages/zarvan_flutter/tool/shader_cost.dart:44-99; packages/zarvan_flutter/test/shader_cost_test.dart
  - **Evidence / impact:** Counts at most one texture call per source line; removes only // comments; loop multiplier is lost when opening brace is on a different line and one-iteration loops can leave depth inconsistent. Current tests cover nested loops with inline braces, line comments and basic shader enumeration.
  - **Acceptance / reproduction:** Add fixtures for two texture calls on one line, block comments, split brace, one/zero-iteration loops, non-unit increments and unsupported dynamic loops. Either produce correct counts or clearly report unsupported constructs.

- [x] **BLD-019 — Validate shader digit generator inputs** (Low; Static defect)
  - **Files / locations:** packages/zarvan_flutter/tool/gen_digits.py:76-91,111-112
  - **Evidence / impact:** Missing args cause IndexError, any non-fa language is interpreted as English but changes generated function name, and missing/empty glyphs or zero-height outlines are not handled.
  - **Acceptance / reproduction:** Test invalid language, missing argument/font, missing glyph, empty outline, and valid fa/en fonts. Require actionable nonzero failure and deterministic valid GLSL for supported inputs.

- [x] **BLD-020 — Validate benchmark chart data and XML output** (Low; Static defect)
  - **Files / locations:** tool/gen_postfx_charts.py:9,13-33,35-53,55-76
  - **Evidence / impact:** Assumes arrays have matching sizes; zip truncates mismatched pixel arrays, labels are inserted directly into XML, and fixed axes can clip future results. Module performs file writes on import.
  - **Acceptance / reproduction:** Test inconsistent arrays, XML-special labels, out-of-range values and import without writing. Validate generated SVG as XML and deterministic output for the checked-in JSON.

- [x] **BLD-021 — Validate idle simulator CLI arguments and exit status** (Medium; Static defect)
  - **Files / locations:** packages/zarvan_gameplay/tool/idle/simulate.dart:4,13-31,44-52
  - **Evidence / impact:** Usage advertises tool/simulate.dart although path is tool/idle/simulate.dart. First non-flag token can be an option value; invalid numeric values fall back silently; malformed JSON throws. Returning int from main does not explicitly set process exitCode.
  - **Acceptance / reproduction:** Run subprocess cases: --days 1 before path, malformed/missing/non-finite/negative options, invalid JSON, missing file and valid simulation. Check usage path and actual nonzero process statuses on all failures.

- [x] **BLD-022 — Ensure asset transformer CLI reports invalid arguments as failure** (Medium; Static defect)
  - **Files / locations:** packages/zarvan_tools/bin/zarvan_tools.dart:6-17; packages/zarvan_tools/test/cli/webp_transform_test.dart
  - **Evidence / impact:** Entry point returns 64 on missing --input/--output without explicitly setting exitCode; check process behavior rather than direct main return. Unknown/duplicate/empty arguments are not rejected.
  - **Acceptance / reproduction:** Run the executable as a subprocess with absent, empty, duplicate and invalid flags; assert diagnostic and nonzero exit status, and verify valid transformation still succeeds.

- [x] **BLD-023 — Make generated documentation tools robust to invocation and failure** (Low; Static risk)
  - **Files / locations:** packages/zarvan_core/tool/gen_bundled_docs.dart:14-39; gen_component_docs.dart:106-137; packages/zarvan_tools/tool/gen_api_docs.dart:10-16
  - **Evidence / impact:** Core tools assume current working directory is package root. Component generator prints output before checking missing schemas (shell redirection can overwrite the existing reference even on failure). API generator ignores unknown flags.
  - **Acceptance / reproduction:** Add isolated subprocess tests for incorrect cwd, missing inputs, unknown flags, missing schema group and deterministic regeneration; require no damaged committed output on failure and generated docs freshness checks.

- [x] **BLD-024 — Resolve invalid empty root package.json** (Low; Static defect)
  - **Files / locations:** package.json
  - **Evidence / impact:** GitHub contents response is empty. If it is intentionally zero-byte, it is not valid JSON and causes npm tooling that parses it to fail. No JavaScript package test setup is established by this file.
  - **Acceptance / reproduction:** Verify the blob size and intended use before choosing to remove the placeholder or replace it with a valid manifest. Run JSON parse and relevant JavaScript tooling in a fresh checkout.


## Test completeness and remaining verification

- Rendering integration: [job 150661207960](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48983389248/job/150661207960) failed before executing tests because the desktop runner requires the Flutter SDK integration_test dependency. Added that dependency and initialized IntegrationTestWidgetsFlutterBinding in the existing ECS suite, retaining all test assertions and the Linux desktop lane. Fresh execution is required; TST-004 remains open.

Resolution progress (2026-12-12): the coverage collector now accepts all nine packages, preserves the existing 100% instrumented-line target, stores fresh reports with source hashes, rejects invalid LCOV records, and compares pure-Dart LCOV against raw VM hit metadata. The explicit full-validation workflow covers minimum/current SDK lanes, all four integration paths, four external Git templates, and script/test inventories; the generated-site browser suite adds negative input and interaction checks. These are implementation changes, not evidence that every package meets the coverage target.

- [Flutter job 150617413884](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48969686370/job/150617413884) passed 830 regular tests, one expected VM skip of the browser-only transport test, the explicit missing-shader fallback test (one passed, no skip), and the Chrome transport test. TST-003 is verified: [full-validation Flutter job 150617414164](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48969686293/job/150617414164) collected both normal and missing-shader reports, audited the standalone test (1 passed, 0 skipped), and reached the merged coverage gate (3731/5015 reported lines, 74.40%). Overall coverage remains below target; the fallback collection itself succeeded.
- TST-001/002/004/005/006/008/009: implementation and test infrastructure added; actual full-matrix reports, independent Flutter instrumentable-line metadata, per-skip reasons, script failure-path mapping and passing acceptance evidence remain required.
- TST-007 verified: [Docs job 150620109051](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48970542745/job/150620109051) completed both root Python and Chromium browser steps successfully at `973d9c2c05ff68d096695bb4323fad147229a6f1`. The independent negative fixtures cover invalid YAML/frontmatter, duplicate navigation, traversal, missing assets and links, unsafe output paths, and invalid local/cross-page fragments. Real generated EN/FA pages exercise navigation, theme persistence, clipboard success/failure, search, RTL and demo selection. Eleven broken anchors found by the new gate were repaired. The resulting stale bundled CLI documentation entry detected by Core job 150620105919 was regenerated from the exact source at `711ca2cf59979085bb0a783a80bc2366fccc5a80`; Core rerun remains pending.
- First coverage baseline: [Physics job 150617413954](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48969686293/job/150617413954) reported 811/847 lines (95.75%), with uncovered registry serializers, PathPoint.copyWith, GridRect, TilePattern, procedural delegates, inside-circle rays and spatial hash clamp branches. Added seven focused behavioral tests in packages/zarvan_physics/test/coverage_contracts_test.dart; [Physics CI job 150622383562](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48971258613/job/150622383562) passed analysis and all seven new tests; fresh coverage still needs confirmation. Do not equate reported lines with all executable code.
- Analytics baseline: [job 150617414024](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48969686293/job/150617414024) passed seven existing tests but reported only 154/260 lines (59.23%). Added nine behavioral regression tests for invalid options/lifecycle, failed initialization, wire format, offline queue restoration, redaction/identity, standard events, concurrent flush and activity contracts. Initial CI detected an unterminated test string and duplicate inserted test block (job 150624468830); repaired the source while preserving all nine new cases. [Analytics job 150629430989](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48973486229/job/150629430989) passed analysis and all 16 tests, including the nine new regressions. Coverage still needs confirmation. Follow-up review found timer/batch-triggered `unawaited(flush())` and `unawaited(_persistQueue())` could leak unhandled exceptions, and successful HTTP uploads could be requeued on local persistence failure. Added a historical background-error getter and separated HTTP acknowledgement from storage updates, with five failure/recovery tests in `packages/zarvan_analytics/test/background_failure_test.dart`. Awaited operations retain their error behavior. Fresh CI verification is required; durable-store ordering, crash recovery and server event-ID deduplication still require separate evidence.
- Integration baseline: [first full run](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48969686293) passed Tools integration; Flutter and Rendering failed with reporter output redirected to artifacts, and Gameplay did not complete. Integration commands now tee their machine-readable reports into CI logs and separately audit outcomes without masking the exit status.
- [Tooling job 150624474351](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48971925704/job/150624474351) passed 35 Python tests and all three Chromium tests, and inventoried 759 source, 630 test, 43 script, 12 workflow, 13 benchmark and 21 native files. ShellCheck warnings concerned unused ref labels and cross-file packaging variables; configured source resolution and documented the helper's intentional architecture outputs. Rendering integration job 150624474589 failed because no supported device was available; now uses the desktop lane. Current SDK compatibility failures in Rendering/Flutter and the external topdown template concern deprecated Material imports (jobs 150624474594, 150624474604 and 150624474634); preserve fatal-infos and minimum SDK declarations until a compatible migration is tested.
- TST-008 follow-up: [Analytics job 150632017002](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48974294754/job/150632017002) at `d878fcbc90225c72983537b6eb4ff7ca1478f9b1` passed analysis and all five new background-failure regressions. The reporter audit now rejects unfinished, orphaned, duplicate and contradictory test lifecycle records, requires at least one visible passing test per report, and lists unexplained skip reasons without inventing them. Nine Python audit fixtures passed locally; full-matrix reporter compatibility and the package-by-package skip/retry inventory still require CI evidence. The 100% line coverage target is unchanged.
- TST-009 follow-up: [tooling job 150632055191](https://github.com/arashrasoulzadeh/zarvan/actions/runs/48974294744/job/150632055191) failed ShellCheck because SC2034 directives were placed before individual case branches in Studio's package_common.sh, also breaking sourced-file analysis in all three platform packagers. Moved the directive before the complete case command; Bash syntax and five isolated packaging-helper tests passed locally (architecture aliases/rejection, lossless arguments, legacy quoting and temporary-file cleanup, invalid version, checksum). Fresh ShellCheck and actual installer builds remain unverified.
- TST-010: tracked source/test/benchmark/native inventory added; full line-by-line review, branch/mutation coverage, benchmark and platform behavior verification are still outstanding. Inventory and test counts are not substitutes for that audit.
- SDK/checkout limitations: no local Dart/Flutter SDK or network-enabled checkout in the assistant environment; GitHub Actions is the execution environment. Do not lower the 100% target or waive missing files to make the workflow green. Record actual uncovered code and test failures separately.


- [ ] **TST-001 — Enable coverage for all engine packages** (High; Static coverage gap)
  - **Files / locations:** tool/coverage.sh:5-14,18-36; tool/check_coverage.py; .github/workflows/zarvan_*.yml
  - **Evidence / impact:** Default and allowed packages are only Core, Tools, Flutter, Gameplay. Physics, Rendering, Studio, Ads, Analytics cannot be requested. None of the reviewed package workflows invokes this coverage gate; passing unit tests do not establish coverage.
  - **Acceptance / reproduction:** Run the appropriate Dart/Flutter coverage collectors for all nine packages at the same commit, store per-package LCOV and reports, and enforce the agreed target without silent exclusions. Verify all nine accepted names and failure on unknown package.

- [ ] **TST-002 — Reject impossible or incomplete LCOV line records** (High; Static coverage defect)
  - **Files / locations:** tool/check_coverage.py:21-35,38-59; tool/test_check_coverage.py:37-41
  - **Evidence / impact:** Coverage parser accepts any reported DA line numbers, does not verify end_of_record or LF/LH consistency, and counts only reported records. Existing merge test even accepts DA:2 for a one-line fixture. A truncated/malformed/stale report can produce a false 100%.
  - **Acceptance / reproduction:** Add regression cases for out-of-range/zero/negative line numbers, negative hit counts, incomplete records, inconsistent totals, stale reports and omitted executable lines; compare with authoritative instrumentation metadata and fail closed on invalid input.

- [x] **TST-003 — Exercise the shader-unavailable test on CI** (Medium; Static coverage gap)
  - **Files / locations:** tool/coverage.sh:23-30; packages/zarvan_flutter/test_support/gpu_light_shader_unavailable_test.dart; .github/workflows/zarvan_flutter.yml:32-35
  - **Evidence / impact:** Only coverage.sh explicitly runs the missing-shader test with ENGINE_TEST_SHADER_ASSET=missing; it is outside test/ and CI runs standard flutter test plus a Chrome asset-worker test.
  - **Acceptance / reproduction:** Run the standalone fallback test with the documented environment, include its results and merged coverage in CI, and ensure the test exercises the fallback rather than silently skipping.

- [ ] **TST-004 — Run the checked-in integration tests** (High; Static CI gap)
  - **Files / locations:** .github/workflows/zarvan_{flutter,gameplay,rendering,tools}.yml; packages/zarvan_flutter/integration_test/engine_view_integration_test.dart; packages/zarvan_gameplay/integration_test/platformer/platformer_integration_test.dart; packages/zarvan_rendering/integration_test/ecs_integration_test.dart; packages/zarvan_tools/integration_test/cli/cli_integration_test.dart
  - **Evidence / impact:** Package workflows run default test commands (plus the Flutter Chrome asset-worker unit test), with no explicit integration_test invocation for these files.
  - **Acceptance / reproduction:** Run integration suites with suitable desktop/device/browser runners; verify exact test paths execute and report results. Add headless/real-platform matrix as appropriate.

- [ ] **TST-005 — Validate generated projects against published Git dependencies** (High; Static CI gap)
  - **Files / locations:** CONTRIBUTING.md:27-32,86-88; packages/*/pubspec_overrides.yaml; .github/workflows/zarvan_tools.yml:23-29
  - **Evidence / impact:** Local sibling overrides validate monorepo code but not an external consumer resolving Git dependency refs. No independent generated-project build is visible in Tools CI.
  - **Acceptance / reproduction:** Generate each supported template in a clean directory without sibling overrides, resolve intended Git refs, run analyze/test and a supported build. Include CLI upgrade and asset transformer end-to-end checks.

- [ ] **TST-006 — Make full-repo validation reproducible across SDKs and path filters** (Medium; Static CI gap)
  - **Files / locations:** .github/workflows/zarvan_{core,physics,tools,analytics,gameplay,studio,flutter,rendering,ads}.yml; CONTRIBUTING.md:9-10
  - **Evidence / impact:** Some workflows use floating stable/Dart SDK, others pin Flutter 3.38.9; path-filtered runs are not all-package checks. At reviewed head only Core, Tools, Studio and Docs ran.
  - **Acceptance / reproduction:** Record resolved SDKs, align minimum-supported and current SDK matrices with package manifests, and add an explicit full-package validation entrypoint. Verify every package and dependent runs at one revision.

- [x] **TST-007 — Add independent negative-path website tests** (Medium; Static test gap)
  - **Files / locations:** tool/test_build_site.py:15-122; tool/build_site.py:117-253,537-795; tool/site_assets/site.js
  - **Evidence / impact:** One Python test method covers a small bilingual fixture and missing Persian page. It does not by itself establish robust handling of malformed YAML/frontmatter, duplicate navigation, invalid anchors/links/images, unsafe output paths, or browser interactions.
  - **Acceptance / reproduction:** Add focused tests for each invalid input and expected diagnostic; exercise generated site navigation, search, clipboard, theme, RTL and demo picker in a real browser. Keep tests independent of deployment.

- [ ] **TST-008 — Audit skipped, flaky and conditionally executed tests across every package** (Medium; Verification required)
  - **Files / locations:** packages/*/test/; packages/*/integration_test/; .github/workflows/zarvan_*.yml
  - **Evidence / impact:** 611 tracked _test.dart files under package test/ were counted; that is file count, not test case count or branch coverage. Only the latest head's Core, Tools and Studio unit logs were examined. Other packages' skip counts are not established.
  - **Acceptance / reproduction:** Run complete expanded or machine-readable test reports for all packages; enumerate every skip, conditional skip, platform restriction, retry and quarantine with exact path, reason and replacement coverage. Resolve or explicitly justify each.

- [ ] **TST-009 — Audit script test inventory and failure cases** (Medium; Verification required)
  - **Files / locations:** tool/; packages/*/tool/; packages/zarvan_tools/bin/; .githooks/; Makefile; tool/site_assets/; packages/zarvan_studio/assets/studio_docs/docs/javascripts/
  - **Evidence / impact:** Script entrypoints and targeted sections reviewed, but no local SDK/checkout or browser runtime was available. Some generators, hook and browser scripts have no obvious dedicated test in the tracked tree; filename matching cannot prove absence.
  - **Acceptance / reproduction:** Enumerate script inputs/outputs/side effects and map each command, error path, platform and cleanup condition to a test. Run Bash syntax checks, ShellCheck, Python unit tests, Dart analysis, JS lint/browser tests and generators in isolated fixtures.

- [ ] **TST-010 — Finish line-by-line engine and test audit** (High; Verification required)
  - **Files / locations:** packages/zarvan_{core,physics,rendering,flutter,gameplay,tools,studio,ads,analytics}/lib/ and corresponding test/; showcase_web/lib/; packages/*/benchmark/
  - **Evidence / impact:** Tracked tree contains 757 production Dart files in package lib/ and 611 package test files, plus integration tests, 13 benchmark scripts and showcase sources. Full line-by-line code/test review, branch coverage, mutation testing, device/GPU behavior and benchmark execution were not possible in this connector-only session.
  - **Acceptance / reproduction:** On a real checkout at this commit, inventory every source, test, benchmark and native build script; run format/analyze/test/coverage per package and integration/platform tests. Inspect untested branches and public contracts (including errors, determinism, lifecycle, persistence and concurrency), record each new finding separately with file/line and a reproducing test.

