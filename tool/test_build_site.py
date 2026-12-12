"""Unit tests for the unified ZARVAN static site & AI-docs builder (`tool/build_site.py`)."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_site


class BuildSiteTests(unittest.TestCase):
    def test_strict_build_enforces_bilingual_parity_and_ai_outputs(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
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
            root = Path(tmp).resolve()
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


if __name__ == "__main__":
    unittest.main()
