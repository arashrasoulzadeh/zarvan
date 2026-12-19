# ZARVAN editorial blog

This folder contains editorial release and engineering stories, separate from the technical reference in `docs/`.

- Add paired files at `blog/en/<slug>.md` and `blog/fa/<slug>.md`.
- Include quoted `title`, `description`, and ISO `date` values in YAML frontmatter. Keep the filename and date paired across languages.
- Use posts for major user-facing changes: new public capabilities, significant behavior or performance changes, platform support, compatibility or security updates. Routine fixes and docs-only changes do not need a post.
- `tool/build_site.py` builds `/blog/`, `/fa/blog/`, each post, and up to three recent cards between Engine and Studio on the home page.

Write a short editorial explanation of what changed, who benefits, and where the boundary or limitation sits. Keep API instructions and exhaustive procedures in `docs/`, then link to them from the post.

Use the published canonical URLs for links from a post to technical documentation. Blog Markdown is rendered as its own site, outside the docs link-rewriting rules.
