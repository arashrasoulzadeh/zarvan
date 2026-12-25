from contextlib import redirect_stderr, redirect_stdout
import io
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

from update_agent_index import GUIDES, INDEX, category, render, shard, tracked_paths, update


class AgentIndexTest(unittest.TestCase):
    def test_exact_coverage_and_roles(self):
        paths = {
            "AGENTS.md", "packages/zarvan_core/lib/zarvan_core.dart",
            "packages/zarvan_core/lib/src/ecs/world.dart",
            "packages/zarvan_core/test/world_test.dart",
            "packages/zarvan_core/coverage_integration/test.dart",
            "packages/zarvan_core/benchmark/world.dart",
            "packages/zarvan_studio/assets/studio_docs/docs/agents.md",
            "docs/agents.md", "docs/fa/agents.md", "docs/img/example.png",
            "packages/new_package/lib/new_package.dart", "tool/new_tool.py",
            ".github/workflows/agent_inventory.yml", "assets/photo.png",
        }
        files = render(paths)
        listed = []
        for name, contents in files.items():
            if name != INDEX + "README.md":
                listed += re.findall(r"^- `([^`]+)`$", contents, re.MULTILINE)
        self.assertEqual(len(listed), len(set(listed)))
        self.assertEqual(set(listed), paths | set(files))
        self.assertEqual(render(paths | set(files)), files)  # fixed point
        self.assertEqual(shard("docs/fa/agents.md"), "docs-fa.md")
        self.assertEqual(category("packages/zarvan_core/coverage_integration/test.dart"),
                         "Recorded coverage artifacts")
        self.assertEqual(category("packages/zarvan_studio/assets/studio_docs/docs/agents.md"),
                         "Bundled Studio documentation")

    def test_staged_changes_are_enforced_and_ignored_files_are_excluded(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            def git(*args):
                subprocess.run(["git", *args], cwd=root, check=True, capture_output=True)
            def write(path, text="example"):
                target = root / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(text, encoding="utf-8")
            def run(check=False):
                with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
                    return update(root, check=check)

            git("init", "-q")
            write(".gitignore", "test_game/\n")
            write("test_game/local.dart")
            write("packages/one/lib/one.dart")
            for guide in GUIDES:
                write(guide)
            write("ENGINE_SYSTEMS.md", "[One](packages/one/lib/one.dart)")
            git("add", ".")
            self.assertNotIn("test_game/local.dart", tracked_paths(root))
            self.assertEqual(run(), 0)
            self.assertEqual(run(check=True), 1)  # generated files must be staged
            git("add", INDEX)
            self.assertEqual(run(check=True), 0)

            write("packages/one/test/feature_test.dart")
            git("add", "packages/one/test/feature_test.dart")
            self.assertEqual(run(check=True), 1)
            self.assertEqual(run(), 0)
            git("add", INDEX)
            self.assertEqual(run(check=True), 0)

            git("mv", "packages/one/lib/one.dart", "packages/one/lib/renamed.dart")
            self.assertEqual(run(check=True), 1)
            self.assertEqual(run(), 0)
            git("add", INDEX)
            self.assertEqual(run(check=True), 1)  # stale link in semantic map
            write("ENGINE_SYSTEMS.md", "[One](packages/one/lib/renamed.dart)")
            git("add", "ENGINE_SYSTEMS.md")
            self.assertEqual(run(check=True), 0)

            git("rm", "-rf", "packages/one")
            self.assertEqual(run(check=True), 1)
            self.assertEqual(run(), 0)
            self.assertFalse((root / INDEX / "one.md").exists())
            git("add", "-A", INDEX)
            write("ENGINE_SYSTEMS.md", "No packages.")
            git("add", "ENGINE_SYSTEMS.md")
            self.assertEqual(run(check=True), 0)

            write(INDEX + "README.md", "tampered")
            self.assertEqual(run(check=True), 1)
            self.assertEqual(run(), 0)
            self.assertEqual(run(check=True), 0)
            write(INDEX + "manual.md", "Do not delete me")
            self.assertEqual(run(check=True), 1)
            self.assertEqual(run(), 1)
            self.assertEqual((root / INDEX / "manual.md").read_text(), "Do not delete me")

    def test_single_backlog_rejects_completed_and_duplicate_lists(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            def git(*args):
                subprocess.run(["git", *args], cwd=root, check=True, capture_output=True)
            def run(check=False):
                with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
                    return update(root, check=check)

            git("init", "-q")
            for guide in GUIDES:
                (root / guide).write_text("# Guide", encoding="utf-8")
            (root / "TODO.md").write_text("- [ ] Open item\n", encoding="utf-8")
            git("add", ".")
            self.assertEqual(run(), 0)
            git("add", INDEX)
            self.assertEqual(run(check=True), 0)

            (root / "TODO.md").write_text("- [x] Already shipped\n", encoding="utf-8")
            self.assertEqual(run(check=True), 1)
            (root / "TODO.md").write_text("- [ ] Open item\n", encoding="utf-8")
            duplicate = root / "packages" / "example" / "TODO.md"
            duplicate.parent.mkdir(parents=True)
            duplicate.write_text("- [ ] Other task\n", encoding="utf-8")
            git("add", "packages")
            self.assertEqual(run(), 0)
            git("add", INDEX)
            self.assertEqual(run(check=True), 1)


if __name__ == "__main__":
    unittest.main()
