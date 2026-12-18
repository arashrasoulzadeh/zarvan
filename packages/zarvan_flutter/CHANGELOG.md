# Changelog

## Unreleased

- Added `WorldTextFitter` for measuring single-line and wrapped world-space labels with RTL support.
- Scene load failures show a dedicated customizable error screen instead of the splash.
- Game exposes its runner-managed loading controller through `game.loadingController`.
- Loading overlay shows progress for multiple concurrent tasks.
- LoadingController exposes immutable snapshots of all active operations.
- Game loading monitor now stays active through asset loading, scene population,
  and warm-up.
- Loading monitor distinguishes whole-pipeline success, failure, and cancellation.
- Loading monitor snapshots expose dependencies and weights; the monitor now
  reports weighted pipeline progress and active step count.
- Loading monitor snapshots now include elapsed time per step, including retry backoff.
- Game exposes a live loading monitor with per-step state, progress, attempts,
  and errors for custom loading screens.
- Idempotent loading steps can opt into bounded retries with cancellable backoff.
- Loading steps can be conditional on values produced by their dependencies;
  skipped step IDs remain available to later steps.
- Loading steps can choose to record a failure and continue the pipeline;
  required steps still abort by default.
- Loading steps can pass typed, temporary results to dependent steps through
  their shared context.
- Games and scenes can register dependency-aware preparation steps; the runner
  executes independent work concurrently and reports weighted progress.
- Scene bundles now resolve lazy `group:` asset packs on first use and retain
  only the four most recently used group archives in memory.
- Add reusable rounded image-card composition, responsive world projection,
  bounded smooth viewport scrolling, fractional tab transitions, and unique
  independent carousel assignment for scene-owned interfaces.

- `ShaderEffect.shaderAsset` lets games render their own Flutter fragment
  shaders live through the ZARVAN renderer, with warmup and serializable
  parameters. Shapes and shader effects can rotate around their centres for
  card-style layouts.

## 0.1.0

Initial release. See the repository's
[CHANGELOG.md](https://github.com/arashrasoulzadeh/zarvan/blob/main/CHANGELOG.md)
for the full, per-commit history across all packages in this monorepo.
