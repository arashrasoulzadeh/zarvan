# CLI reference: `zarvan`

Install:

```bash
dart pub global activate --source git \
  https://github.com/arashrasoulzadeh/zarvan.git \
  --git-path packages/zarvan_tools
```

Run `zarvan help <command>` any time; the tables below mirror that output.

The `zarvan <group> <verb>` operation commands are generated from the same
registry used by MCP, REST, and JSON-RPC. Use `zarvan project write-file`,
`zarvan project patch-file`, and `zarvan project delete-file` for project text
files; each previews a diff and takes a `--confirmation` token to apply. Use
`--args` or `--stdin` for complete file contents, and `--json` for the result
envelope. See the [operations reference](operations.md) for all parameters and
the [agent hub](../agents.md) for validation and safety behavior.
Binary assets can be created or replaced with `zarvan project write-binary`
using base64 input; `project delete-file` handles text and binary files. The
CLI keeps its random confirmation key under the ignored `.studio/` directory,
so a token from a preview works in a later `zarvan` process. File operations
cannot read or overwrite that key.

| Command | One line |
|---|---|
| [`create`](#create) | Scaffold a new Flutter game |
| [`upgrade`](#upgrade) | Re-pin engine packages to a new git ref |
| [`lint`](#lint) | Validate a level JSON file |
| [`pack-assets`](#pack-assets) | Pack images into one atlas |
| [`build`](#build) | Build a platform target or run a configured pipeline |
| [`build-flutter`](#build-flutter) | Run the project pipeline, resolve dependencies, and build a target |
| [`build-install`](#build-install) | Run the pipeline, build a mobile target, then install it |
| [`build-release`](#build-release) | Signed Android AAB / iOS IPA |
| [`studio`](#studio) | Edit and validate level data from the command line |

## create

```bash
zarvan create my_game [--template strategy_game] [--org com.acme]
```

| Option | Default | Meaning |
|---|---|---|
| `--template` | `default_game` | `default_game` — a platformer starter. `topdown_game` — four-direction movement and pickups using core and `zarvan_flutter` only. `strategy_game` — a turn-based skirmish against an AI (uses `zarvan_gameplay`). `idle_game` — a playable idle/incremental game driven by `assets/idle_game.json` (uses `zarvan_gameplay`). |
| `--org` | `com.example` | Reverse-domain id for Android/iOS bundles. |
| `--output-dir` | `.` | Parent directory for the new project. |
| `--engine-repo` | this repo's URL | Git URL the generated `pubspec.yaml` depends on. |
| `--ref` | `main` | Git branch or tag to pin to. |

Project names must be `lower_snake_case`. The command refuses to overwrite an
existing directory.

## build

Use a platform target to resolve dependencies, run the optional project pipeline
and compile the game through Flutter.

```bash
zarvan build web --project-dir path/to/game --release
zarvan build android --project-dir path/to/game --release
zarvan build ios --project-dir path/to/game --release
```

Targets are `web`, `android`, `apk`, `appbundle`, `ios`, `ipa`, `macos`, `windows` and
`linux`. `android` selects an App Bundle. Use `apk` for an APK. Flutter and the
host platform must support the requested target. Signing follows Flutter's
project configuration. For signing options and multi-platform release builds,
see [release builds](../releasing.md).

Use `--release`, `--profile` or `--debug` to select a mode. `--entrypoint` selects
the Dart entrypoint. Repeat `--dart-define=KEY=VALUE` or
`--flutter-arg=--flag` to pass additional values. Web builds also accept
`--base-href` and `--pwa-strategy`. Use `--no-pub` to reuse a current package
graph. A stale graph is refreshed. Use `--json` for JSON Lines events.

To make `zarvan build` select a platform by default, add `gameBuild` alongside
the pipeline in `zarvan.build.yaml`.

```yaml
version: 1
gameBuild:
  defaultTarget: web
pipeline:
  steps: {}
```

An explicit platform overrides the default. Pipeline inspection and maintenance
flags still operate on the pipeline. `--target` selects pipeline step IDs.
Use `--config` to choose a different pipeline file.

Use `--plan --json` or `--preflight --json` to inspect a build before running
it. Historical reports support `--diagnose=RUN_ID` and
`--compare=RUN_A --against=RUN_B`. Use `--resume=RUN_ID` to require verified
cache entries for previously successful steps. See the [build guide](../tools/build.md#build-assistance-for-agents)
for cache trust requirements and limitations.

With no platform or configured default, `zarvan build` reads `zarvan.build.yaml` from the project root and executes its
dependency graph. The `command` step accepts an executable and argument array,
so it does not parse shell operators. `build-release` uses the same runner for
preflight, configured atlas preparation, and the selected platform builds.

```bash
zarvan build --project-dir path/to/game
```

Use `--json` to stream one JSON event per line to stdout for an agent or build
panel, or `--json-summary` to emit a single compact summary JSON object at the
end of the run without `stepLog` noise. Interactive terminals show the overall
pipeline percentage and active step on a single updating status line (respecting
`--no-color` and `NO_COLOR`); redirected output stays plain text. After a run,
human output prints a summary table with durations, cache status, and artifact
sizes, plus the stderr tail of any failed step.

Additional inspection and maintenance flags:

- `--dry-run --format=mermaid|dot` — export the dependency graph in Mermaid or DOT format (and probe cache status in `text`/`json` modes).
- `--schema` — print the JSON Schema for `zarvan.build.yaml`.
- `--explain <stepId>` — inspect a step's config, cache probe outcome, and last recorded run state.
- `--prune-cache [--cache-max-age-days N] [--cache-max-bytes N]` — evict old or excess entries from `.zarvan/cache/build`.
- `--history [--latest] [--limit N] [--status succeeded|failed|incomplete] [--step ID]` — filter persisted run history.

```yaml
version: 1
pipeline:
  maxParallel: 3
  onFailure: stop
  steps:
    check_dart:
      uses: command
      with:
        command: dart
        args: [--version]
    report:
      uses: command
      needs: [check_dart]
      with:
        command: dart
        args: [--version]
      onFailure: continue
```

`needs` names prerequisite step IDs. The runner schedules independent steps up
to `maxParallel`. `onFailure` is `stop` or `continue`; failed dependencies are
blocked, while independent work can continue under the latter policy.
Steps that declare both `inputs` and `outputs` use the local content cache at
`.zarvan/cache/build`. Run and step events are appended as JSON Lines to
`.zarvan/build/runs.jsonl`; declared outputs are reported with size and SHA-256
metadata.

## upgrade

Run inside a generated project:

```bash
zarvan upgrade --ref v0.2.0
```

Rewrites the `ref:` of each supported ZARVAN engine dependency found in the
project's `pubspec.yaml`, then runs `flutter pub upgrade`. Only dependencies
your project actually has are touched.

## lint

```bash
zarvan lint assets/levels/main.level.json
zarvan lint level.json --render level.png --playable
```

| Option | Meaning |
|---|---|
| *(none)* | Validate the file against the content DSL. Exit 0 with a summary, or 1 with the exact error path (e.g. `entities[2].components["position"] must be an object`). |
| `--render <png>` | Also rasterize the `TileMap` (solid / one-way / slope colour-coded, entities as dots). Same preview as `level.lint` with `includeRender` (API returns base64). |
| `--[no-]playable` | Also flood-fill from the spawn entity and report anything unreachable. A conservative tile-connectivity heuristic, **not** a physics simulation. |

Great in CI, and for an agent to check a level it just wrote.

## pack-assets

```bash
zarvan pack-assets --input art/sprites --output-image assets/packed/atlas.png --scales 1.0,0.5
```

MaxRects bin-packs images into sheet(s) plus region manifests. Options: `--input/-i`,
`--output-image/-o`, `--output-manifest/-m`, `--padding` (default 2),
`--max-width` (default 2048, a hint not a cap), `--scales` (e.g.
`"1.0,0.5,0.25"` → `atlas@0.5x.png` …), `--region-names basename|relative`,
and `--format png|webp`. `--quality 1..100` selects lossy WebP quality
(default 85).

Use `--group-by-directory` with `--output-directory` and `--catalog` to create
one atlas per image-containing directory. Add `--group-depth N` to select
directories exactly N levels below the input and pack their contents
recursively. `--group-id-prefix` and `--append-catalog` let multiple source
roots write into one catalog. `--source-prefix` and `--output-prefix` record
project-relative asset paths; repeat `--exclude` for directories to skip. When
configured with `packedAtlasGroups` in `assets/game_config.json`,
`zarvan build-release` runs each grouped source before the Flutter build.

Run `zarvan pack-configured-assets` to execute the same configured packing step
before a non-release Flutter target. Source MD5 hashes and pack options,
including WebP quality, are cached; unchanged groups reuse their generated
sheets and manifests.

## build-release

The release command runs project preflight, configured atlas preparation, and
the selected platform builds as tracked pipeline steps. Existing flags and
release plans remain available.

```bash
zarvan build-release --android --keystore-path release.jks --keystore-password "$KS_PASS" \
    --key-alias upload --key-password "$KEY_PASS"
zarvan build-release --no-android --ios --team-id ABCDE12345 --dry-run
```

| Option | Meaning |
|---|---|
| `-a/--[no-]android` | Build an AAB with `flutter build appbundle` (default on). |
| `-i/--[no-]ios` | Build an IPA with `flutter build ipa` (default off, macOS only). |
| `--build-name`, `--build-number` | Override the `pubspec.yaml` version. |
| `--keystore-path/-password`, `--key-alias/-password` | Android signing - all four, or none. |
| `--team-id` | iOS: generate an automatic-signing `ExportOptions.plist` for this team. |
| `--export-options-plist` | iOS: your own export options (needed for manual signing). |
| `--provisioning-profile`, `--codesign-identity` | Accepted, but an **error** without `--export-options-plist`: `flutter build ipa` has no such flags, so put them in the plist. |
| `--no-codesign` | Unsigned iOS build for testing. |
| `--[no-]split-per-abi` | Smaller per-ABI downloads. |
| `-f/--flavor`, `-t/--target`, `-d/--project-dir` | Flutter build selection. |
| `--[no-]dry-run`, `-v/--[no-]verbose` | Print instead of run / more output. |
| `--json` | Write structured pipeline events as JSON Lines to stdout. |
| `--[no-]parallel` | Run Android and iOS builds concurrently on macOS after `assets` (default on). |

Flutter has no `--keystore` flag, so Android signing works through `android/key.properties`: the command
writes it for the build (and deletes it afterwards, since it holds passwords) and **refuses to build
if the project's `android/app/build.gradle(.kts)` does not read it**, printing the snippet to add. Without that
refusal Flutter would sign with the debug key, which Google Play rejects. See [Releasing](../releasing.md).

!!! warning
    Passwords on the command line end up in shell history. Prefer environment
    variables (as above) or your CI's secret store.

For platform builds, `--verbose` forwards verbose logging to Flutter. Silent builds emit a periodic heartbeat.

<a id="build-flutter"></a>
<a id="build-install"></a>

## build-flutter and build-install

Use these commands for Flutter package and game builds so dependency resolution,
build output, and failures are reported through the `zarvan` CLI:

```bash
zarvan build-flutter web --project-dir path/to/game --release
zarvan build-install apk --project-dir path/to/game --device-id emulator-5554
```

Both commands resolve dependencies first. When `zarvan.build.yaml` exists, they
then run that project pipeline (for example, to validate and pack declared
assets) before compiling. Flutter includes shaders declared by resolved
Flutter packages. `build-install` performs the same steps and then runs
`flutter install`. Flutter selects a single connected
device automatically; use `--device-id` when several are connected. Use
`--no-pub` to reuse the current package resolution. `--base-href`, `--pwa-strategy`,
`--target`, `--build-name`, `--build-number`, and repeated `--dart-define`
options map to Flutter flags. Repeat `--flutter-arg` for additional flags.
Use `--offline` to run `pub get --offline` against the local cache when
pub.dev is unavailable. It requires all dependencies to be cached and cannot
be combined with `--no-pub`.
Use `--console=auto|plain|pretty` to select the human display. Auto uses
interactive progress on capable terminals and key/value records for pipes
and CI. `--no-color` and `--ascii` control display styling. These options
also work with `build` and `build-release`. See the [build guide](../tools/build.md#console-output).
Pass `--json` to emit JSON Lines pipeline events with `kind`, `runId`,
`sequence` and step details. Dependency resolution, project preparation, build
and optional install share one run ID and are saved in
`.zarvan/build/runs.jsonl`. A successful command also emits the legacy
`buildSucceeded` record. Use `zarvan build --history --json` to inspect runs.
Signed releases use `zarvan build-release --json` with the same event format.


## idle validate

```bash
zarvan idle validate assets/idle_game.json
```

Checks an idle game definition and prints every problem with its path (`generators[2].cost.growth must be a number >= 1`),
exit 1 if there are any; on success prints `OK` with the number of generators and upgrades. Run it after editing the JSON, in
CI, or from an agent.

## idle simulate

```bash
zarvan idle simulate assets/idle_game.json --days 2 --prestige-at 2
```

Plays an idle game definition with a deterministic greedy strategy (always buy the best payback, prestige any
layer when it pays `--prestige-at` times what you hold of that layer's currency, play incomplete challenges in
order) and prints when income passes each power of ten, each prestige, each challenge start/completion, each
achievement and the final income. Exits 1 on an invalid definition, printing every problem with its path. The
same input always prints the same report.

| Option | Default | Meaning |
|---|---|---|
| `--days` | `3` | Game time to simulate. |
| `--prestige-at` | never | Prestige a layer once its gain is at least this multiple of what is held. |
| `--play-challenges` / `--no-play-challenges` | on | Start and complete incomplete challenges. |

## studio

Scriptable level editing — the same operations the graphical studio performs,
so an agent can edit levels without opening a UI.

| Subcommand | Does |
|---|---|
| `validate` | Validate all levels in a project against the component schemas. |
| `add-entity` / `remove-entity` / `move-entity` | Entity edits (`add-entity` fills schema defaults). |
| `set-field` | Set one field of one component (creates the component if absent). |
| `set-layer` | Set an entity's draw-order `zIndex`. |
| `paint-tile` / `fill-region` | Edit a `tileMap` (tile id `0` erases). |
| `import-tmx` / `export-tmx` | Convert a Tiled `.tmx` map to a level file and back. |
| `save-prefab` / `place-prefab` | Save an entity as `prefabs/<name>.json`; place a prefab into a level. |
| `diff` | What differs between two level files, by entity and component (`--json`, `--exit-code`). |
| `lock` / `unlock` | Claim / release a level in a shared folder (advisory `<level>.lock`; exit 1 if someone else has it). |
| `merge` | Three-way merge `<base> <ours> <theirs>` by entity and component; exits 1 on conflict. |
| `export-levels` | Rewrite level files in canonical form (validated first). |
| `project-manifest` | Write or update `project.json`. |

### Merging level files in git

Level JSON merges badly line by line (a moved entity and an edited health bar collide on a line
neighbour). `studio merge` merges by entity and component instead, and writes the result over
**ours** the way a git merge driver must:

```gitattributes
# .gitattributes
*.level.json merge=level
```

```bash
git config merge.level.name "zarvan level merge"
git config merge.level.driver "zarvan studio merge %O %A %B"
```

Entities are matched by `name`; give the ones that matter a name. Where both sides changed the same
component differently, ours is kept and the exit code is 1, so git marks the file conflicted.
