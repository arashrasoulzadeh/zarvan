# Working on the docs

The site is [MkDocs Material](https://squidfunk.github.io/mkdocs-material/)
built from this folder and published to GitHub Pages by
`.github/workflows/docs.yml` on every push to `main` that touches `docs/`,
`mkdocs.yml` or the generated-reference inputs.

## Preview locally

```bash
python3 -m venv .venv && . .venv/bin/activate
pip install -r docs/requirements.txt
mkdocs serve            # http://127.0.0.1:8000, live reload
mkdocs build --strict   # what CI runs: fails on broken links
```

## Conventions

- One idea per page. State the audience, prerequisites, public import, expected result and limitations where applicable. Mark incomplete extracts as such. Concepts explain *why*; tutorials are linear; recipes are
  standalone; reference pages are tables.
- Prefer a table or diagram to a paragraph when you're listing or comparing.
- Diagrams are [Mermaid](https://mermaid.js.org/) fenced blocks — they render on
  GitHub and on the site.
- Link to other docs with relative `.md` paths. Links that leave `docs/`
  (to source files or package READMEs) are rewritten to GitHub URLs
  at build time by `hooks/repo_links.py`, so they work in both places.
- Callouts use `!!! note|tip|warning` admonitions.

## Code samples must be real

- Turn-based samples are executed by
  `packages/zarvan_strategy/test/doc_examples_test.dart` and
  `packages/zarvan_core/test/agent_turn_based_test.dart`. When you change a
  sample, change the test in the same commit (and vice versa).
- For other samples, check the signature against the source before committing; add executable tests for new behavior-oriented examples. Do not present CLI placeholders as runnable commands.
- Distinguish trusted Dart behaviors from external agents, file writes from in-memory changes, and public exports from implementation paths. Use the actual registry schema for operation parameters.
- The custom-component recipe has `packages/zarvan_core/test/custom_component_docs_test.dart`; the quiz app tutorial has `packages/zarvan_quiz/test/tutorial_app_docs_test.dart`. Update each test alongside its sample.
- Never use `const` with `Position`, `Velocity` or `Collider` — their
  constructors aren't const.

## Regenerating the component reference

`docs/reference/components.md` is generated from `zarvan_schema`:

```bash
cd packages/zarvan_schema
dart run tool/gen_component_docs.dart > ../../docs/reference/components.md
```

A test fails if the committed file is stale.

`docs/reference/operations.md` is generated from the operation registry (every CLI command, MCP tool, REST route and
JSON-RPC method). After adding or changing an operation:

```bash
cd packages/zarvan_api
dart run tool/gen_api_docs.dart > ../../docs/reference/operations.md
dart run tool/gen_api_docs.dart --transports > ../../docs/reference/transports.md
```

`packages/zarvan_api/test/docs_test.dart` fails when either committed page is stale or a public operation parameter has no description.
When changing operation availability or API transport behavior, also review the API package docs, [agent API tutorial](tutorials/06-agent-api.md), [agent hub](agents.md), `engine_mcp.md`, and any matching landing-page copy. Flutter-dependent operations are API-backed through the configured CLI adapter; they are not CLI-only.

## Agent discovery and offline documentation

MkDocs generates `llms.txt`, `llms-full.txt` and `agent-docs/manifest.json` from navigation using the real page URLs. Each technical page has a raw Markdown copy under `agent-docs/pages/`, and each generated operation group has a focused reference under `agent-docs/operations/`. The versioned manifest records source paths, canonical URLs, Markdown URLs, language and content hashes. The standalone landing page is excluded. Do not edit the generated site outputs. Test the hook from the repository root:

```bash
python -m unittest discover -s hooks -p 'test_*.py'
mkdocs build --strict
test -s site/llms.txt && test -s site/llms-full.txt
test -s site/agent-docs/manifest.json
```

When a curated page listed in `kRemoteDocsPages` changes, regenerate the offline Markdown bundle after regenerating references:

```bash
cd packages/zarvan_core
dart run tool/gen_bundled_docs.dart
dart test test/ops/engine_docs_test.dart
```

The bundle is generated, not hand-authored. API parameter descriptions belong in the operation declarations, not the generated Markdown. Use `engine.operation` to check machine-readable schemas and examples.
