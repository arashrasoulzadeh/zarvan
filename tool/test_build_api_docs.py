import contextlib
import io
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import build_api_docs as api


class ApiDocsTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for package in api.PACKAGES:
            (self.root / 'packages' / package).mkdir(parents=True)

    def index(self, package, *, generated=False, content='docs'):
        base = (self.root / 'packages' / package / 'doc' / 'api'
                if generated else self.root / 'site' / 'api' / package)
        base.mkdir(parents=True, exist_ok=True)
        path = base / 'index.html'
        path.write_text(content)
        return path

    def run_main(self, args):
        with contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()):
            return api.main(args, root=self.root)

    def test_build_uses_correct_sdk_and_copies_fresh_indexes(self):
        def run(command, *, cwd, check):
            self.assertTrue(check)
            if command == ['dart', 'doc', '.']:
                self.index(cwd.name, generated=True)

        self.index('zarvan_core', generated=True, content='stale')
        self.index('zarvan_core', content='stale')
        with patch.object(api.subprocess, 'run', side_effect=run) as command:
            self.assertEqual(self.run_main(['zarvan_core', 'zarvan_studio']), 0)
        self.assertEqual([call.args[0] for call in command.call_args_list], [
            ['dart', 'pub', 'get'], ['dart', 'doc', '.'],
            ['flutter', 'pub', 'get'], ['dart', 'doc', '.'],
        ])
        for package in ('zarvan_core', 'zarvan_studio'):
            self.assertEqual((self.root / 'site' / 'api' / package / 'index.html').read_text(), 'docs')

    def test_dependency_or_dartdoc_failure_blocks_publication(self):
        for failing in ('pub', 'doc'):
            with self.subTest(failing=failing):
                self.index('zarvan_gameplay', content='stale')
                def run(command, *, cwd, check):
                    if command[1] == failing:
                        raise subprocess.CalledProcessError(1, command)
                with patch.object(api.subprocess, 'run', side_effect=run):
                    self.assertEqual(self.run_main(['zarvan_gameplay']), 1)
                self.assertFalse((self.root / 'site/api/zarvan_gameplay/index.html').exists())

    def test_success_without_new_index_fails(self):
        self.index('zarvan_studio', generated=True, content='stale')
        with patch.object(api.subprocess, 'run'):
            self.assertEqual(self.run_main(['zarvan_studio']), 1)

    def test_verify_requires_all_nine_nonempty_indexes(self):
        for package in api.PACKAGES[:-1]:
            self.index(package)
        self.assertEqual(self.run_main(['--verify']), 1)
        self.index(api.PACKAGES[-1], content='')
        self.assertEqual(self.run_main(['--verify']), 1)
        self.index(api.PACKAGES[-1])
        self.assertEqual(self.run_main(['--verify']), 0)


if __name__ == '__main__':
    unittest.main()
