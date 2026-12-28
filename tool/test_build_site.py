"""Unit tests for the unified ZARVAN static site & AI-docs builder (`tool/build_site.py`)."""

from __future__ import annotations

import json
import copy
import yaml
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_site


class BuildSiteTests(unittest.TestCase):
    def test_blog_title_is_rendered_once(self):
        for title in ("Build games", "ساخت بازی"):
            with self.subTest(title=title):
                body = f"# {title}\n\nIntroduction.\n\n## Details\n"
                self.assertEqual(
                    build_site._blog_body_without_duplicate_title(body, title),
                    "Introduction.\n\n## Details\n",
                )
        body = "# A different heading\n\nText.\n"
        self.assertEqual(build_site._blog_body_without_duplicate_title(body, "Title"), body)

    def test_docs_workflow_keeps_production_builds_running(self):
        workflow = yaml.safe_load(
            (build_site.REPO_ROOT / ".github/workflows/docs.yml").read_text(encoding="utf-8")
        )
        concurrency = workflow["concurrency"]
        self.assertIn("github.event_name == 'pull_request'", concurrency["cancel-in-progress"])
        self.assertNotIn("'pages'", concurrency["cancel-in-progress"])
        self.assertIn("github.ref == 'refs/heads/main'", concurrency["group"])
        self.assertIn("'pages'", concurrency["group"])
        self.assertIn("github.ref == 'refs/heads/main'", workflow["jobs"]["deploy"]["if"])

    def test_strict_build_enforces_bilingual_parity_and_ai_outputs(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            docs = root / "docs"
            (docs / "assets").mkdir(parents=True)
            (docs / "img").mkdir(parents=True)
            (docs / "assets" / "logo.png").write_bytes(b"PNG")
            (docs / "assets" / "favicon.png").write_bytes(b"PNG")
            (docs / "img" / "demo.png").write_bytes(b"PNG")

            (docs / "getting-started.md").write_text(
                '---\ntitle: "Getting started"\ndescription: "Start building."\n---\n\n'
                "# Getting started\n\nSee [Operations](reference/operations.md).\n\n![Demo](img/demo.png)\n",
                encoding="utf-8",
            )
            (docs / "reference").mkdir()
            (docs / "reference" / "operations.md").write_text(
                "# Operations\n\nContract.\n\n## world\n\n### `world.build`\n\nBuild.\n",
                encoding="utf-8",
            )

            (docs / "fa" / "reference").mkdir(parents=True)
            (docs / "fa" / "index.md").write_text("# فارسی\n\nخوش آمدید.\n", encoding="utf-8")
            (docs / "fa" / "getting-started.md").write_text(
                '---\ntitle: "شروع سریع"\ndescription: "شروع ساخت."\n---\n\n'
                "# شروع سریع\n\nببینید [عملیات](reference/operations.md).\n\n![دمو](../img/demo.png)\n",
                encoding="utf-8",
            )
            (docs / "fa" / "reference" / "operations.md").write_text(
                "# عملیات\n\nقرارداد.\n\n## world\n\n### `world.build`\n\nساخت.\n",
                encoding="utf-8",
            )

            landing = root / "landing.html"
            landing.write_text("<!doctype html><html><body>Landing</body></html>", encoding="utf-8")

            nav = root / "site_nav.yaml"
            nav.write_text(
                """
site:
  name: ZARVAN
  url: https://example.test/zarvan/
  repo_url: https://github.com/example/zarvan
  repo_name: example/zarvan
  edit_uri: edit/main/docs/
sections:
  - id: start
    en: Start
    fa: شروع
    pages:
      - { path: getting-started.md, en: Getting started, fa: شروع سریع }
      - { path: reference/operations.md, en: Operations, fa: عملیات }
legacy_redirects:
  fa/start/: fa/getting-started/
""",
                encoding="utf-8",
            )

            out = root / "site"
            errors = build_site.build_site(
                out,
                docs_dir=docs,
                landing_file=landing,
                nav_file=nav,
                strict=True,
            )
            self.assertEqual(errors, [])
            self.assertTrue((out / "index.html").exists())
            self.assertTrue((out / "getting-started" / "index.html").exists())
            self.assertTrue((out / "fa" / "getting-started" / "index.html").exists())
            self.assertTrue((out / "fa" / "start" / "index.html").exists())
            self.assertTrue((out / "llms.txt").exists())
            self.assertTrue((out / "llms-full.txt").exists())
            self.assertTrue((out / "search-index.json").exists())
            self.assertTrue((out / "sitemap.xml").exists())
            self.assertTrue((out / "robots.txt").exists())
            self.assertTrue((out / "agent-docs" / "operations" / "world.md").exists())

            manifest = json.loads((out / "agent-docs" / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(manifest["formatVersion"], 1)
            self.assertEqual([g["name"] for g in manifest["operationGroups"]], ["world"])
            langs = {p["language"] for p in manifest["pages"]}
            self.assertEqual(langs, {"en", "fa"})

            # Verify EN<->FA alternate markdown & hreflang tags exist in built HTML
            en_html = (out / "getting-started" / "index.html").read_text(encoding="utf-8")
            self.assertIn('type="text/markdown"', en_html)
            self.assertIn('hreflang="fa"', en_html)
            # Regression: images and internal links must stay local, never rewritten to GitHub
            self.assertIn('src="../img/demo.png"', en_html)
            self.assertIn('href="../reference/operations/"', en_html)
            self.assertNotIn("github.com/example/zarvan/blob/main/img/", en_html)

            fa_html = (out / "fa" / "getting-started" / "index.html").read_text(encoding="utf-8")
            self.assertIn('src="../../img/demo.png"', fa_html)
            self.assertIn('href="../../fa/reference/operations/"', fa_html)

            # Verify missing Persian page triggers strict error
            (docs / "fa" / "getting-started.md").unlink()
            missing_errors = build_site.build_site(
                out,
                docs_dir=docs,
                landing_file=landing,
                nav_file=nav,
                strict=True,
            )
            self.assertTrue(any("fa/getting-started.md" in e for e in missing_errors))
            self.assertEqual((out / 'getting-started/index.html').read_text(encoding='utf-8'), en_html)

    def test_rejects_unsafe_output_paths(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve().resolve()
            docs = root / 'docs'
            docs.mkdir()
            keep = docs / 'keep.txt'
            keep.write_text('keep')
            alias = root / 'alias'
            alias.symlink_to(docs, target_is_directory=True)
            for path in (root, docs, docs / 'nested', alias, build_site.REPO_ROOT):
                with self.subTest(path=path):
                    errors = build_site.build_site(path, docs_dir=docs)
                    self.assertTrue(any('Unsafe output path' in e for e in errors))
            self.assertEqual(keep.read_text(), 'keep')

    def test_bad_frontmatter_has_specific_diagnostics(self):
        for raw, expected in [
            ('---\na: [\n---\n# Body', 'invalid YAML frontmatter'),
            ('---\n- a\n---\n# Body', 'not a mapping'),
            ('---\na: b\n# Body', 'unterminated YAML frontmatter'),
        ]:
            with self.subTest(raw=raw):
                errors = []
                build_site._parse_frontmatter(raw, 'fixture.md', errors)
                self.assertTrue(any(expected in error and 'fixture.md' in error for error in errors))

    def test_invalid_navigation_rejected_before_publication(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve().resolve()
            nav = root/'nav.yaml'
            valid = {'site':{'name':'Fixture','url':'https://example.test/','repo_url':'https://example.test/repo',
                             'repo_name':'repo','edit_uri':'edit/main/docs/'},
                     'sections':[{'id':'start','en':'Start','fa':'شروع',
                                  'pages':[{'path':'page.md','en':'Page','fa':'صفحه'}]}]}
            cases = [('invalid YAML', 'sections: [', 'invalid navigation')]
            for label, change, expected in [
                ('duplicate section', lambda d: d['sections'].append(copy.deepcopy(d['sections'][0])), 'duplicate navigation section'),
                ('duplicate page', lambda d: d['sections'][0]['pages'].append(copy.deepcopy(d['sections'][0]['pages'][0])), 'duplicate navigation route'),
                ('path traversal', lambda d: d['sections'][0]['pages'][0].update(path='../escape.md'), 'unsafe navigation path'),
                ('redirect traversal', lambda d: d.update(legacy_redirects={'../escape/':'page/'}), 'invalid or conflicting legacy redirect'),
            ]:
                bad = copy.deepcopy(valid)
                change(bad)
                cases.append((label, yaml.safe_dump(bad), expected))
            for label, raw, expected in cases:
                with self.subTest(label=label):
                    nav.write_text(raw, encoding='utf-8')
                    errors = build_site.build_site(root/'site', nav_file=nav)
                    self.assertTrue(any(expected in e for e in errors), errors)
                    self.assertFalse((root/'site').exists())
                    self.assertFalse((root/'escape').exists())

    def test_broken_links_and_images_are_independent(self):
        with tempfile.TemporaryDirectory() as tmp:
            docs = Path(tmp)
            for url, image, message in [
                ('missing.md', False, 'broken internal link'),
                ('img/missing.png', True, 'missing asset'),
                ('other.png', True, 'missing asset'),
            ]:
                with self.subTest(url=url):
                    errors = []
                    build_site._rewrite_target(url, 'page.md', 'page/', 'https://example.test/repo',
                                               {'page/'}, docs, image, errors)
                    self.assertEqual(len(errors), 1)
                    self.assertIn(message, errors[0])
                    self.assertIn(url, errors[0])

    def test_fragment_validation_handles_unicode_and_cross_page_links(self):
        articles = {
            'one/': ('one.md', '<h2 id="local">Heading</h2><a href="#local">valid</a>'
                      '<a href="../two/#%D8%A2%D8%B2%D9%85%D9%88%D9%86">valid</a>'
                      '<a href="#missing">invalid</a><a href="../two/#missing">invalid</a>'
                      '<a href="https://external.test/#missing">external</a>'),
            'two/': ('two.md', '<h2 id="آزمون">Heading</h2>'),
        }
        errors = []
        build_site._validate_article_anchors(articles, errors)
        self.assertEqual(len(errors), 2)
        self.assertIn("one.md: broken anchor '#missing'", errors[0])
        self.assertIn("two.md", errors[1])

    def test_blog_postprocess_rewrites_images_links_and_tables(self):
        with tempfile.TemporaryDirectory() as tmp:
            docs = Path(tmp)
            (docs / 'img').mkdir()
            (docs / 'img' / 'chart.svg').write_text('<svg/>', encoding='utf-8')
            (docs / 'data').mkdir()
            (docs / 'data' / 'run.json').write_text('{}', encoding='utf-8')
            raw = (
                '<p><img alt="Chart" src="../../docs/img/chart.svg"></p>'
                '<p><a href="../../docs/benchmarks.md#perf">Docs</a> '
                '<a href="../../docs/data/run.json">Data</a> '
                '<a href="other-post.md">Sibling</a></p>'
                '<table><thead><tr><th>A</th></tr></thead><tbody><tr><td>B</td></tr></tbody></table>'
            )
            errors_en = []
            out_en = build_site._postprocess_blog_html(
                raw, 'blog/en/sample.md', 'en', '../../', docs, {'benchmarks/'}, {'sample', 'other-post'}, errors_en
            )
            self.assertEqual(errors_en, [])
            self.assertIn('src="../../img/chart.svg"', out_en)
            self.assertIn('href="../../benchmarks/#perf"', out_en)
            self.assertIn('href="../../data/run.json"', out_en)
            self.assertIn('href="../other-post/"', out_en)
            self.assertIn('<div class="zv-table-wrap"><table>', out_en)

            errors_fa = []
            out_fa = build_site._postprocess_blog_html(
                raw, 'blog/fa/sample.md', 'fa', '../../../', docs, {'benchmarks/'}, {'sample', 'other-post'}, errors_fa
            )
            self.assertEqual(errors_fa, [])
            self.assertIn('src="../../../img/chart.svg"', out_fa)

            errors_missing = []
            build_site._postprocess_blog_html(
                '<img src="../../docs/img/missing.svg">', 'blog/en/sample.md', 'en', '../../',
                docs, set(), {'sample'}, errors_missing
            )
            self.assertEqual(len(errors_missing), 1)
            self.assertIn('missing asset', errors_missing[0])


if __name__ == "__main__":
    unittest.main()
