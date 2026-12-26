---
title: "Working on the docs & unified website"
description: "How ZARVAN builds its unified bilingual (English + Persian) AI-native website without MkDocs, enforces 100% parity on push, and regenerates reference docs."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">UNIFIED WEBSITE · ZERO MKDOCS · 100% EN/FA PARITY</p>

# Working on the docs &amp; website

The ZARVAN website at `https://meetarash.ir/zarvan/` is built by a single unified, AI-native static site generator — [`tool/build_site.py`](../tool/build_site.py) — combining [`landing/index.html`](../landing/index.html), all English docs (`docs/`), and all 1:1 Persian mirrors (`docs/fa/`) into one cohesive Obsidian &amp; Ancient Gold design system. It is published automatically to GitHub Pages by `.github/workflows/docs.yml` on every push to `main`.
</div>

## Build &amp; preview locally

```bash
python3 -m venv .venv && . .venv/bin/activate
pip install -r tool/site_requirements.txt

# Run builder unit tests + strict full-site build (what CI and pre-push run)
python3 -m unittest discover -s tool -p 'test_build_site.py'
python3 tool/build_site.py --strict --out site

# Preview locally
python3 -m http.server 8765 --directory site
```

## Automatic pre-push hook (keeps style &amp; EN/FA parity in sync)

Install the versioned Git pre-push hook once per clone:

```bash
bash tool/install_hooks.sh
```

On every `git push` that touches `docs/`, `landing/`, `tool/`, or schema/API source files, `.githooks/pre-push` runs `python3 tool/build_site.py --strict --check`, verifying:

- **100% English ↔ Persian 1:1 parity** for every route in `tool/site_nav.yaml`
- **Valid YAML frontmatter** (double-quoted `title` and `description`)
- **Zero broken internal links or missing images**
- **Unified ZARVAN styling &amp; complete AI outputs** (`llms.txt`, `llms-full.txt`, `agent-docs/manifest.json`, `search-index.json`, `sitemap.xml`)

## Conventions

- Keep product requirements in `prd/` and their Persian versions in `prd/fa/`. Put user guides, API references and technical documentation in `docs/`.
- One idea per page. State the audience, prerequisites, public import, expected result, and limitations where applicable.
- **Keep English and Persian in lockstep**: when you add or update `docs/<path>.md`, add or update `docs/fa/<path>.md` in the same change and register it in `tool/site_nav.yaml`.
- **Write a blog post for major releases**: when docs accompany a major user-facing engine update (new public capability, notable behavior/performance change, platform support, compatibility or security change), add matching `blog/en/<slug>.md` and `blog/fa/<slug>.md` files in the same change. The editorial blog is separate from the technical docs and is rendered automatically by `tool/build_site.py`; minor fixes and docs-only edits do not need posts. Include quoted `title`, `description`, and ISO `date` frontmatter.
- Quote YAML frontmatter values (`title: "..."`, `description: "..."`) so colons never break parsing.
- Keep `blog/en/` and `blog/fa/` filenames and dates paired. The builder publishes `/blog/`, `/fa/blog/`, each post, and up to three recent post cards on the landing page.
- Link to other docs with relative `.md` paths. Links leaving `docs/` (to source files or package READMEs) are rewritten automatically to GitHub URLs by `tool/build_site.py`.
- Diagrams are Mermaid fenced blocks (` ```mermaid `) — automatically themed for Dark and Light mode.
- Callouts use `!!! note|tip|warning|info` admonitions.

## Code samples must be real

- Verify every Dart signature and CLI flag against actual package source (`packages/<pkg>/README.md` and `packages/<pkg>/lib/<pkg>.dart`).
- Never use `const` with `Position`, `Velocity`, or `Collider` — their constructors are not const.
- Turn-based samples are tested by `packages/zarvan_gameplay/test/doc_examples_test.dart` and `packages/zarvan_core/test/agent_turn_based_test.dart`; custom-component samples by `packages/zarvan_core/test/custom_component_docs_test.dart`; quiz app tutorial by `packages/zarvan_gameplay/test/tutorial_app_docs_test.dart`.

## Regenerating reference docs &amp; offline bundles

After changing component schemas in `zarvan_core/schemas.dart`:

```bash
cd packages/zarvan_core
dart run tool/gen_component_docs.dart > ../../docs/reference/components.md
```

After adding or changing an operation in `zarvan_tools`:

```bash
cd packages/zarvan_tools
dart run tool/gen_api_docs.dart > ../../docs/reference/operations.md
dart run tool/gen_api_docs.dart --transports > ../../docs/reference/transports.md
```

When a curated page listed in `kRemoteDocsPages` changes, regenerate the offline core Markdown bundle:

```bash
cd packages/zarvan_core
dart run tool/gen_bundled_docs.dart
dart test test/ops/engine_docs_test.dart
```

## Agent discovery outputs

`tool/build_site.py` generates all AI/LLM discovery assets automatically into `site/`:

- `llms.txt` — curated Markdown index of all EN &amp; FA pages and operation groups
- `llms-full.txt` — complete technical documentation corpus in one Markdown stream
- `agent-docs/manifest.json` — versioned JSON manifest with canonical URLs, raw Markdown URLs, language, and SHA-256 hashes
- `agent-docs/pages/<src_uri>` — raw Markdown copy of every page (also linked from every HTML page's `<link rel="alternate" type="text/markdown">` header and `Copy Markdown` button)
- `agent-docs/operations/<group>.md` — focused Markdown references for all 17 operation groups
