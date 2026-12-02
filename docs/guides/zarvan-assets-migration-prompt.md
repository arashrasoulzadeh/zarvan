# Prompt: migrate a game to ZARVAN asset packs

Paste this prompt into an agent working in an existing ZARVAN game project:

> Migrate this game to ZARVAN asset packs without breaking the current loose
> asset workflow. First run `zarvan assets migrate --project-dir .` and inspect
> the proposed inventory. Identify stable scene IDs from the game's scene
> classes and move each scene-only asset under the matching `scenes` entry;
> keep genuinely shared and bootstrap assets under `shared` or loose as
> documented. Do not delete or move source files. Add the `zarvan.assets.pack`
> step to `zarvan.build.yaml`, preceded by `zarvan.assets.validate`, then make
> sure Flutter bundles `assets/packs/`. Preserve existing build steps and make
> the pack step a prerequisite only for build steps that consume its output.
> Review the diff and report assets whose ownership is ambiguous. Remote
> delivery requires a separate `zarvan.assets.remote-manifest` step and upload
> configuration; do not publish assets unless that deployment is requested.
