#!/usr/bin/env python3
"""ZARVAN Unified Static Website & AI-Docs Builder (zero MkDocs dependency).

Builds the complete bilingual (English + Persian) ZARVAN website and paired editorial
blog into one cohesive design system shared with `landing/index.html`, along with all AI/agent discovery
artifacts (`llms.txt`, `llms-full.txt`, `agent-docs/manifest.json`, raw Markdown
pages, per-group operation references, `search-index.json`, `sitemap.xml`, and
`robots.txt`).

Usage:
    python3 tool/build_site.py --strict --out site
    python3 tool/build_site.py --strict --check
"""

from __future__ import annotations

import argparse
import hashlib
import html
import json
import os
import posixpath
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from html.parser import HTMLParser
from urllib.parse import urljoin, urlsplit, unquote

import markdown
import yaml
from pymdownx import superfences

REPO_ROOT = Path(__file__).resolve().parent.parent
DOCS_DIR = REPO_ROOT / "docs"
LANDING_FILE = REPO_ROOT / "landing" / "index.html"
NAV_FILE = REPO_ROOT / "tool" / "site_nav.yaml"
ASSETS_SRC = REPO_ROOT / "tool" / "site_assets"
BLOG_DIR = REPO_ROOT / "blog"

SUMMARY = (
    "An agent-native, simulation-first 2D game engine built with Dart. "
    "Content and world state are JSON; the operation registry exposes "
    "validated project and simulation operations."
)

# Strip legacy MkDocs Material icon shortcodes (e.g. `:material-arrow-right:`).
_ICON_SHORTCODE = re.compile(r":(?:material|octicons|fontawesome)-[a-z0-9-]+:\s*")
_MD_LINK = re.compile(r"(!?\[[^\]]*\]\()([^)\s]+)(\))")
_HTML_ATTR = re.compile(r'(\s(?:src|href)=")([^"]+)(")')
_FRONTMATTER = re.compile(r"^---\r?\n(.*?)\r?\n---\r?\n?", re.S)
_COMMIT_SHA = re.compile(r"^[0-9a-fA-F]{7,40}$")


def _resolve_commit_sha() -> tuple[str, str] | None:
    """Return ``(short_sha, full_sha)`` from ``GITHUB_SHA`` or ``git rev-parse HEAD``."""
    raw = os.environ.get("GITHUB_SHA", "").strip()
    if not raw:
        try:
            proc = subprocess.run(
                ["git", "rev-parse", "HEAD"],
                cwd=REPO_ROOT,
                capture_output=True,
                text=True,
                check=False,
                timeout=5,
            )
            raw = proc.stdout.strip() if proc.returncode == 0 else ""
        except (OSError, subprocess.SubprocessError):
            raw = ""
    if not _COMMIT_SHA.fullmatch(raw):
        return None
    full = raw.lower()
    return full[:7], full


def _commit_badge_html(repo_url: str, commit: tuple[str, str] | None) -> str:
    if not commit:
        return ""
    short, full = commit
    href = f"{repo_url.rstrip('/')}/commit/{full}"
    return (
        f'<a class="zv-commit" href="{html.escape(href, quote=True)}" '
        f'target="_blank" rel="noopener" title="Commit {html.escape(full, quote=True)}">'
        f'<code>{html.escape(short)}</code></a>'
    )


@dataclass
class PageSpec:
    section_id: str
    section_en: str
    section_fa: str
    rel_path: str       # e.g. "packages/zarvan_core.md" (relative to docs/ for EN)
    src_uri: str        # e.g. "packages/zarvan_core.md" or "fa/packages/zarvan_core.md"
    lang: str           # "en" | "fa"
    title: str
    url: str            # e.g. "packages/zarvan_core/" or "fa/packages/zarvan_core/"
    twin_url: str       # exact counterpart URL in the other language


def _url_for(rel_path: str, lang: str) -> str:
    prefix = "fa/" if lang == "fa" else ""
    if rel_path == "index.md":
        return prefix
    if rel_path.endswith("/README.md"):
        return prefix + rel_path[: -len("README.md")]
    if rel_path == "README.md":
        return prefix
    return prefix + rel_path[:-3] + "/"


def _load_nav(nav_path: Path) -> tuple[dict, list[dict], dict[str, str]]:
    data = yaml.safe_load(nav_path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError("navigation must be a mapping")
    site, sections = data.get("site"), data.get("sections")
    if not isinstance(site, dict) or any(
        not isinstance(site.get(key), str) or not site[key].strip()
        for key in ("name", "url", "repo_url", "repo_name", "edit_uri")
    ):
        raise ValueError("navigation site metadata is incomplete")
    if not isinstance(sections, list) or not sections:
        raise ValueError("navigation sections must be a nonempty list")
    ids, routes = set(), {"", "fa/"}
    for section in sections:
        if not isinstance(section, dict) or any(
            not isinstance(section.get(key), str) or not section[key].strip()
            for key in ("id", "en", "fa")
        ):
            raise ValueError("invalid navigation section")
        if section["id"] in ids:
            raise ValueError(f"duplicate navigation section: {section['id']}")
        ids.add(section["id"])
        pages = section.get("pages")
        if not isinstance(pages, list) or not pages:
            raise ValueError(f"invalid navigation pages: {section['id']}")
        for page in pages:
            if not isinstance(page, dict) or any(
                not isinstance(page.get(key), str) or not page[key].strip()
                for key in ("path", "en", "fa")
            ):
                raise ValueError("invalid navigation page")
            rel = page["path"]
            if (not rel.endswith(".md") or rel.startswith(("/", "fa/"))
                    or "\\" in rel or any(part in ("", ".", "..") for part in rel.split("/"))):
                raise ValueError(f"unsafe navigation path: {rel}")
            for lang in ("en", "fa"):
                route = _url_for(rel, lang)
                if route in routes:
                    raise ValueError(f"duplicate navigation route: {route}")
                routes.add(route)
    redirects = data.get("legacy_redirects", {})
    if not isinstance(redirects, dict):
        raise ValueError("legacy redirects must be a mapping")
    for old, new in redirects.items():
        if (not isinstance(old, str) or not old.endswith("/") or old.startswith("/")
                or "\\" in old or any(part in ("", ".", "..") for part in old[:-1].split("/"))
                or old in routes or not isinstance(new, str) or new not in routes):
            raise ValueError(f"invalid or conflicting legacy redirect: {old!r} -> {new!r}")
    return site, sections, redirects


def _parse_frontmatter(raw: str, src_uri: str, errors: list[str]) -> tuple[dict, str]:
    m = _FRONTMATTER.match(raw)
    if not m:
        if raw.startswith(('---\n', '---\r\n')):
            errors.append(f'{src_uri}: unterminated YAML frontmatter')
        return {}, raw
    try:
        meta = yaml.safe_load(m.group(1))
        if not isinstance(meta, dict):
            errors.append(f"{src_uri}: YAML frontmatter is not a mapping")
            return {}, raw[m.end() :]
        return meta, raw[m.end() :]
    except Exception as exc:
        errors.append(f"{src_uri}: invalid YAML frontmatter ({exc})")
        return {}, raw[m.end() :]


def _first_sentence(body: str, meta: dict) -> str:
    if meta.get("description"):
        return str(meta["description"]).strip()[:200]
    for block in re.split(r"\n\s*\n", body):
        text = block.strip()
        if not text or text.startswith(("#", "```", "|", "<", "!!!", "=", "-", ":")):
            continue
        text = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", text)
        text = re.sub(r"[*`>]", "", text).replace("\n", " ")
        return re.split(r"(?<=[.!?؟])\s", text, maxsplit=1)[0][:200]
    return ""


def _strip_text(html_str: str) -> str:
    text = re.sub(r"<(script|style|pre)[^>]*>.*?</\1>", " ", html_str, flags=re.S | re.I)
    text = re.sub(r"<[^>]+>", " ", text)
    text = html.unescape(text)
    return re.sub(r"\s+", " ", text).strip()


def _rewrite_target(
    target: str,
    src_uri: str,
    page_url: str,
    repo_url: str,
    valid_urls: set[str],
    docs_dir: Path,
    is_image: bool,
    errors: list[str],
) -> str:
    if not target or target.startswith(("#", "mailto:", "javascript:", "data:", "http://", "https://")):
        return target
    path_part, sep, anchor = target.partition("#")
    if not path_part:
        return target
    # Strip query for existence checks, re-append at end.
    path_clean, qsep, query = path_part.partition("?")

    # Case 0: Links to showcase/app/ (mounted at site root during deployment)
    # Check BEFORE checking whether path leaves docs/ (e.g. `../../showcase/app/` in docs/fa/showcase.md).
    depth = len([seg for seg in page_url.split("/") if seg])
    to_root = "../" * depth
    if path_clean.endswith("showcase/app/") or "showcase/app/" in path_clean or path_clean == "app/":
        dest = to_root + "showcase/app/"
        if qsep:
            dest += "?" + query
        return f"{dest}#{anchor}" if anchor else dest

    src_dir = posixpath.dirname(src_uri)
    resolved_in_docs = posixpath.normpath(posixpath.join(src_dir, path_clean))

    # Case 1: Leaves docs/ -> rewrite to GitHub repo URL (same rule as legacy hooks/repo_links.py)
    if resolved_in_docs.startswith(".."):
        repo_rel = posixpath.normpath(posixpath.join("docs", src_dir, path_clean))
        if not repo_rel.startswith(".."):
            last = posixpath.basename(repo_rel)
            kind = "blob" if "." in last else "tree"
            url = f"{repo_url.rstrip('/')}/{kind}/main/{repo_rel}"
            return f"{url}#{anchor}" if anchor else url
        return target

    # Case 2: Image or static asset inside docs/
    if is_image or not path_clean.endswith(".md"):
        if is_image or resolved_in_docs.startswith(("assets/", "img/", "data/", "stylesheets/", "javascripts/")):
            asset_file = docs_dir / resolved_in_docs
            if not asset_file.is_file():
                errors.append(f"{src_uri}: missing asset '{target}' (resolved '{resolved_in_docs}')")
            dest = to_root + resolved_in_docs
            if qsep:
                dest += "?" + query
            return f"{dest}#{anchor}" if anchor else dest
        # Directory URL link already pointing to a built doc route (e.g. `zarvan_core/` inside packages.md)
        if not is_image:
            base_url_dir = page_url
            cand = posixpath.normpath(posixpath.join(base_url_dir, path_clean)).strip("/")
            cand_slash = (cand + "/") if cand else ""
            if cand_slash in valid_urls or cand_slash.startswith("agent-docs/") or cand_slash in ("llms.txt/", "llms-full.txt/"):
                return target
        return target

    # Case 4: Internal `.md` link
    if resolved_in_docs.startswith("proposals/") or resolved_in_docs == "studio/qa-level-editor.md":
        # Excluded internal proposal/QA docs -> link cleanly to GitHub source
        url = f"{repo_url.rstrip('/')}/blob/main/docs/{resolved_in_docs}"
        return f"{url}#{anchor}" if anchor else url

    target_lang = "fa" if resolved_in_docs.startswith("fa/") else "en"
    inner_rel = resolved_in_docs[3:] if target_lang == "fa" else resolved_in_docs
    target_url = _url_for(inner_rel, target_lang)

    if target_url not in valid_urls and resolved_in_docs != "README.md":
        errors.append(f"{src_uri}: broken internal link '{target}' (expected route '{target_url}')")

    dest = to_root + target_url
    if qsep:
        dest += "?" + query
    return f"{dest}#{anchor}" if anchor else dest


def _preprocess_markdown(body: str) -> str:
    # Remove legacy MkDocs icon shortcodes outside fenced code blocks.
    # All href/src rewriting runs in a single pass in `_postprocess_html` (never twice!).
    out_lines = []
    in_fence = False
    for line in body.splitlines():
        stripped = line.lstrip()
        if stripped.startswith("```"):
            in_fence = not in_fence
            out_lines.append(line)
            continue
        if in_fence:
            out_lines.append(line)
            continue
        out_lines.append(_ICON_SHORTCODE.sub("", line))
    return "\n".join(out_lines) + "\n"


def _postprocess_html(
    rendered: str,
    src_uri: str,
    page_url: str,
    repo_url: str,
    valid_urls: set[str],
    docs_dir: Path,
    lang: str,
    errors: list[str],
) -> str:
    # Rewrite any raw HTML img/src or a/href attributes
    def sub_html(m: re.Match) -> str:
        prefix, target, suffix = m.group(1), m.group(2), m.group(3)
        is_img = "src=" in prefix
        new_t = _rewrite_target(target, src_uri, page_url, repo_url, valid_urls, docs_dir, is_img, errors)
        return prefix + new_t + suffix

    rendered = _HTML_ATTR.sub(sub_html, rendered)

    # Wrap code blocks with Copy button
    copy_label = "کپی" if lang == "fa" else "Copy"
    rendered = re.sub(
        r'<div class="highlight">(<pre>.*?</pre>)</div>',
        lambda m: (
            f'<div class="zv-code-wrap"><button class="zv-code-copy" type="button">{copy_label}</button>'
            f'<div class="highlight">{m.group(1)}</div></div>'
        ),
        rendered,
        flags=re.S,
    )
    # Wrap tables for clean horizontal scrolling
    rendered = re.sub(
        r"(<table\b[^>]*>.*?</table>)",
        r'<div class="zv-table-wrap">\1</div>',
        rendered,
        flags=re.S,
    )
    return rendered


class _ArticleLinks(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.ids = set()
        self.links = []

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        if values.get("id"):
            self.ids.add(values["id"])
        if tag == "a":
            if values.get("name"):
                self.ids.add(values["name"])
            if values.get("href"):
                self.links.append(values["href"])


def _validate_article_anchors(articles, errors):
    """Check links to fragments of pages emitted by this build."""
    parsed = {}
    base = "https://generated-site.invalid/"
    for route, (source, article) in articles.items():
        parser = _ArticleLinks()
        parser.feed(article)
        parsed[route] = (source, parser)
    for route, (source, article) in parsed.items():
        for href in article.links:
            target = urlsplit(urljoin(base + route, href))
            if target.netloc != "generated-site.invalid" or not target.fragment:
                continue
            path = unquote(target.path).lstrip("/")
            if path.endswith("index.html"):
                path = path[:-len("index.html")]
            if path and not path.endswith("/"):
                path += "/"
            if path in parsed and unquote(target.fragment) not in parsed[path][1].ids:
                errors.append(f"{source}: broken anchor '{href}' in {parsed[path][0]}")


def _slugify_unicode(value: str, separator: str) -> str:
    cleaned = re.sub(r"[^\w\s\u0600-\u06FF-]", "", value.strip().lower())
    return re.sub(r"[-\s]+", separator, cleaned).strip(separator) or "section"


def _make_markdown() -> markdown.Markdown:
    return markdown.Markdown(
        extensions=[
            "admonition",
            "attr_list",
            "md_in_html",
            "tables",
            "toc",
            "pymdownx.details",
            "pymdownx.highlight",
            "pymdownx.inlinehilite",
            "pymdownx.superfences",
            "pymdownx.tabbed",
        ],
        extension_configs={
            "toc": {"permalink": False, "slugify": _slugify_unicode},
            "pymdownx.highlight": {"use_pygments": True, "noclasses": False},
            "pymdownx.superfences": {
                "custom_fences": [
                    {
                        "name": "mermaid",
                        "class": "mermaid",
                        "format": superfences.fence_div_format,
                    }
                ]
            },
            "pymdownx.tabbed": {"alternate_style": True},
        },
    )


def _extract_toc_html(tokens: list[dict]) -> str:
    items = []

    def walk(nodes: list[dict], depth: int) -> None:
        for n in nodes:
            if n["level"] in (2, 3):
                cls = "toc-h3" if n["level"] == 3 else "toc-h2"
                label = html.escape(html.unescape(n["name"]))
                items.append(f'<li class="{cls}"><a href="#{html.escape(n["id"])}">{label}</a></li>')
            if n.get("children"):
                walk(n["children"], depth + 1)

    walk(tokens, 0)
    return "<ul>" + "".join(items) + "</ul>" if items else ""


def _operation_groups(ops_markdown: str):
    sections = re.split(r"(?m)^## ([a-z][a-z0-9_]*)\s*$", ops_markdown)
    intro = sections[0].strip()
    for i in range(1, len(sections), 2):
        name, body = sections[i : i + 2]
        yield name, f"{intro}\n\n## {name}\n{body.rstrip()}\n"


def _render_page_html(
    *,
    site_cfg: dict,
    sections: list[dict],
    page: PageSpec,
    article_html: str,
    toc_html: str,
    description: str,
    prev_page: PageSpec | None,
    next_page: PageSpec | None,
    has_mermaid: bool,
) -> str:
    lang = page.lang
    is_fa = lang == "fa"
    dir_attr = "rtl" if is_fa else "ltr"
    depth = len([seg for seg in page.url.split("/") if seg])
    to_root = "../" * depth if depth else "./"
    home_href = to_root + ("?lang=fa" if is_fa else "?lang=en")
    canonical = urljoin(site_cfg["url"], page.url)
    en_href = to_root + (page.twin_url if is_fa else page.url)
    fa_href = to_root + (page.url if is_fa else page.twin_url)
    raw_md_href = to_root + f"agent-docs/pages/{page.src_uri}"
    edit_href = f"{site_cfg['repo_url'].rstrip('/')}/{site_cfg['edit_uri']}{page.src_uri}"

    # Top nav links (one per section)
    top_links = []
    for sec in sections:
        first_p = sec["pages"][0]["path"]
        sec_url = _url_for(first_p, lang)
        active = " is-active" if sec["id"] == page.section_id else ""
        label = html.escape(sec["fa"] if is_fa else sec["en"])
        top_links.append(f'<a class="{active.strip()}" href="{to_root}{sec_url}">{label}</a>')
    blog_label = "وبلاگ" if is_fa else "Blog"
    blog_url = ("fa/" if is_fa else "") + "blog/"
    top_links.append(f'<a href="{to_root}{blog_url}">{blog_label}</a>')

    # Left sidebar nav groups
    side_groups = []
    for sec in sections:
        sec_active = sec["id"] == page.section_id
        collapsed = "" if sec_active else " is-collapsed"
        sec_title = html.escape(sec["fa"] if is_fa else sec["en"])
        links = []
        for p in sec["pages"]:
            p_url = _url_for(p["path"], lang)
            p_label = html.escape(p["fa"] if is_fa else p["en"])
            cls = "zv-nav-link is-active" if p_url == page.url else "zv-nav-link"
            links.append(f'<li><a class="{cls}" href="{to_root}{p_url}">{p_label}</a></li>')
        side_groups.append(
            f'<div class="zv-nav-group{collapsed}">'
            f'<div class="zv-nav-group__title"><span>{sec_title}</span><span class="zv-nav-group__chev">▾</span></div>'
            f'<ul class="zv-nav-group__list">{"".join(links)}</ul>'
            f"</div>"
        )

    # Prev / Next pagination
    pager_html = ""
    if prev_page or next_page:
        prev_lbl = "قبلی" if is_fa else "Previous"
        next_lbl = "بعدی" if is_fa else "Next"
        left = (
            f'<a href="{to_root}{prev_page.url}"><small>{prev_lbl}</small><strong>{html.escape(prev_page.title)}</strong></a>'
            if prev_page
            else "<div></div>"
        )
        right = (
            f'<a class="is-next" href="{to_root}{next_page.url}"><small>{next_lbl}</small><strong>{html.escape(next_page.title)}</strong></a>'
            if next_page
            else "<div></div>"
        )
        pager_html = f'<nav class="zv-pager" aria-label="Pagination">{left}{right}</nav>'

    mermaid_script = (
        '<script type="module">'
        'import mermaid from "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs";'
        'const theme = document.documentElement.getAttribute("data-theme") === "light" ? "default" : "dark";'
        'mermaid.initialize({ startOnLoad: true, theme });'
        "</script>"
        if has_mermaid
        else ""
    )

    ui = {
        "search": "جستجو" if is_fa else "Search",
        "search_ph": "جستجو در مستندات زروان…" if is_fa else "Search ZARVAN documentation…",
        "menu": "منو" if is_fa else "Menu",
        "home": "→ خانه" if is_fa else "← Home",
        "copy_md": "کپی Markdown" if is_fa else "Copy Markdown",
        "raw_md": "فایل .md ↗" if is_fa else "Raw .md ↗",
        "edit": "ویرایش در گیت‌هاب ↗" if is_fa else "Edit ↗",
        "toc": "در این صفحه" if is_fa else "On this page",
        "foot_copy": "© مشارکت‌کنندگان ZARVAN · مجوز MIT · Dart خالص + Flutter" if is_fa else "© ZARVAN contributors · MIT License · Pure Dart + Flutter",
        "foot_home": "صفحه اصلی" if is_fa else "Home",
        "foot_agents": "مرکز عامل‌ها" if is_fa else "Agent hub",
        "foot_pkgs": "۹ بسته" if is_fa else "9 Packages",
        "foot_showcase": "نمایشگاه زنده" if is_fa else "Showcase",
    }

    return f"""<!doctype html>
<html lang="{lang}" dir="{dir_attr}" data-base="{to_root}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{html.escape(page.title)} — ZARVAN</title>
  <meta name="description" content="{html.escape(description)}">
  <meta name="theme-color" content="#090b0f">
  <link rel="canonical" href="{html.escape(canonical)}">
  <link rel="alternate" hreflang="en" href="{html.escape(urljoin(site_cfg['url'], page.twin_url if is_fa else page.url))}">
  <link rel="alternate" hreflang="fa" href="{html.escape(urljoin(site_cfg['url'], page.url if is_fa else page.twin_url))}">
  <link rel="alternate" type="text/markdown" href="{html.escape(urljoin(site_cfg['url'], 'agent-docs/pages/' + page.src_uri))}">
  <link rel="icon" href="{to_root}assets/favicon.png">
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&family=JetBrains+Mono:wght@400;500;600&family=Space+Grotesk:wght@500;600;700&family=Vazirmatn:wght@400;500;600;700;800&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="{to_root}assets/site.css?v=3">
  <script>(function(){{try{{var t=localStorage.getItem('zv-theme');if(t)document.documentElement.setAttribute('data-theme',t);}}catch(e){{}}}})();</script>
</head>
<body>
  <div class="zv-cosmos" aria-hidden="true"></div>

  <header class="zv-header">
    <div class="zv-header__inner">
      <a class="zv-brand" href="{home_href}">
        <span class="zv-brand__mark"><img src="{to_root}assets/logo.png" alt=""></span>
        ZARVAN
      </a>
      <nav class="zv-topnav" aria-label="Sections">{"".join(top_links)}</nav>
      <div class="zv-header__actions">
        <button type="button" class="zv-search-btn" id="zv-search-open" aria-label="{ui['search']}">
          🔍 <span>{ui['search']}</span> <kbd>⌘K</kbd>
        </button>
        <div class="zv-lang-toggle" role="group" aria-label="Language switcher">
          <a data-lang="en" class="{'on' if not is_fa else ''}" href="{en_href}">EN</a>
          <a data-lang="fa" class="{'on' if is_fa else ''}" href="{fa_href}">فا</a>
        </div>
        <button type="button" class="zv-icon-btn" id="zv-theme" aria-label="Toggle light and dark theme" title="Toggle light and dark theme">◐</button>
        <button type="button" class="zv-icon-btn zv-menu-btn" id="zv-menu" aria-label="Toggle sidebar">{ui['menu']}</button>
      </div>
    </div>
  </header>

  <div class="zv-shell">
    <aside class="zv-sidebar" id="zv-sidebar" aria-label="Documentation navigation">
      {"".join(side_groups)}
    </aside>

    <main class="zv-main">
      <div class="zv-page-bar">
        <div class="zv-page-bar__left">
          <a class="zv-page-bar__home" href="{home_href}">{ui['home']}</a>
          <span aria-hidden="true">/</span>
          <span class="zv-page-bar__path">{html.escape(page.src_uri)}</span>
        </div>
        <div class="zv-page-bar__actions">
          <button type="button" class="zv-chip-btn" id="zv-copy-md">{ui['copy_md']}</button>
          <a class="zv-chip-btn" id="zv-raw-md" href="{raw_md_href}" target="_blank" rel="noopener">{ui['raw_md']}</a>
          <a class="zv-chip-btn" href="{html.escape(edit_href)}" target="_blank" rel="noopener">{ui['edit']}</a>
        </div>
      </div>

      <article class="zv-article">
        {article_html}
      </article>

      {pager_html}
    </main>

    <aside class="zv-toc" aria-label="{ui['toc']}">
      <div class="zv-toc__title">{ui['toc']}</div>
      {toc_html}
    </aside>
  </div>

  <footer class="zv-footer">
    <div class="zv-footer__inner">
      <span>{ui['foot_copy']}</span>
      <div class="zv-footer__links">
        <a href="{home_href}">{ui['foot_home']}</a>
        <a href="{to_root}{'fa/' if is_fa else ''}showcase/">{ui['foot_showcase']}</a>
        <a href="{to_root}{'fa/' if is_fa else ''}packages/">{ui['foot_pkgs']}</a>
        <a href="{to_root}{'fa/' if is_fa else ''}agents/">{ui['foot_agents']}</a>
        <a href="{to_root}llms.txt">llms.txt</a>
        <a href="{to_root}agent-docs/manifest.json">manifest.json</a>
        <a href="{html.escape(site_cfg['repo_url'])}" target="_blank" rel="noopener">GitHub ↗</a>
        {_commit_badge_html(site_cfg['repo_url'], _resolve_commit_sha())}
      </div>
    </div>
  </footer>

  <div class="zv-search-modal" id="zv-search-modal" role="dialog" aria-modal="true" aria-label="{ui['search']}">
    <div class="zv-search-box">
      <div class="zv-search-head">
        <span>🔍</span>
        <input type="search" id="zv-search-input" placeholder="{ui['search_ph']}" autocomplete="off">
        <kbd style="font-size:11px;padding:2px 6px;border-radius:5px;border:1px solid var(--line);color:var(--muted)">ESC</kbd>
      </div>
      <div class="zv-search-results" id="zv-search-results"></div>
    </div>
  </div>

  <script src="{to_root}assets/site.js?v=1"></script>
  {mermaid_script}
</body>
</html>
"""


def _blog_page(site_cfg: dict, *, lang: str, title: str, description: str,
               content: str, to_root: str, route: str, twin_route: str) -> str:
    is_fa = lang == "fa"
    labels = ("اجرا", "عامل‌ها", "موتور", "وبلاگ", "استودیو", "بسته‌ها", "نمایشگاه", "بنچمارک‌ها", "مستندات") if is_fa else (
        "Play", "Agents", "Engine", "Blog", "Studio", "Packages", "Showcase", "Benchmarks", "Documentation")
    lang_prefix = "fa/" if is_fa else ""
    nav_items = (
        ("showcase/app/?demo=pong", labels[0]), (lang_prefix + "agents/", labels[1]),
        ("#engine", labels[2]), (lang_prefix + "blog/", labels[3]),
        (lang_prefix + "desktop-apps/", labels[4]), (lang_prefix + "packages/", labels[5]),
        (lang_prefix + "showcase/", labels[6]), (lang_prefix + "benchmarks/", labels[7]),
        (lang_prefix + "getting-started/", labels[8]),
    )
    base = site_cfg["url"]
    en_route, fa_route = (twin_route, route) if is_fa else (route, twin_route)
    nav_html = "".join(
        f'<a class="{"is-active" if href == lang_prefix + "blog/" else ""}" href="{to_root}{href}">{label}</a>'
        for href, label in nav_items
    )
    return f'''<!doctype html><html lang="{lang}" dir="{'rtl' if is_fa else 'ltr'}" class="zv-blog-page" data-base="{to_root}">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{html.escape(title)} · ZARVAN</title><meta name="description" content="{html.escape(description, quote=True)}">
<link rel="canonical" href="{html.escape(urljoin(base, route), quote=True)}">
<link rel="alternate" hreflang="en" href="{html.escape(urljoin(base, en_route), quote=True)}">
<link rel="alternate" hreflang="fa" href="{html.escape(urljoin(base, fa_route), quote=True)}">
<link rel="icon" href="{to_root}assets/favicon.png"><link rel="stylesheet" href="{to_root}assets/site.css?v=3">
<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&family=JetBrains+Mono:wght@400;500;600&family=Space+Grotesk:wght@500;600;700&family=Vazirmatn:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<script>(function(){{try{{var t=localStorage.getItem('zv-theme');if(t)document.documentElement.setAttribute('data-theme',t);}}catch(e){{}}}})();</script></head>
<body><div class="zv-cosmos" aria-hidden="true"></div><header class="zv-header"><div class="zv-header__inner">
<a class="zv-brand" href="{to_root}?lang={lang}"><span class="zv-brand__mark"><img src="{to_root}assets/logo.png" alt=""></span>ZARVAN</a>
<nav class="zv-topnav" aria-label="Primary">{nav_html}</nav>
<div class="zv-header__actions"><div class="zv-lang-toggle" role="group" aria-label="Language"><a data-lang="en" class="{'on' if not is_fa else ''}" href="{to_root}{en_route}">EN</a><a data-lang="fa" class="{'on' if is_fa else ''}" href="{to_root}{fa_route}">فا</a></div><button type="button" class="zv-icon-btn" id="zv-theme" aria-label="Toggle theme">◐</button></div>
</div></header><main class="zv-blog-main">{content}</main><footer class="zv-blog-footer">ZARVAN · <a href="{to_root}{'fa/' if is_fa else ''}blog/">{'همهٔ نوشته‌ها' if is_fa else 'All posts'}</a>{(' · ' + _commit_badge_html(site_cfg['repo_url'], _resolve_commit_sha())) if _resolve_commit_sha() else ''}</footer>
<script src="{to_root}assets/site.js?v=1" defer></script></body></html>'''


def _blog_body_without_duplicate_title(body: str, title: str) -> str:
    """The article template renders the frontmatter title as its H1."""
    lines = body.lstrip().splitlines(keepends=True)
    if lines and lines[0].strip() == f"# {title}":
        return "".join(lines[1:]).lstrip()
    return body


def _postprocess_blog_html(
    rendered: str,
    src_rel: str,
    lang: str,
    to_root: str,
    docs_dir: Path,
    valid_urls: set[str] | None,
    blog_slugs: set[str],
    errors: list[str],
) -> str:
    src_dir = posixpath.dirname(src_rel)

    def sub_html(m: re.Match) -> str:
        prefix, target, suffix = m.group(1), m.group(2), m.group(3)
        is_img = "src=" in prefix
        if not target or target.startswith(("#", "mailto:", "javascript:", "data:", "http://", "https://")):
            return m.group(0)
        path_part, sep, anchor = target.partition("#")
        if not path_part:
            return m.group(0)
        path_clean, qsep, query = path_part.partition("?")
        resolved = posixpath.normpath(posixpath.join(src_dir, path_clean))

        # Reference into docs/ (images, raw data JSON, or Markdown docs pages)
        if resolved.startswith("docs/"):
            in_docs = resolved[5:]
            if is_img or in_docs.startswith(("assets/", "img/", "data/", "stylesheets/", "javascripts/")):
                if not (docs_dir / in_docs).is_file():
                    errors.append(f"{src_rel}: missing asset '{target}' (resolved 'docs/{in_docs}')")
                dest = to_root + in_docs
                if qsep:
                    dest += "?" + query
                return prefix + (f"{dest}#{anchor}" if anchor else dest) + suffix
            if in_docs.endswith(".md"):
                target_lang = "fa" if in_docs.startswith("fa/") else "en"
                inner_rel = in_docs[3:] if target_lang == "fa" else in_docs
                target_url = _url_for(inner_rel, target_lang)
                if valid_urls is not None and target_url not in valid_urls:
                    errors.append(f"{src_rel}: broken doc link '{target}' (expected route '{target_url}')")
                dest = to_root + target_url
                if qsep:
                    dest += "?" + query
                return prefix + (f"{dest}#{anchor}" if anchor else dest) + suffix

        # Sibling blog post link (e.g. `scoped-variable-store.md`)
        if not is_img and resolved.startswith(f"blog/{lang}/") and resolved.endswith(".md"):
            slug = posixpath.basename(resolved)[:-3]
            if slug not in blog_slugs:
                errors.append(f"{src_rel}: broken blog link '{target}'")
            dest = f"../{slug}/"
            if qsep:
                dest += "?" + query
            return prefix + (f"{dest}#{anchor}" if anchor else dest) + suffix

        if is_img:
            errors.append(f"{src_rel}: unresolved blog image '{target}' (resolved '{resolved}')")
        return m.group(0)

    rendered = _HTML_ATTR.sub(sub_html, rendered)

    copy_label = "کپی" if lang == "fa" else "Copy"
    rendered = re.sub(
        r'<div class="highlight">(<pre>.*?</pre>)</div>',
        lambda m: (
            f'<div class="zv-code-wrap"><button class="zv-code-copy" type="button">{copy_label}</button>'
            f'<div class="highlight">{m.group(1)}</div></div>'
        ),
        rendered,
        flags=re.S,
    )
    rendered = re.sub(
        r"(<table\b[^>]*>.*?</table>)",
        r'<div class="zv-table-wrap">\1</div>',
        rendered,
        flags=re.S,
    )
    return rendered


def _build_blog(out_dir: Path, blog_dir: Path, site_cfg: dict, errors: list[str],
                sitemap_urls: list[str], search_index: list[dict], landing_file: Path,
                *, docs_dir: Path = DOCS_DIR, valid_urls: set[str] | None = None) -> None:
    """Build the editorial blog independently from docs navigation and indexes."""
    en_dir, fa_dir = blog_dir / "en", blog_dir / "fa"
    en_files = {p.stem: p for p in en_dir.glob("*.md")} if en_dir.exists() else {}
    fa_files = {p.stem: p for p in fa_dir.glob("*.md")} if fa_dir.exists() else {}
    for slug in set(en_files) | set(fa_files):
        if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", slug):
            errors.append(f"Invalid blog slug {slug!r}; use lowercase ASCII words separated by hyphens")
            en_files.pop(slug, None)
            fa_files.pop(slug, None)
    if not en_files and not fa_files:
        errors.append(f"Blog has no posts: {blog_dir}")
        return
    if set(en_files) != set(fa_files):
        errors.append("Blog posts must have matching English and Persian files under blog/en and blog/fa")
    md, posts = _make_markdown(), []
    blog_slugs = set(en_files.keys() & fa_files.keys())
    for slug in sorted(blog_slugs):
        post = {"slug": slug}
        for lang, files in (("en", en_files), ("fa", fa_files)):
            src = files[slug]
            src_rel = src.relative_to(REPO_ROOT).as_posix()
            meta, body = _parse_frontmatter(src.read_text(encoding="utf-8"), src_rel, errors)
            if not all(isinstance(meta.get(k), str) and meta[k].strip() for k in ("title", "description", "date")):
                errors.append(f"{src.relative_to(REPO_ROOT)}: title, description, and date are required")
                continue
            if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", meta["date"]):
                errors.append(f"{src.relative_to(REPO_ROOT)}: date must use ISO YYYY-MM-DD format")
                continue
            if not body.strip():
                errors.append(f"{src.relative_to(REPO_ROOT)}: empty blog post")
                continue
            md.reset()
            article_root = "../../../" if lang == "fa" else "../../"
            raw_html = md.convert(_preprocess_markdown(_blog_body_without_duplicate_title(body, meta["title"])))
            rendered = _postprocess_blog_html(
                raw_html,
                src_rel,
                lang,
                article_root,
                docs_dir,
                valid_urls,
                blog_slugs,
                errors,
            )
            post[lang] = {"meta": meta, "body": rendered, "text": _strip_text(rendered)}
        if "en" in post and "fa" in post:
            if post["en"]["meta"]["date"] != post["fa"]["meta"]["date"]:
                errors.append(f"blog/{slug}: English and Persian post dates must match")
            posts.append(post)
    posts.sort(key=lambda p: p["en"]["meta"]["date"], reverse=True)
    base = site_cfg["url"].rstrip("/") + "/"

    def card(post: dict, lang: str, href_prefix: str, home: bool = False) -> str:
        item = post[lang]
        if home:
            return (f'<a class="blog-post-card card reveal" href="{href_prefix}{post["slug"]}/">'
                    f'<span class="idx">{html.escape(item["meta"]["date"])}</span>'
                    f'<h3>{html.escape(item["meta"]["title"])}</h3>'
                    f'<p>{html.escape(item["meta"]["description"])}</p>'
                    f'<span class="blog-read">{"ادامهٔ نوشته ←" if lang == "fa" else "Read the post →"}</span></a>')
        return (f'<a class="zv-blog-card" href="{href_prefix}{post["slug"]}/">'
                f'<span class="zv-blog-date">{html.escape(item["meta"]["date"])}</span>'
                f'<h2>{html.escape(item["meta"]["title"])}</h2>'
                f'<p>{html.escape(item["meta"]["description"])}</p>'
                f'<span class="zv-blog-read">{"ادامهٔ نوشته ←" if lang == "fa" else "Read the post →"}</span></a>')

    for lang in ("en", "fa"):
        is_fa = lang == "fa"
        route = "fa/blog/" if is_fa else "blog/"
        root_prefix = "../../" if is_fa else "../"
        subprefix = "../" if is_fa else ""
        title = "وبلاگ زروان" if is_fa else "ZARVAN Blog"
        description = "یادداشت‌هایی دربارهٔ ساخت، قابلیت‌ها و انتشارهای زروان." if is_fa else "Notes on building ZARVAN, its features, and major releases."
        intro = "یادداشت‌های موتور و پشت‌صحنهٔ انتشارها" if is_fa else "Engine notes and release stories"
        content = (f'<section class="zv-blog-index"><p class="zv-kicker">ZARVAN · BLOG</p><h1>{title}</h1>'
                   f'<p class="zv-blog-lead">{intro}</p><div class="zv-blog-grid">'
                   + "".join(card(p, lang, subprefix) for p in posts) + "</div></section>")
        twin = "blog/" if is_fa else "fa/blog/"
        target = out_dir / route / "index.html"
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(_blog_page(site_cfg, lang=lang, title=title, description=description,
                                     content=content, to_root=root_prefix, route=route, twin_route=twin), encoding="utf-8")
        sitemap_urls.append(urljoin(base, route))

        for post in posts:
            item = post[lang]
            post_route = f"{'fa/' if is_fa else ''}blog/{post['slug']}/"
            twin_route = f"{'blog/' if is_fa else 'fa/blog/'}{post['slug']}/"
            article = (f'<article class="zv-blog-article"><a class="zv-blog-back" href="{root_prefix}{route}">← {title}</a>'
                       f'<p class="zv-kicker">{html.escape(item["meta"]["date"])}</p><h1>{html.escape(item["meta"]["title"])}</h1>'
                       f'<p class="zv-blog-lead">{html.escape(item["meta"]["description"])}</p><div class="zv-article">{item["body"]}</div></article>')
            article_root = "../../../" if is_fa else "../../"
            target = out_dir / post_route / "index.html"
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(_blog_page(site_cfg, lang=lang, title=item["meta"]["title"],
                                         description=item["meta"]["description"], content=article,
                                         to_root=article_root, route=post_route, twin_route=twin_route), encoding="utf-8")
            canonical = urljoin(base, post_route)
            sitemap_urls.append(canonical)
            search_index.append({"title": item["meta"]["title"], "section": "وبلاگ" if is_fa else "Blog",
                                 "url": post_route, "lang": lang, "desc": item["meta"]["description"],
                                 "text": item["text"][:1200]})

    landing = out_dir / "index.html"
    if landing.exists():
        source = landing.read_text(encoding="utf-8")
        cards = ('<div class="blog-posts-en">' + "".join(card(p, "en", "blog/", True) for p in posts[:3]) + "</div>"
                 '<div class="blog-posts-fa">' + "".join(card(p, "fa", "fa/blog/", True) for p in posts[:3]) + "</div>")
        if "<!-- BLOG_POSTS -->" not in source:
            errors.append(f"Landing page is missing <!-- BLOG_POSTS -->: {landing_file}")
        else:
            landing.write_text(source.replace("<!-- BLOG_POSTS -->", cards), encoding="utf-8")


def _write_redirect(dest: Path, target_rel: str) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    safe = html.escape(target_rel)
    dest.write_text(
        f'<!doctype html><html lang="fa"><head><meta charset="utf-8">'
        f'<meta http-equiv="refresh" content="0; url={safe}">'
        f'<link rel="canonical" href="{safe}">'
        f'<title>Redirecting…</title></head>'
        f'<body><a href="{safe}">Continue →</a></body></html>\n',
        encoding="utf-8",
    )


def _write_text_sha(site_dir: Path, rel: str, text: str) -> str:
    p = site_dir / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _build_into(
    out_dir: Path,
    *,
    docs_dir: Path = DOCS_DIR,
    landing_file: Path = LANDING_FILE,
    nav_file: Path = NAV_FILE,
    assets_src: Path = ASSETS_SRC,
    strict: bool = True,
) -> list[str]:
    errors: list[str] = []
    try:
        site_cfg, sections, legacy_redirects = _load_nav(nav_file)
    except (OSError, ValueError, yaml.YAMLError) as exc:
        return [f'{nav_file}: invalid navigation ({exc})']
    base_url = site_cfg["url"].rstrip("/") + "/"
    repo_url = site_cfg["repo_url"]

    # Build ordered page list for EN and FA + Persian Hub `fa/index.md`
    en_specs: list[PageSpec] = []
    fa_specs: list[PageSpec] = []

    for sec in sections:
        for entry in sec["pages"]:
            rel = entry["path"]
            en_url = _url_for(rel, "en")
            fa_url = _url_for(rel, "fa")
            en_specs.append(PageSpec(sec["id"], sec["en"], sec["fa"], rel, rel, "en", entry["en"], en_url, fa_url))
            fa_specs.append(PageSpec(sec["id"], sec["en"], sec["fa"], rel, f"fa/{rel}", "fa", entry["fa"], fa_url, en_url))

    # Persian Docs Hub (`docs/fa/index.md` -> `site/fa/index.html`)
    fa_hub = PageSpec("start", "Start", "شروع", "index.md", "fa/index.md", "fa", "مستندات فارسی زروان", "fa/", "")

    valid_urls = {p.url for p in en_specs + fa_specs} | {"", "fa/"} | set(legacy_redirects.keys())

    out_dir.mkdir(parents=True, exist_ok=True)

    # Copy static directories (`docs/assets`, `docs/img`, `docs/data`) & unified CSS/JS
    for folder in ("assets", "img", "data"):
        src = docs_dir / folder
        if src.exists():
            shutil.copytree(src, out_dir / folder, dirs_exist_ok=True)
    for asset_file in ("site.css", "site.js"):
        shutil.copy2(assets_src / asset_file, out_dir / "assets" / asset_file)

    # Copy landing page as site root (`site/index.html`)
    if not landing_file.exists():
        errors.append(f"Missing landing page: {landing_file}")
    else:
        landing_src = landing_file.read_text(encoding="utf-8")
        commit_badge = _commit_badge_html(site_cfg["repo_url"], _resolve_commit_sha())
        landing_src = landing_src.replace(
            "<!-- BUILD_COMMIT -->",
            f" · {commit_badge}" if commit_badge else "",
        )
        (out_dir / "index.html").write_text(landing_src, encoding="utf-8")

    # Render all pages + collect AI discovery & search metadata
    md = _make_markdown()
    manifest: dict = {"formatVersion": 1, "pages": [], "operationGroups": []}
    search_index: list[dict] = []
    articles: dict[str, tuple[str, str]] = {}
    sitemap_urls: list[str] = [base_url]
    llms_entries: list[tuple[int, str, str, str, str]] = []
    full_chunks: list[tuple[int, str, str, str]] = []

    priority_map = {
        "agents.md": 0,
        "guides/for-ai-agents.md": 1,
        "getting-started.md": 2,
        "reference/operations.md": 3,
        "reference/components.md": 4,
    }

    def process_group(specs: list[PageSpec]) -> None:
        for idx, spec in enumerate(specs):
            src_file = docs_dir / spec.src_uri
            if not src_file.exists():
                errors.append(f"Missing page file: docs/{spec.src_uri}")
                continue
            raw_text = src_file.read_text(encoding="utf-8")
            meta, body = _parse_frontmatter(raw_text, spec.src_uri, errors)
            if not body.strip():
                errors.append(f"Empty page body: docs/{spec.src_uri}")
                continue

            desc = _first_sentence(body, meta)
            pre = _preprocess_markdown(body)
            md.reset()
            rendered = md.convert(pre)
            toc_html = _extract_toc_html(getattr(md, "toc_tokens", []))
            final_article = _postprocess_html(
                rendered, spec.src_uri, spec.url, repo_url, valid_urls, docs_dir, spec.lang, errors
            )
            articles[spec.url] = (spec.src_uri, final_article)
            has_mermaid = 'class="mermaid"' in final_article

            prev_p = specs[idx - 1] if idx > 0 else None
            next_p = specs[idx + 1] if idx + 1 < len(specs) else None
            page_html = _render_page_html(
                site_cfg=site_cfg,
                sections=sections,
                page=spec,
                article_html=final_article,
                toc_html=toc_html,
                description=desc,
                prev_page=prev_p,
                next_page=next_p,
                has_mermaid=has_mermaid,
            )

            out_html = out_dir / spec.url / "index.html"
            out_html.parent.mkdir(parents=True, exist_ok=True)
            out_html.write_text(page_html, encoding="utf-8")
            sitemap_urls.append(urljoin(base_url, spec.url))

            # Raw Markdown for AI agents (`agent-docs/pages/<src_uri>`)
            canonical = urljoin(base_url, spec.url)
            raw_rel = f"agent-docs/pages/{spec.src_uri}"
            raw_url = urljoin(base_url, raw_rel)
            raw_doc = f"Source: {spec.src_uri}\nURL: {canonical}\n\n{body.rstrip()}\n"
            digest = _write_text_sha(out_dir, raw_rel, raw_doc)

            manifest["pages"].append({
                "source": spec.src_uri,
                "title": spec.title,
                "description": desc,
                "url": canonical,
                "markdownUrl": raw_url,
                "sha256": digest,
                "language": spec.lang,
            })

            prio = priority_map.get(spec.src_uri, 5 if spec.lang == "en" else 6)
            llms_entries.append((prio, spec.src_uri, spec.title, raw_url, desc))
            full_chunks.append((prio, spec.src_uri, canonical, body.rstrip()))

            # Per-group operation Markdown files (from English canonical operations.md)
            if spec.src_uri == "reference/operations.md":
                for group_name, group_body in _operation_groups(body):
                    g_rel = f"agent-docs/operations/{group_name}.md"
                    g_url = urljoin(base_url, g_rel)
                    g_sha = _write_text_sha(out_dir, g_rel, group_body)
                    manifest["operationGroups"].append({
                        "name": group_name,
                        "markdownUrl": g_url,
                        "url": f"{canonical}#{group_name}",
                        "sha256": g_sha,
                    })

            # Client-side search index entry
            search_index.append({
                "title": spec.title,
                "section": spec.section_fa if spec.lang == "fa" else spec.section_en,
                "url": spec.url,
                "lang": spec.lang,
                "desc": desc,
                "text": _strip_text(final_article)[:1200],
            })

    process_group(en_specs)
    process_group(fa_specs)
    process_group([fa_hub])
    _validate_article_anchors(articles, errors)
    landing_html = (out_dir / "index.html").read_text(encoding="utf-8") if (out_dir / "index.html").exists() else ""
    if "<!-- BLOG_POSTS -->" in landing_html:
        _build_blog(out_dir, BLOG_DIR, site_cfg, errors, sitemap_urls, search_index, landing_file,
                    docs_dir=docs_dir, valid_urls=valid_urls)

    # Legacy Persian redirects
    for old_url, new_url in legacy_redirects.items():
        depth = len([seg for seg in old_url.split("/") if seg])
        rel_target = ("../" * depth) + new_url
        _write_redirect(out_dir / old_url / "index.html", rel_target)

    # Emit AI discovery files (`llms.txt`, `llms-full.txt`, `agent-docs/manifest.json`)
    llms_entries.sort(key=lambda x: (x[0], x[1]))
    full_chunks.sort(key=lambda x: (x[0], x[1]))

    llms_lines = [
        "# ZARVAN",
        "",
        f"> {SUMMARY}",
        "",
        "Start with the Agent hub for integration contracts. "
        "Use the live operation registry for exact tool schemas. Links below serve raw Markdown; "
        "each page identifies its canonical HTML URL and original source path. "
        "Relative links refer to the original source tree.",
        "",
        f"- [Full documentation Markdown]({urljoin(base_url, 'llms-full.txt')})",
        f"- [Machine-readable documentation manifest]({urljoin(base_url, 'agent-docs/manifest.json')})",
        "",
        "## Pages",
        "",
    ]
    for _, _, title, raw_url, desc in llms_entries:
        llms_lines.append(f"- [{title}]({raw_url})" + (f": {desc}" if desc else ""))
    llms_lines.extend(["", "## Operation groups", ""])
    for group in manifest["operationGroups"]:
        llms_lines.append(f"- [{group['name']}]({group['markdownUrl']})")

    full_lines = [
        "# ZARVAN technical documentation",
        "",
        f"> {SUMMARY}",
        "",
        "Each page is identified by its canonical URL and source path. "
        "Relative links in the original Markdown are relative to that source page.",
        "",
    ]
    for _, src_uri, canonical, body_txt in full_chunks:
        full_lines.extend(["---", "", f"Source: {src_uri}", f"URL: {canonical}", "", body_txt, ""])

    _write_text_sha(out_dir, "agent-docs/manifest.json", json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    (out_dir / "llms.txt").write_text("\n".join(llms_lines) + "\n", encoding="utf-8")
    (out_dir / "llms-full.txt").write_text("\n".join(full_lines) + "\n", encoding="utf-8")
    (out_dir / "search-index.json").write_text(json.dumps(search_index, ensure_ascii=False), encoding="utf-8")

    # Emit sitemap.xml & robots.txt (pointing bots + AI agents to llms.txt & manifest)
    sm = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for u in sorted(set(sitemap_urls)):
        sm.append(f"  <url><loc>{html.escape(u)}</loc></url>")
    sm.append("</urlset>\n")
    (out_dir / "sitemap.xml").write_text("\n".join(sm), encoding="utf-8")
    (out_dir / "robots.txt").write_text(
        f"User-agent: *\nAllow: /\nSitemap: {urljoin(base_url, 'sitemap.xml')}\n"
        f"# AI & LLM discovery\n# {urljoin(base_url, 'llms.txt')}\n# {urljoin(base_url, 'agent-docs/manifest.json')}\n",
        encoding="utf-8",
    )

    # Bilingual 404 page
    (out_dir / "404.html").write_text(
        f"""<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>404 — ZARVAN</title><link rel="stylesheet" href="{base_url}assets/site.css?v=3"></head>
<body style="display:grid;place-items:center;min-height:100vh;padding:24px;text-align:center">
<div class="zv-hero-panel" style="max-width:520px"><p class="zv-kicker">404 · PAGE NOT FOUND</p>
<h1>World not found.</h1>
<p>This page doesn't exist — or moved. صفحهٔ مورد نظر پیدا نشد.</p>
<p style="margin-top:20px;display:flex;gap:10px;justify-content:center;flex-wrap:wrap">
<a class="zv-btn zv-btn--primary" href="{base_url}">Home (EN) →</a>
<a class="zv-btn" href="{base_url}fa/">مستندات فارسی ←</a></p></div></body></html>\n""",
        encoding="utf-8",
    )

    if strict and errors:
        return errors
    return errors


def build_site(
    out_dir: Path,
    *,
    docs_dir: Path = DOCS_DIR,
    landing_file: Path = LANDING_FILE,
    nav_file: Path = NAV_FILE,
    assets_src: Path = ASSETS_SRC,
    strict: bool = True,
) -> list[str]:
    requested = Path(out_dir).absolute()
    target = requested.resolve()
    sources = [REPO_ROOT, docs_dir, landing_file, nav_file, assets_src]
    if requested != target or requested.is_symlink():
        return [f"Unsafe output path (alias or symlink): {requested}"]
    for source in sources:
        source = source.resolve()
        if target == source or target in source.parents:
            return [f"Unsafe output path (contains source): {target}"]
        if source != REPO_ROOT and source in target.parents:
            return [f"Unsafe output path (inside source): {target}"]
    marker = ".zarvan-generated-site"
    if target.exists() and (
        not target.is_dir()
        or not ((target / marker).is_file()
                or all((target / name).is_file() for name in
                       ("index.html", "llms.txt", "search-index.json", "sitemap.xml")))
    ):
        return [f"Unsafe output path (not a generated site): {target}"]
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".zarvan-site-", dir=target.parent) as tmp:
        stage = Path(tmp) / "new"
        errors = _build_into(stage, docs_dir=docs_dir, landing_file=landing_file,
                             nav_file=nav_file, assets_src=assets_src, strict=strict)
        if errors:
            return errors
        (stage / marker).write_text("Generated by tool/build_site.py\n", encoding="utf-8")
        backup = Path(tmp) / "previous"
        if target.exists():
            target.rename(backup)
        try:
            stage.rename(target)
        except BaseException:
            if backup.exists():
                backup.rename(target)
            raise
    return []


def main() -> int:
    parser = argparse.ArgumentParser(description="Build the unified bilingual ZARVAN website.")
    parser.add_argument("--out", type=Path, default=REPO_ROOT / "site", help="Output directory (default: site/)")
    parser.add_argument("--strict", action="store_true", help="Fail with non-zero exit code on any error")
    parser.add_argument("--check", action="store_true", help="Build into a temporary directory to validate without touching site/")
    args = parser.parse_args()

    if args.check:
        with tempfile.TemporaryDirectory() as tmp:
            errors = build_site(Path(tmp).resolve() / "site", strict=True)
    else:
        errors = build_site(args.out, strict=args.strict)

    if errors:
        print(f"BUILD FAILED with {len(errors)} error(s):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(f"ZARVAN unified website built cleanly -> {'(check only)' if args.check else args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
